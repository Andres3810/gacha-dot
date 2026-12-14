# Placement tree v2: static timeline state

The [v2 schema](layer-tree.schema.v2.json) requires `schemaVersion: 2` and three additional keys per child. The reader rejects v1, other versions and incomplete records. The absence of these keys in v1 does **not** mean everything is visible. Order, geometry, names, the manifest and its pivots are unchanged.

| Field | Instance state at the parent's `ShowFrame` |
|---|---|
| `visible` | Last **explicit** UI8: 0 maps to `false`, 1 to `true`; any other value is an error. `null` means never specified, not `true`: the consumer chooses the default. This is local visibility, not the combined visibility of the ancestors. |
| `ratio` | Last explicit UI16 (0-65535); `null` if never written. Zero is a value, not an omission. This field does not prescribe interpolation. |
| `isImage` | `true` if the placement received `HasImage`; initially `false`. Identifies a native bitmap by its placement, not by the symbol name. |

State belongs to the occupant of a depth within a sprite. A new placement starts at `(null, null, false)`. A Move without an ID keeps the occupant and changes only the fields present. A Move with an ID initializes the replacement with those three defaults before applying its fields. The v1 rules for other keys still apply. Remove discards the record. `ShowFrame` writes nothing: even with `visible=false`, the child stays in the tree.

**Not verified in AIR/Ruffle:** the effective initial value when an object is placed again without `HasVisible`, precedence between the timeline and AS3, and all three fields during Move + ID replacement. Resetting on replacement is a modeling choice. A snapshot is not an instruction to write every frame; it does not record player write order.

**Synthetic cases derived from static inspection, not AIR/Ruffle execution:** L42 placement without flags; L43 placement at zero and persistence without Move; L44 Move without UI8 on a hidden instance; L45 Move to one; L46 replacement with and without explicit fields; L47 removal and placement again; L48 invalid UI8; L49 ratio limits; L50 native bitmap; L51 rejection of an unsupported version or incomplete contract.
