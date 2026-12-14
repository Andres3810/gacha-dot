# The 90 reserve character slots

**Scope.** Static inspection of the local arm64-v8a APK, entry `assets/gacha_club.swf`, SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`. Placements, initial assignments and control branches were inspected as data without running the movie. Frame, page and slot numbers start at 1; code field indices start at 0. This is not a runtime trace.

## What the 612a bundle already provides

* `ui.timelines.tool_strip` -> `trees/25576.json` (access bar); `ui.timelines.slot_exchange` -> `trees/28161.json` (full panel).`ui.timelines.slots` -> `trees/25837.json` is the **ten main** bar, also included within the panel. There is no tree per reservation or one per page.
* 28161 closure includes 72 timelines and 144 distinct leaves: 121 images declared by `ui.leaf_assets` and 23 text definitions resolved by `texts/index.json` (20 static and 3 dynamic). The two sounds are solved in `audio/index.json`. No need for new PNGs, trees, icons, audios or interface texts.
* `presets/initial_slots.json` contains ten local records of majors, not reserves. In the initializations of 90 APK reserve slots, only the first field of the code changes, but **none** has the other 444 fields identical to an initial record or a club catalog code. The name of the static field of a cell is not a template. This difference justifies the only new index, described at the end.

## Opening the panel, geometry and hit targets

Logical stage **900 x 500**, without multiplying coordinates by the scale of the PNG. From the main 11 frame, `adjustx` (25576) listens to the initial **press**, not release, of `slotsbt` (4277). Its local center is (0,05; -144,55); in the Home bar placement (514; 252,95), it remains in (514,05; 108,4). When the first zoom step is selected, the actor is placed in (107; 425), with vertical scale 1,1 and horizontal sign according to the flip, and the navigation, selectors and accessories of the Home/editor are hidden. The main actor remains the big preview; the grid does not create actors.

`clonego`, `gacha_club_fla.switchclone_11280` class, CharacterID **28161**, is at the 2069 depth of the main 11-15 frames. Its origin is **(1050,65; 394)**, without scale or rotation. The local 1 frame is stationary, has the 28118 text outside the useful area and does not contain controls. The local **2** frame mounts the panel. The following coordinates are local **to 28161**; add the source to get positions on screen.

| Instance or group | ID | Centre/local origin (X; Y) and function |
|---|---:|---|
| No name | 28119 / 28120 / 28157 | Panel plate, pagination plate and left selector frame, placed in (0; 0). It's not the targets. |
| `closebt` | 24590 | (-201,8; -356,45), 1,3081 scale. It contains the 24587 and `24589 -> 24588` chart as a pulsation surface. |
| `pagexx` | 28121 | (-347,8; 30,75), scale 1,2759. Page indicator; not listening to pulsations. |
| `selectx` / `copycol` / `textmode` | 28132 / 28142 / 28156 | (-598,15; 48,2), (-370,2; 48,45), (-839,1; -359,65). They present mode, color policy and instructions. Do not confuse with `charbar.selectx`. |
| `charbar` | 25837 | (-789,65; -111,35), 1,06744 scale. Two columns by five rows of principals, by rows. |
| `extraslot1` ... `extraslot45` | 28160 | Five columns by nine rows, **by** columns. Each instance reuses the same background, name field and target. |
| `swapbt`, `copybt`, `copyclothesbt`, `copyhairbt`, `copycolorsbt` | 4277 | Y=49,9; X=-790,45 / -686,2 / -581,55 / -477,3 / -371,75. Scales X/Y -2,85883 / 1,72028. |
| `pagebt` | 4277 | (-236,95; 49,9), scales 4,29338 / 1,72028. **A single** target alternates the two pages. |

**Reserve grid.** X = -646,20; -537,35; -428,85; -320,25; -211,75. Y = -301,75; -265,15; -228,60; -191,55; -154,95; -117,90; -80,80; -44,20; -7,60. For column and row starting at zero, the visible index is `1 + 9 * column + row`; the target is the most visible `45 * (page - 1)`. So, the top left corner represents 1 or 46; the bottom right, 45 or 90. A cell does not have a global number drawn by the SWF.

The 28160 cell has three depths: 28158 background (106,4 x 33,6); `namex` 28159 in (-50; -13); `bt` 4277 in (0,1; 0), with 2,99681 / 0,97223 scales. The latter contains the form 4276 (local box from -18; -18, size 36,05 x 36,05). Its transformed area measures approximately **108,04 x 35,05**: do not use the name length as a sensitive area. Each 45 `bt` acts with initial pulsation. There is no standalone target for erasing, renaming, confirming or dragging on this panel.

**Main.** Inside `charbar`, `charslot1..10` (25833) uses X-19,45 / 45,35 and Y-162,9; -101,4; -39,9; 21,6; 82,1 (0,83586 scale). The actual `slotbt1..10` (24589) targets use X-19,75 / 45,4 and Y-163,15; -101,9; -40,75; 20,5; 82,55, with 1,50867 / 1,40945 scales over 24588. `charbar.selectx` (25836) displays the frame of the selected main, 1-10; the 11 is empty. Pressing a principal changes recipient and refreshes actor and portraits; **does not write in any** reserve slots.

## Text and portraits

* `extraslotN.namex` receives the saved name **separately** for the global index, as simple text. DefineEditText 28159: read-only, left-only, 17 px, no automatic jump, `#B1B3E9` color, local box (-2; -2) to (101; 24,75). `pagexx` is 28121: 20 source to 20 px, centered, `#B2B4DB` color; receives a current page indicator over two. Do not replace the cell with the first template name after an exchange.
* Titles and help come from 28156 frames, 28143/28144 text pairs, 28145/28146, 28150/28151, 28152/28153 and 28154/28155. Copy modes include the 28149 decorative clip (34 frames). 28132 mode indicator, 1-5 frames; 28142 color indicator, 1-3 frames. Solve static text from the index; do not write movie labels in code or documentation.
* Only the top ten have portraits on this screen. 25833 groups 25682 plate, `char` (25831, 14 frames, selected by `icon`) and `namex` (25832, 15 px, centered, `#8991C2` color). It is not a complete miniature of equipped clothing: `head` is dyed with the leather base, `c1/c2/c5` with the three colors of back hair, `c3` with tips, and `eye1/eye2` with the first color of the corresponding eye. 45 **cells do not have**, portrait or icon selector.
* Both name fields declare source **18**. The font index 612a identifies it but does not have TTF exported (`cmap_overflow`); use explicit fallback for names in a viewer, without claiming typographic parity. The 20 and 24513 fonts of static text do have file. Do not interpret the saved name as HTML or play the initial content of the field as character data.

## State and operations observed in the APK

When entering the 2 frame: **page 1, exchange (1 mode), enabled colors (1 policy)**; the main active is retained. Change page only alternates 1 <-> 2 and refreshes the 45 names and counter. Choosing a mode does not operate on data or change page. Pressing a reservation immediately executes the operation and refreshes **names and portraits without leaving**, changing the main one, moving on page or advancing the selection. There's no second touch of acceptance.

| Mode in film | Reservation after operation | Main after operation (code inclusive indices) |
|---|---|---|
| 1: Exchange | Get **all** the offline code and the name of the previous principal, captured before you import anything. | Imports the previous reservation as well as in 2 mode, including color policy. |
| 2: Character Copy | Intact. | It matters 0-278; also 279-444 if the policy is 1 or 3. With 2 policy it retains all its colors. |
| 3: Copy of clothing | Intact. | 43-66 and 192-201; only with 1 policy adds 346-411. |
| 4: Hair copy | Intact. | 22-26 and 204-215; only with 1 policy adds 281-297. |
| 5: Colours only | Intact. | 281-444 with 1 or 3 policy: expressly excludes **279-280 (skin)** and never copies full names, models or settings. |

Color policy and **mode are not the same variable**. Press `copycolorsbt` in status **1 -> 2** retains the chosen mode; **2 -> 3** selects 5 mode; **3 -> 1** selects 1 mode. The four ordinary mode buttons change mode and instructions but **no** restart the policy. If you choose clothes or hair while the policy is still in 3, models and settings are applied, **not** their colors. Exchange with deactivated colours is not a symmetrical swap either: the deposit is complete; the asset retains its previous colors. There is no address selection: copies always travel from reservation to principal.

There is another asymmetry in the film even with all the colors enabled: to **export**, the field 20 is taken from the order of head of the asset; to **import** a full code is intended for `petshadow`, not that order. The rest of the 445 fields of the entire path have destinations consistent with export (the colors return to the internal format with prefix). The pasted text palette filter is a conditional branch separated from the transfer of pre-existing reserves. These observations are not data loss requirements for the port.

**Close.** `closebt` returns to the local 1 frame, resets the full import selector and refreshes the main and visible controls. If there was an active editing page (`custpage >= 1`), it retrieves the editor's layout; if not, it recovers Home. The closure also updates an ad counter: it does not involve an operation on the character or a necessary network call for the screen. Neither change page nor close reverse exchanges. A new access does restart mode, policy and page.

**Audio.** With enabled effects (`mutesfx = 1` in the film), opening, mode choice, color button, main selection and backup press use `clickxx`, CharacterID **80**, `ui_click` role. Close uses `clickclose`, **29**, `ui_close`. `pagebt` does not play sound. There is no music of your own, no dedicated sound of success or error of reservation. Do not duplicate the click on the back soda.

## Intentional differences in the port (Strict contract)

* **Reversible exchange.** The port permutates the full **445 fields**, including the head order in **20**, between the main active and the indicated reserve. The **color policy does not filter the** exchange, even in 2 status. Two consecutive exchanges of the same couple, without intermediate editions, restore both characters. Do not use the asymmetric importer of the film to implement it.
* **Copy is not exchange.** In copies, the reservation remains intact and the range of fields and color policy is documented for each mode. Color-only mode doesn't touch both skins. The Strint exception for exchange does not convert partial copies into copies of 445 fields or force the head order to be discarded.
* **Last reserve slot.** The port intentionally highlights the last reservation used, identifying it by its global ordinal and not by the visible button reused on both pages. It is a viewer help, not a 28160 selection frame or a APK confirmation step; do not confuse it with the brand of the main asset. It doesn't alter the character code.
* **Without doubling reserves when reloading.** Persistence of the port retains the 90 independent destinations and should not reproduce the aliases of the save reader of the film described below.

## Templates, migration and persistence limits

New-game initialization writes two series of literals with suffixes 1-90: `extranameN` and `extraslotN`. For all 90 slots the name matches field 0 of the initial code, and fields 1-444 match across slots. This is a property of the **factory defaults**, not a constraint on edited data. The movie saves `extranamestring` (90 names joined by `|`) and `extraslotstring` (90 codes joined by `¦`, U+00A6) in destination order. Fields within each code use `|`.

Your reader divides the two series but **no** is its exact inverse. In both, type the 6 entry into the 7 destination and then overwrite it with the 7. Similarly, type the 60-69 entries in the 70-79 destinations and then overwrite them with the 70-79 entries. As a result, **6 and 60-69 do not recover their** saved value along this path; the other 79 destinations end with their correct input (ordinal 1 base). There are no missing eleven templates in the initializer or index. This recharge anomaly should not be imitated in a Strict save. The ten local records of principals have another color format. The general persistence and its writing moments are not an additional confirmation of the modal.

**Optional contract v1.** In `bundle.json`, `modules.extra_slots.index` is worth `extra_slots/index.json`. The [Draft 2020-12 schema](extra-slots.schema.json) limits the document to these four fields:

| Field | Contract |
|---|---|
| `schema_version` | Whole 1. |
| `source_swf_sha256` | The SHA-256 of the manifest and the audited input. |
| `names` | 90 different factory names, not empty, in order of destination, without the two separators. |
| `template_tail` | **1-444** fields joined by `|`, without initial separator: 9 texts, 269 decimal integers int32 and 166 RGB six digit hexadecimal **without** `0x`. Preserve box and initial zeros of color. |

To initialize or migrate an unreserved session, validate the entire index and then, for each `i = 0..89` array index, create `names[i]` name and `names[i] + "|" + template_tail` code as separate records for the `i+1` reserve. This reconstructs **exactly** the initial 90 codes; it does not invent an eleven character or an empty string. Do not regenerate reserve slots from a session that already preserves them, or correct a truncated session by quietly mixing defaults and user data. The v1 bundles without the module are still valid, but do not advertise authentic templates: do not guess a route, do not replace them with main ones and do not modify the profile to obtain them. An advertised and invalid index does not amount to missing module.

The private index is **initial data**, not a saved with 90 animated actors, nor a catalog of presets, nor an export of the film code. The extractor uses the literal destinations before the first loading fork, checks the 180 assignments and rejects omissions, duplicates or differences in the queue. The format is not intended to cover another compilation. No network, ads, binary serialization of AIR, identical rendering of the 18 source or running of the Android application were validated.

**Verification of candidate 612c to 2 x .** Files (including manifest) were left from 17.407 and **17.408** remained. The **17.406** previous resources other than the manifest retained its SHA-256; it was found that its files and manifests are physically independent between the two folders. The origin kept all his tracks. By removing from the new manifest the only added statement is literally recovered the 7.940 bytes of the previous one; the new occupies 7.989. The only new file, the 2.976 bytes index, has SHA-256 `fb69542b61205a557b0789364ce5ef0f1550148ad9c63acf47d31cb07eabc6de`. Another reading of the APK reproduced it byte a byte and the reconstructed 90 codes coincided with its literal 90. No profile was promoted.
