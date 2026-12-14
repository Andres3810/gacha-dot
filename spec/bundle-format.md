# Bundle v1: one directory, one source

The entry point is `bundle.json` ([Draft 2020-12 schema](bundle.schema.json)). The manifest lists only installed modules. A missing module is not an error. The manifest contains no embedded bitmaps, scripts, machine paths, user keys or game files. **The generated bundle contains local artwork and must not be distributed.**

| Field | Contract |
|---|---|
| `schema_version` | Whole 1. Other versions require another reader. |
| `source_swf_sha256` | SHA-256 of the SWF input bytes, not of the ZIP or decompressed film. 64 hexadecimal minuscule. |
| `scale` | 1, 2 o 4. It applies only to vector raster, not to native arrays, offsets or bitmaps. |
| `modules` | Map not empty. Each visual module declares `timelines` (rol -> JSON path) and `leaf_assets` (leaf index route). `memory_match` further requires `clip_map`. `audio`, `fonts`, `texts`, `arcade_messages`, `combat_data`, `gacha_data`, `units_data` and `presets` are optional and declare `index`; only `presets` supports also `catalog` and `objects`, both optional. |

Example of **synthetic** manifest, without game files:

```json
{
  "schema_version": 1,
  "source_swf_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "scale": 2,
  "modules": {
    "character": {"timelines": {"actor": "trees/3.json"}, "leaf_assets": "leaf-assets.json"}
  }
}
```

### What the reader loads

The extractor continues to produce PNG. In a copy prepared for the viewer from 7a.1b, the historical key `png` also supports a relative path `.webp`; neither scale nor geometry changes. To keep masks thin and colours under alpha zero, check the dimensions and decoded RGBA bytes of each leaf. Previous readers may require the original PNG copy.

| Module | `timelines` roles in exporter v1 |
|---|---|
| `character` | `actor` |
| `backgrounds` | `base`, `backdrop`, `foreground` |
| `ui` | Historical selection: `top_bar`, `slots`, `navigation`, `customizer`, `background_picker`, `palette`. Optional extensions: see below. |
| `memory_match` | `board`; `clips` map for back/front and path to face selector |
| `minigames` | `dance_stage`, `left_dancer`, `right_dancer`, `left_panel`, `right_panel`, `cue`, `dance_hud`, `whack_hud`, `whack_hole`, `usagi_back`, `usagi_ground`, `usagi_front`, `usagi_target`, `usagi_hud` |
| `combat` | `arena`, `enemy`, `party`, `hud` |
| `combat_data` | `index` only: `combat_data/index.json`. [Rows for the bridge and auxiliary boards of Tower, enemies, booty and sands](combat-data.md). It does not depend on the visual modules. |
| `combat_ui` | Optional [Plan of Combat](combat-ui.md) Delta: 45 timelines and twelve direct leaf roots. The four historical roles of `combat` remain unchanged. |
| `combat_secret` | `illustration` 29255 and its closure, including the decision of 29254:291. Optional, independent of the four 32 modes. |
| `arcade_menu` | Optional: `backdrop` 28917, `cards` 29752, `bits` 29755, `heading` 29758, `exchange` 29786 and `memory_stage` 30524. [Registration and selectors](scene-roots.md#arcade-and-combat). |
| `arcade_play` | Optional: [record and consignments](minigames-ui.md) complementary roots, plus the overall `click` 24492 effect. It does not replace `minigames`, `memory_match`, `arcade_menu`, `texts` or `fonts`. |
| `arcade_messages` | Optional, only `index`: [six input messages and one hundred messages per selector](arcade-messages.schema.json) in the identified SWF, two empty series for an unknown source. They are not texts from the visual dictionary or code. |
| `screens` | Optional. Title and Options independent roots and a direct leaf for the logo; [placements, roles and reproduction](ui-layout.md#title-siblings-on-frame-main-6). It does not change `ui`, `backgrounds` or tree format. |
| `studio` | Optional. Sixteen roots of the [Studio floor plan](studio-ui.md), including pet wrappers and object. It does not declare a composite scenario, ten copies of the actor or a stage saver. |
| `gacha` | Optional: 15 timelines of the [selector, invocation and results](gacha-ui.md) and two `leaf_roots` (`retry_plate`, `pull_plate`). No balance, no lists of units. |
| `gacha_data` | Optional: `index` only, with `gacha_data/index.json` route. [Scheme of banners, offers, sections and pools](gacha-data.schema.json). It does not contain code or means; it is only generated for the audited SWF. |
| `units` | Optional: ten timelines and direct leaf `pet_plate`. [Roles, frames, records and controls](units-ui.md). |
| `units_data` | Optional: `index` only, `units_data/index.json` route. [Initial collection scheme, equipment, XP and costs](units-data.schema.json). Do not repeat `combat_data` tiles. |
| `audio` | No timelines: `index` points to the [audio index](audio-manifest.schema.json), usually `audio/index.json`. |
| `fonts` | No timelines: `index` points to the [source index](fonts-manifest.schema.json), usually `fonts/index.json`. |
| `texts` | No timelines: `index` points to the [inventory of texts](texts.md), usually `texts/index.json`. It does not change the leaf index. |
| `presets` | No timelines: `index` is `presets/initial_slots.json` ([ten first-game slots](initial-slots.schema.json)); `catalog` points to [Club Presets catalog](preset-catalog.md) and `objects` to [30 Initial objects](preset-catalog.md#initial-objects). They don't depend on each other. |

Optional **UI (6.8a):** in Home, `home_beats`, `news_banner`, `gift_button`, `tool_strip`, `free_gems`; in editing, `editor_slot`, `slot_exchange`, `restore_ui`, `release_input`, `code_panel`; windows and transitions: `gift_panel`, `news_panel`, `home_profile`, `player_profile`, `ad_panel`, `ad_wait`, `tutorial`, `music_transition`, `rating`, `loading`. The absence of any or all of these roles is valid in v1. Skip only that decoration/window or maintain native control: **no** invent routes or discard the rest of the module. The schema keeps valid role names open and checks the path of each role, new, historical or unknown. A present role with a broken reference is not an optional absence.

Each visual role points to **a v2 tree unchanged** ([semantics](layer-tree-v2.md), [schema](layer-tree.schema.v2.json)): `rootSymbolId` is the actual ID of the sprite and `timelines` is its closure by active placements in some frame, even hidden. The siblings on a screen do not become fictitious children. The consumer takes the roots of the manifesto, does not deduce them from the name of the archives. See [IDs, classes, layers and boxes](scene-roots.md) and [stage plane](ui-layout.md).

If the placed root is already a leaf, the module can name it in `leaf_roots` (rol -> CharacterID positive in `assets`), without manufacturing a timeline. `minigames` uses `whack_usagi_backplate` for the common plate of both screens. It is included in the same leaf closure requested.

Modules can share the [v1 leaf index](leaf-assets.schema.json): a new export writes **a single index** with the binding of selected closures. A visual magnification can declare another index of the same version to not modify the previous one. Two roots reaching the same ID share the PNG. The used bitmaps *inside* of the filler in a form are inputs of the rasterizer, not PNG independent unless they are also placed as leaves. `unsupported` retains the tag of the leaves that are not drawn (e.g. text); do not replace them with empty PNG. The package is not a screenshot atlas.

For Memory Match the neighboring names `leaf-assets.json`, `timelines-v2.json` and `memory-match-map.json` are retained. The map uses the [viewer](../README.md) composite contract: `swfSha256`, `timelines`, `clips.back` and `clips.front`, not a fictitious face map -> PNG. The card and its selector are already inside the Tableau closing. In the other modules, the physical frame number is consulted directly in v2.

### Portable paths and validation

1. Resolve from the `bundle.json` directory, even if you changed drive or device. The manifest routes use ASCII segments in lower case, `/` and `.json` extension; they are not URL. Do not allow schemas, units, inverted bars, empty segments, `.` or `..`. The generated names also do not use device reserved names. When opening an external package, reject links that leave the directory.
2. Validate the manifest and each document with your own contract. Check that your hashes match and the density of the index matches `scale` (absence of density in v1 means 1). The manifest scheme does not verify disk content or authenticity. Each referenced file must exist before giving the bundle for imported.
3. `png` routes remain relative **to the** index, and `timelines` from the composite map is a neighboring file under its original contract. This exporter places both documents at the root of the bundle: the two bases coincide without modifying the schemes. The expected size in textels is the ceiling of each local dimension by effective density. Do not zoom twice.
4. A `audio`-only bundle does not need trees, PNG or leaf index. Its files are related to the directory of the audio index; `scale` does not intervene. The above v1 visual bundles remain valid **without** migration or empty module. See [formats, roles, diagnoses and politics of silence](audio.md).
5. `fonts` follows the same form: a folder of its own, a [index](fonts-manifest.schema.json) and files related to that index, without `scale`. Missing the module, or missing a role within it, does not invalidate the bundle: the consumer draws his text with his native typography. A previous **bundle without** `fonts` is read the same as before. See [inventory, roles, export limits and diagnostics](fonts.md).

### Adding a standalone module to an existing bundle

`audio`, `fonts`, `texts`, `arcade_messages`, `combat_data`, `gacha_data`, `units_data` and `presets` do not share files with visual modules: each writes only their folder and their manifest input. Therefore, they can be added to a previously published bundle without redoing the trees or PNGs, with these conditions:

* The SWF input must have exactly the `source_swf_sha256` of the manifest. With another hash nothing is added.
* The module cannot be already declared and a folder with its name can not exist except when completing `presets`. If missing `catalog` u `objects`, validate **all** the indices already announced against SWFwithout rewriting them. Only the missing indexes and their references are published. A new route already occupied, an inconsistent previous index or a complete module prevent publication.
* The module is exported and validated in a neighbouring temporary directory. Then you move your folder and replace `bundle.json` with a copy with the entry added. No other file in the bundle is opened for writing; `schema_version`, `scale` and previous entries do not change.
* The extension of historical visual modules is still not supported. `screens`, `arcade_menu`, `arcade_play`, `combat_ui`, `combat_secret`, `studio`, `gacha` and `units` are extended to the **scale released** (1, 2 or 4). There's no CLI override. A visual delta per operation is added so that the next one also reuses its PNG.

### Units

`units` and `units_data` are independent and do not change either `core` or version. A previous v1 manifest without both remains valid; do not infer a path or install an example formation if a module is missing. If an index is announced but broken, report error. An earlier consumer with a closed list does not necessarily admit the new candidate.

In a complete export, `units` participates in the common visual index. In an extension, `units-leaf-assets.json` in the root covers the ten `units/trees` **and** `leaf_roots.pet_plate` trees; only new PNGs are written under `units/leaves`. A bitmap still has 1 density. `texts`, if present, is contrasted by ID and type before posting, also if added after `units`. No strings are copied or characters rasterized.

The [numeric index](units-data.schema.json) requires the same audited hash. `initial` are collection and training faults, **not a** game. `copies`, `xp`, `active`, `passive` use ID unit minus one; `stock`, ID pet minus one. `parties` and `pet_parties` are indexed per team and placed minus one; **its values and selectors** `party`/`pet_party` are base one, with 0 only for an empty position. IDs are solved against `combat_data.units`, not against the Gacha reward order. `levels[L-1]` starts and width of XP; `enhance` specifies lot, XP per grade and gold per piece; `skills` gives prices per branch and current range, and `awaken` ceilings, next threshold or `null` and their prices. The quantities of material always go from lower to higher. The maximum skill and maximum level rows are presentation rows. [Consumer rules and means of delivery](units-rules.md). `all` includes the index for this hash; for another source it omits it with warning and explicitly requests it fails. The generated index is not distributed.

### Gacha

Art and data can be ordered separately or together, without changing `core`, the version number or modules already published. `all` includes both for the audited source. For another source, `all` omits the data index with warning; explicitly requesting it fails even with unknown hash permission. A new export shares the leaf index. The extension writes `gacha/trees`, `gacha/leaves` and `gacha-leaf-assets.json`; the latter points to old PNG **in its original location** or delta, never copies. Non-scrambled text IDs are resolved by ID and tag in `texts` if present. Each extension prepares its documents out of destination and replaces the manifest last. A previous v1 without these entries is still valid; this does not enable Gacha in an old viewer.

In the data index, `page` is the banner selector (1-18), not the four-button group; `preview` are unit IDs **of submission**. Each `offer` expresses counter mode, quantity, price, currency and increase. For each draw, go through `bands` in order and take the first one whose inclusive `through` reaches the result 1...`denominator`. Uniformly select **a** pool, unconsumed shows if the list has a single name. Already in that pool: `fixed` does not draw; `choices` draws an index preserving order and multiplicity; `first` and `count` draw a scroll from scratch. Thus a fixed path does not advance the RNG of the following box. `kind` separates drive, pet, material and ticket even if their IDs match. In material, 1-9 IDs encode grade and family in the order of [rules](gacha-rules.md); the ticket is a monetary increase. `overflow_gold` is applied by way of acquisition. Pool keys are local to the document; do not search for those names or infer files into other modules. The actual rows and previews remain in the private package.

### Studio

In an extension, `modules.studio.timelines` leads to `studio/trees/<id>.json`. `studio-leaf-assets.json`, neighboring the manifest, covers **all** delta leaves, including reused ones. Solve each `png` from that index; only the unavailable leaves are published under `studio/leaves/`. A new export with `studio` or `all` uses the common index. `core` does not change. Existing contracts for v2 tree, v1 leaf and text are maintained; the CharacterID text is consulted in `texts`, not baked in PNG. The absence of `studio` remains valid in v1. That the scheme accepts an optional new **no** module implies that a previous consumer with a closed list of modules accepts it. The [scene model](studio-state.md) is not a new file of the bundle.

### Visual additions in `screens`

`screens` is not required for v1. Tour **`modules.screens.timelines`** for roles and **`modules.screens.leaf_roots.title_logo`** for bitmap. Do not search for a root called `main` or `options`, or order the ID 24426 tree. Home backgrounds, its hoop, its bars and version text are not extracted again to create artificial roles. Transparent surfaces are not images to be placed above the interface. Without the module, a backup screen is retained; `schema_version` is still in 1.

* **Title:** `title_background`, `title_beats`, `title_caption` (degraded), `title_brand`, `title_prompt`, `title_restore`, `title_terms`, `title_language`, `title_exit_fade`, `title_particle`; `screen_fade` is used in both scenes. `title_logo` is the only direct leaf. The language selector on the title button is in its own tree. No role contains legal conditions, credentials, a save system or actions to execute.
* **Options:** `options_beats`, `options_toggle`, `options_panel`, `options_reset_data`, `options_reset_studio`, `options_labels`, `options_language_icon`, `options_header_plate`, `options_header`. `options_toggle` is instanced four times; `options_labels` is a text layer, not the panel or navigation. On a `screens`-only load, components of other modules (e.g. `ui.top_bar`, texts, BGM) may not be available.
* **Incremental resolution:** `modules.screens.leaf_assets` points to `screens-leaf-assets.json`, **at the root**. It contains the complete closure of the module, not just new leaves. The `png` path of each entry is relative to that index: you can designate a PNG already present in another folder of the same bundle or a new PNG within `screens/leaves/`. The new trees are in `screens/trees/`. Never use `../`, deduce paths from the ID or add the tree folder to the PNG path. In a complete export routes may differ; the manifest is authority.
* **Publication:** a single `extend-bundle` writer by destination. The delta requires the same hash, missing module and free publishing routes. All the above indices must match the scale of the manifest (abmission in index = 1). Type, box and source are checked, and re-used PNG file and dimensions are verified: `ceil(bounds * scale)` for native bitmap shapes and size. New leaves follow the same rule. Trees, archives, index and manifest are prepared in a neighboring temporal. Only new routes are published, with the manifest as the last atomic replacement; if the operation throws an error the paths it moved will be removed. Readers of the previous manifesto never need to access a route to media publishing. After an abrupt interruption of the process, a reservation or delta may remain unannounced: they are not automatically overwritten. No previous index, tree or PNG is altered, not even to normalize your order. This does not amount to art authentication: v1 indexes of leaves do not carry individual digests of the PNG.

1 x : **20 trees**, **58** PNG reachable (**19** reused uncopyed and new **39**), **30** text definitions not rasterized and **0 broken references**. The texts remain in the global index when they are present. The renderer must retain the order, the matrices and the phases of the children; the presence of a leaf does not make it a capture of a frame.

Playbacks of scripts, translations, controls, and Android uploads are not specified here.

### The `arcade_menu` module

Same validation, publication and reversal protocol as `screens`. The incremental `arcade_menu-leaf-assets.json` index is solved next to the manifest; the six new trees are under `arcade_menu/trees`. The index contains the complete closure, not only rasterized leaves in this operation. On the reference lot with `screens`: **301 PNG reused, new 13 and 30 non rasterized leaves**. The absence of the module does not change the validity of v1 or the economy of games.

### The `arcade_play` module

Same v1 to 1 x  protocol. 26 trees are added and the `arcade_play-leaf-assets.json` index: 19 PNG are reused by route, 90 PNG are new and 70 IDs are non-raterized text. The record reuses the background and header; the game reuses historical trees. The 30335 plate remains a direct leaf; the three direct texts of the leaf are resolved against the existing text index. No consumer should search for resources in the extraction folder. An updated reader accepts the above manifest without modifying it; the absence of the delta does not invent a click effect.

### Initial slots in `presets`

**90** reserves are not part of the top ten index: see [optional `extra_slots` contract (6.12c) and template reconstruction](extra-slots.md#templates-migration-and-persistence-limits).

`modules.presets.index` -> `presets/initial_slots.json`. Only `schema_version: 1`, `source_swf_sha256` identical to the manifest and `slots`: ten strings in **order of destination 1 to 10**. Each string is a separate local `charstring`: 445 tokens separated by `|`, text without `|` or `¦`, canonical decimal int32 integers and RGB with `0x` and six hexadecimals (preserve box and zeros). The [audit 1b](character-state.md#data-interfaces-do-not-translate-or-reorder) distinguishes the initial allocation of the first game after applying the presets: **[20] retains the assigned head order (1)**. Do not copy into it the token diverted to the transient shadow. There's no sticker flag or legacy shadow on the forefinger.

The consumer validates the ten chains and the **origin before** applies them. For `chara-core`, assemble local records in the `import_save_payload` format, do not call the offline importer or pallet filter. The index is not by itself the payload of the editor. It does not require scale, images, profiles or services.

* **Absent module:** bundle valid v1, without initial slots provided. Use the above behavior; do not infer a path or search for loose data.
* **Module announced, but index absent, illegible, foreign, with erroneous version/form or invalid slot:** error explicit; do not apply or partially complete. `slots: []` does not represent absence.
* **Unknown origin:** with unknown hash authorization, `export-bundle --modules all` omits `presets` with warning; order by name fails unpublished. `extend-bundle` also does not allow mixing origins. With the source audited, a reading or validation failure does not become a silent omission.

### Club Presets catalog

`modules.presets.catalog` -> `presets/catalog.json`. The [v1 scheme](preset-catalog.schema.json) describes `schema_version`, `source_swf_sha256` and `clubs`; the [catalogue contract](preset-catalog.md) specifies indexes, names, navigation, states and confirmation. An updated reader supports `presets` with only `index`; the absence of `catalog` does not invalidate the initial ten slots. The presence of `catalog` without `index` is invalid. Faced with an announced but illegible, foreign or invalid catalogue, report the error and do not offer a partial list. The slot index does not become an alternative catalog source.

### Initial objects

`modules.presets.objects` -> `presets/objects.json`. The [v1 scheme](preset-objects.schema.json) identifies the SWF and 30 dictionaries in slot order. It does not count models available nor does it contain images. Without `objects` the above behavior is maintained; if announced, check the 30 logs and source before using any. Do not deduce the path into old bundles or replace saved edits with initial data. [Fields, units and provenance](preset-catalog.md#initial-objects).
