# Folder mods (v1)

This format belongs to the port; it does not modify the APK or bundle. A mod supplies JSON and PNG files from its author. It does not load scripts, Godot resources, remote paths or executables. The [character bindings](character-mapping.md) and [map of 28001](ui-customizer.md) identify the equipped part. A vanilla leaf filename is **not** a mod identifier.

## Creating and installing a mod

In **Options > Advanced > Mods**, open the mods folder. Create a subfolder containing `mod.json` and your own PNGs. This manifest adds a hat and replaces the first hat. The example filenames do not refer to images distributed with the project:

```json
{
  "schema_version": 1,
  "id": "mi-taller",
  "name": "Sombreros de papel",
  "author": "Autor local",
  "version": "1.0",
  "entries": [
    {"entry_id": "cono", "category": "hat", "mode": "add", "tintable": false,
     "image": "papel.png", "offset": [-16, -24]},
    {"entry_id": "cinta", "category": "hat", "mode": "override", "target_id": 1,
     "tintable": true, "layers": {"base": "base.png", "sub": "banda.png", "outline": "borde.png"}}
  ]
}
```

Select **Reload mods**, then enable the mod. Changing `name`, `version`, the folder or a PNG filename does not change the item's identity. Changing `id` or `entry_id` does: `mi-taller:cono` is the key stored in the save. Both IDs are lowercase ASCII slugs of up to 64 characters. Digits are allowed; `-` and `_` are allowed after the first character. `description` is optional. A UTF-8 manifest supports up to 1 MiB and 1 to 4096 entries. The [Draft 2020-12 schema](mod-format.schema.json) lists keys and limits. The loader also checks paths, uniqueness and image decoding on disk.

## Categories and selection

| Category | Destination of the statement or inventory | Last ID vanilla |
|---|---|---:|
| `front_hair`, `rear_hair`, `back_hair`, `ponytail`, `ahoge` | 22, 23, 24, 25, 26 | 323, 224, 100, 83, 51 |
| `eyes`, `mouth`, `glasses`, `hat`, `head_acc` | 27/28, 33, 34, 38, 39-42 | 125, 254, 52, 120, 215 |
| `shirt`, `jacket`, `sleeves`, `pants` | 43, 44, 45/46, 47/48 | 97, 57, 93, 38 |
| `socks`, `shoes`, `skirt`, `gloves` | 49/50, 51/52, 53/54, 55/56 | 127, 88, 117, 18 |
| `cape`, `scarf`, `wings`, `tail` | 59, 60/61, 62/63, 64 | 60, 117, 60, 93 |
| `prop_left`, `prop_right`, `shield` | 67, 68, 71 | 288, 288, 41 |
| `pet`, `object` | Registration model (20 pets / 30 objects), not the slot equipped | 238, 386 |

For gloves and props, the top of the verified bank remains reserved: fewer frames in one pose do not free vanilla IDs. `target_id` identifies an existing drawing, never the removal value (`0`). `add` does not take a `target_id`. Additions receive consecutive numbers after the largest vanilla ID **in their category**, traversing active mods in display order and then entries in manifest order. If several `override` entries match, the last one wins. Reordering or disabling mods never writes to the bundle leaves.

## Images, registration and errors

`image` requires `tintable: false` and keeps the PNG colors. `layers` requires `tintable: true` and three channels: `base`, `sub`, `outline`. Use matching canvas sizes to align layers. `thumbnail` supplies a separate preview and never determines the size of an equipped item.

### Size and registration

With no `fit`, or with `"fit":"auto"`, align the canvas centers and measure the union of nontransparent pixels. Crop the three layers together. A layer may be empty, but auto fit rejects a fully transparent item. Fit the drawing into its box without distortion, **then** multiply by `scale` (default `1`). More pixels add detail, not size. `offset` moves the content center in local 900 x 500 stage pixels. Register hats a quarter of their height above the anchor to clear the eyes. `flip_x` mirrors the item about its registration point. Apply item adjustments and actor mirroring afterward. A 2x bundle does not double any measurement.

The following rounded design boxes are in receiver coordinates. They reflect head, torso, limb and inventory sizes; they are not per-item data from the APK. Use the smaller of the width and height fit ratios.

| Category | Nominal box (width x high) | Category | Nominal box |
|---|---:|---|---:|
| `hat` | 128 x 72 | `front_hair` | 136 x 96 |
| `rear_hair`, `back_hair` | 152 x 144 | `ponytail` | 128 x 160 |
| `ahoge` | 52 x 44 | `eyes` | 32 x 24 |
| `mouth` | 20 x 12 | `glasses` | 108 x 40 |
| `head_acc` | 80 x 56 | `shirt`, `jacket` | 48 x 56 |
| `sleeves`, `pants`, `socks` | 28 x 44 | `shoes`, `gloves` | 28 x 32 |
| `skirt` | 72 x 48 | `cape` | 120 x 128 |
| `scarf` | 40 x 32 | `wings`, `tail` | 96 x 80 |
| `prop_left`, `prop_right`, `shield` | 64 x 88 | `pet` | 112 x 128 |
| `object` | 128 x 128 | | |

To preserve a mod's original pixel dimensions, add `"fit":"raw"` to the entry. It keeps the canvas, center and `offset`, with one texel per local pixel at scale 1. No PNG conversion is necessary.

Character selection icons are **stylized portraits**, not scaled actors. They retain their icons, palette, order and masks. Equipped hair, hats and eyes are not added over the face. This applies to the Home, Customizer, Extra Slots and Studio bars. Profile avatars represent the selected `avatarId`, not the inventory. Each reserve page shows 45 **names**; the ten portraits beside it are the active characters. The gallery and the item thumbnail do show the mod drawing.

Paths are relative to the manifest and use `/`, the `.png` extension and ASCII segments. Reject `.` and `..` segments, drive paths, UNC paths, URIs, links, junctions and Windows device names. Before decoding, the viewer checks a maximum of 16 MiB per file, 4096 pixels per side and 8,388,608 pixels per PNG. An invalid entry or thumbnail invalidates **the whole mod**. A duplicate mod `id` invalidates both folders; the loader does not choose between them. Fix the file and reload to validate it again. The loader neither copies images into the bundle nor retains GPU textures for inactive mods.

## Priority, saves and migration

`user://mods_config.json` stores order and activation with its own atomic replacement. Slots and reserves retain the existing format when they have no additions. Otherwise, the local save envelope stores safe vanilla values and adds `mod_refs`: `1/38` identifies the first actor's hat, `11/38` the first reserve's hat, and `objetos/3` the third object's model. References resolve **by category** when opening the save or changing the live catalog. A missing reference neither protects nor invalidates the file: use `1` for shirts, pants and inventory models, and `0` for other parts. Studio memories keep the same identity in the model token without adding columns to vanilla scenes.

An `override` keeps the vanilla number, including when sharing an offline code. The editor rejects an OC with an equipped `add` item on offline export. Select a vanilla item first to get a portable code. Importing a vanilla code does not install mods or change their priority. To transfer a fully customized OC, use the local save and the authorized mods with their original IDs. Do not copy additive numeric IDs from one profile to another.

Extended OC offsets, scales and flips are stored in the optional `adjust=` header of the local payload, not in its 445 fields. Offline export rejects adjustments it cannot represent. **Reset** restores the part and removes its extension. Vanilla values without flips still export without an extension. Object adjustments belong to the inventory record; Studio scene mirroring is independent.
