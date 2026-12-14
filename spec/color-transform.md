# Character color transforms

**Verified by static inspection** unless noted: coefficients, offset rounding, write paths and visibility rules. The same qualification applies to the rows of `color-bindings.tsv`. **Not verified in AIR:** the rasterized pixel and which instance receives an access when names are duplicated. Cases C01-C08 are **derived from static inspection** (C08 is a synthetic contract), not AIR results.

Sources: `fl.motion.Color.setTint`; `MainTimeline` (**M**: `tintColor`, `updatechar`, `updatestudiochar`); `colorwheelbox_11297` (`subbtx`, `outlinebtx`, `colupdate`). `F/P/H/B` abbreviations have the meaning of [layer-tree.md](./layer-tree.md).

## Calculation and operation order

1. Solve the piece and its frames before searching for channels. A channel is a **MovieClip target**, not a RGB component or an index on a global palette. The color reaches `setTint` as `uint` (slot values like `"0xFFEBD2"` move to number); take **R** bits 16-23, **G** from 8-15 and **B** from 0-7. The 24-31 bits are not the alpha of this operation.
2. For each $j$ component of RGB, with $T_j$ tint byte and $t$ force, the multiplier is $m_j=1-t$ and the offset $b_j=\operatorname{round}_{AS3}(T_jt)$. For non-negative operands of the game is $\lfloor T_jt+0.5\rfloor$, **does not round to the pair**. First round the offset, then apply the $v'_j=v_j m_j+b_j$ transformation. Do not use $\operatorname{round}((1-t)v_j+tT_j)$ as a substitute. The builder part of RGBA `(1,1,1,1)` multipliers and `(0,0,0,0)` offsets; `setTint` modifies RGB, **no** alpha. In these alpha instances 1 multiplier and offset 0; alpha/visibility of other levels remain independent. The `alphaSet` parameter of `tintColor` is **strength of the** tint, not opacity of the sprite.
3. In leaves, the force is **1**. The RGB result no longer depends on the original grey or color of the pixel; it retains its coverage. `transform.colorTransform` receives the transform of that **channel by** allocation, unconcatened to which it left the last update. The same color object is used for multiple clips when sharing the key. A graphic element without its own writing retains its authored transformation; if it is below a tinted parent inherits its effect.
4. Then comes the whole tint. `tint` 0-20 chooses $t=k/20$ (21 explicit cases); `tintcolorx` gives the RGB. `tintColor` creates a new `Color` and replaces the transform of each **parent listed**, even with $t=0$. Applies to 19 **pose branches with an exception of** path: for shield is assigned to `P.shield.shield`, not to `P.shield`; adds `F.shadow`. Do not tint `F` whole: `F.chatx` and `F.emote` do not appear in this pass. `F.fx` uses `specialtint` and `tintspecialcolorx`; `F.fx2` uses `specialtint2x` and `tintspecialcolor2x`, with the same table and **without** inheriting the body tint as siblings. Source: `MainTimeline.updatechar` and `MainTimeline.updatestudiochar`.
5. In the leaf  -> parent string, two related transformations before rasterizing are mathematically equivalent to $m=m_pm_h$, $b=m_pb_h+b_p$. Do not apply the parent twice or use the global color as a substitute for the garment color. There is no explicit `clamp` of force or pixel in `Color.setTint`; neither is `else` that will saturate invalid entries in the `tintcol` tables. Do not confuse with the different `brightness` setter, which does narrow down your parameter. For RGBA8 output the representative interval is 0-255. **UNVERIFIED** in `fl.motion.Color` and `MainTimeline`: intermediate quantization, exact saturation, fraction treatment, premultiplied alpha, antialiasing and mixture by native runtime. The RGB vectors below give integers within the * before* range of that step; they do not require an invented rule of conversion to byte. Do not interpret RGB under zero alpha as visible color.

### 1-to-1 mapping of state fields to transforms

| Clean name | Original | Source |
|---|---|---|
| `partRgb[key]` | `colorKey` literal + slot (e.g. `shirtcolor1x1`) | [color-bindings.tsv](./color-bindings.tsv), column `colorKey` |
| `partTransform[key]` | `transformKey` literal + slot (e.g. `shirtc1x1`) | `transformKey` and `layerPath` columns of the [Channel map](color-bindings.tsv) |
| `bodyTintStep` / `bodyTintRgb` | `tint` / `tintcolorx` + slot | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| `effect1TintStep` / `effect1TintRgb` | `specialtint` / `tintspecialcolorx` + slot | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| `effect2TintStep` / `effect2TintRgb` | `specialtint2x` / `tintspecialcolor2x` + slot | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| `tintStrength` | `tintcol` (shared time, **without** slot) | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| `showOutlines` | `displayoutline` + slot (`1` = display; other branch = hide listed destinations) | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |

The [Channel map](./color-bindings.tsv) lists **206 destinations**, **159 transform keys different**. Each row identifies without shortening the route from the outside actor, the original RGB key, the original transform and outline control. There is no need to deduce colors by names of art. Examples that avoid errors:

| Piece | Proven rule |
|---|---|
| Shirt/jacket | `P.body.shirt` and `P.belt.shirt` share `shirtcolor1x/2x/3x` (expanded: `shirtcolor1x`, `shirtcolor2x`, `shirtcolor3x`); `P.body.jacket`/`P.belt.jacket` jackets use `shirtexcolor1x`, `shirtexcolor2x`, `shirtexcolor3x`. `c1` main, `c2` outline, `c3` third color. Do not move `c2` to `c3` in the order of buttons. |
| Tips | Several surfaces per selection: `pants1color1x` reaches `body.pants.c1`, `thigh.pants.c1` and `foot.pants.c1` in `P`. `pants2color1x` to `backthigh.pants.c1` and `backfoot.pants.c1`; **no** to the pelvis. The sleeves dye shoulder and hand; fingers/hand receive `skincolor1x`/`skincolor2x`, glove and wristband have their own channels. |
| Hair | `c1` main and `c2` contours specific to each piece; the third piece color (`...color3x`) goes to **`c5`**. `hairtipscolorx` shared tips/reflections -> `c3` in bangs, `rearhair` and hair tail; `hairacccolorx` -> `c4` in `rearhair`, rear hair and tail. `ahoge` only receives `c1,c2,c5`. `highlights=0` hidden `c3` from bangs; frame is only requested with non-null value in editor, even with zero in Studio ([rules](frame-mapping.md)). |
| Exception of rear hair | `backhairc3x` is prepared from `hairtipscolorx`, and `backlowerhair_394` declares `c3`, **but neither of the two routines assigns that transform to `B.backhair.backhair.c3`**. Do not include it as character binding. **VERIFIED BY EXTRACTION:** form under `c3` in 100 frames of 5543 (contrast). **NOT VERIFIED IN AIR:** visible color. |
| Eyes | `H.eye1.eye1` and `H.eye2.eye2` are written `c1,c2,c3`, with the three keys of their own **** eye. `eye1color3x` and `eye2color3x` also reach `H.eye1.blinkx.c3` and `H.eye2.blinkx.c3` respectively. The inner pupils have two independent colors; the brightnesses are shown/hidden separately. |
| Face and logo | `blushcolorx` and `faceshadowcolorx` dye the entire **clip**, not a `c1`. `logocolorx` is indeed assigned to `P.body.logo.c1`. `faceshadow` is not a crop mask because it has "shadow" in the name. |

`displayoutline` writes `visible` on **67** destinations `c2`, does not change RGB, does not generate a new stroke and does not hide all clips called `c2`. Within the 206 bindings only `c2` of **`H.eye1.eye1`, `H.eye2.eye2` and `H.nose`** are left out of that writing. The outline button can choose the second eye color without the global switch hiding that clip. The TSV distinguishes both made with `outlineToggle`. Wheel selection restrictions (`checkbadcolor`) are UI, not a RGB correction in `setTint`.

## Clipping masks

**VERIFIED BY EXTRACTION:** zero `clipDepth` authored ranges in the snapshots reachable from `chara` of this hash. **VERIFIED BY STATIC INSPECTION:** the search on the AS3 dump and candidate review does not identify a mask assignment. **NOT VERIFIED IN AIR:** masks added or effective running. Belonging to a MovieClip, switching brightness/splash and `bodymapmode` are not evidence of clipping.

**Extractor rule, not observed game result:** in each snapshot of the same parent, a deep $d$ placement with `clipDepth=e` defines a sibling mask in $d<depth\le e$. `e` must be greater than `d`; there doesn't have to be a sibling exactly in `e`. Do not draw the mask as normal art. Apply its geometry with its own matrix in the parent's space; if a container is trimmed, its descendant composition is trimmed. Do not extend the range to equal depths in another parent; resolve the current ranges again if the frame replaces, moves or removes the mask. Keeping all ranges if there is more than one. `clipDepth:null` means * it has been proven that this effective placement does not define a mask*. For other modes of mask/blinding or its exact edge coverage, evidence of SWF/runtime is needed.

## Parity cases: inputs and expected outputs

`RGBA` are straight components for mathematical testing. Without other ancestors no identity or background mix; in a hidden clip `visible` is checked, not the RGB bytes of a transparent pixel.

| ID | Input | Observable output | Evidence |
|---|---|---|---|
| C01 | `P.body.shirt.c1`: RGBA `(8,16,32,73)`, `shirtcolor1x=0x123456`, `tint=0` | `(0,0,0,1)` leaf multipliers, offsets `(18,52,86,0)`; RGBA `(18,52,86,73)`; `P.belt.shirt.c1` receives identical transform | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar`; `Color.setTint` |
| C02 | Leaf `0x204060`, alpha 255; `tint=10`, `tintcolorx=0x010305` | Parent: $m=0.5$, offsets RGB `(1,2,3)`; RGBA resulting `(17,34,51,255)`. The first offset is not 0 | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar`; `Color.setTint` |
| C03 | `c1` inner eye with `eye1color1x=0x445566`, `tint=20`, `tintcolorx=0xC80A14`, alpha 128 | RGBA `(200,10,20,128)`: wins parent to 100 %, does not become opaque | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| C04 | $t=0$, `0xFFFFFFFF` tint, RGBA `(7,9,11,29)` in `tintColor` | `(1,1,1,1)` multipliers, offsets `(0,0,0,0)`, RGBA `(7,9,11,29)`; do not use high byte as alpha | `MainTimeline.tintColor`; `Color.setTint` |
| C05 | Previous visibility `true`: `displayoutline=2`, `shirtcolor2x=0xABCDEF`, `eye1color2x=0x102030` | `P.body.shirt.c2.visible=false`, RGB offsets follow `(171,205,239)`; `H.eye1.eye1.c2` remains visible with `(16,32,48)` | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| C06 | `fronthaircolor3x=0x010203`, `hairtipscolorx=0x112233`, `highlights=0` | `H.fronthair.fronthair.fronthair.c5`: offsets `(1,2,3)`; `c3`: offsets `(17,34,51)` but `visible=false` | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| C07 | `tint=20`, `tintcolorx=0xFF0000`, `specialtint=0`, `specialtint2x=20`, `tintspecialcolor2x=0x0000FF`; RGB FX `(12,34,56)` input | Red shadow; `F.fx` identity -> `(12,34,56)`; `F.fx2` -> `(0,0,255)`. Do not apply red to FXs before their tints | `MainTimeline.updatechar` y `MainTimeline.updatestudiochar` |
| C08 | Synthetic contract test: siblings with `4,5,7,8` depths; mask in `4`, `clipDepth=7`; another parent with `5` depth | Affected only `5,7` of the first parent. `4` is not painted; `8` and the other parent are left out. **It is not a mask observed in the game** | Semantic extraction contract; requires local visual contrast |

L01-L09 cases in the [tree](./layer-tree.md) complement these cases. The capture parity requires the SWF of the same hash and a reference of AIR; passing these vectors alone does not demonstrate it.
