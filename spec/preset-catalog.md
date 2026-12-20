# Optional Club Presets catalog (28001)

If present, `modules.presets.catalog` points to `presets/catalog.json`, relative to the manifest. The [v1 document](preset-catalog.schema.json) contains exactly `schema_version: 1`, `source_swf_sha256` (matching the manifest) and `clubs`. It does not replace `modules.presets.index`. A bundle without a catalog remains valid; do not guess its path. A declared but invalid catalog is not the same as an absent one.

Each club has `id`, `entries` and optionally `name`. IDs are consecutive from 1, in order. `name` is the SWF identity name read by ID: it is not a translation or reconstructed text of an icon. Tickets are ordered by `pick`, consecutive from 1 **within the** club. Each entry has exactly two fields:

| Input | Meaning |
|---|---|
| `{pick, code}` | Apply according to the chosen copy and color masks. In the **40** club, show the record first: only your confirmation applies **that same** code. Close doesn't apply anything. |
| `{pick, status: "randomizer"}` | Open the randomized; do not apply a code of that position. |
| `{pick, status: "NO VERIFICADO"}` | Keep the box and its number, without application or substitute. |

`code` is the [offline formatting](code-format.md), not the save format: 445 tokens, 10 texts without field/session delimiters, 269 integers int32 decimal canonical, 166 RGB six hexadecimal **without** `0x`. The character's name is the 0 token, not `club.name`. literally keep the code, including [20], box and RGB zeros. Do not simulate a paste or correct a faulty code secretly.

**Audited static navigation.** In the templates section of 28001 there are 40 families: the first presents eight pages of ten and the next one a page of ten. `pick = slot + 10 * (page - 1)`. The arrows advance/retrace between pages and clubs, in ring; back from the front page enters the last page of the previous club. The direct selector opens the chosen club on its 1 page. Navigate does not apply a code or change the character's club. The first box of the 1 club opens the randomizer. All ten of the 40 club have pre-deposit, **without** selection subvariates. In the 1 club, pick 67, a RGB token has an initial space: the strict catalog retains the position as unavailable. This does not state that AIR disables the box. The unattainable constants on these pages are not additional entries, not even the eleventh internal registration of the 40 club.

**How the names were credited.** Each of the 40 frames in the club indicator contains one form; the club selector reuses the same 40 shapes. They are not interpreted as text or translated by visual similarity. The label comes from the textual identity table using the same ID 1-40, contrasted by index with SWF operands. When there is no such evidence, skip `name`, do not publish an invented string. Reference tests are static, not an interface execution in AIR.

**Presentation HD of the viewer.** `26532` selects clubs; the ten `28001` character receivers overlap with the `allpresets` (`26423`) film. Each `code` is applied in a private portrait session. The equipped session only changes by clicking and, in the 40 club, after confirming. The foil is preserved for the two states without code and as backup. Baking does not write images or change the catalog contract.

## Initial objects

`modules.presets.objects` is independent of `catalog`. The [document v1](preset-objects.schema.json) contains only `schema_version: 1`, `source_swf_sha256` identical to the manifest and `objects`. Your array contains **30 records in target order**: `objects[0]` initializes the 1 slot; `objects[29]`, the 30. There is no `slot` key, page index or model deduction from position.

| Accurate registration key | Type and meaning |
|---|---|
| `modelo` | Integer 1-386; model selector, not slot. |
| `color 1`, `color 2`, `color 3`, `color 4` | Four `0x` independent strings + six hexadecimal digits. Store box and zeros. |
| `intensidad del tinte` | Enter 0-20 in steps of 5 %, not the percentage shown. |
| `RGB del tinte` | Fifth RGB string of the same format. Store even with zero intensity. |
| `desplazamiento Y` | Integer -200...200; vertical setting, not absolute position in Studio. |
| `contorno` | Enter 1 (visible) or 2 (hidden), not boolean. |
| `sombra` | Integer 0-10; 0 disables shadow. |

**Provenance.** `MainTimeline.frame5` distinguished the 300 literal initialization assignments from the 300 subsequent `objectstring` readings, conditioned to a saved game. Extraction solves the class and its method in the ABC, stops at the first control deviation and reads only direct scripts about the instance. The suffix of the destination fixes the slot; the position of the literal in the pool or method does not fix it. The ten fields also coincide with those moved by the copy of objects. It does not include transformations, scene position or color caches, nor does it reconstruct palettes by the appearance of the PNG.

The index is not a profile or a saved migration. The absence of the reference is valid; if the file is present and missing, the hashes do not match, a field is missing or there is an invalid value, report the error without providing partial records or estimated values. Static audit of the identified APK, not proof of execution in AIR. Do not distribute the index or private inputs.
