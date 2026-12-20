# Mapping CharacterState to the layer tree

**Structural contract for the engine and viewer.** The reference case is a live slot in the full-body Editor after an accepted full offline import, in a normal pose with no map active. It is neither a slot icon nor a Studio scene. **Static inspection** establishes requests, writes and ordering. The **extracted tree** establishes IDs, depths, lengths and labels. Only observations explicitly labeled as probes were measured in Flash Player 32 Debugger, using synthetic clips rather than the game. The final cases are expectations, not captures. This contract does not cover colors, tints or palettes.

**Interface.** `[i]` is a **position from 0** in the 445 tokens register, not the slot suffix or a frame. In tables the **is designated live value** after loading, except where "token" is used. The literal routes begin below the root of the actor, distinguish capital letters and retain each repeated name. The [code table](code-format.md#field-order) and the [save contract](save-format.md) identify the same index/original name pair; the destination exception when importing [20] is in section 7. The internal names correspond to the [in-memory schema](character-state.schema.json). The links give traceability; the rules needed for mapping are explained here.

| Magnitude | What to record | Which **No** is deduced |
|---|---|---|
| Frame order | In `frameRequests`, destination and integer `stopAt` **or** label `playLabel`, retaining order and repetitions. No call there's no element. | Neither the observed playhead nor the identity of the children after the jump. |
| Local visibility | Live Boolean of **** occupant at a depth. Switches to a specific application or timeline script. | Hiding the parent does not write `false` on his children. Asking 0 is not hiding. |
| Effective Visibility When Drawing | A placed branch participates only if the node is visible and **all** its living ancestors, including the outer root. | Opaque pixels: a visible clip can be empty or covered. A hidden node is still addressable. |

## 1. Architecture and pass order

| Abbreviations | Path from the actor | Content |
|---|---|---|
| `A` | root (empty path) | Editor's Actor; in Studio, `char1` to `char10`. The `chara` root of the manifest is 24343. Siblings `char`, `pet`, `hitbox`; `hitbox` is not an aspect selector. In the tree, 1 frame: `char` at depth 24, `pet` at 295, `hitbox` at 318; 2 frame: `pet` at 1, `char` at 24, `hitbox` at 318. |
| `F` | `char` | Figure 24342. In its 25 frames, from back to front: `fx2` to 1, `shadow` to 3, `char` to 5, `fx` to 263, `chatx` to 265, `emote` to 270. Neither shadow nor FX are under the pose. |
| `P` | `char.char` | Pose bank. Body branches named: `backfoot`, `backhair`, `backhand`, `backshoulder`, `backthigh`, `backweapon`, `belt`, `body`, `cape`, `foot`, `handx`, `head`, `scarf`, `shield`, `shoulder`, `tail`, `thigh`, `weapon`, `wings`. This **no** enumeration is a drawing order. |
| `H` | `char.char.head.head` | Inside head. The `P.head` parent selects orientation; `H` selects layout. `H.rearhair` is not the hair of `P.backhair`. |
| `B` | `char.char.backhair.backhair` | Interior container of the back hair. Host the `backhair` and `ponytail` branches; it has head scale and own animation. |
| `A.pet` | `pet` | Equipped Pet, **** sibling of `F`. It inherits the root, not `F` scales/rotation. It's not a pet independent of the scene. |

Body **Z:** touring active placements in increasing local depth, completing each sibling's subtree at his post. Use the living parent, his bank and his frame; keep anonymous and homonymous placements. There is no unique list of garments that can be ordered once for all poses. The external ordination of Studio by Y does not modify this interior route.

### Full editor refresh after import

`runtime.updateScope` (`updateall`) in 2 means complete. In `runtime.pass`, `postureMode` (`standx`), `poseUpdateGate` (`dontupdatepose`), `geometryGate` (`coloronly`) and `adjustmentGate` (`adjustonly`) are integers, not booleans. At the ordinary entrance all three gates are in 1. Rows are **execution order**, not layers that need to be drawn in that order.

| Step | Writings or structural requests, in order |
|---:|---|
| 1 | Select bank in `F`, then frame in `P` and hide `F.chatx` in section 2 posture branches. The pose gate in 2 returns to 1 after the attempt. |
| 2 | Whether geometry = 1 and (adjustment = 1 or complete): scales and rotation of `F`; fully, preparatory order 1 to `P.head`, orientation to `P.head` and `P.backhair`, posture rotation. Order to `H`, `H` and `B` scales, emote height calculation and `F.emote` update. |
| 3 | On the same gate: solve preset **before** order the outer eyes. Write absence/presence of the five hair graphics; choose bangs, their reflection and other hair; face shadow, initial visibility of inner eyes and shines, camera, pupils, hands and remaining selectors. The order of unique orders is in section 3; both dolls are reordered before both props and shield. Close the series with shade, front FX and rear FX. |
| 4 | Even in that gate: rotation and position of the shield; position, scale and rotation of the front prop and then of the rear if the pose permits; scale of the shield. Write visibility of optional parts and discrete Y blush. The two knee pads also receive a second deed of presence. |
| 5 | If geometry = 1 and (adjustment = 2 or complete): local scales, then positions and detail rotations; at the end, **frame** angle of bangs and rotations of the two FX containers. Do not regroup this late frame with the first selection of bangs if the clip history is reproduced. |
| 6 | After the non-structural appearance block and, in home, miniature update: head groups, face, hair, body, shoulder close, shoulder far away, hand close, hand far away, thigh close, thigh far away, foot close, foot far away. Then [96], override map, hide the two `blinkx`. The two gates of geometry do not govern here. On exit, reach and adjustment return to 1. |
| 7 | The home import caller applies animation to the six branches, then updates the pet, background, bar, miniature and finally the outside zoom. Temporary blinking is a tick callback, **no** a synchronous phase inserted before the pet. Stopping animation is another explicit pass. |

A partial soda may omit writes: not then reconstruct all children with defaults. For two implementations to compare the same **neutral static image**, fix as preconditions a newly initialized receiver (1 order), 1 map mode, position/gates in 1, complete update, zoom 1 and a declared outer frame. Apply the load according to section 7, run the previous flow and use the stop of section 2/section 4 before drawing, without advancing a tick. If there is a pet equipped, your registration is also needed. It is a reproducible convention of the viewer, not the affirmation that a code with positive animation stops on its own.

## 2. Poses, banks and animation

With 1 posture, full range and 1 pose gate, `pose` [16] (`poseId`) first orders the bank in `F`, saves its displacement and asks `P` for the entire $p-\mathrm{desplazamiento}$. Inclusive intervals. The ID identifies the symbol placed as `F.char` at depth 5; it is not the argument of the first order.

| Pose | Bank (frame F) | ID of P | Displacement | P frames |
|---|---:|---:|---:|---|
| 1-25 | 1 | 24146 | 0 | 1-25 |
| 26-50 | 2 | 24179 | 25 | 1-25 |
| 51-75 | 3 | 24180 | 50 | 1-25 |
| 76-100 | 4 | 24181 | 75 | 1-25 |
| 101-125 | 5 | 24182 | 100 | 1-25 |
| 126-150 | 6 | 24185 | 125 | 1-25 |
| 151-175 | 7 | 24186 | 150 | 1-25 |
| 176-200 | 8 | 24189 | 175 | 1-25 |
| 201-225 | 9 | 24190 | 200 | 1-25 |
| 226-250 | 10 | 24191 | 225 | 1-25 |
| 251-275 | 11 | 24192 | 250 | 1-25 |
| 276-300 | 12 | 24193 | 275 | 1-25 |
| 301-325 | 13 | 24194 | 300 | 1-25 |
| 326-350 | 14 | 24195 | 325 | 1-25 |
| 351-375 | 15 | 24196 | 350 | 1-25 |
| 376-400 | 16 | 24197 | 375 | 1-25 |
| 401-425 | 17 | 24207 | 400 | 1-25 |
| 426-450 | 18 | 24240 | 425 | 1-25 |
| 451-475 | 19 | 24299 | 450 | 1-25 |
| 476-500 | 20 | 24327 | 475 | 1-25 |
| 501-525 | 21 | 24328 | 500 | 1-25 |
| 526-550 | 22 | 24338 | 525 | 1-25 |
| 551-575 | 23 | 24339 | 550 | 1-25 |
| 576-600 | 24 | 24340 | 575 | 1-25 |
| 601-603 | 25 | 24341 | 600 | 1-3 |

* **Outside 1-603**, within the normal selection branch: no writing to the bank or scrolling, but **yes** order inside $p-\mathrm{desplazamiento\ previo}$; in the Editor that branch also hides the editor's chat. `poseBankOffset` is global and initially 0; `studioBankOffset` is by actor and initially 1. Do not extend the bank formula, implicitly reject the code or invent a 26 bank. The visual result of an unmeasured concrete jump is **UNVERIFIED** (N2).
* **Postura 2**: 1 bank force, 1 interior and hidden chat, even without full update; do not restart scrolling or replace `[16]` in RAM. Complete with geometry: 1 head and hair orientation, 0 figure rotation; hands receive 1 (close) and 2 (far away) at the selection gate. If you do not enter any branch of pose, there is no order for bank/post. Props exceptions always consult the **saved pose**, not the forced frame.
* **Orientation and order**: [79] `headflip` requests a frame to `P.head` and `P.backhair` (control 1-22); does not change `scaleX`. [20] `headlayer` requests a frame to `H` (control 1-3, map 4). In 1 the eyes are behind `faceshadow` and `rearhair`; in 2 those two pass behind the eyes; in both the bangs is before the eyes. In 3 both eyes and glasses are left in front of bangs; 4 retains 3 depths and IDs but **change 21** matrices. Read the placement of the selected frame, do not simulate it with a fixed exchange. [213] `fronthairrot` requests a frame (control 1-30) **at intermediate level**, never degrees.

| Field -> internal state | Only branch that receives that command |
|---|---|
| [104] `wingsani` -> `wingAnimation` | `P.wings` |
| [105] `capeani` -> `capeAnimation` | `P.cape` |
| [106] `tailani` -> `tailAnimation` | `P.tail` |
| [278] `bhairani` -> `backHairAnimation` | `B` |
| [277] `fhairani` -> `frontHairAnimation` | `H.ahoge` |
| [277] `fhairani` -> `frontHairAnimation` | `H.fronthair` |

In the order of the table: 0 stops in 1 frame; any integer other than 0 requests **playback per** `ani` label followed by decimal integer. The control offers 1-10; `ani11` also exists. `ani1` to `ani11` tags start respectively in **2, 51, 90, 120, 140, 153, 202, 241, 271, 291, 304**; returns at the beginning of your own loop are in **50, 89, 119, 139, 152, 201, 240, 270, 290, 303, 308**. Do not send the label to `P`, `H`, `H.rearhair`, both inner wings, inner hair parts, props, eyes, pet or any other receiver. Explicit stop: the six branches to 1 regardless of their fields, without changing the record. Non-existent tag: **UNVERIFIED** (N4); do not apply numeric clamp to text.

## 3. Direct selectors: 76 paths and 66 fields

One row per pair **field/path** full body. `k` = live value of field. First intervention order of the selector in the Editor; additional banking, camera, animation and pet navigation is not part of the count. The preset decides the order, does not generate a second pass on both eyes. In the settings pass [213] arrives after the other selectors. The columns distinguish **argument** and **local effect by zero**; no line affirms effective visibility.

* **S**: Asks for 0 and does not hide by that field. **SO**: Ask for 0 and hide the receiver locally. **O**: Hidden without ordering frame. **SP**: Ordering the child and separate writing to the **parent** indicated. For eyes, hands and orientation, the conditional command of the fourth column prevails; "hidden" does not cancel the order. section 5 specifies tests for negatives and subsequent groups.
* **Duplicate name**: **W** = the outer stretch `weapon` itself is ambiguous. **C1/C3** = the documented ambiguity is in a **descendant** of that name, not in the order to the selector of this row. Solve each stretch per member of the living parent, not by first coincidence, ID, index or length; preserve both siblings. See [homonymous resolution](homonyms-resolution.md). A script does not establish universal uniqueness; it indicates that no additional note is needed for that row.

| [i] original | Member of `character` | Literary path from A | Order (without offset unless indicated) | With k = 0 | Duplicate name |
|---|---|---|---|---|---|
| [79] `headflip` | `headOrientationFrame` | `char.char.head` | first 1; then k in 1 position, if not 1; only complete | S in pose 1 | - |
| [79] `headflip` | `headOrientationFrame` | `char.char.backhair` | k in 1 position, if not 1; only complete | S in pose 1 | - |
| [20] `headlayer` | `headOrderFrame` | `char.char.head.head` | k (Editor) | S | - |
| [238] `emotex` | `emoteId` | `char.emote` | k only from 2 | Or (also in 1) | - |
| [27] `eyes1x` | `eye1Id` | `char.char.head.head.eye1` | 1 eye according to preset, section 4 | Hide; order 0, substitute or nothing according to preset | C3 inside |
| [28] `eyes2x` | `eye2Id` | `char.char.head.head.eye2` | 2 eye according to preset, section 4 | Hide; order 0, substitute or nothing according to preset | C3 inside |
| [22] `fronthair` | `frontHairId` | `char.char.head.head.fronthair.fronthair.fronthair` | k | SO | - |
| [204] `highlights` | `hairHighlightFrame` | `char.char.head.head.fronthair.fronthair.fronthair.c3` | k if not 0 | Or in Editor; SO in Studio | It's not the ocular C3. |
| [23] `rearhair` | `rearHairId` | `char.char.head.head.rearhair` | k | SO | - |
| [26] `ahoge` | `tuftId` | `char.char.head.head.ahoge.ahoge` | k | SO | - |
| [24] `backhair` | `looseHairId` | `char.char.backhair.backhair.backhair.backhair` | k | SO | - |
| [25] `ponytail` | `ponytailId` | `char.char.backhair.backhair.ponytail.ponytail` | k | SO | - |
| [94] `faceshadow` | `faceShadowId` | `char.char.head.head.faceshadow` | k | SO | - |
| [31] `pupil1x` | `pupil1Id` | `char.char.head.head.eye1.eye1.pupil.pupil` | k after camera | SO | - |
| [32] `pupil2x` | `pupil2Id` | `char.char.head.head.eye2.eye2.pupil.pupil` | k after camera | SO | - |
| [82] `hand1x` | `nearHandId` | `char.char.handx.handx` | k in 1 position, if not 1 | S in pose 1 | - |
| [83] `hand2x` | `farHandId` | `char.char.backhand.handx` | k in 1 position, if not 2 | S in pose 1 | - |
| [29] `eyebrows1x` | `brow1Id` | `char.char.head.head.eyebrow1.eyebrow1` | k | SO | - |
| [30] `eyebrows2x` | `brow2Id` | `char.char.head.head.eyebrow2.eyebrow2` | k | SO | - |
| [33] `mouth` | `mouthId` | `char.char.head.head.mouth` | k | SO | C3 |
| [76] `blush` | `blushId` | `char.char.head.head.blush` | k | SO | - |
| [74] `headshape` | `headShapeId` | `char.char.head.head.skinc` | k | S | - |
| [75] `nose` | `noseId` | `char.char.head.head.nose` | k | SO | - |
| [34] `glasses` | `glassesId` | `char.char.head.head.glasses` | k | SO | - |
| [35] `accessory1x` | `faceExtra1Id` | `char.char.head.head.accessory1` | k | SO | - |
| [36] `accessory2x` | `faceExtra2Id` | `char.char.head.head.accessory2` | k | SO | - |
| [37] `accessory3x` | `faceExtra3Id` | `char.char.head.head.accessory3` | k | SO | - |
| [38] `hat` | `hatId` | `char.char.head.head.hat` | k | SO | - |
| [39] `other1x` | `headExtra1Id` | `char.char.head.head.other1` | k | SO | - |
| [40] `other2x` | `headExtra2Id` | `char.char.head.head.other2` | k | SO | - |
| [41] `other3x` | `headExtra3Id` | `char.char.head.head.other3` | k | SO | - |
| [42] `other4x` | `headExtra4Id` | `char.char.head.head.other4` | k | SO | - |
| [65] `shoulder1x` | `nearShoulderId` | `char.char.shoulder.shoulder` | k | SO | - |
| [66] `shoulder2x` | `farShoulderId` | `char.char.backshoulder.shoulder` | k | SO | - |
| [45] `sleeves1x` | `nearSleeveId` | `char.char.shoulder.sleeves` | k | SO | - |
| [46] `sleeves2x` | `farSleeveId` | `char.char.backhand.sleeves` | k | SO | C3 |
| [45] `sleeves1x` | `nearSleeveId` | `char.char.handx.sleeves` | k | SO | C3 |
| [46] `sleeves2x` | `farSleeveId` | `char.char.backshoulder.sleeves` | k | SO | - |
| [55] `gloves1x` | `nearGloveId` | `char.char.handx.handx.glove` | k | SO | - |
| [56] `gloves2x` | `farGloveId` | `char.char.backhand.handx.glove` | k | SO | - |
| [57] `wrist1x` | `nearWristwearId` | `char.char.handx.handx.wrist` | k, two orders | SO | - |
| [58] `wrist2x` | `farWristwearId` | `char.char.backhand.handx.wrist` | k, two orders | SO | - |
| [43] `shirt` | `shirtId` | `char.char.body.shirt` | k | S | C1 |
| [43] `shirt` | `shirtId` | `char.char.belt.shirt` | k | S | - |
| [44] `shirtex` | `jacketId` | `char.char.body.jacket` | k | SO | - |
| [44] `shirtex` | `jacketId` | `char.char.belt.jacket` | k | SO | - |
| [93] `logopos` | `logoPositionStep` | `char.char.body.logo` | k | S; presence by [92] | - |
| [92] `logo` | `logoId` | `char.char.body.logo.c1` | k | SP, hide `P.body.logo` | It's not the C1 shirt |
| [47] `pants1x` | `nearPantsId` | `char.char.body.pants` | k | S | - |
| [47] `pants1x` | `nearPantsId` | `char.char.thigh.pants` | k | S | - |
| [47] `pants1x` | `nearPantsId` | `char.char.foot.pants` | k | S | - |
| [48] `pants2x` | `farPantsId` | `char.char.backthigh.pants` | k | S | - |
| [48] `pants2x` | `farPantsId` | `char.char.backfoot.pants` | k | S | - |
| [90] `knee1x` | `nearKneeId` | `char.char.foot.knee` | k | SO | - |
| [91] `knee2x` | `farKneeId` | `char.char.backfoot.knee` | k | SO | - |
| [49] `socks1x` | `nearSockId` | `char.char.thigh.socks` | k | SO | - |
| [49] `socks1x` | `nearSockId` | `char.char.foot.socks` | k | SO | - |
| [50] `socks2x` | `farSockId` | `char.char.backthigh.socks` | k | SO | - |
| [50] `socks2x` | `farSockId` | `char.char.backfoot.socks` | k | SO | - |
| [53] `belt1x` | `belt1Id` | `char.char.belt.belt1` | k | SO | C3 |
| [54] `belt2x` | `belt2Id` | `char.char.belt.belt2` | k | SO | C3 |
| [51] `shoes1x` | `nearShoeId` | `char.char.foot.shoe` | k | SO | C3 |
| [52] `shoes2x` | `farShoeId` | `char.char.backfoot.shoe` | k | SO | C3 |
| [59] `cape` | `capeId` | `char.char.cape.cape.cape` | k | SO | - |
| [60] `scarf1x` | `scarf1Id` | `char.char.scarf.scarf1` | k | SO | - |
| [61] `scarf2x` | `scarf2Id` | `char.char.scarf.scarf2` | k | SO | - |
| [62] `wings1x` | `wing1Id` | `char.char.wings.wing1.wing` | k | SO | - |
| [63] `wings2x` | `wing2Id` | `char.char.wings.wing2.wing` | k | SO | - |
| [64] `tail` | `tailId` | `char.char.tail.tail.tail` | k | SO | - |
| [67] `weapon1x` | `nearPropId` | `char.char.weapon.weapon` | k even in special pose | SP, `P.weapon` according to section 5 | W |
| [68] `weapon2x` | `farPropId` | `char.char.backweapon.weapon` | k even in special pose | SP, `P.backweapon` according to section 5 | - |
| [71] `shield` | `shieldId` | `char.char.shield.shield` | k | SP, hide `P.shield` | - |
| [19] `shadow` | `shadowId` | `char.shadow` | k only if positive | O | - |
| [97] `special` | `effect1Id` | `char.fx.fx` | k only if positive | O | - |
| [263] `special2x` | `effect2Id` | `char.fx2.fx` | k only if positive | O | - |
| [213] `fronthairrot` | `frontHairAngleFrame` | `char.char.head.head.fronthair.fronthair` | k, in adjustments | S | - |

**Receiver limit:** does not adjust `k` on the record or according to the family maximum. For numerical orders, 1 probe rule: limit the **playhead** to $[1,\mathrm{totalFrames}]$ of the live receiver. In the 66 clip, 67 and 99 from 33 reached 66; 0 and -1 reached 1. In this rewinding the previous instance survived at equal depth and constant/notified ratio; with change of depth or ratio the child of 1 was seen. Do not implement module, skip omitted, empty drawing or unconditional snapshot reconstitution. Structural example: `shirt=97` requests 97 to the torso (97 frames) **and** to the waist (66); 66 is the expected playhead at the waist, not the argument. The actual drawing by variant and sequence follows **UNVERIFIED** (N2).

**Member Link:** keep the list of siblings by depth and, separately, the reference by `(instancia padre, nombre)`. In the 2 probe, two simultaneous `c3` elevations in the first frame of a new parent linked the member to the superior (declared or dynamic parent); the name search found the lower one. With the upper already placed and a posterior discharge below in a dynamic parent, the member passed to the new lower ****. The body uses the limb, not the search. For `weapon` do not reconstruct the story from a snapshot: in pose 426 coexist 9433 at depth 1 and 24206 at 240; in 529-532, 9433 at 1 and 24337 at 226. Solve the second `weapon` only under the first **already linked**. A trace without sufficient identity is **UNVERIFIED** (N1), not permission to choose by maximum depth.

## 4. Face presets, camera and blinking

[203] `facepreset` (`expressionPresetId`) **only replaces orders to both external eyes**. In this table `I` = [27], `D` = [28], and **record** means always pupils [31,32], eyebrows [29,30], mouth [33], nose [75], flushing [76], facial shadow [94] **without replacement**. Don't mutate those fields or the two eye IDs. Outside the table the block does not issue any orders to the outside eyes; the other selectors do follow its course.

| Preset | `H.eye1` (left of format) | `H.eye2` (right of formatting) | Other features |
|---:|---:|---:|---|
| 1 | I | D | record |
| 2 | 35 | 35 | record |
| 3 | 35 | D | record |
| 4 | I | 35 | record |
| 5 | 34 | 34 | record |
| 6 | 34 | D | record |
| 7 | I | 34 | record |
| 8 | 37 | 37 | record |
| 9 | 38 | 38 | record |
| 10 | 39 | 39 | record |
| 11 | 44 | 44 | record |
| 12 | 50 | 50 | record |
| 13 | 58 | 58 | record |
| 14 | 43 | 43 | record |
| 15 | 40 | 40 | record |
| 16 | 41 | 41 | record |
| 17 | 42 | 42 | record |
| 18 | 46 | 46 | record |
| 19 | 91 | 91 | record |
| 20 | 49 | 49 | record |
| 21 | 47 | 47 | record |
| 22 | 48 | 48 | record |
| 23 | 51 | 51 | record |
| 24 | 52 | 52 | record |
| 25 | 53 | 53 | record |
| 26 | 54 | 54 | record |
| 27 | 55 | 55 | record |
| 28 | 56 | 56 | record |
| 29 | 57 | 57 | record |
| 30 | 59 | 59 | record |
| 31 | 60 | 60 | record |
| 32 | 89 | 89 | record |
| 33 | 90 | 90 | record |
| 34 | 91 | 91 | record |
| 35 | 92 | 92 | record |
| 36 | 94 | 94 | record |
| 37 | 96 | 96 | record |
| 38 | 98 | 98 | record |
| 39 | 99 | 99 | record |
| 40 | 103 | 103 | record |

**Inner Eyes:** [72] `eyecam` (`eyeCameraMode`) in 1 requests (1,1) to `H.eye1.eye1`, `H.eye2.eye2`; **any other** requires (2,3). Pupil orders are then resolved on living descendants. [73] `eyehigh` (`eyeHighlightMode`) only allows `H.eye1.highlight` and `H.eye2.highlight2` when it is worth 1; do not operate on another `highlight` by name resemblance. [224] evaluates original eye IDs, **no** replaced frames. A preset does not guarantee that the eye, pupil or brightness contained in your frame is drawn.

| Status/transition | `H.eye1.blinkx`, `H.eye2.blinkx` | `H.eye1.eye1`, `H.eye2.eye2` | The two controlled brightnesses |
|---|---|---|---|
| Complete update end, or explicit stop | false | true | real only with [73] = 1 |
| Tick enabled, **counter after decrement** = 2 | true | false | false |
| Tick enabled, counter after decreasing = 0 | false | true | according to [73]; rearm counter |
| Other tick, or [103] less than 1 | no write | no write | no write |

[103] `blinkani` (`blinkSpeedStep`) is not a `blinkx` selector. With value >=1 decreases in one; the Editor uses global `blinkCountdown`, `studioBlinkCountdown` Studio per active slot. Initial value when installing callback: random integer 20-49. Inclusive rearmament integer intervals for steps 1, 2, 3, 4, 5, 6 respectively: **50-299, 40-239, 30-179, 20-119, 10-59, 5-29**. For another positive there is no branch of rearmament. Disabling the step is not a re-opening order: this is done by the complete update or stop, which also disconnects the callback in the Editor. Keep the time out of converting a code to a static state.

## 5. Local visibility: parts, groups and the last writer

section 3 lists **each** destination of absence. To play the exact predicate, even after receiving an integer out of domain, apply these **rules in the corresponding** phase:

| Local test | Fields and recipients (exact routes by field are in section 3) |
|---|---|
| Show if other than 0; hide if equal to 0 | Hair [22-26] at start (later re-evaluated [22,23,26]); reflection [204]; pupils [31,32]; flushing [76]; glasses [34], accessories [35-37], hat [38], ornaments [39-42]; gloves [55,56], wrists [57,58], sleeves [45,46] on shoulder **and** hand, knee pads [90,91], shoes [51,52], stockings [49,50] on foot **and** thigh; scarves [60,61], inner wings [62,63], belts [53,54], `P.body.logo` on [92], both jackets [44] and inner shoulder straps [65,66]. The sleeves are not inherited from the torso. |
| Show if positive, hide in another case | Shadow [19] and FX [97,263] on its receivers; frame is only required when displaying. Face, hair, coat, tail, shield and props have the additional conditions of the group frame. |
| Show only from 2 | Emote [238]. With 0 or 1 neither frame is asked for nor recalculated. |
| No rule of absence of its own | Shirt [43] and pants [47,48] receive the value even in 0. The same for head shape [74], orientation, order, hand shape and logo position: neither 'frame 0 = invisible' nor 'show always' are valid rules. |

### Character visibility groups

Each flag enables **only in 1**. If 1 is not valid, `false` is written to **all** destinations in your row. With 1, `true` is written except for the conditions described. Do not spread value to all descendants. Close/far indicates the branches of the format, not right/left on screen.

| [i] original -> clean member | Local destinations and condition when enabling |
|---|---|
| [223] `displayhead` -> `showHead` | `P.head`, real `P.backhair`. The second receives another writing by [225]. |
| [224] `displayface` -> `showFace` | `H.eyebrow1.eyebrow1`, `H.eyebrow2.eyebrow2` if [29], [30] other than 0; `H.eye1`, `H.eye2` if [27], [28] other than 0; `H.mouth`, `H.nose`, `H.faceshadow` if [33], [75], [94] >=1, respectively. He doesn't write in blush, glasses, pupils or accessories. |
| [225] `displayhair` -> `showHair` | `P.backhair` if [223] = 1; `H.fronthair.fronthair.fronthair`, `H.rearhair`, `H.ahoge.ahoge` if [22], [23], [26] >=1, respectively (both enabled first and tested first). Do not rewrite [24,25] leaves. |
| [226] `displaybody` -> `showBody` | `P.body`, `P.scarf`, `P.belt`, `P.wings`; `P.cape.cape.cape` if [59] >=1 and `P.tail.tail.tail` if [64] >=1. The last two **no** are its external containers. |
| [227] `displayshoulder` -> `showNearShoulder` | `P.shoulder` |
| [228] `displayhand` -> `showNearHand` | `P.handx`; `P.weapon` if [67] >=1 **or** pose in 421-504 or 529-532. |
| [229] `displaybackshoulder` -> `showFarShoulder` | `P.backshoulder` |
| [230] `displaybackhand` -> `showFarHand` | `P.backhand`; `P.backweapon` if [68] >=1 **or** pose in 451-456; `P.shield` if [71] >=1, without exception of pose. |
| [231] `displaythigh` -> `showNearThigh` | `P.thigh` |
| [232] `displayfoot` -> `showNearFoot` | `P.foot` |
| [233] `displaybackthigh` -> `showFarThigh` | `P.backthigh` |
| [234] `displaybackfoot` -> `showFarFoot` | `P.backfoot` |

In postage exceptions a prop with ID 0 **receives 0 in the child**, the container can be locally visible and **does not write the child's five** settings (section 6). With the hand disabled the container is hidden even in those poses; the interior order is not cancelled. Do not use the child length to decide which `weapon` to select.

### Outline [96]: `displayoutline` -> `showOutlines`

Write in **a `c2` member for each** listed parent, true only for 1, false otherwise. Each cell lists the complete parents except for the root abbreviation; for example `P.thigh.socks` means to write in `char.char.thigh.socks.c2`. They are **67** destinations, not a recursive search for `c2`.

| Family | Parents whose direct child `c2` receives writing |
|---|---|
| Skin and hands | `P.body.skinc`, `H.skinc`, `P.shoulder.skinc`, `P.backshoulder.skinc`, `P.handx.handx`, `P.backhand.handx`, `P.thigh.skinc`, `P.foot.skinc`, `P.backthigh.skinc`, `P.backfoot.skinc` |
| Hair | `H.fronthair.fronthair.fronthair`, `H.rearhair`, `B.backhair.backhair`, `B.ponytail.ponytail`, `H.ahoge.ahoge` |
| Traits | `H.mouth`, `H.eyebrow1.eyebrow1`, `H.eyebrow2.eyebrow2`, `H.eye1.eye1.pupil.pupil`, `H.eye2.eye2.pupil.pupil` |
| Head accessories | `H.accessory1`, `H.accessory2`, `H.accessory3`, `H.glasses`, `H.hat`, `H.other1`, `H.other2`, `H.other3`, `H.other4` |
| Shoulders, knees and sleeves | `P.shoulder.shoulder`, `P.backshoulder.shoulder`, `P.foot.knee`, `P.backfoot.knee`, `P.shoulder.sleeves`, `P.backshoulder.sleeves`, `P.handx.sleeves`, `P.backhand.sleeves` |
| Hands and shoes | `P.handx.handx.glove`, `P.backhand.handx.glove`, `P.handx.handx.wrist`, `P.backhand.handx.wrist`, `P.foot.shoe`, `P.backfoot.shoe` |
| Pants and stockings | `P.foot.pants`, `P.backfoot.pants`, `P.thigh.pants`, `P.backthigh.pants`, `P.body.pants`, `P.thigh.socks`, `P.backthigh.socks`, `P.foot.socks`, `P.backfoot.socks` |
| Torso and waist | `P.body.shirt`, `P.belt.shirt`, `P.body.jacket`, `P.belt.jacket`, `P.belt.belt1`, `P.belt.belt2` |
| Neck, back and props | `P.scarf.scarf1`, `P.scarf.scarf2`, `P.cape.cape.cape`, `P.tail.tail.tail`, `P.wings.wing1.wing`, `P.wings.wing2.wing`, `P.weapon.weapon`, `P.backweapon.weapon`, `P.shield.shield` |

Does not include `c2` of the inner eye or nose graphics. That one of these channels is called the same doesn't make it a switchable outline.

### Editor map: writes after group and outline updates

When entering 2-4 mode save **pose, zoom, width, height and order** on a single backup. Fix [14,15] to 1, posture and pose gate to 1; zoom, complete refresh and animation stop. On explicit return with active map, restore the five values in the current slot, fix position/gate to 1 and mode to 1, refresh, zoom and re-log blinking. The mode is not deduced from `[16]`.

| Mode | Pose / command / zoom on entry | Force Visible | Forcing Hidden (Exact Local Routes) |
|---:|---|---|---|
| 1 | does not replace | none | None per map |
| 2 | 601 / previous / 11 | none | `P.cape`, `P.tail`, `P.wings`, `P.weapon`, `P.backweapon`, `P.shield`, `F.shadow` |
| 3 | 602 / previous / 11 | none | `P.head`, `P.backhair`, `P.shoulder`, `P.backshoulder`, `P.foot`, `P.thigh`, `P.backthigh`, `P.backfoot`, `P.handx`, `P.backhand`, `P.body`, `P.belt`, `P.scarf`, `F.shadow` |
| 4 | 603 / **4** / 2 | `P.head` | `P.backhair`, `P.shoulder`, `P.backshoulder`, `P.foot`, `P.thigh`, `P.backthigh`, `P.backfoot`, `P.handx`, `P.backhand`, `P.body`, `P.belt`, `P.scarf`, `P.cape`, `P.tail`, `P.wings`, `P.weapon`, `P.backweapon`, **`P.shield.shield`**, `F.shadow` |

They are not graphic masks or type in `F.emote`, both FX or `A.pet`. To force the head visible in 4 does not reopen what they hid [224,225]. The return is not a universal `true` script above all destination played in the previous mode: ordinary rules on occupants then run.

### Pets and effective visibility

| Condition of the equipped pet pass | Requests | Local writes |
|---|---|---|
| [102] `petequip` < 1 | none | Fake `A.pet`. **No** it is necessary to write in `pet.chatpos`, the shadow or leaves on this branch. |
| [102] >=1 | [217] `mypetposx` in 1/2 orders **that frame to A**, without depth request for another value. `pet` is requested by `petx` from the inventory register indicated by [102], **no [102]**. | True `A.pet`; fake `pet.chatpos`, after selecting species. In 1 the pet is in front of the figure; in 2 behind. |
| Equipped and [216] `mypetshadowx` > 0 | order [216] to `pet.shadow` | show `pet.shadow`; if [216] <=0 hide without jumping. It does not use the human shadow [19]. |
| Equipped, `petoutlinex` inventory outline | none | True `pet.c4` only if the value of the pet record is 1; independent of [96]. |

**Do not filter `symbol_id 183` globally.** In the pet, the `chatpos` marker is 184 and its anonymous leaf is 183; **is hidden from the instance of the** marker. The same 184 definition also appears as `c2` in 16984 and 16995. Remove 183 from the dictionary or draw list by ID removes geometry alien to the pet. A code with a positive pet does not contain its inventory: without that record do not invent species or outline (N5).

**Timeline vs. local writing.** An autorative value `null` means "unspecified", not hidden. In the 3 probe a low, empty frame and new high without flag gave a new **object, visible**, not the `false` of the retired one. In the 4 probe a movement of the **itself** occupant without flag retained the value written in execution; a later movement with explicit flag replaced it. Do not reapply the last authored flag in each drawing. N1/N2 delimit evidence about other transitions. No general rules by gender/body type or "one hidden other garment" were identified in these passes; their out-of-audit existence is **UNVERIFIED** (N6). Do not implement such filters.

## 6. Local transforms and adjustments

A **setter replaces the local** property of the live receiver; it does not add to the autoral translation/rotation or multiply by the autoral scale. A script means **without** writing, not "write zero/identity". Keep other properties and all transformation of ancestors. With column vectors, $M_{mundo}=M_{padre}M_{local}$; the manifest transfers are already in pixels, X to the right and Y to the bottom. For a cropped image, subtract your **pivot once** in your space before applying the string. Do not recenter using the rectangle or annul an ancestor's bias. The accuracy of the runtime when modifying an already biased matrix is delimited in N3.

**How to run the table.** In rows with numerical base and position indices, $x=b_x+[i_x]$, $y=b_y+[i_y]$, in local pixels. All numerical rotations are **the value indicated in degrees**, positive time in this space, not an index of an angular multiple. For scales, `S`, `T`, `X` and `Y` are tables **from 1**, by axis. If the value is outside one of these tables there is no writing of that axis; it is not a clamp to the nearest size. Original names without slot suffix are indicated. The first name is the inner family, not an alias of instance.

| Table | Factors for consecutive steps |
|---|---|
| S | `1, 1.05, 1.10, 1.15, 1.20, 1.25, 1.30, 1.35, 1.40, 1.45, 1.50, .55, .60, .65, .70, .75, .80, .85, .90, .95` |
| T | `.80, .84, .88, .92, .96, 1, 1.03, 1.06, 1.09, 1.12, 1.15, .48, .51, .54, .57, .60, .64, .68, .72, .76` |
| Y (high figure/head) | `1, 1.03, 1.06, 1.09, 1.12, 1.15, 1.18, 1.21, 1.24, 1.27, .70, .73, .76, .79, .82, .85, .88, .91, .94, .97` |
| X (figure width/head) | 1-20 steps identical to Y; 21-30 steps: `.65, .60, .55, .50, .45, 1.30, 1.35, 1.40, 1.45, 1.50` |

### Adjustments by target and pass

**43 rows** are counted by destination and pass: the two head scale destinations, the two wings, the parents and children of FX and the two outer placements are separated. `E` and `U` are the external zoom magnitudes of Editor and Studio defined below; $s$ is +1 if the corresponding exterior orientation is worth 1, -1 in another case. Except for the two prop rows there is no exclusion by **pose interval** in these settings. A piece can receive them even if it is hidden. The chat rows describe the separate Pass from the Studio, do not add selectors to the section 3 inventory.

| Family | Destination | Base (x,y) | X/Y entries or exact placement | X/Y scale | Rotation or derogation |
|---|---|---|---|---|---|
| `editorFacing` | `A` (Editor) | frame | X context; Y according to `editorZoom` | [18] `flip`, `zoomin`: $(sE,E)$ | - |
| `studioFacing` | `A` (Studio) | (0,0) | Direct `studio.sceneX,sceneY` (`xpos,ypos`) | `sceneflip,sceneheight`: $(sU,U)$ | - |
| `figure` | `F` | - | - | X[14] `heightx`, Y[15] `heighty` | [17] `rotation`; in full Editor with a position other than 1, 0 |
| `head` | `H` | - | - | X[77] `headsize`, Y[78] `headsizey` | - ; [79] is not twist |
| `backHair` | `B` | - | - | X[77] `headsize`, Y[78] `headsizey` | - |
| `eye1` | `H.eye1` | (-7.5,-32.5) | [107,108] `leyexpos,leyeypos` | S[109,110] `leyesize,leyesizey` | [111] `leyerot` |
| `eye2` | `H.eye2` | (33.5,-32.5) | [112,113] `reyexpos,reyeypos` | S[114,115] `reyesize,reyesizey` | [116] `reyerot` |
| `pupil1` | `H.eye1.eye1.pupil.pupil` | (0,0) | [117,118] `lpupilxpos,lpupilypos` | S[119,120] `lpupilsize,lpupilsizey` | [121] `lpupilrot` |
| `pupil2` | `H.eye2.eye2.pupil.pupil` | (0,0) | [122,123] `rpupilxpos,rpupilypos` | S[124,125] `rpupilsize,rpupilsizey` | [126] `rpupilrot` |
| `brow1` | `H.eyebrow1` | (-11.5,-59) | [127,128] `leyebrowxpos,leyebrowypos` | S[129,130] `leyebrowsize,leyebrowsizey` | [131] `leyebrowrot` |
| `brow2` | `H.eyebrow2` | (33.5,-58.5) | [132,133] `reyebrowxpos,reyebrowypos` | S[134,135] `reyebrowsize,reyebrowsizey` | [136] `reyebrowrot` |
| `mouth` | `H.mouth` | (13,-7) | [137,138] `mouthxpos,mouthypos` | S[139,140] `mouthsize,mouthsizey` | [141] `mouthrot` |
| `nose` | `H.nose` | (19,-17) | [142,143] `nosexpos,noseypos` | S[144,145] `nosesize,nosesizey` | [146] `noserot` |
| `blush` | `H.blush` | - | Just and by [80] `blushpos`: steps 1-15 -> `-21,-23,-25,-27,-29,-31,-33,-35,-37,-9,-11,-13,-15,-17,-19`; another step does not write | - | - |
| `hat` | `H.hat` | (4,-62) | [147,148] `hatxpos,hatypos` | T[149,150] `hatsize,hatsizey` | [151] `hatrot` |
| `glasses` | `H.glasses` | (10,-25) | [152,153] `glassesxpos,glassesypos` | T[154,155] `glassessize,glassessizey` | [156] `glassesrot` |
| `headExtra1` | `H.other1` | (2,-62) | [157,158] `other1xpos,other1ypos` | T[159,160] `other1size,other1sizey` | [161] `other1rot` |
| `headExtra2` | `H.other2` | (2,-62) | [162,163] `other2xpos,other2ypos` | T[164,165] `other2size,other2sizey` | [166] `other2rot` |
| `headExtra3` | `H.other3` | (2,-62) | [167,168] `other3xpos,other3ypos` | T[169,170] `other3size,other3sizey` | [171] `other3rot` |
| `headExtra4` | `H.other4` | (2,-62) | [172,173] `other4xpos,other4ypos` | T[174,175] `other4size,other4sizey` | [176] `other4rot` |
| `faceExtra1` | `H.accessory1` | (-12,-13) | [177,178] `acc1xpos,acc1ypos` | T[179,180] `acc1size,acc1sizey` | [181] `acc1rot` |
| `faceExtra2` | `H.accessory2` | (-12,-13) | [182,183] `acc2xpos,acc2ypos` | T[184,185] `acc2size,acc2sizey` | [186] `acc2rot` |
| `faceExtra3` | `H.accessory3` | (-12,-13) | [187,188] `acc3xpos,acc3ypos` | T[189,190] `acc3size,acc3sizey` | [191] `acc3rot` |
| `frontHair` | `H.fronthair` | (8,-81) | [205,206] `fronthairxpos,fronthairypos` | S[207,208] `fronthairxscale,fronthairyscale` | - ; [213] `fronthairrot` is a frame of the child `H.fronthair.fronthair` |
| `tuft` | `H.ahoge` | (-4,-93) | [209,210] `ahogexpos,ahogeypos` | T[211,212] `ahogexscale,ahogeyscale` | [215] `ahogerot` |
| `looseHair` | `B.backhair.backhair` | (0,0) | [248,249] `backhairxpos,backhairypos` | T[250,251] `backhairxscale,backhairyscale` | [214] `backhairrot` |
| `ponytail` | `B.ponytail.ponytail` | (21,-43) | [252,253] `ponytailxpos,ponytailypos` | T[254,255] `ponytailxscale,ponytailyscale` | [256] `ponytailrot` |
| `cape` | `P.cape.cape.cape` | (0,0) | [257,258] `capexpos,capeypos` | S[192,193] `capesize,capesizey` | [194] `caperot` |
| `tail` | `P.tail.tail.tail` | (0,0) | [259,260] `tailxpos,tailypos` | S[195,196] `tailsize,tailsizey` | [197] `tailrot` |
| `wingPair` (1) | `P.wings.wing1.wing` | (0,0) | [198,199] `wingxpos,wingypos` | S[200,201] `wingsize,wingsizey` | [202] `wingrot` |
| `wingPair` (2) | `P.wings.wing2.wing` | (0,0) | [198,199] `wingxpos,wingypos` | S[200,201] `wingsize,wingsizey` | [202] `wingrot`; same value, not deny |
| `nearProp` | `P.weapon.weapon` | (0,0) | [271,272] `propxpos1x,propypos1x` | S[84] `propsize1x` on both axes | [86] `proprot1x`; skip **all row** in 421-504 and 529-532 |
| `farProp` | `P.backweapon.weapon` | (0,0) | [273,274] `propxpos2x,propypos2x` | S[85] `propsize2x` on both axes | [87] `proprot2x`; skip **all row** in 451-456 |
| `shield` | `P.shield.shield` | (0,0) | [275,276] `shieldxpos,shieldypos` | S[88] `shieldsize` on both axes | [89] `shieldrot`; without exception of pose |
| `effect1` (graphic) | `F.fx.fx` | (0,0) | [261,262] `specialxpos,specialypos` | S[98,99] `specialsizex,specialsizey` | - |
| `effect1` (container) | `F.fx` | - | - | - | [269] `specialrot`, Editor Only |
| `effect2` (graphic) | `F.fx2.fx` | (0,0) | [264,265] `specialxpos2x,specialypos2x` | S[266,267] `specialsizex2x,specialsizey2x` | - |
| `effect2` (container) | `F.fx2` | - | - | - | [270] `specialrot2x`, Editor Only |
| `emote` | `F.emote` | local head $(h_x,h_y)$ | Only [238] >=2: with 10, $(h_x+72,h_y-C+90)$; rest, $(h_x-50,h_y-C+70)$ | X = -1 for 10 in **both** orientations; rest X = $s$; and without writing | - |
| `equippedPet` | `A.pet` | (-60,7) | [218,219] `mypetxposx,mypetyposx` | S[220,221] `mypetxscalex,mypetyscalex` | [222] `mypetrotx`; row only if [102] >=1 |
| `chat` (Studio) | `F.chatx` | local head | $(h_x,h_y-160)$, independent of [78] | X = $s$ scene, Y without writing | - |
| `chatText` (Studio) | `F.chatx.chatx.chatx.chatx` | - | Y-only of non-empty text: line height + font setting [236] `chatfontx` (below) | - | - |
| `displayName` (Studio) | `F.chatx.namex` | - | Only Y with non-empty name: 4 + font setting [235] `namefontx` + style setting [239] `chatstylex` (below) | - | - |

**Reading of special rows:**

* **Outer mirror:** `editorFacing` [18] or `studio.studioFacing`, **no** `headflip`, determines the X sign of `A`. Do not deny local X, do not invest `scaleY`, do not swap tips and do not reflect `F` again. In the Editor `zoomin` 1, 2, 3, 4, 5, 10, 11 -> $(E,y)$ respectively `(1.1,425), (1.5,480), (2,555), (2.5,630), (3,710), (2.5,900), (1.3,460)`. The zoom doesn't write X. External framing examples: open 154 customization, close 317, 107 slot view, hide 451 interface, capture 500; there is no X screen in character code. In Studio `sceneheight` 1-16 -> $U=1+0.2(k-1)$; 17-22 -> $U=0.4+0.1(k-17)$. Position and zoom do not change the local record of the drawing.
* **Emote:** $(h_x,h_y)$ are the living local properties of `P.head`, **no** world coordinates or pivot of a cut. $C$ = `runtime.emoteHeightOffset` (`chatheight`), written by [78] steps 1-20: `150,153,156,159,161,164,167,170,172,175,118,121,124,128,132,135,138,141,144,147`. In an untabulated step neither the head height nor $C$ is written ($C$ initialization value: 1).
* **Studio Dialog:** with text, [239] asks for style to `F.chatx`, [237] `bubblex` requests bubble to `F.chatx.chatx`. In `F.chatx.chatx.chatx` a line with length <6, 6-7, 8-10 or >10 requests respectively 1, 2, 3 or 4; two, three, four or at least five lines ask for 5, 6, 7 or 8. The heights corresponding to 1, 2, 3, 4, >=5 lines are -12, -27, -40, -57, -76. For [236] steps 1-20 settings Y are `0,2,-2,-2,1,1,-1,-1,3,3,1,1,-2,2,2,0,1,0,0,2`; for [235] they are `0,2,0,0,2,2,1,1,3,3,2,2,-1,2,1,0,1,0,0,3`. 1,3,6,8,11,13 name styles -> `29,0,-6,30,0,29`; others -> 0. These are custom layout entries, not body offsets.
* **Without body binding on these passes:** [69,70] `weaponsize1x,weaponsize2x` are not [84,85]; [81] `nosepos` is not [143]. Do not use them as second size or position. [21] `objectshadow` and [101] `objectpose` belong to the object, do not replace human shadow or pose. The parts without adjustments in the table keep their placements alive.

## 7. Editor, Studio and state provenance

| Theme | Full Body Editor / Local Saved | Studio, code or separate pass |
|---|---|---|
| Slot and scope | A live slot; `updateScope=2` enables the full branches of section 1; it is not a loop over ten actors. | Complete Studio runs through 1-10; partial, only the chosen one. Update body only with `scenechar` = 2. When entering, visibility is written in the root according to presence; hiding the stage does not write in each piece. |
| Bank and pose | section 2 2 gates and posture; displacement is global. | Only with `studioPoseUpdate` = 2 is selected bank and pose. Slot scrolling; at the end of the pass the gate returns to 1. There is no forced posture; use both hand IDs and [79], including the 1 preparatory order to `P.head`. |
| Head order | On the geometry gate asks for the `headOrderFrame` alive to `H`. | **The Studio Body does not order `headlayer` to `H`**. Do not simulate that omission by issuing 1 or infer the Editor's order. |
| Fang reflex [204] in 0 | After choosing the `c3` **hidden bangs without** jump. | It also hides it, but also **requests 0** to the chosen `c3`. Same local visibility doesn't mean the same history. |
| Internal order of adjustments | Repeat wrists before props/shield; the props/shield settings precede the visibility per piece; and flush after them and before the block of detail scales. | Repeat **dolls after** props/shield. Scale of the shield between detail scales; and of flushing after scales; the inner props settings follow to the facial and wing positions/rotations, before shield position and angular frame of the bangs. Same pose exceptions. |
| FX | [269,270] Turn `F.fx`, `F.fx2`, not their children. | The Studio body writes position/scale of the graph of both FX but **no** those two rotations. Do not reset them to zero by default. |
| Exterior and body rotation | [18] and Editor zoom in `A`; [17] in `F` according to posture. | `xpos,ypos` in `A` when updating the actor. The height pass (elector or all present) writes [17] in `F`, chat/emote sign and external scale according to `sceneflip,sceneheight`. The code does not provide the six `studio` properties. |
| Emote, dialogue and label | The body updates emote with [18]; the `F.chatx` hidden pose branch. | The `F.chatx` counterflex body with `sceneflip`. When you finish call the chat pass for the ten slots present; there you update emote (also in height). `F.chatx.chatx` hidden empty scene text; otherwise shown. Empty name clears the two texts on the label, does not write for it `false`; with name, `F.chatx.namex` is shown only in the six styles of section 6. |
| Animation / blink | Animation in separate call after the body on import; global counter. | In the body of each actor present: hide both `blinkx`, apply the six animation commands, then move on to the next actor. The blink callback runs through the present, with individual counters. |
| Map | 4 mode force 603/4 and section 5 overrides. The previous five values are not serialized; normalizing is not restoring. | Studio does not execute the final map overrides. Pose 603 received by code, saved or scene **no** Enables mode 4. |
| Equipped pet | Pass after the body and its animation. Choose 1/2 frame in `A` by [217] if there is a pet; then process `A.pet`. | The body selects the `A` frame by [217] **before** of its X/Y and bank; the equipped pet pass runs separately through 1-10 present, same geometry, hidden marker and shadow [216]. Do not duplicate root change in this second pass. |
| Independent pet | None is created as a body layer by importing [102]. | Up to 20 scene roots `pet1` to `pet20`: `peton` = 2 shows root, another value hides it. If you activate, `petvisiblex` = 1 shows your child `pet`; species per `petx`, X/Y external by `petxpos,petypos`, scale by `petscale` (same table U) and sign by `petflip`, inner rotation by `petrot`. Your `chatx` takes X/Y from `pet.chatpos` and **hides the** marker, not the dialog by that rule. Positive `petshadow` asks for that frame and displays `pet.shadow`, if it does not hide it without jumping; `petoutlinex` = 1 shows `pet.c4`, if it does not hide it. These are inventory/scene data, not 20 bodies or [216]. |
| External Pass Order | In home, import accepted: body -> animation -> pet -> background -> bar -> thumbnail -> zoom. PNG captures scenario; it does not import or issue code. | Entrance to the Studio: place/activate 10 actors, 20 pets and 30 objects; body (includes animation and final call to chat) -> equipped pets -> independent (and your chat) -> height of all -> objects -> background -> icons -> external order by Y. Panels/miniatures do not define body z. |
| Miniature, panels and screen | The thumbnail requests [13] `icon` to `leftchar.charx.char`, and [204] to its `c3`, **even in 0**. The selectors of the object panel or pet record operate in their own previews. Screens like the background can hide **A**, not change the local presence of each garment. | The icon, object and scene pets are also not inserted as children of `P`. When hiding and re-showing the Studio, it operates on roots according to presence, not on 67 outline members. |
| Token [20] | Both emitters write `headlayer`. A local `charstringN` assigns 20 to `character.headOrderFrame`. The back healer of the active slot replaces by 1 an order outside 1-3; it is not part of the raw reading. | Complete code import: [20] -> `runtime.legacyPetShadow` (`petshadow`), **unwritten `headOrderFrame`**. Keep previous order (1 in newly initialized slot); do not write both. [216] remains `equippedPetShadowId`. Without the previous receiver, the order of the person who imported is not recoverable from the code. |
| Scope of loading | The scene snapshot can replace pose, orientation, hands, rotation and shadow, but no head order. The placement/dialogue belong to the scene. | Import masks are not drawing passes: complete reads the structural fields of [0-278] with the exception [20]; clothing only [43-66,192-201], hair only [22-26,204-215], only color does not alter structural fields. Rejection does not replace the actor. Reservations use code importer, not slot reader. |

## 8. Test cases, traceability and open questions

First validate the **sequence orders** (including those omitted), then the local **scripts** by identity, then the effective **tree** in local z. Register the pass, slot, pre-values and input to the frame; do not validate those three levels with a single capture.

| Synthetic case | Input | Discriminatory outcome |
|---|---|---|
| Banks and limits | [16] = 25, 26, 600, 601, 603 in 1 position, complete pass | Pairs `(1,25), (2,1), (24,25), (25,1), (25,3)`. Then 604 without any other navigation: no order to `F`, order 4 to `P` with 600 prior base; no 604 pose in the catalog. |
| Pose | [16]=529, 2 posture, [79]=8, 7/9 hands, [17]=30, nearby prop 0 and [228]=1 | 1/1 bank/post; head receives 1 preparatory and 1 posture, 1 hair, 1/2 hands, `F` to 0 degrees. The prop receives 0, its parent is enabled by **529**, and no interior position is written. |
| Lengths | 97 Shirt; then return to 0 from a non-initial live receiver | Orders 97/97, No 97/66; expected playheads 97/66. The zero doesn't hide by shirt either. Backward not to confuse 1 frame and object that is drawn (1 and 5 probes). |
| Replaced but invisible eye | [203]=3, [27]=0, [28]=7, 2 camera, 4/6 pupils, [224]=1, [73]=1 | 35/7 exterior orders, 2/3 interiors, 4/6 pupils. Fake local 1 eye by **[27]**; real local 1 shine at rest but not drawable through the 1 eye. |
| Blink | [103]=6, 3 counter, [73]=2, face enabled | After a tick: 2 counter, visible overlays and hidden interiors. After two more ticks: counter rearmated in 5-29, hidden overlays, visible interiors and still hidden shines. |
| Part and group | [45]=2, [227]=2, [228]=1; then switch [45] to 0 | Two 2 orders; both sleeves locally visible, only the shoulder sleeve is excluded by that flag. With 0: two orders 0 and two local deeds to fake. |
| Derogations from props | Test [67,68]=0, hands enabled; border pairs 420/421, 504/505, 528/529, 532/533; for rear 450/451, 456/457 | Outside: hidden parent and adjustments apply. Inside: visible parent and do not touch its five interior properties; the child receives 0 in both cases. Repeat with disabled hand: parent hidden in both. |
| `weapon` Siblings | Pose 426 or 529; give each candidate a distinctive identity and an inner child | Operate only for the outside member and then for your child. Keep the other and its depth even if its interior is longer. Compare high joint with input from another pose (2 probe); without link trace do not proclaim which ID won. |
| Adjustments, inheritance and mirror | Eye 1: [107,108]=3,-2, [109,110]=12,2, [111]=15; [18]=2, zoom 1 | Local `(-4.5,-34.5)`, scale `(.55,1.05)`, turn `15 degrees` even with different auto translation. `A` with scale `(-1.1,1.1)`; do not deny the offset of the eye. [213]=12 requests the frame 12 and does not rotate that eye or bangs. |
| Map and load | Receiver with 2 order; emit during 4 map; compare raw local load and complete import | Local: 603/4 in pose/order, before healing. Offline: 603 pose, 2 order and 4 legacy shadow. Neither of the two loads recreates the map context alone. The producer's return restores its previouss. |
| Flecillo and FX per pass | [204]=0 with a previous reflex in 3; [269]=30, [270]=-15 | Editor: hide reflex without jumping; write turns on both FX parents. Studio: hide and order 0 from the reflex; do not write those turns. Distinguish default from typing 0 degrees. |
| Pet marker | Without pet and then equipped with known inventory, [217]=2, [216]=0; include another placement of 184 | No pet: fake local `pet`. Equipped: root in 2, true `pet`, fake `pet.chatpos` and `pet.shadow`; the 183 leaf of the other placement follows your own **** chain. |
| Continuity of visibility | Same child: hidden tall, local writing to true, unflagged movement, false flag movement. Apart: low, empty frame and new high without flag | First false -> true -> true -> false on the same object; in the second mount, new visible object. They are synthetic measurements of the 3 and 4 probes. |

**From results.** The indices are contrasted separately with [local save](save-format.md) and [offline code](code-format.md); the path indicates the receiver of the operation, not the ID chosen between [duplicate name](homonyms-resolution.md). AVM2 probes narrow down what can be said about the playhead, reference, and observed local state. A maximum button does not intervene in order resolution.

### Unverified behavior

The priority refers to **structural parity of a static image of** offline code. "Conditional" means that it blocks asserting parity for that case, not that it prevents implementation of known cases.

| ID | UNVERIFIED / limit of evidence | Priority and action |
|---|---|---|
| N1 | Accurate live link on the 21 homonymous snapshots of the game. In particular `weapon` in 18 frame 1 (426 post), 22 frames 4-7 bank (529-532). There are four `c3` parents with no accredited access string; a name match does not prove writing. | **Conditional critical** for those props; duplicate channel names alone do not block static composition. Check depth, both sibling references and the child's parent. Do not apply the operation to both siblings. |
| N2 | Children actually preserved or replaced when navigating the actor, including rewinding, off-range jumps, bank/root changes, ID replacement, visibility after non-measured sequences and receiving orders after changing an ancestor. Playhead clamp and visibility probes do not test the snapshot drawn for each game variant/AIR/Ruffle. | **Conditional critical**, even static if the result depends on history. Compare identity, ratio, playhead, local properties and descendants from two previous states. The command for pose out of range **yes** is known. |
| N3 | Numerical/pixel equivalent of the game to setters on an already skewed/reflected receiver, rounding and final composition. Local arithmetic and authoring matrices are not a catch of the player. | **Conditional for exact geometric parity**, not to generate orders or compose parents. Measure matrices before/after, not estimating raster pivot. |
| N4 | Behaviour of a non-existent label, exact phase of the first cartoon and order with respect to a concurrent tick in the game. | **Non-blocker** for explicit static stop. Measure only for temporary reproduction or invalid entries. |
| N5 | Species/Pet outline equipped without the reference inventory [102]; previous order of head of an unknown receiver; initial value/independent `legacyPetShadow` persistence. It is a lack of context, no ambiguity of the fate of [20]. | **Critical if it is required to reconstruct that exact receiver or pet only from the** string: external data is needed, not a clamp or probe that guesses the state. With new receiver use initial order 1; without pet, inventory does not block. Independent legacy shadow does not block the body. |
| N6 | Additional universal rule of gender/body type, or exclusion between garments. There's no evidence of her on the audited body passes. | **Non-blocker**: apply only the listed writers and author z. |
| N7 | Effect on execution of frame action of the 7 bank, 10 frame (160 post); the tree itself does not execute that action. | **Conditional critical** to certify that pose; observe entry and if update comes to term. |
