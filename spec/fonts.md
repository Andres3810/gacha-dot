# Fonts, roles and interchange format

**Scope.** Static inspection of SWF SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`. The [inventory by CharacterID](fonts-inventory.tsv) contains declared identifiers, names, counts and metrics for interoperability, not outlines, font files or screen text. A font definition, a field declaring that font and the string actually displayed at runtime are different kinds of evidence. Only the first two are established here. Roles are port-defined keys, not original game names.

## Complete inventory

The main timeline, where all dictionary definitions reside, was crossed.

| Tag | Count | Meaning |
|---|---:|---|
| `DefineFont3` | 32 | All SWF sources. 24 bring layout (ascent, descent, interline and advancements); 8 are subsets without layout. |
| `DefineFont`, `DefineFont2`, `DefineFont4`, `DefineFontInfo`, `DefineFontInfo2` | 0 of each | There are no sources of previous generations and no CFF data embedded. |
| `DefineFontName` | 32 | A readable name and copyright notice by source. The warning is not reproduced here. |
| `DefineFontAlignZones` | 32 | Alignment zones for smoothing of the player. They're not exported. |
| `CSMTextSettings` | 414 | Text smoothing adjustments. They are counted; they are not interpreted. |
| `DefineText` / `DefineText2` | 863 / 290 | 1.153 static texts: 1.151 declare exactly one source and 2 do not have a source record. |
| `DefineEditText` | 844 | They all declare the source by CharacterID, none by class, and they all ask for embedded outlines. |

[inventory](fonts-inventory.tsv) Columns: `glyphs` is the number of glyphs of the tag; `ascent`, `descent` and `leading` are in units of a square em of **20.480** (1.024 x 20) and are worth `-` without layout; `static_refs` counts static texts and `edit_refs` editable fields that declare the source; `export` is `ttf` or diagnosis; `unmapped` lists the tag codes that the file does not assign; `roles` is `-` or a comma-separated list.

The SWF separates two groups:

* **Twenty dialog and name sources, CharacterID 1-20.** Each one is linked to a `Font1` class... `Font20`; the `symbol` column gives the correspondence, which **no** follows the order of the CharacterID (for example, `Font1` is the ID 18 and `Font3` the 20). `MainTimeline` creates an instance of each class and `custpageupdate`, `updatestudiochat`, `updatestudiopetchat` and `updatenarrator` assigns to the name and dialogue formats the source of the `FontK` class when the selector is worth K. The fields [235] `nameFontId` y [236] `chatFontId` of the [character status](character-state.md) have that domain 1-20. Each of the twenty has at least one editable field that embeds it. Four of them (17, 18, 19 and 20) also declare interface texts.
* **Twelve sources only of interface and art, CharacterID from 4274.** Barlow Condensed Regular and SemiBold with 485 glyphs each, Barlow Condensed Bold with 62, Comfortaa Regular with 773 and eight subsets without layout, between 9 and 27 glyphs, which only cover the static signs that use them.

The ID 18 has **36.686 glyphs** and is the source of the text that the user introduces: it is declared by 221 editable fields and no static text.

## Fonts declared by each screen

Close each root of the [bundle](bundle-format.md) by active placements in some frame, as in [scene roots](scene-roots.md). The figures count achievable text definitions, not screen appearances. The height is that declared by the tag, in pixels to 1:1 (twips / 20). `ID: n` means n texts with that font.

| Root (bundle) | Static texts | Editable Fields |
|---|---|---|
| `ui.top_bar` 25541 | - | 20: 7 (25 px x 4, 26 px x 2, 15 px x 1): 18: 2 (18 px) |
| `ui.slots` 25837 | - | 18: 1 (15 px) |
| `ui.navigation` 25905 | 20: 1: 24513: 1 (29 px) | 20: 18 (23 px): 18: 15 (20-21 px) |
| `ui.customizer` 28001 | 20: 96: 24499: 52: 24513: 19: 24561: 6: 17: 4: 27947: 1 | 24499: 172: 18: 152: 20: 49: 24513: 3 |
| `ui.palette` 28343 | 24513: 11 (16 px x 9, 30 px x 2): 20: 2: 17: 1 | - |
| `ui.background_picker` 28303 | 24499: 11: 20: 3: 17: 1: 16: 1 | 20: 7 |
| `minigames.whack_hud` 30348 | 20: 1 (23 px) | 20: 1 (58 px): 15: 1 (55 px) |
| `minigames.dance_hud` 30258 | - | 24513: 2 (23 px) |
| `minigames.usagi_hud` 30482 | - | 20: 3 (29, 21 and 21 px) |
| `combat.party` 30901 | 24513: 1 (19 px): 24561: 1 (48 px) | 24513: 3 (52, 52 and 30 px) |
| `combat.enemy` 30877 | 24561: 1 (48 px) | - |
| `combat.hud` 30931 | 20: 1 (25 px): 24499: 1 (22 px) | 24499: 3 (25 px): 20: 1 (31 px) |
| `character.actor` 24343 | - | 18: 5 |
| `backgrounds.foreground` 25649 | 16: 1: 17: 1 | - |

`memory_match.board`, the other two backgrounds and other roots of `minigames` and `combat` do not reach any text. Counting once each definition reached by 26 roots of `ui`, static texts are distributed 231 / 74 / 69 between ID 20, 24499 and 24513, and editable fields 114 / 175 / 5, plus 180 of ID 18.

## Font roles in the port

A role is the answer to "what source to use for this type of label" when the consumer draws his own text. They are only assigned to the audited hash and only to sources with file.

| Role | CharacterID | Evidence of reading |
|---|---|---|
| `title` - Titles and HUD | **24513**: Barlow Condensed SemiBold | Two palette headers (30 px), the two HUD dance fields (23 px) and the three combat group fields (52, 52 and 30 px). 281 static texts and 92 fields in the SWF. |
| `label` - buttons and tags | **20**: Barlow Condensed Medium | The 18 navigation sign fields (23 px) and 96 static texts from the editing panel. It is the most stated source: 572 static and 269 fields. |
| `counter` - counters and numbers | **20**: Barlow Condensed Medium | The seven fields of the [top bar](ui-layout.md), which the plane identifies as gems, gold, level and experience (25-26 px and 15 px); a 58 px field of the HUD of Whack and the three of the HUD of Usagi. |
| `body` - body and lists | **24499**: Barlow Condensed Regular | 172 of the 376 editable fields of the editing panel, with 17 px as the most frequent height in the SWF, and three fields of the HUD combat (25 px). |

The three role files assign U+0020-U+007E and U+00A0-U+00FF complete: they cover English and Spanish. None of them bring pairs of kerneling in the tag.

Allocation limits:

* `label` and `counter` share source because the SWF also does. In combat, the camps of the group use `title`. A consumer with more than four styles should consult the screen table, not multiply roles.
* The ID 24561 (Barlow Condensed Bold) only has 62 glyphs, without the entire alphabet or accented vowels. It serves the 73 static texts that declare it; it does not receive a role.
* The ID 18 has no exported file (see below). There is no role for text introduced by the user: the consumer uses his native source for names and dialogues.
* The twenty dialogue sources are identified by `symbol`. Applying them to [235] and [236] is a different use of the four roles and this contract does not require it.

## What FFDec exports

FFDec 26.6.0 nightly 3758, `FontExporter`, no player or rasterized. The exporter offers **TrueType and WOFF**; it does not offer OpenType/CFF. In the previous probe he wrote 32 files in each format. The module only publishes TrueType.

* **Structure.** sfnt 1.0 with tables `OS/2`, `cmap`, `glyf`, `hdmx`, `head`, `hhea`, `hmtx`, `loca`, `maxp`, `name` and `post`; 1.024 units per em; a `cmap` Unicode subtable of 4 format, so only the basic plane is directed. There is no `kern` or `GPOS`: the kernel pairs that bring nine of the dialog sources (IDs 1, 2, 4, 5, 8, 9, 11, 16 and 19) do not pass to the file.
* **Codes.** Control codes (minors that U+0020) are never assigned, even if the tag has glyph for them. A spaceless font is added to U+0020 (IDs 4274 and 24493). Outside of that, 30 of the 31 files assign exactly the tag codes. The exception is the **ID 7**: the tag defines a contoured glyph for U+20AC and the file does not assign it. The index records it in `unmapped_codes`.
* **Advances.** In the exported 23 layout fonts, the advance of each code matches that of the tag with a maximum difference of 0,5 units, which is the rounding of 1/20.
* **Vertical metrics.** `hhea` does not reproduce the layout of the tag: the exporter recalculates it. For ID 20 the tag declares 22.038 / 5.610 / 1.781 over 20.480 and the 1.098 / -214 / 170 file over 1.024. The index retains the values of the tag in `layout` for those who need the authored interline.
* **Sums and dates.** Directory control sums and `head` setting do not follow the standard sfnt calculation. FreeType-based loaders ignore them; a strict validator can reject them. `head` bears the date of export: two runs on the same SWF differ on those dates and in their derived amounts, and nothing else. The `sha256` of the index describes the bytes of **that** export.
* **ID 18, no file.** A 4 format subtable saves its length and displacements in 16 bits, and the exporter writes one entry per code for each block covered. With 36.686 glyphs it doesn't fit. In the probe, the file declared a 26.784 bytes subtable occupied by 92.320; from U+E000 the scrolls turn around, so that the file assigns 6.435 codes that the tag does not define and 933 codes have a different advance. The module records the source with `cmap_overflow` and does not publish the file. Above 32.767 glyphs is not even attempted export.

## Index, validation and fallback behavior

The [bundle v1](bundle-format.md) declares `modules.fonts.index`; the [v1 index](fonts-manifest.schema.json) lists **all** definitions in `fonts`, whether they are filed or not.

| Field | Contract |
|---|---|
| `source_swf_sha256` | Hash of the original SWF; must match that of the bundle manifest. |
| `tag_counts` | The twelve types of the inventory table, even if they're zero. |
| `roles` | Role -> CharacterID from a source with file. Empty if the SWF is not the audited: roles are not inferred by name or similar. |
| `id`, `tag`, `symbol`, `name`, `bold`, `italic`, `glyph_count`, `layout` | Reading the tag. `symbol` and `layout` are null if they do not exist; `glyph_count` is null only when the tag does not display a table of glyphs. |
| `static_text_refs`, `edit_text_refs` | Definitions of text that declare the source, directly or by its linked class. |
| `file`, `format`, `sha256`, `units_per_em`, `codepoints`, `unmapped_codes` | Only with file. `file` is relative to the index and is exactly the decimal ID followed by `.ttf`. `codepoints` counts the codes that the file assigns to a glyph. |
| `diagnostic` | Only without file: `cmap_overflow`, `no_glyphs` (source declared without outlines) or `unsupported_tag` (`DefineFont` and `DefineFont4`, whose export is not attempted). |

* Before publishing, each file is reread: signature, directory, mandatory tables, `head`, horizontal metrics, `loca` coherence with `glyf` and complete path of the 4 format subtable. Coverage and progress are compared with the tables in the tag. A file that assigns non-tag codes or a separate **advance is** error and nothing is published; it is not a silent degradation. The same applies to a text declaring a non-existent source.
* The reader checks version, hash between documents, counting by tag type, ID uniqueness, path containment, hash of each file, its structure and that `codepoints` and `unmapped_codes` describe the present file. A role that points to a source without a file is an invalid index.
* No module, or no role: the consumer uses his native typography. A font is not replaced by a similar name, nor is it synthesized bold or italic to simulate an absent cut.
* No source file is part of this specification or the repository. Each file retains in its `name` table the copyright notice of the tag; this document does not evaluate licenses.

## Loading fonts in Godot 4.7.2

Local verification, outside of any project and without the editor's import step:

* `FontFile.load_dynamic_font` loaded **31 from 31** module files. `get_supported_chars` returned for each one exactly `codepoints`, i.e. the FreeType count matches that of the extractor validator.
* In headless mode, `render_glyph` produced coverage in the glyph cache of the 31 sources. With OpenGL Compatibility, one line per source was drawn and inspected; the three with role showed complete accented letters and Spanish opening signs.
* No `.import` or other file appeared next to the sources or in the working directory.
* The 32 WOFF and the discarded ID 18 file were also loaded in the previous probe. That a file does not charge that its codes are those of the tag: that's why the ID 18 is left out.

## Unverified behavior

* AIR parity of rasterisation, smoothing described by `CSMTextSettings` and alignment zones, baseline, interletting and running kerneling. No catch of the game was compared.
* Which string presents each editable field in execution and if the markup of a field changes the source from the declared one. The content of any text was not copied.
* A file usable for the ID 18 and cause the ID 7 to lose U+20AC.
* The advances of the eight sources without layout: the tag does not bring them and there is nothing to compare them with.
* The export of `DefineFont` and `DefineFont4`, which this SWF does not contain. `DefineFont2` was only tested with a synthetic source.
* The actual use of the twenty on-screen dialog sources: the mapping by reading was credited, not the drawing.
