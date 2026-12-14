# In-memory character state

**Port contract:** [Draft 2020-12 schema](character-state.schema.json). This describes a typed character slot during an Editor or Studio pass, not a Flash file, preset record or screenshot. **Static inspection (L):** the original divides data between slot-suffixed properties and shared records. **Extraction (E):** evidence applies only to the structure of the SWF with the audited hash. **Unverified (NV):** the missing evidence is identified explicitly. The final cases are **derived from static inspection**, not AIR/Ruffle observations.

## Contents of a character record

| Contract field | Meaning, type, domain and initialization | Class; producer -> consumer |
|---|---|---|
| `slotId` | Integer 1-10, **index this record**. In editor `slot` is projected (initial 1, `mainstring[9]`); in Studio it is the index of the actor traveled, not necessarily `pickstudiochar`. This index is not written within a code. | L: persistent data address; selection of the Studio editor/track -> access to slot. `MainTimeline`. |
| `character` | Closed object: 445 values **live** from the table below. Each member appears once, even if it has several consumers. Initial slot assignment defaults, **before** to load data or apply presets. | L: (a) PERSISTENT; initializer, charger, editing/import -> serializers and table modules. |
| `studio` | Closed object: the six properties of placement and dialogue of the actor. It does not include the narrator or independent collections of pets/objects. | L: (a) PERSISTENT, by scene/slot, **no** in character code. |
| `runtime` | Context for a pass, not a second persistent copy of the actor. `pass` discriminates editor and Studio **by its form**; global records showing a tile should not be replicated as ten independent owners. | L: control/animation/render -> next update. (b) TRANSIENT except for the explicit caveat of `legacyPetShadow`. |
| `frameRequests` | Ordered list of upgrade orders considered, initially empty **in the** contract. A destiny can be repeated. It's not the display list. | L: (b) TRANSIENT, output derived from selection/animation -> player adapter. The AS3 calls directly, does not store this list. |

**L - reference classes.** `MainTimeline`, customization (`custbox_10886`), pose pages (`posepagesx_10921`), import/export (`importexpoort_11311`) and navigation below (`bottomselel_10870`). For profile selection, background and slot exchange: `avataroshoi_11258`, `bgsstudio_11288` and `switchclone_11280`, respectively. **format positions from 0**.

## Data interfaces: do not translate or reorder

* **L - saved local.** `MainTimeline` opens `gachaclub_save`. `savex` writes `firsttime` and, for each of the ten slots, a single string in `save1.data.charstring1` ... `charstring10` (`MainTimeline`). The original **column** of the table, in index order, is the source of each token; the slot suffix is added **after** of the complete prefix (`hand1x` in 2 slot -> `hand1x2`). There are no 445 properties with those names in the file. With `firsttime` of `data` equal to 2 the loader separates by `|`, retains texts/RGB and converts 10-278 positions to sign integers (`MainTimeline`). Corroborated the ten sequences, not just the first one.
* **L - long code.** `MainTimeline.updatesnippet` form `snippet` and copy the same string to `undocode`; use the same order of **output** as `charstringN`. 0-9 Indices: text (even age); 10-278: text numbers; 279-444: when issuing RGB the first two characters are removed. The saved preserves `0x`, the conventional code has six digits without prefix. Do not merge data with comma, sort alphabetically, add header or assume `|` escape: in these writers there is no escape. `importexpoort_11311` requires **444** separators on offline input; `importexpoort_11311` and `MainTimeline` also have content/pallet controls. The RAM **non-** scheme implements that filter.
* **L - Asymmetry in the 20 index.** Both the save and the **code emit `headlayer`**. The `charstringN` load is assigned to `headlayerN`; instead, `importsnippet`, with `importchoice=1`, assigns it to **`petshadow`**, unwritten `headlayer` (import versus local charge). It is the only destination difference when contrasting the 445 positions in the full branch with enabled color. `petshadow`, `petshadowx` from pet inventory and `mypetshadowx` in 216 are different. Do not "fix" the asymmetry in a parity reader. In `MainTimeline` the RGB block requires `colchoice` 1 or 3 and skin colors require full import; partial modes 2/3/4 do not replace the complete record (`MainTimeline`).
* **L - delivery.** `importexpoort_11311` builds and copies the `snippet` when entering the page. Subsequent copying or sending actions use the **text already built**. The ID query response feeds `importcode`. The short identifier is not another local serialization of the 445 positions. **NV:** server-held content and effective delivery: no queries or transfer. `MainTimeline.export` **is PNG**, it does not emit character code.
* **L - other collections.** `extranamestring` and `extraslotstring` store, respectively, 90 names separated by `|` y 90 reserve chains separated by `¦`; they are not others 90 active actors. `startswap` you can build the current slot code before loading the reserve (`switchclone_11280`; `MainTimeline`). `scenestring` does not contain a second complete record. `savescene` yes copy in the reserve scene, in addition to the placement, groups `pose`, `headflip`, `hand1x`, `hand2x`, `rotation`, `shadow`: slot position $s$ = base + $s-1$, bases 1063, 1073, 1083, 1093, 1103, 1113. He doesn't copy `headlayer` into that string. Then call `savex`, which does write it in `charstringN` (`MainTimeline`: `extrascenestring`).

**L - first game, do not confuse two defaults.** `frame5` assigns the dictionary values before consulting the save. In the title, if `firsttime=1`, the counter applies a preset per slot via the importer. For 1 -> 10 slots, the pairs (`presetclub`,`presetpick`) are (1,2), (1,3), (1,6), (31,1), (1,8), (1,9), (1,11), (1,10), (1,4), (1,5). For each field, the value after that full import is its preset token with the conversion indicated above; **`headlayer` retains the initial**. `MainTimeline`. Do not use a preset as a universal default. **NV-AIR:** instant of first visible frame.

## Studio placement and transient state

**L**, except NV cells. In `studio`, type and control range are distinguished from the conversion of the charger. `scenestring` bases (and start of the backup scene) for $s=1$; add $s-1$. Common writer: initializer/scene load; common readers: `savex`/`savescene`. `MainTimeline`.

| Clean field  <->  original | Type; control domain; default | Other writers -> readers | Class |
|---|---|---|---|
| `actorPresence`  <->  `scenechar` [23] | integer; 1/2, initial 1; 2 enables the actor | selection of studio actor -> render studio | (a) L |
| `studioFacing`  <->  `sceneflip` [33] | integer; 1/2, initial 1; 1 does not reflect | mirror controls -> actor scale, chat | (a) L |
| `chatText`  <->  `scenechat` [43] | text, empty initial; maximum common length NV (the loader does not check it) | dialog editor -> `updatestudiochat` | (a) L |
| `studioZoomStep`  <->  `sceneheight` [53] | whole; steps 1-22, initial 1 | scale controls -> `updateheight`, drag | (a) L |
| `sceneX`  <->  `xpos` [63] | number, px; initial per slot: 80,180,280,380,480,580,680,780,780,780 | drag -> actor/render; reload as integer | (a) L |
| `sceneY`  <->  `ypos` [73] | number, px; initial: 414,436,414,436,414,436,414,436,436,436 | drag (with height compensation) -> actor/render and depth; recharge as integer | (a) L |

**L:** `MainTimeline`; `movesection_11855`. **NV** for X/Y: a universal box of permissible coordinates is not shown; the drag reads the pointer and does not prove that the position should be whole in RAM. [geometric contract](coordinate-system.md) matrices/pivots are not editable fields of a slot.

**L - run records.** `global` means one for the program context; `s` means slot suffix. Defaults are **input/start**, not applied as repair of invalid inputs. `1/2` are integers, not booleans. A field with no proven value is not filled with zero.

| Clean abbreviated route  <->  original | Type; rank; default | Writer -> reader; evidence | Class |
|---|---|---|---|
| `updateScope`  <->  `updateall` (global) | 1/2 integer; 1 | control/load/render -> editor (2 updates everything) and Studio (2 covers all ten); `MainTimeline` | (b) L |
| `emoteHeightOffset`  <->  `chatheight` + s | px integer; initial 1 and the 20 values of the head height table | render head -> emote/chat; `MainTimeline`; [table](layer-tree.md) | (b) L |
| `tintStrength`  <->  `tintcol` (global) | 0 to 1 number per 0,05 step; 0 | body table and both tables FX -> tint operation; `MainTimeline` | (b) L |
| `legacyPetShadow`  <->  `petshadow` + s | integer when assigned; 0-`maxpetshadow` control (10 frames shadow source, E); default **NV**, no localized initializer | importer [20]/shadow control -> `updatestudiopet2`; `MainTimeline` | (c) **UNVERIFIED** as independent persistent data: it enters by code, but no audited issuer reads **its** value. It's omitted if it's not known. |
| Editor: `postureMode`  <->  `standx` | 1/2 integer; 1 | Position button and map -> geometry; `MainTimeline`; `bottomselel_10870` | (b) L |
| `poseUpdateGate`  <->  `dontupdatepose` | 1/2 integer; 1 | control/update/map -> pose jump; `MainTimeline` | (b) L |
| `geometryGate`  <->  `coloronly` / `adjustmentGate`  <->  `adjustonly` | two integers 1/2; 1 each | color editing/sets and render -> geometry gate in `MainTimeline`; `MainTimeline` | (b) L |
| `editorZoom`  <->  `zoomin` (global) | whole; 1-5, 10 (PNG), 11 (map); 1 | controls, map, return, capture -> `zoomgo`; `MainTimeline` | (b) L |
| `poseBankOffset`  <->  `poseaddnum` (global) | 0-600 integer of 25 in 25; 0 | Bank selection -> calculation of the interior order; `MainTimeline` | (b) L |
| `blinkCountdown`  <->  `blinktimer` (global) | integer; 20-49 random initial; with 1-6 rearming selection between 5 and 299 according to speed | entry/editor and `updateblinking` -> blinking. `MainTimeline`. With unconceived value there is no rearmament demonstrated: do not impose minimum 0. | (b) L |
| Studio: `studioPoseUpdate`  <->  `updatestudiopose` | 1/2 integer; 1 | Studio selector -> `updatestudiochar`, which returns it to 1; `posepagesx_10921`, `MainTimeline` | (b) L |
| `studioBankOffset`  <->  `poseaddnum` + s | integer; **1 initial**, then multiples of 25 between 0 and 600 | initializer/Studio render -> interior order; `MainTimeline` | (b) L |
| `studioBlinkCountdown`  <->  `blinktimer` + s | integer; random initial 20-49; rearming equal to editor, only actor enabled | initializer/Studio loop -> blinking; `MainTimeline` | (b) L |
| `bodyMap.mode`  <->  `bodymapmode` | whole 1-4; 1 | `custbox_10886` / return / home entry -> map/visibility; `MainTimeline` | (b) L |
| `bodyMap.saved.poseId`  <->  `beforepose` | integer; copy of live value of `pose`, initial 1 | `hidego` -> `hidereturn` | (b) L |
| `bodyMap.saved.editorZoom`  <->  `beforezoom` | integer; copy of `zoomin`, initial 1 | `hidego` **y PNG** -> `hidereturn` **y `done`** | (b) L |
| `bodyMap.saved.figureWidthStep`  <->  `beforeheightx` | integer; copy of `heightx`, initial 1 | `hidego` -> `hidereturn` | (b) L |
| `bodyMap.saved.figureHeightStep`  <->  `beforeheighty` | integer; copy of `heighty`, initial 1 | `hidego` -> `hidereturn` | (b) L |
| `bodyMap.saved.headOrderFrame`  <->  `beforeheadlayer` | integer; copy of `headlayer`, initial 1 | `hidego` -> `hidereturn`. All five copies are global; `MainTimeline`. | (b) L |

**L - Object limits:** The working `Color` can be derived, not a second persistent palette. If created as a cache, `partTransform[key]` corresponds to `transformKey` + slot, initializes with identity, writes the tint module and reads it the render (RGBA multipliers/offsets: [formula and exceptions](color-transform.md), [Table by destination](color-bindings.tsv); `MainTimeline`). The standard record does not need to serialize those objects, MovieClipss, placement matrices, pixels or application counters that are external to the actor.

<a id="map-1b"></a>

## Map override: inputs and outputs

**L.** The order button cycla **1 -> 2 -> 3 -> 1** (`custbox_10886`). The visibility page records three different buttons (`custbox_10886`). Before overwriting, `hidego` in mode greater than 1 copies **pose, zoom, X step, Y step and** command. It does not store slot, posture, flags, animation or a stack of snapshots. Write in the **live slot** itself that read serializers; keeping an "untouchable" base copy to save would change behavior. In 1 mode, hiding the interface does not make these five copies or activate map pose.

| Entry (L) | Pose, order, width, height, zoom right after typing | Update |
|---|---|---|
| `bodymapbt1x` -> 2 mode | 601, previous order, 1, 1, 11 | pose and pose gate to 1, `zoomgo`, complete update and `stopanimation` |
| `bodymapbt2x` -> 3 mode | 602, previous order, 1, 1, 11 | equal; changes the hidden set |
| `bodymapbt3x` -> 4 mode | **603, 4, 1, 1, 2** | With enabled geometry, order 4 to `char.char.head.head`; bank 25, interior 3. Then stop the six animated clips in 1 and unhook the blink. It is not equivalent to selecting 603 by other means. |

**L:** `MainTimeline`. The parents of ordinary controls (`custx`, `botnav`, `adjustx`, `charbar`, `leftchar`, among others) are hidden and `fullbt` visible. Distinguish **connected path**, **routine effect if invoked** and **interaction reachability**. The following table lists both literal `hidereturn` callers, all writers identified in the relevant mode/backend and alternative paths. No generic closure implicitly executes the return.

| Path | Restore the previous five? What if it happens in the middle of the map? | State/source |
|---|---|---|
| Click on `fullbt` -> `fullbtx` -> `hidereturn` | **Yes**, with >1 mode. First open/close the UI according to `custpage`, then replace the five in the current **slot**, posture and pose gate to 1, mode to 1, update, zoom and blink. With 1 **no** mode read all five copies. It does not restore a previous 2 posture. | L, `MainTimeline`. |
| PNG Capture -> `done` -> `hidereturn` | **Yes to the last** backup, if it reaches `done` and mode >1. `export` uses the same `beforezoom`, zooms 10 and calls **again** to `hidego`. Forced in 4 mode replaces the backup with the 10 map and zoom values: **no** necessarily recovers the pre-input settings. No call to `done` no automatic cleaning demonstrated. | L, `bottomselel_10870`; `MainTimeline`. NV click PNG during the map (hidden navigation) and behavior if capture fails. |
| Direct pose change | **No.** In editor `poseupdatex` writes only the new pose and updates; neither deletes the 4 nor consumes the backup. A post-`hidereturn` call does return to the initial pose, not the newly chosen one. The studio selector writes the chosen actor and does not restore. | L, `posepagesx_10921`. NV shortcut by click while the UI is hidden. |
| Code/preset/unit/exchange, full or partial load | **No.** The importer writes its subset; in full load replaces `pose`, `heightx/y` and **no** `headlayer`. You can recalculate render/animation without exiting the mode. If there is then return, recover all five of the backup, do not undo the rest of the import. A rejected income is not a restoration. | L, `MainTimeline`; `importexpoort_11311`. NV sequence UI/callback concurrent during map. |
| `closecust` Single / `closebtx` Customizer Closing | **No** in none. The first only changes the interface. The second calls `changechar` (includes `checkbadvalues`), `closecust`, back to the sanitizer and then `savex`: in order 4 the sanitizer writes **1**, not the previous. Do not sane the 603 pose or replenish width/high/zoom. Instead, when `closecust` is called **within** `hidereturn`, the external return does restore if >1 mode. | L, `custbox_10886`; `MainTimeline`. NV click on the hidden control. |
| Slot change (button/arrow) | **No.** Change address and `changechar` validates the new **** slot. If return is then forced, global copies are written on that new slot, not on which it opened the map. | L, `MainTimeline`. NV change per click within the map. |
| Browse to Studio/other menu, delete home, re-enter home or reload from disk | **No.** `deletehome` removes clips, does not replace status. `studiobtx` willea; `studiobtxs` also saves. When entering home 1 **mode is set before** `checkbadvalues`, then backups are reset: normalize 4 to 1 or read **no** disk pose recovers the previous five. `loadscene` can replace pose and Studio data, does not invoke return. | L, `bottomselel_10870`; `MainTimeline`. NV Direct navigation with hidden buttons. |
| Pause/resumption, Back/Menu, completion of the process | Pause and resumption change audio, FPS/quality; Back/Menu are intercepted; **none restores or calls `savex`** in those handlers. A process death is not a call to `hidereturn`. | L, `MainTimeline`. **NV:** physical dump of `SharedObject` by AIR/SO and status recovered after actual completion. |
| Save / generate code / re-enter `hidego` | **No.** Save or build the code does not mute the backup or call the sanifier. Another entry with >1 mode overwrites the five copies; in 1 mode no. | L, `MainTimeline`. |

**Persistence conclusion (L): yes at serializer level.** If `savex` is executed between input and restoration without intermediate healer, type `[14,15,16,20] = [1,1,603,4]` into `charstringN`. If `updatesnippet` runs in that interval, it generates exactly those four tokens. None reads `beforeheadlayer`; **the mode, zoom and backups are not saved** in those formats. Restore RAM does not rewrite a string already made. Save *after* from `hidereturn` gives the previouss; save after *close direct* can give 603 and 1. **NV:** has not been shown an ordinary user path that opens the save or code exporter from the hidden UI, nor delivers a callback in that window. The existence of other `savex` callers (e.g. `accounts_11401`) does not prove that interspersing. Do not state "impossible to save 4" or "self-saved map button".

## Requests, ranges and results: engine invariants

**Scope (L):** the 87 registration destinations correspond to body assembly, emote, shadow and FX. Internal drawing of the sandwich, pet and interface are excluded; the dialogue data of the actor are preserved. See `MainTimeline`.

1. **L - three domains.** The tile integers retain the value that the decoder (32 bits with sign) can deliver. The button domain is viewed separately in the table and in `#/$defs/buttonValues` for partial editions with demonstrated limits. It's not an import healer or a saturation order. In particular, do not make the association unconditional `mode 4 => pose 603 and order 4`: is a **postcondition of entry**Not from all subsequent writing. Nor do you deduce 4 mode from a 4 value on disk. The typed model rejects RGB misformed; **NV** native result of damaged strings, do not apply a default color. `default` is documentation, not a validator write.
2. **L - per order:** `target` (chain in the destination enum, without default) is the logical route of [bindings](layer-bindings.tsv), `actor` designates the external actor; 1 is translated to 1 to **member path not resolved**. `stopAt` (integer, without layer cap or default) is the stop argument; **alternatively** `playLabel` (`ani` chain + non-zero decimal integer, without default) is the playback argument in the six animated branches. All three are **(b) TRANSIENT**, produced by the pass, read by the adapter. A non-stop is represented by **absence of** element, not by `null`, `0`, 1 frame or the last frame. Do not store `currentFrame`, winning depth or pixels in this schema.
3. **L - produce orders before viewing.** Apply [rules per family](frame-mapping.md): bank and frame interior for valid pose; 2 position strength (1,1); eyes according to preset and camera; zero reflection without jump in editor, with jump in Studio; shadow/FX hidden may not jump; a numerical selection is not a label. Sort the writes as in the pass. Yes ID pose is out of 1-603, in the complete pose branch is not assigned a new bank, but the pass of `MainTimeline` still calculates the inner argument with the offset **Current**; do not extend the formula of valid banks. Do not re-run entry gates using only the left-over **flags after** pass.
4. **L/E - separate visibility, geometry and color.** The two shirt destinations receive the same value even if the waist length is 66 and the torso 97. Neither `totalFrames`, nor the last physical frame of the manifest, nor the depth of the candidates modifies the argument issued. 78 discrepancies; 21 homonymous snapshots. **NOT VERIFIED IN AIR:** `currentFrame`, errors, final visibility and receiver (including descendants of a duplicate name). Do not choose failback or recipient. For an oracle record player/version, sequence and previous frame, arguments and, separately, identity, rear frame, visibility and errors.

<a id="cases-1b"></a>

## Cases L18-L32, derived from static inspection

**L** for written status and conditional orders, **E** for long/candidates; **NOT VERIFIED IN AIR** for effective result and accessibility of routes indicated as forced. Common starting point where applicable: same slot, 26 pose, 2 order, X/Y 5/6 steps, 3 zoom, enabled geometry; each row starts from a separate record.

| ID | Stimulation | Expected check (not catch) |
|---|---|---|
| L18 | Third map button; insert `savex` and `updatesnippet`, then `fullbt` | Copy (26,3,5,6,2) in order pose/zoom/X/Y/order. 25 bank orders, 3 interior pose, 4 head; saved and code contain (1,1,603,4) in 14/15/16/20. After RAM (26,3,5,6,2) return, 1 mode; first saved and code remain unchanged. A new **saved** emits (5,6,26,2). |
| L19 | Repeat return with `custpage>=1` and `custpage=0`; try also 1 mode with old backup | Returns to UI open/closed respectively, both restore the five in 4 mode. In 1 mode, even if there are old copies, the return does not apply. Entry position 2 does not return to 2. |
| L20 | 4 mode, invoke `poseupdatex` for 51 pose and return | Before return: 51 pose, 4 order, 4 mode; no restore when editing pose. Next: 26 pose, order 2. Selecting 603 by code without opening the map does not create backup. |
| L21 | Full import valid on the map: pose 52, index 20 = 3 and new shirt; then return. Repeat with partial load of hair and with a joint | Complete: 52 pose, `petshadow=3`, order still 4; after 26 pose return and 2 order, the imported shirt remains. Partial does not replace copies; undo uses the importer, not `hidereturn`. |
| L22 | Force `closecust` alone; repeat with `custbox_10886.closebtx` | UI only: 603/4 intact. Complete closure: 4 sane to 1 (not to 2), 603 pose save, 1/1 steps, still 4 mode. Distinguish it from the closure inside L19. |
| L23 | Force slot change A -> B and then `fullbtx` | B receives the five previouss of A where appropriate; zoom is global; A does not receive that return. Don't invent a `beforeSlot`. |
| L24 | Exit from home to Studio through the two entries; compare with other menu paths; re-enter home | `deletehome` does not restore. Compare branch that sanes with which **and** sane saves; when re-entering, the backup is reset mode and the active slot is validated. Loading scene is not return either. |
| L25 | Pause and resume; send Back/Menu. Separately finish the process between L18 save and return | The handlers don't touch the five or issue code/saved. The boot can **read** `[20]=4` on `charstringN`; in home the asset healer turns it 1 without recovering 2. Physical persistence after completion: measure, not presuppose. |
| L26 | PNG normal in 1 mode; separate force PNG during 4 mode | In 1 `done` mode, zooms in and does not use map copies. In the 4 `hidego` mode reentry copy again (603,10,1,1,4); `done` uses the latest backup. No long code is generated. |
| L27 | Input and return with 1 and 2 map buttons; hide UI with 1 mode | 2 and 3 modes require 601 and 602, zoom 11, steps 1/1, do not write 4 and restore all five. 1 mode does not overwrite the backup when hiding. |
| L28 | `shirt=66,67,97` and then imported integer 98; repeat from a different previous frame | 97 valid for the button, 98 not; both are representable integers in RAM. Same argument to the torso and waist at each pass. No substitute 66 jump. Measure aside frame/error. |
| L29 | From 26 pose (25 offset) send entire 604 in full update | No new bank selection; 579 interior order. From offset 0 it would be 604. Reject 604 as an ordinary option, not as a loaded RAM diagnosis. Do not predict the resulting frame. |
| L30 | Reflection 0 and 5 with short variant; prop under parent name | Zero in editor: hide without order; Studio: hide and order 0. Five is still 5. For prop to record a literal path, not a diffusion to both depths. |
| L31 | Reload save and reimport L18 code into two slots with previous order 3 | Local Loader writes order 4 **before validation**; importer writes `petshadow=4`, preserves order 3. Both read 603 pose. Save colors with prefix, code without it. |
| L32 | Try to register both label and number, a `currentFrame` or an unknown selection; try `ani2` label, 0 argument and empty list | The scheme rejects the three invented forms. Accepts the label in animated destination, the numeric zero and the empty list with the different meanings indicated above. |

## Dictionary of all 445 fields

**L** for order, load type and defaults; **(a) PERSISTENT for each** row. The rows are a **bijection clean name of `character`  <->  original source of the writer**; except [20], also  reader's destination. Names in external interfaces are original, not JSON keys. The same [schema](character-state.schema.json) retains these indices as annotations; do not depend on the order of the JSON properties.

**How to read columns.** `T` = text (maximum universal length **NV**, not checked by the charger); `I` = integer with 32 bit decoding sign, not "physical ID"; `RGB` = canonical text `0xRRGGBB` in RAM, value RGB24. The additional range is the **interval, an identified** control, not of all scripts (e.g. mirrored rotation, preset, override, load). Where a safe limit is missing NV is indicated and the reason. The class next to the range identifies the control of the original field; the numerical values for maximums per clip are **E** of the [range contrast](frame-mapping.md), allocation of the maximum **L** `MainTimeline`; constants **L** `MainTimeline`. `a / b` in default means 1 / slots 2-10. Do not confuse these `frame5` defaults with the first values visible after editing or loading.

**Modules per Row (L).** All have `savex` and `updatesnippet` readers, `frame5` initializer writers and local load (`MainTimeline`). `Imp` is the additional writer `importsnippet` when its branch is fulfilled; it does not write `headlayer`. In the L+ / E+ columns, identified readers/writers are added; no visual consumption is inferred for an opaque key. `-` = any additional accredited, not absence of reading by serializers. `UI` = customization; `Ed`/`Est` = rendering of the editor/Studio; `Map` includes return; `Color` = selector with dynamic `MainTimeline` key. `Load scene` only applies to the six groups of the reserve slot scene. See [adjustments and destinations](layer-tree.md), [Frame bindings](layer-bindings.tsv) and [RGB channels](color-bindings.tsv) for exact member/operation.

**L - text controls:** `Text` = `tyyppep_11000`. In the ten rows `T` the number is `maxChars` of the control, which excludes both separators; do not impose it on the already read value of the save. `buttonValues` only validates the numerical dimensions with both ends demonstrated for that control. A field absent from that view means "not covered by this control", not "prohibited selection".

| Index | Normalized (RAM) | Original (output) | Type; range | Default | L+ | E+ |
|---:|---|---|---|---|---|---|
| 0 | `displayName` | `namex` | T; 24 | `Character Name` | Chat, Mini, Profile, Slot, UI | Imp, Text |
| 1 | `birthdayText` | `birthday` | T; 12 | `2/22/2000` | UI | Imp, Text |
| 2 | `ageText` | `age` | T; 5 | `20` | UI | Imp, Text |
| 3 | `biography` | `profile` | T; 300 | `Profile` | UI | Imp, Text |
| 4 | `creatorName` | `creator` | T; 24 | `Name` | UI | Imp, Text |
| 5 | `favoriteColor` | `favcolor` | T; 24 | `Blue` | UI | Imp, Text |
| 6 | `favoriteFood` | `favfood` | T; 24 | `Double Cheeseburger` | UI | Imp, Text |
| 7 | `locationText` | `location` | T; 24 | `USA` | UI | Imp, Text |
| 8 | `personalityText` | `personality` | T; 24 | `Funny` | UI | Imp, Text |
| 9 | `occupationText` | `occupation` | T; 24 | `Student` | UI | Imp, Text |
| 10 | `avatarId` | `avatar` | I; NV (UI catalog other than the actor tree; effective unchecked ends) | `1` | Profile, Slot, UI | Imp, Profile |
| 11 | `clubId` | `club` | I; NV (UI catalog other than the actor tree; effective unchecked ends) | `1` | Profile, UI | Imp, Profile |
| 12 | `titleId` | `title` | I; NV (UI catalog other than the actor tree; effective unchecked ends) | `1` | Profile, UI | Imp, Profile |
| 13 | `iconId` | `icon` | I; 1-maxicons (`MainTimeline`; maximum physical NV: outside the body tree) | `2` | Mini, Slot, UI | Imp, UI |
| 14 | `figureWidthStep` | `heightx` | I; 1-30 (`MainTimeline`) | `1` | Ed, Est, Map, UI | Imp, Map, UI |
| 15 | `figureHeightStep` | `heighty` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, Map, UI | Imp, Map, UI |
| 16 | `poseId` | `pose` | I; 1-600 (`posepagesx_10921`; map 601-603) | `1` | Ed, Est, Save Scene, Map, Pose | Load scene, Imp, Map, Pose |
| 17 | `figureRotation` | `rotation` | I; 0-357 (`MainTimeline`) | `1` | Ed, Est (`MainTimeline`), Save Scene, UI | Load scene, Imp, UI |
| 18 | `editorFacing` | `flip` | I; 1-2 (`MainTimeline`) | `1` | Ed, UI, Zoom | Imp, UI |
| 19 | `shadowId` | `shadow` | I; 0-10 (E, `MainTimeline`) | `1` | Ed, Est, Save scene, UI | Load scene, Imp, UI |
| 20 | `headOrderFrame` | `headlayer` | I; 1-3 (`custbox_10886`; map 4) | `1` | Ed, Map, Sanitizer, UI | Map, Sanitizer, UI |
| 21 | `objectShadowId` | `objectshadow` | I; 0-10 (E, `MainTimeline`) | `1` | UI | Imp, UI |
| 22 | `frontHairId` | `fronthair` | I; 0-323 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 23 | `rearHairId` | `rearhair` | I; 0-224 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 24 | `looseHairId` | `backhair` | I; 0-100 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 25 | `ponytailId` | `ponytail` | I; 0-83 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 26 | `tuftId` | `ahoge` | I; 0-51 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 27 | `eye1Id` | `eyes1x` | I; 0-125 (E, `MainTimeline`) | `2` | Ed, Est, UI | Imp, UI |
| 28 | `eye2Id` | `eyes2x` | I; 0-125 (E, `MainTimeline`) | `2` | Ed, Est, UI | Imp, UI |
| 29 | `brow1Id` | `eyebrows1x` | I; 0-100 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 30 | `brow2Id` | `eyebrows2x` | I; 0-100 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 31 | `pupil1Id` | `pupil1x` | I; 0-100 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 32 | `pupil2Id` | `pupil2x` | I; 0-100 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 33 | `mouthId` | `mouth` | I; 0-254 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 34 | `glassesId` | `glasses` | I; 0-52 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 35 | `faceExtra1Id` | `accessory1x` | I; 0-126 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 36 | `faceExtra2Id` | `accessory2x` | I; 0-126 (E, `MainTimeline`) | `2` | Ed, Est, UI | Imp, UI |
| 37 | `faceExtra3Id` | `accessory3x` | I; 0-126 (E, `MainTimeline`) | `3` | Ed, Est, UI | Imp, UI |
| 38 | `hatId` | `hat` | I; 0-120 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 39 | `headExtra1Id` | `other1x` | I; 0-215 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 40 | `headExtra2Id` | `other2x` | I; 0-215 (E, `MainTimeline`) | `2` | Ed, Est, UI | Imp, UI |
| 41 | `headExtra3Id` | `other3x` | I; 0-215 (E, `MainTimeline`) | `3` | Ed, Est, UI | Imp, UI |
| 42 | `headExtra4Id` | `other4x` | I; 0-215 (E, `MainTimeline`) | `4` | Ed, Est, UI | Imp, UI |
| 43 | `shirtId` | `shirt` | I; 1-97 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 44 | `jacketId` | `shirtex` | I; 0-57 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 45 | `nearSleeveId` | `sleeves1x` | I; 0-93 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 46 | `farSleeveId` | `sleeves2x` | I; 0-93 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 47 | `nearPantsId` | `pants1x` | I; 1-38 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 48 | `farPantsId` | `pants2x` | I; 1-38 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 49 | `nearSockId` | `socks1x` | I; 0-127 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 50 | `farSockId` | `socks2x` | I; 0-127 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 51 | `nearShoeId` | `shoes1x` | I; 0-88 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 52 | `farShoeId` | `shoes2x` | I; 0-88 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 53 | `belt1Id` | `belt1x` | I; 0-117 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 54 | `belt2Id` | `belt2x` | I; 0-117 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 55 | `nearGloveId` | `gloves1x` | I; 0-{17, 18} (E, `MainTimeline`); maximum active NV | `1` | Ed, Est, UI | Imp, UI |
| 56 | `farGloveId` | `gloves2x` | I; 0-{17, 18} (E, `MainTimeline`); maximum active NV | `1` | Ed, Est, UI | Imp, UI |
| 57 | `nearWristwearId` | `wrist1x` | I; 0-33 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 58 | `farWristwearId` | `wrist2x` | I; 0-33 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 59 | `capeId` | `cape` | I; 0-60 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 60 | `scarf1Id` | `scarf1x` | I; 0-117 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 61 | `scarf2Id` | `scarf2x` | I; 0-117 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 62 | `wing1Id` | `wings1x` | I; 0-60 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 63 | `wing2Id` | `wings2x` | I; 0-60 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 64 | `tailId` | `tail` | I; 0-93 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 65 | `nearShoulderId` | `shoulder1x` | I; 0-19 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 66 | `farShoulderId` | `shoulder2x` | I; 0-19 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 67 | `nearPropId` | `weapon1x` | I; 0-{1, 288} (E, `MainTimeline`); maximum active NV | `1` | Ed, Est, UI | Imp, UI |
| 68 | `farPropId` | `weapon2x` | I; 0-{1, 288} (E, `MainTimeline`); maximum active NV | `1` | Ed, Est, UI | Imp, UI |
| 69 | `nearWeaponSizeStep` | `weaponsize1x` | I; NV (without accredited body control) | `1` | - | Imp |
| 70 | `farWeaponSizeStep` | `weaponsize2x` | I; NV (without accredited body control) | `1` | - | Imp |
| 71 | `shieldId` | `shield` | I; 0-41 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 72 | `eyeCameraMode` | `eyecam` | I; 1-2 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 73 | `eyeHighlightMode` | `eyehigh` | I; 1-2 (`MainTimeline`) | `1` | Anim, Ed, Est, blink, UI | Imp, UI |
| 74 | `headShapeId` | `headshape` | I; 1-10 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 75 | `noseId` | `nose` | I; 0-20 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 76 | `blushId` | `blush` | I; 0-10 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 77 | `headWidthStep` | `headsize` | I; 1-30 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 78 | `headHeightStep` | `headsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 79 | `headOrientationFrame` | `headflip` | I; 1-22 (`MainTimeline`) | `1` | Ed, Est, Save scene, UI | Load scene, Imp, UI |
| 80 | `blushPositionStep` | `blushpos` | I; 1-15 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 81 | `nosePositionStep` | `nosepos` | I; NV (without accredited body control) | `1` | - | Imp |
| 82 | `nearHandId` | `hand1x` | I; 1-22 (`MainTimeline`) | `1` | Ed, Est, Save scene, UI | Load scene, Imp, UI |
| 83 | `farHandId` | `hand2x` | I; 1-22 (`MainTimeline`) | `1` | Ed, Est, Save scene, UI | Load scene, Imp, UI |
| 84 | `nearPropScaleStep` | `propsize1x` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 85 | `farPropScaleStep` | `propsize2x` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 86 | `nearPropRotation` | `proprot1x` | I; 0-357 (`MainTimeline`) | `1` | Ed, Est, Sanitizer, UI | Imp, UI |
| 87 | `farPropRotation` | `proprot2x` | I; 0-357 (`MainTimeline`) | `1` | Ed, Est, Sanitizer, UI | Imp, UI |
| 88 | `shieldScaleStep` | `shieldsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 89 | `shieldRotation` | `shieldrot` | I; 0-357 (`MainTimeline`) | `1` | Ed, Est, Sanitizer, UI | Imp, UI |
| 90 | `nearKneeId` | `knee1x` | I; 0-16 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 91 | `farKneeId` | `knee2x` | I; 0-16 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 92 | `logoId` | `logo` | I; 0-36 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 93 | `logoPositionStep` | `logopos` | I; 1-18 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 94 | `faceShadowId` | `faceshadow` | I; 0-10 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 95 | `bodyTintStep` | `tint` | I; 0-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 96 | `showOutlines` | `displayoutline` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 97 | `effect1Id` | `special` | I; 0-113 (E, `MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 98 | `effect1ScaleStepX` | `specialsizex` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 99 | `effect1ScaleStepY` | `specialsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 100 | `effect1TintStep` | `specialtint` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 101 | `objectPoseId` | `objectpose` | I; NV (without accredited body control) | `1` | - | Imp |
| 102 | `equippedPetSlot` | `petequip` | I; 0-20 (`custbox_10886`) | `1` | Est, Pet, UI | Imp, UI |
| 103 | `blinkSpeedStep` | `blinkani` | I; 0-6 (`MainTimeline`) | `0` / `1` | Blinking, UI | Imp, UI |
| 104 | `wingAnimation` | `wingsani` | I; 0-10 (`MainTimeline`) | `0` / `1` | Anim, Est, UI | Imp, UI |
| 105 | `capeAnimation` | `capeani` | I; 0-10 (`MainTimeline`) | `0` / `1` | Anim, Est, UI | Imp, UI |
| 106 | `tailAnimation` | `tailani` | I; 0-10 (`MainTimeline`) | `0` / `1` | Anim, Est, UI | Imp, UI |
| 107 | `eye1OffsetX` | `leyexpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 108 | `eye1OffsetY` | `leyeypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 109 | `eye1ScaleStepX` | `leyesize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 110 | `eye1ScaleStepY` | `leyesizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 111 | `eye1Rotation` | `leyerot` | I; -177-180 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, Sanitizer, UI |
| 112 | `eye2OffsetX` | `reyexpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 113 | `eye2OffsetY` | `reyeypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 114 | `eye2ScaleStepX` | `reyesize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 115 | `eye2ScaleStepY` | `reyesizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 116 | `eye2Rotation` | `reyerot` | I; -177-180 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 117 | `pupil1OffsetX` | `lpupilxpos` | I; -50-50 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 118 | `pupil1OffsetY` | `lpupilypos` | I; -50-50 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 119 | `pupil1ScaleStepX` | `lpupilsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 120 | `pupil1ScaleStepY` | `lpupilsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 121 | `pupil1Rotation` | `lpupilrot` | I; -177-180 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 122 | `pupil2OffsetX` | `rpupilxpos` | I; -50-50 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 123 | `pupil2OffsetY` | `rpupilypos` | I; -50-50 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 124 | `pupil2ScaleStepX` | `rpupilsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 125 | `pupil2ScaleStepY` | `rpupilsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 126 | `pupil2Rotation` | `rpupilrot` | I; -177-180 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 127 | `brow1OffsetX` | `leyebrowxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 128 | `brow1OffsetY` | `leyebrowypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 129 | `brow1ScaleStepX` | `leyebrowsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 130 | `brow1ScaleStepY` | `leyebrowsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 131 | `brow1Rotation` | `leyebrowrot` | I; -177-180 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 132 | `brow2OffsetX` | `reyebrowxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 133 | `brow2OffsetY` | `reyebrowypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 134 | `brow2ScaleStepX` | `reyebrowsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 135 | `brow2ScaleStepY` | `reyebrowsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 136 | `brow2Rotation` | `reyebrowrot` | I; -177-180 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 137 | `mouthOffsetX` | `mouthxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 138 | `mouthOffsetY` | `mouthypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 139 | `mouthScaleStepX` | `mouthsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 140 | `mouthScaleStepY` | `mouthsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 141 | `mouthRotation` | `mouthrot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 142 | `noseOffsetX` | `nosexpos` | I; -10-10 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 143 | `noseOffsetY` | `noseypos` | I; -10-10 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 144 | `noseScaleStepX` | `nosesize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 145 | `noseScaleStepY` | `nosesizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 146 | `noseRotation` | `noserot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 147 | `hatOffsetX` | `hatxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 148 | `hatOffsetY` | `hatypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 149 | `hatScaleStepX` | `hatsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 150 | `hatScaleStepY` | `hatsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 151 | `hatRotation` | `hatrot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 152 | `glassesOffsetX` | `glassesxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 153 | `glassesOffsetY` | `glassesypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 154 | `glassesScaleStepX` | `glassessize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 155 | `glassesScaleStepY` | `glassessizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 156 | `glassesRotation` | `glassesrot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 157 | `headExtra1OffsetX` | `other1xpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 158 | `headExtra1OffsetY` | `other1ypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 159 | `headExtra1ScaleStepX` | `other1size` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 160 | `headExtra1ScaleStepY` | `other1sizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 161 | `headExtra1Rotation` | `other1rot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 162 | `headExtra2OffsetX` | `other2xpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 163 | `headExtra2OffsetY` | `other2ypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 164 | `headExtra2ScaleStepX` | `other2size` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 165 | `headExtra2ScaleStepY` | `other2sizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 166 | `headExtra2Rotation` | `other2rot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 167 | `headExtra3OffsetX` | `other3xpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 168 | `headExtra3OffsetY` | `other3ypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 169 | `headExtra3ScaleStepX` | `other3size` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 170 | `headExtra3ScaleStepY` | `other3sizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 171 | `headExtra3Rotation` | `other3rot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 172 | `headExtra4OffsetX` | `other4xpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 173 | `headExtra4OffsetY` | `other4ypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 174 | `headExtra4ScaleStepX` | `other4size` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 175 | `headExtra4ScaleStepY` | `other4sizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 176 | `headExtra4Rotation` | `other4rot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 177 | `faceExtra1OffsetX` | `acc1xpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 178 | `faceExtra1OffsetY` | `acc1ypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 179 | `faceExtra1ScaleStepX` | `acc1size` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 180 | `faceExtra1ScaleStepY` | `acc1sizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 181 | `faceExtra1Rotation` | `acc1rot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 182 | `faceExtra2OffsetX` | `acc2xpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 183 | `faceExtra2OffsetY` | `acc2ypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 184 | `faceExtra2ScaleStepX` | `acc2size` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 185 | `faceExtra2ScaleStepY` | `acc2sizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 186 | `faceExtra2Rotation` | `acc2rot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 187 | `faceExtra3OffsetX` | `acc3xpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 188 | `faceExtra3OffsetY` | `acc3ypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 189 | `faceExtra3ScaleStepX` | `acc3size` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 190 | `faceExtra3ScaleStepY` | `acc3sizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 191 | `faceExtra3Rotation` | `acc3rot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 192 | `capeScaleStepX` | `capesize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 193 | `capeScaleStepY` | `capesizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 194 | `capeRotation` | `caperot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 195 | `tailScaleStepX` | `tailsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 196 | `tailScaleStepY` | `tailsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 197 | `tailRotation` | `tailrot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 198 | `wingPairOffsetX` | `wingxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 199 | `wingPairOffsetY` | `wingypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 200 | `wingPairScaleStepX` | `wingsize` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 201 | `wingPairScaleStepY` | `wingsizey` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 202 | `wingPairRotation` | `wingrot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 203 | `expressionPresetId` | `facepreset` | I; 1-40 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 204 | `hairHighlightFrame` | `highlights` | I; 0-5 (`MainTimeline`) | `1` | Ed, Est, Mini, Slot, UI | Imp, UI |
| 205 | `frontHairOffsetX` | `fronthairxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 206 | `frontHairOffsetY` | `fronthairypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 207 | `frontHairScaleStepX` | `fronthairxscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 208 | `frontHairScaleStepY` | `fronthairyscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 209 | `tuftOffsetX` | `ahogexpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 210 | `tuftOffsetY` | `ahogeypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 211 | `tuftScaleStepX` | `ahogexscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 212 | `tuftScaleStepY` | `ahogeyscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 213 | `frontHairAngleFrame` | `fronthairrot` | I; 1-30 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 214 | `looseHairRotation` | `backhairrot` | I; 1-13 (`MainTimeline`) | `0` / `1` | Ed, Est, Sanitizer, UI | Imp, UI |
| 215 | `tuftRotation` | `ahogerot` | I; 0-357 (`MainTimeline`) | `1` | Ed, Est, Sanitizer, UI | Imp, UI |
| 216 | `equippedPetShadowId` | `mypetshadowx` | I; 0-10 (`MainTimeline`) | `1` | Pet, UI | Imp, UI |
| 217 | `equippedPetDepthMode` | `mypetposx` | I; 1-2 (`MainTimeline`) | `1` | Est, Pet, UI | Imp, UI |
| 218 | `equippedPetOffsetX` | `mypetxposx` | I; -100-200 (`MainTimeline`) | `0` | Pet, UI | Imp, UI |
| 219 | `equippedPetOffsetY` | `mypetyposx` | I; -300-50 (`MainTimeline`) | `0` | Pet, UI | Imp, UI |
| 220 | `equippedPetScaleStepX` | `mypetxscalex` | I; 1-20 (`MainTimeline`) | `1` | Pet, UI | Imp, UI |
| 221 | `equippedPetScaleStepY` | `mypetyscalex` | I; 1-20 (`MainTimeline`) | `1` | Pet, UI | Imp, UI |
| 222 | `equippedPetRotation` | `mypetrotx` | I; 0-357 (`MainTimeline`) | `0` | Pet, UI | Imp, UI |
| 223 | `showHead` | `displayhead` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 224 | `showFace` | `displayface` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 225 | `showHair` | `displayhair` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 226 | `showBody` | `displaybody` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 227 | `showNearShoulder` | `displayshoulder` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 228 | `showNearHand` | `displayhand` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 229 | `showFarShoulder` | `displaybackshoulder` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 230 | `showFarHand` | `displaybackhand` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 231 | `showNearThigh` | `displaythigh` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 232 | `showNearFoot` | `displayfoot` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 233 | `showFarThigh` | `displaybackthigh` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 234 | `showFarFoot` | `displaybackfoot` | I; 1-2 (`custbox_10886`) | `1` | Ed, Est, UI | Imp, UI |
| 235 | `nameFontId` | `namefontx` | I; 1-20 (`MainTimeline`) | `1` | Chat, UI | Imp, UI |
| 236 | `chatFontId` | `chatfontx` | I; 1-20 (`MainTimeline`) | `1` | Chat, UI | Imp, UI |
| 237 | `bubbleId` | `bubblex` | I; 1-3 (`MainTimeline`) | `1` | Chat, UI | Imp, UI |
| 238 | `emoteId` | `emotex` | I; 1-12 (`MainTimeline`) | `1` | Chat, Ed, UI | Imp, UI |
| 239 | `chatStyleId` | `chatstylex` | I; 1-15 (`MainTimeline`) | `1` | Chat, UI | Imp, UI |
| 240 | `backgroundId` | `bgx` | I; NV (UI catalog other than the actor tree; effective unchecked ends) | `1` | Background | Background, Imp |
| 241 | `backgroundOffsetX` | `bgxposx` | I; -300-300 (`MainTimeline`) | `0` | Background, UI | Imp, UI |
| 242 | `backgroundOffsetY` | `bgyposx` | I; -200-200 (`MainTimeline`) | `0` | Background, UI | Imp, UI |
| 243 | `backgroundScaleStepX` | `bgxscalex` | I; 1-20 (`MainTimeline`) | `1` | Background, UI | Imp, UI |
| 244 | `backgroundScaleStepY` | `bgyscalex` | I; 1-20 (`MainTimeline`) | `1` | Background, UI | Imp, UI |
| 245 | `backgroundTintStep` | `bgtintx` | I; 0-20 (`MainTimeline`) | `0` | Background, UI | Imp, UI |
| 246 | `foregroundId` | `fgx` | I; NV (UI catalog other than the actor tree; effective unchecked ends) | `1` | Background, Map | Background, Imp |
| 247 | `foregroundTintStep` | `fgtintx` | I; 0-20 (`MainTimeline`) | `0` | Background, UI | Imp, UI |
| 248 | `looseHairOffsetX` | `backhairxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 249 | `looseHairOffsetY` | `backhairypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 250 | `looseHairScaleStepX` | `backhairxscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 251 | `looseHairScaleStepY` | `backhairyscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 252 | `ponytailOffsetX` | `ponytailxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 253 | `ponytailOffsetY` | `ponytailypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 254 | `ponytailScaleStepX` | `ponytailxscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 255 | `ponytailScaleStepY` | `ponytailyscale` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 256 | `ponytailRotation` | `ponytailrot` | I; 0-357 (`MainTimeline`) | `0` | Ed, Est, Sanitizer, UI | Imp, UI |
| 257 | `capeOffsetX` | `capexpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 258 | `capeOffsetY` | `capeypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 259 | `tailOffsetX` | `tailxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 260 | `tailOffsetY` | `tailypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 261 | `effect1OffsetX` | `specialxpos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 262 | `effect1OffsetY` | `specialypos` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 263 | `effect2Id` | `special2x` | I; 0-113 (E, `MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 264 | `effect2OffsetX` | `specialxpos2x` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 265 | `effect2OffsetY` | `specialypos2x` | I; -100-100 (`MainTimeline`) | `0` | Ed, Est, UI | Imp, UI |
| 266 | `effect2ScaleStepX` | `specialsizex2x` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 267 | `effect2ScaleStepY` | `specialsizey2x` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 268 | `effect2TintStep` | `specialtint2x` | I; 1-20 (`MainTimeline`) | `1` | Ed, Est, UI | Imp, UI |
| 269 | `effect1Rotation` | `specialrot` | I; 0-357 (`MainTimeline`) | `0` / `1` | Ed, Sanitizer, UI | Imp, UI |
| 270 | `effect2Rotation` | `specialrot2x` | I; 0-357 (`MainTimeline`) | `0` / `1` | Ed, Sanitizer, UI | Imp, UI |
| 271 | `nearPropOffsetX` | `propxpos1x` | I; -100-100 (`MainTimeline`) | `0` / `1` | Ed, Est, UI | Imp, UI |
| 272 | `nearPropOffsetY` | `propypos1x` | I; -100-100 (`MainTimeline`) | `0` / `1` | Ed, Est, UI | Imp, UI |
| 273 | `farPropOffsetX` | `propxpos2x` | I; -100-100 (`MainTimeline`) | `0` / `1` | Ed, Est, UI | Imp, UI |
| 274 | `farPropOffsetY` | `propypos2x` | I; -100-100 (`MainTimeline`) | `0` / `1` | Ed, Est, UI | Imp, UI |
| 275 | `shieldOffsetX` | `shieldxpos` | I; -100-100 (`MainTimeline`) | `0` / `1` | Ed, Est, UI | Imp, UI |
| 276 | `shieldOffsetY` | `shieldypos` | I; -100-100 (`MainTimeline`) | `0` / `1` | Ed, Est, UI | Imp, UI |
| 277 | `frontHairAnimation` | `fhairani` | I; 0-10 (`MainTimeline`) | `1` | Anim, Est, UI | Imp, UI |
| 278 | `backHairAnimation` | `bhairani` | I; 0-10 (`MainTimeline`) | `1` | Anim, Est, UI | Imp, UI |
| 279 | `skinRgb1` | `skincolor1x` | RGB | `0xFFEBD2` | Color, Ed, Est, Sanitizer, Slot | Color, Imp |
| 280 | `skinRgb2` | `skincolor2x` | RGB | `0x8A624F` | Color, Ed, Est | Color, Imp |
| 281 | `rearHairRgb1` | `rearhaircolor1x` | RGB | `0x0256C9` | Color, Ed, Est, Slot | Color, Imp |
| 282 | `rearHairRgb2` | `rearhaircolor2x` | RGB | `0x020202` | Color, Ed, Est, Slot | Color, Imp |
| 283 | `rearHairRgb3` | `rearhaircolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est, Slot | Color, Imp |
| 284 | `frontHairRgb1` | `fronthaircolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 285 | `frontHairRgb2` | `fronthaircolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 286 | `frontHairRgb3` | `fronthaircolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 287 | `looseHairRgb1` | `backhaircolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 288 | `looseHairRgb2` | `backhaircolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 289 | `looseHairRgb3` | `backhaircolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 290 | `ponytailRgb1` | `ponytailcolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 291 | `ponytailRgb2` | `ponytailcolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 292 | `ponytailRgb3` | `ponytailcolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 293 | `tuftRgb1` | `ahogecolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 294 | `tuftRgb2` | `ahogecolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 295 | `tuftRgb3` | `ahogecolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 296 | `hairAccessoryRgb` | `hairacccolorx` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 297 | `hairTipsRgb` | `hairtipscolorx` | RGB | `0x0256C9` | Color, Ed, Est, Slot | Color, Imp |
| 298 | `eye1Rgb1` | `eye1color1x` | RGB | `0x0256C9` | Color, Ed, Est, Slot | Color, Imp |
| 299 | `eye1Rgb2` | `eye1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 300 | `eye1Rgb3` | `eye1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 301 | `eye2Rgb1` | `eye2color1x` | RGB | `0x0256C9` | Color, Ed, Est, Slot | Color, Imp |
| 302 | `eye2Rgb2` | `eye2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 303 | `eye2Rgb3` | `eye2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 304 | `pupil1Rgb1` | `pupil1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 305 | `pupil1Rgb2` | `pupil1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 306 | `pupil2Rgb1` | `pupil2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 307 | `pupil2Rgb2` | `pupil2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 308 | `brow1Rgb1` | `eyebrows1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 309 | `brow1Rgb2` | `eyebrows1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 310 | `brow2Rgb1` | `eyebrows2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 311 | `brow2Rgb2` | `eyebrows2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 312 | `glassesRgb1` | `glassescolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 313 | `glassesRgb2` | `glassescolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 314 | `glassesRgb3` | `glassescolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 315 | `faceExtra1Rgb1` | `accessory1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 316 | `faceExtra1Rgb2` | `accessory1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 317 | `faceExtra1Rgb3` | `accessory1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 318 | `faceExtra2Rgb1` | `accessory2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 319 | `faceExtra2Rgb2` | `accessory2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 320 | `faceExtra2Rgb3` | `accessory2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 321 | `faceExtra3Rgb1` | `accessory3color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 322 | `faceExtra3Rgb2` | `accessory3color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 323 | `faceExtra3Rgb3` | `accessory3color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 324 | `blushRgb` | `blushcolorx` | RGB | `0xFFC2C2` | Color, Ed, Est | Color, Imp |
| 325 | `logoRgb` | `logocolorx` | RGB | `0xFFC2C2` | Color, Ed, Est | Color, Imp |
| 326 | `noseRgb1` | `nosecolor1x` | RGB | `0xFFC2C2` | Color, Ed, Est | Color, Imp |
| 327 | `noseRgb2` | `nosecolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 328 | `mouthRgb1` | `mouthcolor1x` | RGB | `0xFF8383` | Color, Ed, Est | Color, Imp |
| 329 | `mouthRgb2` | `mouthcolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 330 | `mouthRgb3` | `mouthcolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 331 | `hatRgb1` | `hatcolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 332 | `hatRgb2` | `hatcolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 333 | `hatRgb3` | `hatcolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 334 | `headExtra1Rgb1` | `other1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 335 | `headExtra1Rgb2` | `other1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 336 | `headExtra1Rgb3` | `other1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 337 | `headExtra2Rgb1` | `other2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 338 | `headExtra2Rgb2` | `other2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 339 | `headExtra2Rgb3` | `other2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 340 | `headExtra3Rgb1` | `other3color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 341 | `headExtra3Rgb2` | `other3color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 342 | `headExtra3Rgb3` | `other3color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 343 | `headExtra4Rgb1` | `other4color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 344 | `headExtra4Rgb2` | `other4color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 345 | `headExtra4Rgb3` | `other4color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 346 | `shirtRgb1` | `shirtcolor1x` | RGB | `0x0256C9` | Color, Ed, Est, Sanitizer | Color, Imp, Sanitizer |
| 347 | `shirtRgb2` | `shirtcolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 348 | `shirtRgb3` | `shirtcolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 349 | `jacketRgb1` | `shirtexcolor1x` | RGB | `0x0256C9` | Color, Ed, Est, Sanitizer | Color, Imp, Sanitizer |
| 350 | `jacketRgb2` | `shirtexcolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 351 | `jacketRgb3` | `shirtexcolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 352 | `nearShoulderRgb1` | `shoulder1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 353 | `nearShoulderRgb2` | `shoulder1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 354 | `nearShoulderRgb3` | `shoulder1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 355 | `farShoulderRgb1` | `shoulder2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 356 | `farShoulderRgb2` | `shoulder2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 357 | `farShoulderRgb3` | `shoulder2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 358 | `nearSleeveRgb1` | `sleeves1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 359 | `nearSleeveRgb2` | `sleeves1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 360 | `nearSleeveRgb3` | `sleeves1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 361 | `farSleeveRgb1` | `sleeves2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 362 | `farSleeveRgb2` | `sleeves2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 363 | `farSleeveRgb3` | `sleeves2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 364 | `nearPantsRgb1` | `pants1color1x` | RGB | `0x0256C9` | Color, Ed, Est, Sanitizer | Color, Imp, Sanitizer |
| 365 | `nearPantsRgb2` | `pants1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 366 | `nearPantsRgb3` | `pants1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 367 | `farPantsRgb1` | `pants2color1x` | RGB | `0x0256C9` | Color, Ed, Est, Sanitizer | Color, Imp, Sanitizer |
| 368 | `farPantsRgb2` | `pants2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 369 | `farPantsRgb3` | `pants2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 370 | `belt1Rgb1` | `belt1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 371 | `belt1Rgb2` | `belt1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 372 | `belt1Rgb3` | `belt1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 373 | `belt2Rgb1` | `belt2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 374 | `belt2Rgb2` | `belt2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 375 | `belt2Rgb3` | `belt2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 376 | `nearGloveRgb1` | `gloves1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 377 | `nearGloveRgb2` | `gloves1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 378 | `nearGloveRgb3` | `gloves1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 379 | `farGloveRgb1` | `gloves2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 380 | `farGloveRgb2` | `gloves2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 381 | `farGloveRgb3` | `gloves2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 382 | `nearShoeRgb1` | `shoes1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 383 | `nearShoeRgb2` | `shoes1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 384 | `nearShoeRgb3` | `shoes1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 385 | `farShoeRgb1` | `shoes2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 386 | `farShoeRgb2` | `shoes2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 387 | `farShoeRgb3` | `shoes2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 388 | `nearSockRgb1` | `socks1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 389 | `nearSockRgb2` | `socks1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 390 | `nearSockRgb3` | `socks1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 391 | `farSockRgb1` | `socks2color1x` | RGB | `0xFFAA80` | Color, Ed, Est | Color, Imp |
| 392 | `farSockRgb2` | `socks2color2x` | RGB | `0xFF93BC` | Color, Ed, Est | Color, Imp |
| 393 | `farSockRgb3` | `socks2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 394 | `capeRgb1` | `capecolor1x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 395 | `capeRgb2` | `capecolor2x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 396 | `capeRgb3` | `capecolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 397 | `scarf1Rgb1` | `scarf1color1x` | RGB | `0x9DFF95` | Color, Ed, Est | Color, Imp |
| 398 | `scarf1Rgb2` | `scarf1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 399 | `scarf1Rgb3` | `scarf1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 400 | `scarf2Rgb1` | `scarf2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 401 | `scarf2Rgb2` | `scarf2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 402 | `scarf2Rgb3` | `scarf2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 403 | `wing1Rgb1` | `wings1color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 404 | `wing1Rgb2` | `wings1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 405 | `wing1Rgb3` | `wings1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 406 | `wing2Rgb1` | `wings2color1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 407 | `wing2Rgb2` | `wings2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 408 | `wing2Rgb3` | `wings2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 409 | `tailRgb1` | `tailcolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 410 | `tailRgb2` | `tailcolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 411 | `tailRgb3` | `tailcolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 412 | `nearPropRgb1` | `weapon1color1x` | RGB | `0xF0B088` | Color, Ed, Est | Color, Imp |
| 413 | `nearPropRgb2` | `weapon1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 414 | `nearPropRgb3` | `weapon1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 415 | `farPropRgb1` | `weapon2color1x` | RGB | `0xFFFAB6` | Color, Ed, Est | Color, Imp |
| 416 | `farPropRgb2` | `weapon2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 417 | `farPropRgb3` | `weapon2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 418 | `shieldRgb1` | `shieldcolor1x` | RGB | `0x0256C9` | Color, Ed, Est | Color, Imp |
| 419 | `shieldRgb2` | `shieldcolor2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 420 | `shieldRgb3` | `shieldcolor3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 421 | `nearWristwearRgb1` | `wrist1color1x` | RGB | `0xFFBBDC` | Color, Ed, Est | Color, Imp |
| 422 | `nearWristwearRgb2` | `wrist1color2x` | RGB | `0xD4BDFF` | Color, Ed, Est | Color, Imp |
| 423 | `nearWristwearRgb3` | `wrist1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 424 | `farWristwearRgb1` | `wrist2color1x` | RGB | `0xBCBBFF` | Color, Ed, Est | Color, Imp |
| 425 | `farWristwearRgb2` | `wrist2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 426 | `farWristwearRgb3` | `wrist2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 427 | `nearKneeRgb1` | `knee1color1x` | RGB | `0xFFBBDC` | Color, Ed, Est | Color, Imp |
| 428 | `nearKneeRgb2` | `knee1color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 429 | `nearKneeRgb3` | `knee1color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 430 | `farKneeRgb1` | `knee2color1x` | RGB | `0xBCBBFF` | Color, Ed, Est | Color, Imp |
| 431 | `farKneeRgb2` | `knee2color2x` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 432 | `farKneeRgb3` | `knee2color3x` | RGB | `0x8AAEFF` | Color, Ed, Est | Color, Imp |
| 433 | `faceShadowRgb` | `faceshadowcolorx` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 434 | `bodyTintRgb` | `tintcolorx` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 435 | `effect1TintRgb` | `tintspecialcolorx` | RGB | `0x020202` | Color, Ed, Est | Color, Imp |
| 436 | `nameRgb` | `namecolorx` | RGB | `0xFFFFFF` | Chat, Color, UI | Color, Imp |
| 437 | `chatRgb` | `chatcolorx` | RGB | `0x020202` | Chat, Color, UI | Color, Imp |
| 438 | `bubbleRgb` | `bubblecolorx` | RGB | `0xFFFFFF` | Chat, Color, UI | Color, Imp |
| 439 | `bubbleSecondaryRgb` | `bubblecolor2x` | RGB | `0x020202` | Chat, Color, UI | Color, Imp |
| 440 | `backgroundTintRgb` | `bgtintcolorx` | RGB | `0x020202` | Color, Background | Color, Imp |
| 441 | `backgroundPrimaryRgb` | `bgcolor1x` | RGB | `0x020202` | Color, Background | Color, Imp |
| 442 | `backgroundSecondaryRgb` | `bgcolor2x` | RGB | `0x020202` | Color, Background | Color, Imp |
| 443 | `foregroundTintRgb` | `fgtintcolorx` | RGB | `0x020202` | Color, Background | Color, Imp |
| 444 | `effect2TintRgb` | `tintspecialcolor2x` | RGB | `0x020202` | Color, Ed, Est, Sanitizer | Color, Imp, Sanitizer |
