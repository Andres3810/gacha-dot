# Local character save format

**Logical contract verified by static inspection.** A save is not a dump of the [in-memory schema](character-state.schema.json). This specification covers ten active characters, their 90 reserves and auxiliary keys insofar as they affect an actor. It does not describe accounts, combat, mini games or independent inventories. String indices start at **0**; slot numbers start at **1**.

## Container and addresses

`MainTimeline.frame5` opens a local `SharedObject` called **`gachaclub_save`**, without explicit path or security option. `save1` is the reference in RAM; the following keys are properties of your `data` object. `MainTimeline.savex` writes the mark and strings of all slots, not just the selected one. It ends without explicit `flush` or write confirmation. **UNVERIFIED:** physical path, bytes/coding AMF used by the player, quotas, atomity, moment of persistence and rereading after completion of the process.

| `data` literal key | Written form | Correspondence with record |
|---|---|---|
| `firsttime` | 2 number in a normal save; it is not a format version. | Charging gate, not a member of the scheme. Different from the first position of `mainstring`. |
| `mainstring` | 475 tokens separated by `\|` vertical bar. | [0] = `firsttime` alive (first game control); [9] = `slot`, integer -> `slotId` from the editor. The address of each saved record is its own suffix, not [9]. The other tokens do not form the character's record. |
| `charstring1`, `charstring2`, `charstring3`, `charstring4`, `charstring5`, `charstring6`, `charstring7`, `charstring8`, `charstring9`, `charstring10` | A slot string, 445 tokens separated by `\|` if the texts do not contain the bar. | Each [i] -> `character.` + the member of the [common table of 445 positions](code-format.md#field-order). The original column + slot number identifies the live property: `hand1x` of the 2 slot is `hand1x2`. There is no `data` key per field. |
| `extranamestring` | 90 tags separated by `\|`, in order `extraname1` ... `extraname90`. | Independent metadata, no field of its own on the record. When an exchange is made, `character.displayName` is taken from the outgoing; **no** is regenerated from the code when loading. |
| `extraslotstring` | 90 **offline** codes in order `extraslot1` ... `extraslot90`, separated by `¦` (U+00A6); each code has internal `\|` (U+007C). | Each element is preserved as a string; when you activate it, use the [code importer](code-format.md#import), not the `charstringN` reader. Do not assign `slotId` 11-100. See loss when loading reserves. |
| `scenestring` | 403 tokens separated by `\|`. | Six groups of placement/dialogue of the actor, according to the table below; does not contain the 445 fields. |
| `extrascenestring` | 30 elements separated by `¦`: first `extrascenestring1` ... `extrascenestring15` (1163 tokens scene installers with `\|`); then `extrascenebg1` ... `extrascenebg15` (bottomers, not actor fields). | Each snapshot includes the six placement groups and six additional appearance groups. Not `extraslotstring`. |

### Scene indices belonging to the actor

For $s$ actor from 1 to 10, the index is $b+s-1$. `MainTimeline.savex` and `MainTimeline.frame5` write/read on the current scene. `MainTimeline.savescene` assembles the selected snapshot and then calls `savex`; `MainTimeline.loadscene` is the one who applies the snapshot, **no** reading its wrapper in `frame5`.

| $b$ | Original + suffix | Schema member | Load conversion | Where |
|---:|---|---|---|---|
| 23 | `scenechar` | `studio.actorPresence` | integer | Both scenes |
| 33 | `sceneflip` | `studio.studioFacing` | integer | Both |
| 43 | `scenechat` | `studio.chatText` | direct text | Both |
| 53 | `sceneheight` | `studio.studioZoomStep` | integer | Both |
| 63 | `xpos` | `studio.sceneX` | integer; loses fraction although RAM supports number | Both |
| 73 | `ypos` | `studio.sceneY` | Same | Both |
| 1063 | `pose` | `character.poseId` | integer | Snapshot only |
| 1073 | `headflip` | `character.headOrientationFrame` | integer | Snapshot only |
| 1083 | `hand1x` | `character.nearHandId` | integer | Snapshot only |
| 1093 | `hand2x` | `character.farHandId` | integer | Snapshot only |
| 1103 | `rotation` | `character.figureRotation` | integer | Snapshot only |
| 1113 | `shadow` | `character.shadowId` | integer | Snapshot only |

The snapshot does not copy `headlayer`. Loading it can change the pose and leave the head order intact. Neither the `runtime` context (including the previouss of the map and `legacyPetShadow`) nor `frameRequests` are written as groups in these keys.

## Loading the main record: missing and corrupt data

1. **Initialization.** `MainTimeline.frame5` assigns `slot=1`, `firsttime=1` and 445 allocation defaults in each slot: for each index of the [common table](code-format.md#field-order), the exact value is `default` of that member in the [schema](character-state.schema.json). For `studio`, presence/mirror/zoom starts in 1, empty chat, X/Y on their `x-defaultBySlot` lists. Each reservation is initialized with `Default` tag followed by its number and a 445 token code: same template body in the 90, with that name in [0]. **No** is equivalent to initializing the actor with defaults and exporting it.
2. **Gate.** Only if `data.firsttime` compares equal to 2 are the divisions and assignments attempted (non-strict comparison: also the `"2"` string). Absent or other value that does not match the same: strings are not interpreted, even if they exist. `resetdata_11407.yesbtz` uses the 1 mark to re-enter initialization. In the loading branch, [0] and [9] of `mainstring` are converted to integer, without validating that the slot is between 1 and 10. The external mark does not force the internal value to 2. If the internal is worth 1, `MainTimeline.onEnterFramexx` applies the presets per slot using `MainTimeline.updatepreset` in the title; [couples and distinction with defaults](character-state.md). `tutorialll_11338.closebtxx` changes the internal to 2 and saves when closing the first tutorial.
3. **Present string.** The reading divides by `|` without escape, trim, count, vocabulary filter or palette test. In the ten slots, for **each** [0-9] and [279-444] directly assigns the token; for [10-278] converts integer with 32 bits. Flags included: are not booleans. With normal RAM the RGB are `0x` chains + six hexadecimals; here it is not removed, added, checked or normalized the prefix or capitals. An unexpected RGB chain is preserved as it is. A text with `|` displaces everything that follows; the leftover indexes are ignored. There is no default filling of the scheme.
4. **Token present empty vs. missing index.** An empty token assigned directly gives empty string; an index out of the list gives `undefined` in non-type destinations, **no** the text `"undefined"`. In the entire positions both give 0; a non-numeric string too. The conversion truncates fractions to zero and wraps $2^{32}$ module with sign; it does not saturate at the limit of the control. Reconcatenating a `undefined` can convert it into literal text; it does not preserve the type. An entirely empty slot string still has [0] empty. These rules assume you got to that slot.
5. **Complete key absent with open gate.** Different from an absent token: the reader first assigns the property to a temporary `String` and calls its division. Absence/`null` leaves a null receiver: there is no proof of existence, substitute, local capture or guaranteed continuation. A non-null number can be coerced into text and produce a short list; it is not rejected by type. The keys are loaded sequentially: a previous key may also fail; there is no rollback. **UNVERIFIED:** diagnosis/end screen of AIR/Ruffle in front of a broken container. Do not invent a successful slot restoration.

### Reserve slots: write order and actual load order

`MainTimeline.frame5` only reads the two reserve strings and the backup wrapper when `tryreload=1` (started by `MainTimeline.frame1`). `MainTimeline.goreload` enters with 2: initializes, reads the main ones with the open mark, omits those blocks and resets the indicator at the end of the load branch. It does not merge previous reserve slots with initialized ones.

In **both** 90 strings, the writer travels the 90 suffixes in order. In the table, $j$ is token index (0 base); the destinations are **label suffixes and** code suffixes (1 base).

| Token $j$ | Destination during loading | Outcome at completion |
|---|---|---|
| 0-4, 7-58, 79-89 | $j+1$ | Preserved. |
| 5 | 7, no 6 | Overwritten with [6]; slot 6 remains initial. |
| 6 | 7 | Preserved. |
| 59-68 | 70-79, no 60-69 | Overwritten with [69-78]; 60-69 slots remain initial. |
| 69-78 | 70-79 | Conserved. |

Thus **79 of 90** pairs come from their saved position; **11** lose changes in a normal load. Re-save type the initial values of those 11 over the previous save. The **non-** displacement persists in either 7 or 70-79. Nor is it a failure of the writer or importer of the 445 positions. A truncated record does not win defaults except for the never-allocated destinations: the missing read indices give `undefined`. A `¦` within a code breaks the reserve wrapper, even if it does not break the isolated offline code.

`switchclone_11280.updatenames` presents two pages of 45. `switchclone_11280.startswap` uses the button number plus 45 on the second page. In exchange (option 1), first get the code and asset name, take the incoming code, **replaces** both reserve entries by outgoings and then import into the asset; there is no local reversal. In copy (2 option) only matters; 3/4/5 options select clothes/hair/colors. They pass `colchoice` and call the kernel directly, without the count or text filter of the offline button. The exchange itself does not write the `SharedObject`: that is the responsibility of `savex`. Saving the collection does not amount to decoding your codes.

## Post-load validation is separate from splitting

`MainTimeline.frame11` (entry to home) and `MainTimeline.changechar`, among other controls, call `MainTimeline.checkbadvalues` for **the selected slot**. `frame5` does not apply it in batch. `custbox_10886.closebtx` passes by character change and **healer before** save. For the actor, the observed rules are:

- [20] outside 1-3 -> **1**, not the nearest end. It does not fix [16] 603 pose. [444] only if compared equal to the **** `"undefined"` string -> `0x020202`; it is not a general repair of `undefined`, empty string, `0xundefined` or malformed RGB.
- If any rotation in [86, 87, 89, 111, 116, 121, 126, 131, 136, 141, 146, 151, 156, 161, 166, 171, 176, 181, 186, 191, 194, 197, 202, 214, 215, 256, 269, 270] compares 1, **the only destination placed in 0 is [111]** (`leyerot` / `eye1Rotation`). It doesn't put in 0 every rotation that fired the test. It is not a general angular normalization.
- If [279] belongs to the set A, for each of [346, 349, 364, 367] whose value belongs to A **or** B, only that RGB is replaced by `0x020202` and visual update is requested. Verbal comparison with prefix, box sensitive. Reproducible identification of both sets below. It is not the validation of 166 colors of the offline button, nor applies to all RGBs or all slots at once.

**Sets A and B:** number from 0 the 334 colors of the [ordered offline palette](code-format.md#palette) and put `0x` at the chosen value. A (`checkskin`, 54): 199, 224, 233, 236, 240, 241, 245, 246, 248, 251, 252, 254, 260, 261, 262, 263, 264, 265, 267, 272, 276, 277, 279, 283, 285, 286, 287, 288, 291, 292, 293, 294, 296, 297, 309, 310, 312, 313, 314, 315, 316, 317, 318, 319, 320, 322, 324, 325, 326, 327, 328, 329, 330, 331. B (`checkskin2`, 42): 54, 61, 62, 65, 69, 82, 87, 101, 102, 103, 111, 114, 122, 127, 129, 131, 143, 148, 153, 155, 161, 164, 167, 168, 176, 182, 185, 193, 194, 196, 203, 209, 210, 215, 217, 227, 238, 245, 252, 266, 285, **plus `0x352E2B`**, foreign to that palette.

## Interoperability recommendation, not legacy behavior

To migrate a valid save, read reserves by **the position in which they were written**. Keep all 90 pairs, separate metadata and raw integers until validation completes. Offer explicit emulation if the caller needs to reproduce the loss of 11 reserve slots or the sanitizer that runs on entering the editor. For incomplete data, report the key, slot and index. Do not replace the original save or manufacture a default character. Keep file import separate from scene selection, sanitization and the [map and code policy](code-format.md#compatibility).

## Local save test cases

**All cases are read-derived; all input data are synthetic.** Compare the status **at completion of** decoding unless otherwise indicated. The game wasn't played. In L52-L57, the other necessary pre-keys are assumed to be present and well formed; do not use a user save.

| Case | Construction and expected result |
|---|---|
| L52 - Derived from static inspection | Round-trip complete of the ten `charstringN`s. For each $s,i$, use `S{s}T{i}` text in [0-9], $1000s+i$ integer in [10-278] and in [279-444] `0x` plus $1000s+i$ in six hex large digits. Issue and reload with 2 mark: 444 slot bars and exactly 445 slot equalities, also [20], **before** of the sanitizer; do not create `legacyPetShadow`. Sentinels are codec, not UI options. |
| L53 - Derived from static inspection | With a missing mark and residual data, the slots are not read. With 2 brand and slot key absent, do not expect a default slot or full load. With key present containing only `A`, [0] = `A`, missing text/RGB (no type), missing integers -> 0. |
| L54 - derived from static inspection | Give each reserve the label `R{n}` and a distinct synthetic code named `C{n}`. Mark 6/7 and 59/60/69/70/79/80. After a normal reload, 6 and 60-69 have their **initial label and code**; 7, 59 and 70-90 retain their own. Check all 90 and reissue: only 11 pairs differ. The special reload skips all 90, not just those 11. |
| L55 - Derived from static inspection | Inject in RAM name `A` + U+007C + `B` and birthday `C`: the main reread name `A`, birthday `B`, age `C` and does not consume the last remaining token. Separately, include U+00A6 in the 1 reservation profile: your code is divided between the first two elements of the code list, without starting the tag list. |
| L56 - Derived from static inspection | In a slot fix [16]=603, [20]=9, [111]=42, [116]=1, [444]=text `undefined`; `0xFFDBEF` skin, `0x352E2B` shirt. Raw reading retains everything; when you clean that slot, you have 603, 1, 0, 1, `0x020202`, the same skin and `0x020202` shirt. A second slot not selected does not change for that pass. |
| L57 - Derived from static inspection | Actor 3: X = -7,75 and Y = 8,5 in RAM. Reloading the scene leaves -7 and 8. Save a snapshot with 52 pose and 2 command; switch to 53 pose and 3 order and load only that snapshot: 52 returns and 3 is preserved. An offline code does not contain X/Y or the scene dialog. |
