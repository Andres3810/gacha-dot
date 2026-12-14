# Home and Character Customizer stage layout

**Navigation (6.9d.3).** The Gamepad opens the [Mini Games stage](scene-roots.md#arcade-and-combat), not a list over Home. The store takes focus and occupies the full screen, so the pointer cannot reach Home controls behind it. The menu and games share the bundle, not a Home screenshot. Card and drawing coordinates scale together. The outer background is framed separately and does not change simulator coordinates.

**Result:** the RECT of the SWF is `(0, 0; 18000, 10000)` twips: **900 x 500 px**, 24 fps nominal, 96 main frames. Home and Customizer are two states of the same main frame **, 11**. Do not place two scenarios next to each other. `MainTimeline` changes children, frames, visibility and some records; there is no sprite that represents the entire capture of the editor.

## Placement contract

The [stage table, TSV](ui-layout.tsv) is the complete inventory of the **39 direct occupants** of the 11 frame, sorted from back to front. Each row was contrasted with FFDec over the [SWF identified](scene-roots.md). It also contains off-screen records, diagnostics and the five placements that persist from the 1 frame. **No** is a list of 39 elements simultaneously visible. `-` means instance without name or `SymbolClass`; the class, if it exists, carries the prefix `gacha_club_fla.`. All are `DefineSprite` except 28461/28462 (`DefineEditText`) and 24506 (`DefineShape`).

* `first_stage_frame` is the occupant's discharge, not a frame request for the child. Frame base of sprites in the detail tables: **1**, unless expressly indicated. A `gotoAndStop`, tag or child animation can be removed from the base frame.
* `x_px,y_px` locate the **record**, not the corner of the image. In the 39 rows the cross components are zero and the two scales are `scale_fixed16 / 65536`, **without rounding**. Axes: right and down. The PNG exporter scale does not enter this matrix. For children the [local matrix v2](coordinate-system.md) is composed with the parent matrix. The Z of a child is the **path of** depts, not a sum or a new stage depth.
* Filter `role` by `ui.` gives the 26 roots published. The rest names the three backgrounds, the placed actor (25166, not 24343), two auxiliary fields, two hidden controls when entering and five global layers: pointer, cast, ad load, border and anonymous form. They're not cards, pose controls or a second top bar.
* `MainTimeline.frame1` requests `SHOW_ALL` in the full-screen interactive branch (`app=2`); in the other branch requests normal window. **UNVERIFIED:** physical viewport, bands, safe area, effective alignment, device factor and drawing order after callbacks in AIR. No coordinates come from measuring a port catch.

## Home: what each area draws

**Background and actor.** `bgcol` 24708 `(449,252)` and `bgx` 25165 `(450,250)` are not the same plane. `updatebg` adds X/Y displacements of the slot to the second; For each axis the 1-11 steps represent 1,00-1,50 of 0,05 in 0,05; 12-20 represent 0,55-0,95. `fggo` 25649 is **ahead** of `adjustx` (424 versus 403) and below `charbar` (437); the second frame requests the `fgx` internal selector 25648. `char` 25166 is in `(311.7,410.85)` a depth 9 before writing. The `character` module uses 24343 with the shared 24342 kernel: **no** adds another stage transformation for 24343. Zoom, mirror and return change visible anchor; see [States and actions](ui-interactions.md).

**Top.** `topbar` 25541, depth 328, has **one** frame. It contains `avatars` 25447 (depth 4; stage `48.85,25.65`), `titlex` 25525 (15), the gem and gold fields (21/25 and 24/31), level (22/26), XP (29) and its 25539 (32); `gembt` and `profilebt` are controls (35/37). Don't stretch this tree to fill the right. Two siblings overlap there: `newsx` 25568 and `giftbt` 25572. The first places `tabletx` 25555, the two 25567 mobile banners and the forward/opening surfaces; the second contains a control, 25569 text and 25571 graph. **The Customization header does exist:** glyph identification credits static text 25549 (`DefineText2`), within `newsx -> tabletx -> 25554 -> 25549`, `366/1/14/1` deps. With all a 1 frame your record falls into **(574.946929168701171875, 11.830524444580078125)**, $(60721/65536)(63307/65536)$ uniform scale. It is not a 25541 or 28001 title. It is also not the character image of the tablet (`tabletx.char`, 25546). In the bundle text is identified in `unsupported`, **no** is obtained a PNG of its font.

**Right.** `custx` 28001 to 1 frame presents **nine**, not six, input surfaces. Icon and control are different objects; for each row the exact position in stage is $(776.4+s x,198.7+s y)$, with $s=71862/65536$. Exact control scale = $s(k_x,141559)/65536$; do not scale the icon as if it were the hitbox. The stage Z starts with 774. `thetext` 25952 brings together nine pairs of label fields; it does not include the previous header.

| Access | Chart (ID @ depth) | 24589 instance @ depth | x, and in `custx` | $k_x$ |
|---|---|---|---|---:|
| Presets | 25898 @ 9 | `cpresetsbt` @ 76 | -148.65, -31.8 | 144618 |
| Body | 25911 @ 5 | `cbodybt` @ 78 | -52.85, -31.8 | 141604 |
| Head | 25909 @ 3 | `cheadbt` @ 80 | 42, -31.8 | 141604 |
| Clothing | 25913 @ 11 | `cclothesbt` @ 82 | -148.8, 62.65 | 142606 |
| Props | 11260 @ 72 | `cpropsbt` @ 84 | -53.45, 62.65 | 141604 |
| Chat | 25954 @ 68 | `cchatbt` @ 86 | 42.45, 63.05 | 142256 |
| Pets | 25915 @ 47 | `cpetsbt` @ 88 | -148.8, 158.05 | 142606 |
| Objects | 25956 @ 70 | `cobjectsbt` @ 90 | -53.45, 158.05 | 141604 |
| Profile | 25907 @ 1 | `cprofilebt` @ 92 | 42.45, 158.5 | 142256 |

**Left and tools.** `charbar` 25837 is not a ten-row vertical strip: it has **two columns by five rows**. The ten 25833 instances are at depths 2,22,...,182, in order per row. Local coordinates X = -19.45 / 45.35; Y = -162.9, -101.4, -39.9, 21.6, 82.1. Its local scale is 0.8358612060546875; to get the stage apply the 437 row of the TSV. 25836 a depth 202 is the selection indicator, **no** the portrait source. The [portrait contract](ui-interactions.md) distinguishes icon composed of slot, profile avatar and tablet portrait. `freegemsbt` 25680 is a **sibling** under the grid; its first frame includes `gemspin` and `adbt`. `adjustx` 25576 has five 25574 plates, a 25575 shape with pictograms and five 4277 surfaces. Z local 12,14,16,18,20; X local 0.05 and Y -144.55, -72.3, 0, 72.25, 144.55; local scale `(1.3203125,1.9634246826171875)`. Add `(514,252.95)` to Home, `(298,252.95)` after opening edition.

**Down.** In 25905 the snapshots of placements of the 1 and 2 frames match. `optionsbt` is the seventh control, 24589 to `696/77`, `(830,468.25)` record in stage. The previous six occupy 65-75 deps every two. The 25843 plate, bitmap 24412, 25872 label group and selection 25886 belong to the same root. Phone functional text is credited **in** Options, not as the eighth Home button. **UNVERIFIED:** another independent phone access visible in Home.

## Customizer: changes on the same stage

`opencust` hides top bar, novelties, gift, animation and ten slot grid; places the actor in X=154, tools in X=298, reward block in `(85,46)`, side selector in 2 frame and navigation in 3 frame. `closecust` restores, among others, X=317 for the actor and `(85,411)` for the reward. Do not replace the entry line by those values. The background/first plane is still on the stage. A window may appear even if your root record is **outside the RECT**, because it changes the placement of your children.

| Block (local frame) | ID and Z (stage/child) | Accurate registration in stage, px | Stage/observation scale |
|---|---|---|---|
| Active slot (25842:2) | 25841 `charx`, 660/2 | 217.6, 30 | 1; name, icon and arrows. The root remains in -227.05,82. |
| Lower bar (25905:3) | 25890 `studiobts`, 696/1; 25893 `undobt`, 696/7 | 279.25,466.2; 109.35,467.6 | 1; `undobt` starts hidden. |
| PNG position/output (25905:3) | 25901 `standbt`, 696/12; 25904 `savebt`, 696/18 | 34.7,467.65; -78.35,402.5 | 1; presence on the list does not guarantee visibility of `savebt`. |
| Main panel (28001) | `custx`, 774 | 776.4,198.7 | $s$; internal 25959 to depth 1 frame in Body and Presets. It doesn't encapsulate the actor. |
| Body Poses (28001:6) | 26707 `posesx`, 774/95; 26721 `posemore`, 774/151 | $(776.4,198.7)+s(-22.45,216.55)$ y $(776.4,198.7)+s(-279.55,179.4)$ | $s$; do not confuse with the position of the bottom bar. |
| Background selector, sample (28303:2) | 28247 `overpic`, 2584/3 | 408.05,293.95 | 1; **no** is a permanent frame for character preview. |
| Background/front (28303:2/3) | 28285 `selectx`, 2584/1180; 28302 `fgselectx`, 2584/1162 | 142.05,106.75; 140.25,145.95 | 1; closed 1 frame, 2 background, 3 front. |
| Open pallet (28343:2) | 28327 `colorsx`, 3765/12; 28330 `coloron`, 3765/705 | 585.2,31; 340,64.95 | 1 and `(59564,55705)/65536`; 336 selection surfaces, not 337 colors. |

The six categories (Presets, Body, Head, Clothes, Special/Other, Profile) correspond to the **editing navigation**. In Body the local centers of the six surfaces are `(-370.95,-147.9)`, `(-298.95,-147.9)`, `(-227.7,-147.9)`, `(-156.5,-147.9)`, `(-85,-147.9)`, `(-13.4,-147.9)`. Depts 30,32,34,36,38,40; local scale `(110000,87888)/65536`. Do not identify a surface by name only: in this frame the first two carry `presetsbt` in the dictionary. In Presets the header is nested in 25982. For other internal placements see `timelines[ID].frames[frame-1].placements` **by symbolId**, not by position of sprite in the arrangement; compose with the TSV. Trees contain exact matrices, including non-digital matrices, without duplicating the art and snapshots in this specification.

**Status Map:** [character code frames, controls and positions](ui-customizer.md), [445 fields](character-state.md). **UNVERIFIED:** an independent sprite that permanently frames the actor, parity of fonts and pixels, effective instant of each animation/entry, result of external services and any non-deductible final physical position of those matrices and a known state.

## Home music ring

The initial background of the ten slots is `backgrounds.backdrop` **25165:1**: Place the bitmap **24425**, a static urban landscape, at `58062/65536` scale and local `(-506.25,-334.8)` translation. When choosing another background, another 25165 frame is selected. The **non-** color bar ring is baked in that landscape and is not a child of the actor. In the main frame `home` (11), the Z is **1** `backgrounds.base`, **5** `backgrounds.backdrop`, **7** `ui.home_beats` **24517**, **9** actor **25166**. The hoop has `(90,41.15)` record, even scale `59266/65536` and alpha multiplier **100/256**. Its canvas center is the local point `(250,250)`, not the record; do not center the PNG on `(90,41.15)`.

24517 does not have frame class, tags, animated children or callbacks. Its **32** snapshots place **a single** image in depth 1, identity matrix, no rotation, tint or local mask. For the physical frame $f=1\ldots32$ the bitmap is $24442-\lfloor(f-1)/2\rfloor$. They are **16 PNG RGBA really different from 500 x 500**; part of the canvas is transparent. A **24 Hz rated**, each image lasts two ticks; the natural loop is **32 -> 1** (4/3 s). The change of bar lengths is in the images, not at an accumulated angle or in a sample of audio amplitude. Use the same watch as the actor but an independent counter from the frame of the pose. The change of background, mirror and zoom of the actor do not transform the hoop. It is displayed with high quality (`lag=2`), hidden in clean editing/view; BGM mute does not disable it. Hiding an instance does not prove that the player has stopped it. The circle following the pointer (**24492**) is another symbol.

## Title: siblings on frame `main` (6)

The AIR **`com.lunime.gachaclub` descriptor, version 1.0.1**, the native **arm64-v8a** libraries and the SHA-256 of the SWF `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37` were tested. The jump is to the main frame 6 **stopped**. It is not a video, a single sprite or a loop of the main frames 6-10. There are 20 direct occupants. The following rows use role names of the optional module [`screens`](bundle-format.md), **** record in pixels and `k` column of uniform scale in units of 1/65536. Identity = 65536. Alpha by default = 256/256. To solve animated poses, the actual matrices of the v2 tree are composed; two-layer rotations rotated or scaled are not added.

| Dept | Role / ID | Registration x, y | k and observation |
|---:|---|---|---|
| 1 | `title_background` 24516 (`openbg`) | 390.05, 253.85 | 65536; temporary bank of **132** frames |
| 4 | `title_beats` 24518 | 446.9, 249.75 | linear matrix `[a,b,c,d]=[68528,-14313,14313,68528]/65536`; alpha **141/256** |
| 6 | `leaf_roots.title_logo` **24426** | 294.25, 93 | 51964; **bitmap 400 x 400**, without wrapper or frame of its own |
| 7 | `title_caption` 24520 | 451.25, 447.6 | 65536; 24519 plate/degradation, not a text field |
| 9 | `title_brand` 24468 | 7.05, 484.3 | 31689; alpha **172/256**, lower mark 24467; other than the central logo |
| 11 | `vnum` 24521 | 161.6, 472.25 | 53870; direct field of the `texts` index, not a PNG leaf. The execution version overwrites its sample value. |
| 12 | `title_prompt` 24528 | 449.8, 461.75 | 63586; 24522 support @2, 24526 arrows @3/@5, graphic legend 24527 @9 |
| 22 | `touchx` 4277 | 447.8, 248.15 | `(1836329,1036014)/65536`; alpha 0; the starting area is not the legend rectangle |
| 24 / 29 / 34 | `title_restore` 24531 / `title_terms` 24534 / `title_language` 24551 | (865.35,20.15) / (97.4,19.5) / (865.55,476.35) | 46626 / 47066 / 46610; each button has shape, static legend and transparent zone 4277; the language one also has `langx` 24550 @4 |
| 42 | `title_exit_fade` 24553 | -224, 150.05 | 65536; wait in 1, transition from 2, exit callback in 9 (empty physical 10) |
| 44 / 96 / 152 | original panels 24608 / 24631 / 24656 | (1113,174.6) / (1082.95,294.25) / (1062.95,316.05) | 65536 / 52229 / 65536; conditions, recovery and language, not an installation wizard |

The remaining five global siblings (5155, 5157, 5159, 5163, 5177) are the same as the [stage inventory](ui-layout.tsv). The **24496** inlet cast, `screen_fade` role, has `start` in **2** and returns from **8 to 1 stopped**. In title is `(-224.4,148.85)`. The customer's welcome and configuration are their own; the existence of an original button does not oblige them to execute their service or present their conditions.

**What to play** In 24516 the bitmap 24462 lasts the frames 1-132: it contains the decoration and static **side portraits**; they are not ten actors. In **86-132** the articulated character **24461** is also placed to depth **2**: scale ~0.6594 and `tx=62.65`; it changes its height with the saved matrices (Y local 42.05 in 86, -95.45 in 100, 30.4 in 132). The parent without script returns **132 -> 1** and removes the character. When discharged, start the child in 1, not 86 or `ratio=85` (not a frame selector). It has nine independent graphic parts and a 199 surface; its own tags are `still` **1**, `walk` **31**, `walkloop` **35**, `cstill` **56**. The autologous returns in **30, 55, 85** reproduce **1, 35, 56** respectively; at this discharge a walking request was not accredited. Do not make the character walk the 85 consecutive poses ignoring returns.

In 24518, advance **only your child** 24517, placed to 1 depth with `k=67706` and local registration `(-254.25,-256.25)`. Its animation is the same 32 loop as Home; the wrapping inclination is constant, not a tick rotation. In the 24528 prompt the two 24526 children advance **1-49 -> 1**, moving 24525 -> 24524 between 0 and 10.25 px in X. His records are `(165.1,-0.25)` and `(-167.05,-0.25)`; the second is reflected in X. The touch legend is in a **form**, not in the text index. None of these three timelines should advance the language selector.

### The 120 title particles

The entry creates **120** instances of `screens.title_particle` **4281**. They are not part of the 20 autorales occupants. The sprite has a single frame: form **4280** to local depth 3, identity matrix, local box from `(-17.05,-17.05)` to `(17.05,17.05)`. It is placed by its center, not by the corner of the PNG. The background remains in the 0 display index; each new particle is inserted into the 1 index, behind the previous ones and the title ring. They are not 120 textures or 120 timelines.

**When creating a** instance, seven separate random samples are taken, in the order of rows (X before Y). Each $u$ represents a new sample in $[0,1)$, except the scale, which is drawn **once** for both axes. These intervals are requested before any player quantification.

| Magnitude | Initial value | Unit |
|---|---|---|
| Speeds $v_x$, $v_y$ | Each $5u-6$ component, in $[-6,-1)$ | Px logic per pulse, **no** per second |
| Loss of alpha $d$ | $u/100$, in $[0,0.01)$ | alpha per pulse; fixed throughout the life of that instance |
| Position $x$, $y$ | $uW$ and $uH$, with different samples; in the nominal plane: $[0,900)$ and $[0,500)$ | px of stage; $W,H$ are the width and high logic when creating it |
| Initial Alpha | $u$, in $[0,1)$ | opacity fraction; recovery starts off |
| Scale | $s=u$, in $[0,1)$; the same $s$ for X and Y | uniform local factor, also preserved when restarted |

**For each** pulse (`ENTER_FRAME`, 24 Hz nominal), apply these steps **in order**:

1. Add to position its two speeds and **subtract $d$** from alpha, even if it is recovering. Going out on a border doesn't trigger the restart.
2. If the resulting alpha is **<= 0**, **replaces** by two independent integer draws: $x=350+\lfloor750u\rfloor$ (**350-1099** inclusive) and $y=520+\lfloor200u\rfloor$ (**520-719** inclusive). They are fixed coordinates, not percentages or initial discharge ranges. Redraw $v_x$ and $v_y$ with the same initial interval and activate recovery. Do not redraw the alpha, $d$ or scale, or advance the position in that pulse again.
3. If recovery is active, **add 0.15** to alpha, **even at the same pulse that triggers** restart. If after adding you reach **>= 1**, disable recovery. There is no return timer or explicit assignment of alpha to 0 or 1 in these steps. **UNVERIFIED:** the actual rounding or saturation when writing and rereading the alpha in AIR; neither does the RNG sample sequence.

Leaving the title removes the listener from each instance, removes all 120 particles from the stage and clears the collection. A client can update the group on one clock; it does not need a timer per particle.

**Audio.** `main` requests **BGM `title`, ID 30** if music is enabled; Home/return to Home does not impose a restart and Options does not choose a different theme. The accredited repeat parameter is 999. The touch in the start area requires the UI 80 effect if enabled; the port can offer keyboard as an alternative. [Channels and reactivation from Options](audio.md).

## Options: main `options` frame (16)

**40 direct occupants, not a modal exported as an image.** 24708 and 25165 remain in Z 1 and 5. No actor, no `custx`. The following roles are independent (same `k` convention as above). English and Espanol use the first set of fields; you do not get Spanish by asking for the second frame of each field.

| Dept | Role / ID | Registration x, y | k/use |
|---:|---|---|---|
| 7 | `options_beats` **28736** | 667.15, 247.95 | 65536; selector **stopped** in 1 (low: 28735 only) or 2 (high) |
| 13,15,17,19 | `options_toggle` **28739**, four instances | X 284.8; Y 131.1 / 191.95 / 253.1 / 313.9 | 62280; music, SFX, quality and language. Frames 1/2: leaves **28737/28738**. Music/SFX enabled -> 2; high quality -> 2. The fourth does not receive an audio/quality status. |
| 21 | `options_panel` **28741** | 538.9, 235.95 | 72272; 28740 leaf with remaining plates, **no** is the entire panel |
| 23 / 26 | `options_reset_data` **28745** / `options_reset_studio` **28748** | (48.05,88.25) / (2.65,143.8) | 60633 / 65536; 28745 has 28743/28744 plate and field; 28748, 28746 form and 28747 static text |
| 29 | `options_labels` **28769** | 447.7, 251.95 | 72272; ten editables from the table below, not ten sliders |
| 40 | `options_language_icon` **24550** | 159.35, 314.25 | 28465, RGB  x 207/256 and sum (20,23,34); language selector 1-12 (English 1, Spanish 2) |
| 668 / 691 | `options_header_plate` **28771** / `options_header` **28774** | (712.7,36.8) / (711.1,34.6) | 50925 / 65536; 28770 support and `textx` 28772/28773 field |
| 694 | `screen_fade` **24496** | -224.1, 148.85 | 65536; in this sibling (`fademe2`) the entry asks to play from **4** |
| 696 / 774 | `ui.navigation` **25905** / `ui.top_bar` **25541** | (450.1,466.1) / (8,6.5) | 65536; lower bar with `selectx` **25886:7** and higher economy/identity. Do not duplicate these roles in `screens`. |

In **28736:2** there are **two different** placements of 24517, both called `beats`: **1 and 3**, local scale **89238/65536**, alpha **115/256**, in `(-1022.15,-544.4)` and `(-53.9,-114.9)`. Above goes the 28735 plate to **depth 5** (in the low quality variant is a 1 depth). To encourage them, keep 28736 stopped at 2 and select the **24517** frame on both physical paths. Do not replace the panel with expanded 24517 or convert quality into volume.

**Receivers and Legends.** The ten stage zones are **199 -> 198**, alpha 0, linear matrix diagonal `(552386,93834)/65536` over a local box of 36 x 36 px. They have positions other than editables; names are instance identifiers, not text to display. In 28769, frame 1 uses the IDs below; frame 2 uses the same names and depths with **ID+10** for the typographical variant of languages >=9. The language and state replace the sample value. Do not present the initial text as a persisting state.

| Area (dept stage) | Stage click center | Local 28769 field @ depth | Original action |
|---|---|---|---|
| `bgmbt` (671) | 286.9,130.5 | `bgmtxt` 28749 @1 | Switch music; turn off stops channel and reactivate requests ID 30. |
| `sfxbt` (673) | 286.9,191.35 | `sfxtxt` 28750 @2 | Change effects, independent of BGM. |
| `lagbt` (675) | 286.9,253.1 | `lagtxt` 28751 @3 | Low/high quality and selector of the two rings. |
| `languagebt` (677) | 286.9,313.9 | `lantext` 28757 @9 | Open selector 24656:2. |
| `databt` (679) | 614.7,133.05 | `datatext` 28752 @4 | 28802:2 transfer. |
| `checkbt` (681) | 614.7,191.2 | `checktext` 28753 @5 | Phone 28915:2; it's not checking a gift or opening News. |
| `tutorialbt` (683) | 614.7,253 | `replaytext` 28754 @6 | Tutorial 28645:2. |
| `creditsbt` (685) | 614.7,313.8 | `creditstext` 28758 @10 | Credits 28877:2. |
| `titlebt` (687) | 285.2,374.55 | `returntext` 28755 @7 | Confirmation 28817:4 before returning to title. |
| `exitbt` (689) | 614.7,374.65 | `exittext` 28756 @8 | Confirmation 28817:3. |

The two side actions of reset require 28817:2 (data) or :5 (Studio). Other screen siblings: **28802 transfer @812**, **28817 confirmations @839**, **28877 credits @857**, **24656 language @1306**, **28915 @1404**, `ui.tutorial` **28645 @4839**, `ui.player_profile` **28729 @4973** and `ui.loading` **28734 @5153**. The five global layers mentioned above are added together. Do not draw a window open by the mere fact of being placed. No 0-100 sliders, local bundle selector or Hub management were accredited in that SWF: they are customer native controls, not invented frames.

**UNVERIFIED:** Accurate phase of first drawing, interpolation and order of callbacks in AIR, sequence of RNG particles, instant presented when running a tag jump, mixing physical audio and pixel-to-pixel parity. The previous paths, frames and matrices were obtained by static reading, without reproducing code or services of the original.

## Profile, read-only view and editing fields

| View in the main 11 frame | Registration / depth | Tested composition |
|---|---|---|
| Character, edition | 28001:108 in `(776.4,198.7)`, @774, `71862/65536` scale | The values are in `namex`, `birthdayx`, `agex`, `profilex`, `creatorx`, each with a `textx` child. The avatar, club and title are different banks. |
| Additional details | 27964 in the local 140 depth of 108, `(215.55,24.55)` record | Frame 2: five 27886 wrappers and one 24590 closure @29. Favorite color is a free text, not a RGB. |
| Character Consultation | 28179:2 in `(1207.2,120.05)`, @2516, 1 scale | Close 24590 @3 in local `(-359.05,-82.45)`. Name 28174 @53 and author 28176 @55 are direct leaves; the avatar is nested in 28178 @56; title 25525 @50 and club 26468 @67 are siblings. No records or player balances on this record. |
| Transfer of code | 28413 in `(1213.35,200.1)`, @4497, 1 scale | 3 export: 28378 leaf in `(-662.7,205.05)`; 5 offline import: 28410 leaf in `(-665.7,-105.2)`. Both with `64793/65536` scale (use the index matrix). |

**How to locate the text editor.** Read the four `bounds` ends of the [definition](texts.md), compose the matrix of the leaf with that of each wrapper and finally with the transformation of the plane. For name and author **27885** is reused, with local `(-32.8,-2; 218.05,30.15)` box and `(-92.25,-24.65)` record within 27886. Its wrappers are placed respectively in `(-278.65,-61.85)` and `(-278.65,226.95)` in 108: the same ID **no** identifies the same data. Birthday uses 27898, age 27901 and biography 27888. This last box measures **238.7 x 130.15** px local. Do not use the limits of the 24589 transparent surface, glyph metrics, or the center of the window as text boundaries.

### Player Profile (top bar)

In the main 11 frame, the **28729** record is in **(1004.9,118.9)**, depth **4973**, 1 scale. The open frame **2** has **64 placements**. The closure is `closebt`, **24590 @4**, local registration **(-164.4,-85.45)**; it is left in **(840.5,33.45)** on the plane. The large slot image uses **25546** with `avatarId`, not the 25831 tinted icon. The title is the **25525** logo and the club corresponds to the slot. The direct name `namex` **28687 @77** and the biography `profilex.textx` **27889 -> 27888** are **definitions of** read-only. There is no evidence of a `DefineEditText` to write the player's title above the badge.

The viewer retains the four legends of the clip and badge; it does not place tabs or labels on its backup form on the composition. The only recipients of the client on the open record are closure, name and biography. The latter two temporarily replace their own leaf, not the plate or other instances of the same symbol. Narrator, OC/pet dialog in Studio, 108 and importer apply the same rule; exporting presents code without a permanent editor. The receivers use the transformed box; the editor draws their glyphs in the window and not in the retained texture of the clip.

`levelx`, `xpx` and `xpbar` represent level, progression within the level and its fraction; `gemsx`, `goldx`, `ticketsx` and `bitsx` are four separate balances. The nine inventory boxes represent three groups of resources, not records. Collection counters, unit levels, draws and time are also not minigame markers. There are seven computer boxes; their empty status is **5**. `idx` contains the friendship identifier; `favnamex` is the name of the avatar unit, not the account identity. **UNVERIFIED:** values that depend on an original user's inventory, services or games, and final rendering parity with AIR.
