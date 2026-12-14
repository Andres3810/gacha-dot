# Character layer tree and extraction contract

The schemas describe the structure produced by the extractor, not a native game file.

## Reading the inventory

* [layer-bindings.tsv](./layer-bindings.tsv): 1 to 1 match of **329 character mount** paths (includes containers and channels). `logicalLayer` is the port name; `instancePath`, the literal path from the outside actor; `parentPath` empty means that actor. `sourceClass` identifies the class that declares the route or uses one of its descendants. For generator compatibility, `frameKeyLine` retains its name: it is now the selection ordinal (1-76), not a code location. `frameKey` is the actual prefix of the direct selection variable, **without** slot number; if empty it does not presuppose 1 frame. `maxFromThisClip` indicates how much of the character is read from * that* clip, not all of its equivalents. Row order is query, **no** painted.
* [timeline-classes.tsv](./timeline-classes.tsv): `chara` literal index and 490 `gacha_club_fla` package timeline classes in the `_85` to `_9879` name stretch, with its declared `MovieClip` members; includes the numerous variants of eyes, bangs, hands and poses. An empty cell shows no absence of nameless shapes or objects. **class suffixes are not selection** IDs or substitute `SymbolClass` or SWF dictionary. A member declared as `MovieClip` does not say what class will occupy that depth in each frame.
* [color-bindings.tsv](./color-bindings.tsv) y [color-transform.md](./color-transform.md): contracts of inkable descendants. [layer-tree.schema.json](./layer-tree.schema.json) y [asset-manifest.schema.json](./asset-manifest.schema.json) are **New formats defined for the extractor**, not formats found in AS3. No fictional manifest is delivered.

Next, **M** = `MainTimeline`. `A` = external actor (`this.char` in editor; `char1` ... `char10` in studio); `F` = `A.char`, `P` = `F.char`, `H` = `P.head.head`, `B` = `P.backhair.backhair`. They are reading abbreviations: they are not instance names of the SWF. Example: `H.eye1.eye1.pupil.pupil` in the TSV is `char.char.head.head.eye1.eye1.pupil.pupil`. Routes retain intentional repetitions. The external Studio clip is instanced as `chara` (`chara` class).

## Hierarchy and selection

`A` declares `char`, `pet`, `hitbox`; only `char` is the character. `F` has `char`, `chatx`, `emote`, `fx`, `fx2`, `shadow`: the shadow and **no** effects go under the head or torso. Sources: `charhome_85`, `character_86`, `MainTimeline`. The icon/miniature (`MainTimeline.miniupdatechar`) uses another drawing; it does not serve as a reference for the full body tree. Pets, scene objects and internal chat design are not body layers.

These are the **19 sibling branches of P**. The first two columns form the 1 to 1 map of the port (`actor.figure.pose.` logical prefix); the last one shows the children and main selectors. The channels and intermediate levels are broken down into the concordance. There is no anatomic inferiation of `near`/`far`.

| Logical layer | Literal instance in P | Descendants and selection (procedure paths) |
|---|---|---|
| backHair | `backhair` | `backhair.backhair.backhair`  <-  `backhair`; `backhair.ponytail.ponytail`  <-  `ponytail` |
| farFoot | `backfoot` | `skinc`; `knee`, `shoe`, `socks`, `pants`  <-  `knee2x`, `shoes2x`, `socks2x`, `pants2x` |
| farHand | `backhand` | `handx`  <-  `hand2x`; `handx.glove`, `handx.wrist`, `sleeves`  <-  `gloves2x`, `wrist2x`, `sleeves2x` |
| farProp | `backweapon` | `weapon`  <-  `weapon2x` |
| farShoulder | `backshoulder` | `skinc`; `shoulder`, `sleeves`  <-  `shoulder2x`, `sleeves2x` |
| FarThigh | `backthigh` | `skinc`; `pants`, `socks`  <-  `pants2x`, `socks2x` |
| waist | `belt` | `shirt`, `jacket`, `belt1`, `belt2`  <-  `shirt`, `shirtex`, `belt1x`, `belt2x` |
| torso | `body` | `skinc`; `shirt`, `jacket`, `pants`  <-  `shirt`, `shirtex`, `pants1x`; `logo`  <-  `logopos`, `logo.c1`  <-  `logo` |
| cape | `cape` | `cape.cape`  <-  `cape` |
| nearFoot | `foot` | `skinc`; `knee`, `shoe`, `socks`, `pants`  <-  `knee1x`, `shoes1x`, `socks1x`, `pants1x` |
| nearHand | `handx` | `handx`  <-  `hand1x`; `handx.glove`, `handx.wrist`, `sleeves`  <-  `gloves1x`, `wrist1x`, `sleeves1x` |
| head | `head` | `head`  <-  `headlayer` in editor; see below |
| neckwear | `scarf` | `scarf1`, `scarf2`  <-  `scarf1x`, `scarf2x` |
| shield | `shield` | `shield`  <-  `shield` |
| nearShoulder | `shoulder` | `skinc`; `shoulder`, `sleeves`  <-  `shoulder1x`, `sleeves1x` |
| tail | `tail` | `tail.tail`  <-  `tail` |
| nearThigh | `thigh` | `skinc`; `pants`, `socks`  <-  `pants1x`, `socks1x` |
| nearProp | `weapon` | `weapon`  <-  `weapon1x` |
| wings | `wings` | `wing1.wing`, `wing2.wing`  <-  `wings1x`, `wings2x` |

The `charposes1x_95` statement matches members with other 23 index classes. That **no** sets the correspondence 25 banks -> classes. The inner head declares 21 children in `headhead_5002`: `accessory1`, `accessory2`, `accessory3`, `ahoge`, `blush`, `eye1`, `eye2`, `eyebrow1`, `eyebrow2`, `faceshadow`, `fronthair`, `glasses`, `hat`, `mouth`, `nose`, `other1`, `other2`, `other3`, `other4`, `rearhair`, `skinc`. `rearhair` and `B.backhair.backhair` are different pieces. `eye1.highlight` and `eye2.highlight2` are the brightnesses that control the program; `rightyeye_6340` also declares `highlight`, without that writing. The eyebrows and pupils have an inner selector clip. Source of routes and selectors: `MainTimeline`.

### Banks, IDs and labels

* $p=1\ldots603$ positive position: `F` $=1+\lfloor(p-1)/25\rfloor$ bank; `P` $=1+((p-1)\bmod25)$ frame. The last bank receives only 601-603. In editor, only `updateall=2`, `dontupdatepose=1`, `standx=1`; `standx=2` force `(1,1)` and hide `F.chatx` are selected. In Studio `updatestudiopose=2` selects the banks of `scenechar=2` actors (`MainTimeline`). Don't invent a 604 pose.
* In full `standx=1` editor update, **`headflip` select** frames from `P.head` and `P.backhair`; it is not a simple sign. If `standx` is not 1, 1 is used in both and 0 rotation in `F`; the hands use 1 and 2 frames respectively. The `headlayer` button chooses 1, 2 or 3 in `H` (`MainTimeline`); `custbox_10886` cyclates it. `hidego` temporarily requests 4 for `bodymapmode=4` ([trace](frame-mapping.md)). Studio uses `headflip` and both hands saved; **`updatestudiochar` does not write `headlayer` on H**. **VERIFIED BY EXTRACTION:** order per frame of the ID 24144 in structural closure.
* The positive IDs of parts `frameKey` **ask for** the same frame number, from 1 Except rules described here. `0` is usually absent because `visible`, **no** an asset with ID 0. For `shirt`, `pants1x`, `pants2x` the minimum customization is 1 (`MainTimeline`). `MainTimeline` gets the main maximums of `totalFrames` from the clip indicated in the TSV; do not confuse the number of frame scripts with that length. The same family limit is used for 2 variants (e.g. `maxeyes` leaves `H.eye1`). **VERIFIED BY EXTRACTION:** lengths per variant in the [range contrast](frame-mapping.md); **NOT VERIFIED IN AIR:** maximum read if font varies and result of an overorder. They are literal `maxheadshape=10`, `maxheadflip=22`, `maxhand=22`, `maxlogopos=18`, `maxhighlight=5`, `maxemote=12`, `maxani=10` (`MainTimeline`).
* `facepreset=1`: `(eyes1x,eyes2x)` outer eye frames. For `2,3,4`: `(35,35),(35,eyes2x),(eyes1x,35)`; for `5,6,7`, same with 34 instead of 35. For **8-40** IDs, the same frame on both eyes, respectively: `37,38,39,44,50,58,43,40,41,42,46,91,49,47,48,51,52,53,54,55,56,57,59,60,89,90,91,92,94,96,98,99,103`. `eyecam=1` selects `(1,1)` in `H.eye1.eye1`/`H.eye2.eye2`; the other `(2,3)` state. `eyehigh=1` allows brightness. With active blinking, when the counter reaches 2 **after decreasing**, the `blinkx` are displayed and both inner eyes and brightness are hidden; when reaching 0 they are reset according to `eyehigh` (`MainTimeline`).
* `wingsani`, `capeani`, `tailani`, `bhairani`, `fhairani` control `P.wings`, `P.cape`, `P.tail`, `B` and, for the latter, **both** `H.fronthair` and `H.ahoge`. `0` stops in 1 frame; positive plays the `ani` label followed by the decimal integer (`MainTimeline`). The six `wings_1151`, `cape_719`, `tail_883`, `nkhairr_97`, `fronthairani_7757`, `ahogeani_9241` classes contain these **frame pairs that jump -> target tag**: `50->ani1`, `89->ani2`, `119->ani3`, `139->ani4`, `152->ani5`, `201->ani6`, `240->ani7`, `270->ani8`, `290->ani9`, `303->ani10`, `308->ani11`. They are not the *start* frames. `ani11` exists as a reference although `maxani=10`; **VERIFIED BY EXTRACTION** numerical destinations in the label table.

### Visibility is distinct from drawing order and masking

`MainTimeline`. Evaluate local visibility **and** that of all parents. `displayhead` governs head and rear hair group; `displayhair` also controls `B` by his parent and the fringe charts, `rearhair` and `ahoge`. `displayface` decides eyebrows, outer eyes, mouth, nose and `faceshadow`, not all children of `H`. `displaybody` controls torso, neck, waist, wings and tail/layer graphics; `displayshoulder`, `displaybackshoulder`, `displayhand`, `displaybackhand`, `displaythigh`, `displaybackthigh`, `displayfoot`, `displaybackfoot` control their branches separately. Optional zero-selection garments are hidden on the affected routes, including both sleeve halves or sock. `emotex` is only shown from 2; FX and shadow, from 1.

Posture exception: If the hand is shown, `weapon` **remains visible even with `weapon1x=0`** in 421-504 and 529-532; outside those intervals it is hidden with 0. The position/scale/rotation inside the prop is also not overwritten at these intervals. For `backweapon` the equivalent interval is 451-456. The shield depends on `displaybackhand` and `shield>=1`. Frame selections and these visibility tests are distinct steps. `bodymapmode=2` hides layer, tail, wings, both props, shield and shadow; `3` hides head/hair, extremities, torso, waist, neck and shade; `4` visible head strength, hides the rest of the branches and shadow (on shield writes in `P.shield.shield`). They're later editor overrides, not SWF masks.

## Local transforms and state traceability

Separate **position from the log on** parent of **pivot into a cropped image**. The following values are absolute allocations to local `x/y`, not scrolling over the author matrix. The branches not adjusted by AS3 retain the frame placement. Do not recenter by budds, do not create an assumed skeleton (e.g.`handx` does not hang from `shoulder`), do not apply offsets twice. Rotation in degrees in Flash space (X right, Y down); reflection on a parent does not exchange the names of children. With column arrays, $M_{mundo}=M_{padre}M_{local}$.

| Normalized state | Original AS3 name in M (by slot unless indicated) | Effect |
|---|---|---|
| `poseId` | `pose` | Bank and frame interior |
| `figureWidthStep` / `figureHeightStep` | `heightx` / `heighty` | `F` Scales |
| `figureRotation` | `rotation` | `F` rotation |
| `headWidthStep` / `headHeightStep` | `headsize` / `headsizey` | Scales of `H` and `B`, equal to each other by axis |
| `headOrientationFrame` / `headOrderFrame` | `headflip` / `headlayer` | Different selectors, not angles |
| `editorFacing` / `editorZoom` | `flip` / `zoomin` (global) | `A` Sign and Scale in `zoomgo` |
| `studioFacing` / `studioZoomStep` | `sceneflip` / `sceneheight` | `A` Sign and Scale in `updateheight` |
| `sceneX` / `sceneY` | `xpos` / `ypos` | Position of `A` under Studio |
| `emoteHeightOffset` | `chatheight` | Derived from `headsizey`, not a pivot |

For the rest, `selection[k]` is traced exactly to `k` in `frameKey` of TSV and to `MainTimeline` control. `adjust[group].x/y/rotation/scaleStepX/scaleStepY` is drawn column by column below, always in `MainTimeline`. For numbered families `N` is replaced by the same digit in **all** columns. An entry can move two drawings without doubling the status. `-` means that there is no such mapping in this table, not zero value.

| Clean group and destination | Local base (x,y) | X/Y keys | Rotation | X/Y scale steps (table) |
|---|---|---|---|---|
| `eye1` -> `H.eye1` | -7.5, -32.5 | `leyexpos` / `leyeypos` | `leyerot` | `leyesize` / `leyesizey` (S) |
| `eye2` -> `H.eye2` | 33.5, -32.5 | `reyexpos` / `reyeypos` | `reyerot` | `reyesize` / `reyesizey` (S) |
| `pupil1` -> `H.eye1.eye1.pupil.pupil` | 0, 0 | `lpupilxpos` / `lpupilypos` | `lpupilrot` | `lpupilsize` / `lpupilsizey` (S) |
| `pupil2` -> `H.eye2.eye2.pupil.pupil` | 0, 0 | `rpupilxpos` / `rpupilypos` | `rpupilrot` | `rpupilsize` / `rpupilsizey` (S) |
| `brow1` -> `H.eyebrow1` | -11.5, -59 | `leyebrowxpos` / `leyebrowypos` | `leyebrowrot` | `leyebrowsize` / `leyebrowsizey` (S) |
| `brow2` -> `H.eyebrow2` | 33.5, -58.5 | `reyebrowxpos` / `reyebrowypos` | `reyebrowrot` | `reyebrowsize` / `reyebrowsizey` (S) |
| `mouth` -> `H.mouth` | 13, -7 | `mouthxpos` / `mouthypos` | `mouthrot` | `mouthsize` / `mouthsizey` (S) |
| `nose` -> `H.nose` | 19, -17 | `nosexpos` / `noseypos` | `noserot` | `nosesize` / `nosesizey` (S) |
| `hat` -> `H.hat` | 4, -62 | `hatxpos` / `hatypos` | `hatrot` | `hatsize` / `hatsizey` (T) |
| `glasses` -> `H.glasses` | 10, -25 | `glassesxpos` / `glassesypos` | `glassesrot` | `glassessize` / `glassessizey` (T) |
| `headExtraN` -> `H.otherN` (1-4) | 2, -62 | `otherNxpos` / `otherNypos` | `otherNrot` | `otherNsize` / `otherNsizey` (T) |
| `faceExtraN` -> `H.accessoryN` (1-3) | -12, -13 | `accNxpos` / `accNypos` | `accNrot` | `accNsize` / `accNsizey` (T) |
| `frontHair` -> `H.fronthair` | 8, -81 | `fronthairxpos` / `fronthairypos` | **frame** `fronthairrot` in `H.fronthair.fronthair`, 1-30 | `fronthairxscale` / `fronthairyscale` (S) |
| `tuft` -> `H.ahoge` | -4, -93 | `ahogexpos` / `ahogeypos` | `ahogerot` | `ahogexscale` / `ahogeyscale` (T) |
| `looseHair` -> `B.backhair.backhair` | 0, 0 | `backhairxpos` / `backhairypos` | `backhairrot` | `backhairxscale` / `backhairyscale` (T) |
| `ponytail` -> `B.ponytail.ponytail` | 21, -43 | `ponytailxpos` / `ponytailypos` | `ponytailrot` | `ponytailxscale` / `ponytailyscale` (T) |
| `cape` -> `P.cape.cape.cape` | 0, 0 | `capexpos` / `capeypos` | `caperot` | `capesize` / `capesizey` (S) |
| `tail` -> `P.tail.tail.tail` | 0, 0 | `tailxpos` / `tailypos` | `tailrot` | `tailsize` / `tailsizey` (S) |
| `wingPair` -> `P.wings.wing1.wing` y `P.wings.wing2.wing` | 0, 0 both | `wingxpos` / `wingypos` | `wingrot` | `wingsize` / `wingsizey` (S) |
| `propN` -> `P.weapon.weapon`, `P.backweapon.weapon` (1,2) | 0, 0 | `propxposNx` / `propyposNx` | `proprotNx` | `propsizeNx`, uniform (S); position exception above |
| `shield` -> `P.shield.shield` | 0, 0 | `shieldxpos` / `shieldypos` | `shieldrot` | `shieldsize`, uniform (S) |
| `effect1` -> `F.fx.fx` | 0, 0 | `specialxpos` / `specialypos` | `specialrot` in **F.fx** | `specialsizex` / `specialsizey` (S) |
| `effect2` -> `F.fx2.fx` | 0, 0 | `specialxpos2x` / `specialypos2x` | `specialrot2x` in **F.fx2** | `specialsizex2x` / `specialsizey2x` (S) |

Each base is added to slot adjustments; it is not the global position. The two effects rotations are written in `updatechar` and not in `updatestudiochar` (`MainTimeline`). `blushpos` controls `H.blush` only Y: steps 1-15 -> `-21,-23,-25,-27,-29,-31,-33,-35,-37,-9,-11,-13,-15,-17,-19`.

| Table | Accurate factors, in index order (from 1) |
|---|---|
| S | `1, 1.05, 1.10, 1.15, 1.20, 1.25, 1.30, 1.35, 1.40, 1.45, 1.50, .55, .60, .65, .70, .75, .80, .85, .90, .95` |
| T | `.80, .84, .88, .92, .96, 1, 1.03, 1.06, 1.09, 1.12, 1.15, .48, .51, .54, .57, .60, .64, .68, .72, .76` |
| Body/head (`MainTimeline`) | `1, 1.03, 1.06, 1.09, 1.12, 1.15, 1.18, 1.21, 1.24, 1.27, .70, .73, .76, .79, .82, .85, .88, .91, .94, .97`; **only X** adds `.65, .60, .55, .50, .45, 1.30, 1.35, 1.40, 1.45, 1.50` |

`zoomgo` Editor (`MainTimeline`): `zoomin` 1,2,3,4,5,10,11 -> (magnitude, and exterior) `(1.1,425),(1.5,480),(2,555),(2.5,630),(3,710),(2.5,900),(1.3,460)`. X positive scale with `flip=1`, negative on the other branch; Y positive scale. Studio `sceneheight` 1-16 -> 1.0 to 4.0 by 0.2; 17-22 -> 0.4 to 0.9 by 0.1; X sign by `sceneflip` (1 positive), never deny Y scale or each tip. `F.chatx` counter-reflective with X scale `+1/-1`. `F.emote`: ID 10 uses X scale -1 with **both** orientations and `(P.head.x+72, P.head.y-chatheight+90)` position; the others visible use `+1/-1` and `(-50,+70)` instead of `(+72,+90)`. `chatheight` for `headsizey` 1-20: `150,153,156,159,161,164,167,170,172,175,118,121,124,128,132,135,138,141,144,147` (`MainTimeline`).

## Extracting depth, registration, bounds and the manifest from a local APK

**rules of the** exchange format. Data is published only if readable; not serialize "UNVERIFIED" as a number, identity, missing mask or pivot centered.

1. Identify the SWF, calculate SHA-256 on the same bytes in both documents. Solve `SymbolClass` (e.g. `chara`) and `DefineSprite`/forms by **CharacterID from the** dictionary. The `rootSymbolId` represents the external actor. A graphic symbol may not have a class. Keeping names and uppercases of classes, placements and `FrameLabel` without standardization. `null` in name or class means *absence verified*, not unawareness.
2. For each timeline of the actor's achievable sprite, play `PlaceObject`/variants, movements, replacements and `RemoveObject`/variant; in each `ShowFrame` issue the **active direct children**, with its effective values, not only changes. A move that does not provide a matrix does not imply identity. Also include nameless placements and unclassified graphics. `frames.number` contiguous from 1, without duplicates; `labels` are frame, without dragging them. In `timelines`, a definition used several times is not duplicated. Leaf shape IDs should be solved in the dictionary even if they do not have a timeline of their own.
3. Inside the same parent/frame, **`depth` increasing = from back to front**; save that command in `placements`, without doubling depth. Walk each subtree in the position of his parent, not interspersing depths of different parents. The `(parent symbolId, frame number)` pair determines the snapshot; the path of instances placed determines the context. `clipDepth` masks according to [color-transform.md](./color-transform.md). `depthgo` (`MainTimeline.depthgo`) rearranges actors, pets and objects from the **** scenario by y-coordinate; it does not give any inner index of the character.
4. Register the **full-next** matrix of the placement (including reflections and bias) and its effective authored RGBA transformation. The JSON uses local scenario pixels: 20 twips per pixel, without rounding the transfers. The local **registration point** is the origin of the symbol; the matrix takes it to `(tx,ty)` in the parent. If you cut the local drawing to 1:1 with upper left corner `(xmin,ymin)`, register `pivot=(-xmin,-ymin)` with respect to that corner; if there is padding, count the *real* corner exported. Do not confuse `tx,ty`, the center of bounds or eye offsets with the pivot. Without raster trimming, use the exported local rectangle as an explicit reference. If the frame is proven empty, `pivot:null` can be used. For non-empty art, unknown is not `null`: incomplete extraction.
5. In the manifest, identify an input by `(category,id,layer,sourceSymbol.symbolId,sourceSymbol.frame)` within the SWF. `category` is the match selector (not a translated category); `id`, its positive selection value; `layer`, the `instancePath` separated in segments from `A`; `sourceSymbol` identifies **the selector clip and its** frame, not the first child or the ordinal of a extracted file. E.g.: `shirt=1` selection describes separate `char.char.body.shirt` and `char.char.belt.shirt`, both 1 frame, not a single image. Solve variants of pose/hand/class from the tree; other nested selectors and their matrices remain active, do not bake the current pose/pallet as the only asset. `tintChannels` are clip-related paths, with exact color prefix and outline control; use `[]` as a path for the clip itself. More than one selector can share descendants (e.g.`logopos` and `logo`). An empty channel list means **no direct binding or descendant applicable in that** drawing, not absence of the parent tint.
6. In addition to validating the schemas, verify common hash, uniqueness of timeline IDs and the composite key of asset, existence of root/frames/symbols, `depth`/`clipDepth`, presence of each route according to its frame and absence of cycles in the expansion used. Cross channels with the TSV (without repeating a path in an input). A frame without drawing is different from a non-existent ID. If the extractor cannot solve a symbol, mask or link, report the SWF, parent, frame and depth; **no** complete with a visual convention. The schemes are structural: JSON Schema does not contrast two documents or prove those relationships.

## Structural parity cases inferred from M without rendering

Unless indicated, editor in full update with `standx=1`, `dontupdatepose=1`, `coloronly=1`; local property is checked after the assignment, not a final pixel.

| ID | Input | Expected departure | Evidence |
|---|---|---|---|
| L01 | `pose=25`, then `26`, then `603` | `(F.frame,P.frame)` = `(1,25)`, `(2,1)`, `(25,3)` | `MainTimeline.updatechar` |
| L02 | `pose=603`, `standx=2`, `hand1x=7`, `hand2x=8`, `headflip=3`, `rotation=90` | Frames `(1,1)`, hands `(1,2)`, `P.head` and `P.backhair` frame 1, `F.rotation=0` | `MainTimeline.updatechar` |
| L03 | `leyexpos=4`, `leyeypos=-2`, `leyerot=15`, `leyesize=12`, `leyesizey=11` | `H.eye1`: `(x,y)=(-3.5,-34.5)`, `15` rotation, `(.55,1.5)` scale | `MainTimeline.updatechar` |
| L04 | `hatxpos=3`, `hatypos=-4`, `hatsize=12`, `hatsizey=6` | `H.hat`: `(7,-66)`, `(.48,1)` scale | `MainTimeline.updatechar` |
| L05 | `heightx=25`, `heighty=20`, `headsize=26`, `headsizey=11` | `F` scale `(.45,.97)`; `H` and `B` scale `(1.30,.70)`; `chatheight=118` | `MainTimeline.updatechar` |
| L06 | `displayhand=1`, `weapon1x=0`, `420,421,504,505,528,529,532,533` poses | `P.weapon.visible`: `false,true,true,false,false,true,true,false` respectively | `MainTimeline.updatechar` |
| L07 | `facepreset=3`, `eyes1x=8`, `eyes2x=9`, `eyecam=2` | `(35,9)` exterior eyes, `(2,3)` interiors | `MainTimeline.updatechar` |
| L08 | `sceneflip=2`, `sceneheight=17`, `scenechar=2` under Studio | `A.scaleX=-.4`, `A.scaleY=.4`, `F.chatx.scaleX=-1` | `MainTimeline.updateheight` |
| L09 | `wingsani=2`, `capeani=0` | `P.wings` plays `ani2`; `P.cape` stops in 1; Wing script in 89 reorders `ani2` | `MainTimeline`; `wings_1151` |

**VERIFIED BY EXTRACTION:** inventory of nameless placements and linkage by parent/frame (sources and fields). **NOT VERIFIED IN AIR:** effect of `q` isolated expression in 10 frame of `charposes4x_9789`. Raster and clipping doubts are in the [colour contract](color-transform.md).
