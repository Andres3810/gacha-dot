# Offline character codes

**Verified by static inspection.** An offline code is a string of **445 tokens** (indices 0-444) separated by **444 ASCII vertical bars** `|` (U+007C). It has no header, version, length, slot identifier, mandatory terminator, checksum or file wrapper. If the final token is empty, the string ends with its separator. Keep that empty token when counting. **Online** codes exist, but their protocol is **outside the scope** of this specification.

## Encoding and representation

`MainTimeline.updatesnippet` connects **the selected live slot**, in the [table order](#field-order), and saves that string both in `snippet` and in `undocode`. `importexpoort_11311.frame3` builds it when opening the page; `importexpoort_11311.copyallbtx` copies the text of the page, **without rebuilding it when you press copying**. `MainTimeline.pressundo` uses the importer, does not restore a bit-to-bit copy of the object. `MainTimeline.export` is not this writer: it corresponds to PNG.

| Inclusive indices | Count | Normal emission | Input to the core in full color mode |
|---|---:|---|---|
| 0-9 | 10 | Text literal, including birthday and age. No quotes, no escape. | Direct assignment, without trim, numerical conversion or length limit by field. |
| 10-278 | 269 | Textual representation of the live value; for normal integers, decimal with `-` if applicable. No base64, bit packaging or padding. | Convert to a signed 32-bit integer without validating the selector range. Flags such as [96] and [223-234] are integer control values, not `true`/`false`. The exception for [20] affects its destination, not its type. |
| 279-444 | 166 | From each RGB string cuts exactly the first two characters. `0x00ABCD` comes out of `00ABCD`; retains initial zeros and box. It does not recognize the prefix, it does not format numbers, it does not validate or fill in up to six. | literally put `0x` before the token if that block is applied. The offline button previously requires the exact six digits **of the** palette in **all** the 166 indexes. The reserve slot reader may not do that check. |

In the [local variant](save-format.md) the colour prefix **is preserved** in the token and the load takes it as it is. Pasting a normal `charstringN` as offline code fails to control the palette; using a code like `charstringN` leaves RGB without prefix. The RGB domain of the [in-memory schema](character-state.schema.json) is not the UI admission list. If the issuer receives a short RGB string, it can issue an empty or mutilated token; if the value does not support substring operation there is no repair path.

### Text, limits and delimiters

Code & Save writers do not escape **any** character: no quotes, backbar, Unicode characters or separators. A `|` in the live name adds a real column, indistinguishable from a separator; there is no notation with `\`, double quotes or `%7C` that the reader unscape. A `¦` (U+00A6) **no** separates fields from the code but **yes** separates codes in the reserve container. The logical format is text; encoding the clipboard/file in bytes and normalizing jumps when passing through widgets: **UNVERIFIED**.

Don't confuse three layers. **Profile Editor:** `tyyppep_11000.frame2` excludes both bars on the widget and fixes `maxChars` by [0-9]: 24, 12, 5, 300, 24, 24, 24, 24, 24, 24. `tyyppep_11000.finishtype` also checks content. **Sticked Code:** counts the full text bars and applies its own filter, does not check those ten maximums. **Core:** divides only by `|`. The restriction on typing a name does not guarantee that a value loaded or assigned to RAM is safe to reissue.

<a id="import"></a>
## Import: three checks before assignment

1. `importexpoort_11311.offlinebtx` opens the offline input. `importexpoort_11311.importbtx` and `importexpoort_11311.getMatchCount` require **exactly** 444 bars. With less **or** more, they show error (indicator, 2 frame) and do not call the kernel. The count does not certify that the cuts are correct: one embedded bar and another absent can be compensated.
2. `importexpoort_11311.frame5` prepares the filter; `importexpoort_11311.finishtype` checks **all** string in one copy. It masks coincidences of its global expression, insensitive to capital letters, with asterisks; if the result **contains `***`** shows rejection, even if those three asterisks were already literal. It does not transfer censored text: if it passes, it delivers **the original** text and activates `checkimportbad=2`. There is no content filter when writing the code.
3. `MainTimeline.importsnippet` divides by `|`. With that flag checks by literal belonging, without trim or conversion to number, **each index 279-444** against the [palette](#palette). If all pass, select `importchoice=1`, indicate success (frame 3) and leave the flag in 1; **does not force `colchoice` to 1**. If any fails, select `importchoice=10`, indicate error and do not assign actor fields. The flag passes to 3 and in home (`mapx=5`) rearms to 1 without refreshing the character. In home the successful branch asks for updates of character/animation, pet, background, bar, thumbnail and zoom; that does not credit the visual result.

### Noncanonical input: what changes and what stays the same

| Input | Offline button | Direct core without validation flag, if mode reads field |
|---|---|---|
| A whole field is missing, including its bar/add another field with bar | Rejection before assigning even if only the right end was changed. | It doesn't count fields. It consumes only the declared indices; leftover ignored. In a short string, missing integers -> 0, missing texts -> `undefined` and missing RGB -> `0xundefined` string. |
| Content is broken but 444 bars remain | **is not rejected by** string length; it depends on the content. Last empty or incomplete RGB does not belong to the palette -> Unallocated rejection. | Empty RGB -> `0x`; incomplete -> prefix + fragment, without completing digits. |
| Empty token between two bars | Text -> `""`; integer -> 0; RGB empty -> **rejection of the entire** input, even if the colors would not be copied. | Same text/integer conversions; empty RGB is not missing RGB. |
| Non-numerical, fractional or out of edit domain | It does not intervene in the RGB test. When assigning: no numeric -> 0; fraction -> truncation to zero; overflow -> entire module $2^{32}$ with sign, not saturation. For example `-3.9` -> -3, `2147483648` -> -2147483648. A ID 604 in [16] is still 604 in the kernel. | Same. Do not confuse RAM range, button option and effective frame. Numbers are reissued from the converted value: `0007` does not retain its spelling. |
| RGB out of palette, with `0x`, spaces, `#` or lowercase | Rejection by textual comparison even if the numerical value represented an admitted color. | Unvalidated `0x` is put first: for example `0x123456` -> `0x0x123456`. A RGB valid according to the schema may not be reimportable by the UI. |

The **silent rejection of the** actor on the button does not imply that the interface, its indicators or internal selectors remain unchanged. Instead, `switchclone_11280.startswap`, `MainTimeline.updatepreset` and `MainTimeline.pressundo` call the kernel without going through those first two gates. Its effects depend on living flags; not assuming that any direct call is validated as a paste. The back healer of the active slot has [separate rules](save-format.md#post-load-validation-is-separate-from-splitting); it is not transactional validation of the code.

### Engine write masks

Inclusive indices; **any unmarked index retains the value of the** receiver. The validated button uses the 1 mode; partials also explain copies between slots, they are not formats of different lengths. The modes and colors are selected, among others, in `switchclone_11280.startswap` and `custbox_10886.presetupdatex`.

| `importchoice` | Fields no RGB | RGB with `colchoice=1` | RGB with `colchoice=2` | RGB with `colchoice=3` |
|---|---|---|---|---|
| 1, complete | 0-278; [20] diverted | 279-444 | none | 279-444 |
| 2, clothing | 43-66 y 192-201 | 346-411 | none | none |
| 3, hair | 22-26 y 204-215 | 281-297 | none | none |
| 4, color only | none | 281-444, **skinless** | none | 281-444, **skinless** |
| 10, Palette rejection | none | none | none | none |

Do not extend 'clothing' to all clothing parts/colors: for example [57] enters and [421] does not. 'Pel' does not include subsequent adjustments [248-256]. The entire branch writing jumps internally from [66] to [192-201] and returns to [67]; that **no** rearranges the string.

<a id="compatibility"></a>
## Asymmetries and compatibility policy

| Observed fact | Read-probable consequence |
|---|---|
| **[20]**: Both emitters read `headlayer` (`character.headOrderFrame`). The local reader returns it to `headlayer`; the entire code kernel writes it in `petshadow` (`runtime.legacyPetShadow`), **without writing the** head order. | With 3 issuing orders and 1 receiving, after importing there is 3 legacy shadow and order 1; re-export da 1. It is the only discrepancy of **target** in the 445 mappings of color 1 mode. Neither [216] `mypetshadowx` nor the `petshadowx` of another inventory is that destination. The previous independent/default value of `petshadow` is not accredited. |
| **Map mode:** `MainTimeline.hidego` backs pose, zoom, width, height and order; in 4 mode it puts [16]=603, [20]=4, [14]=[15]=1 and zoom 2. Neither of the two writers consults the previous ones. | Local **and** code can emit 603/4 and 1/1 steps; mode, previouss and zoom are not tokens. The local relee 603/4; the code gives 603 pose and 4 legacy shadow without imposing 4 order. `MainTimeline.hidereturn` replaces all five if it continues in map mode; it does not modify what is already issued. `custbox_10886.closebtx` can save **603/1** when it heals, it does not restore the previous order. In 2/3 modes you can emit 601/602 without forcing order 4. |
| The venue retains literal RGB and reads without pallet filter, content or counting. The RGB cut/prefix code, the UI validates content, 444 bars and colors 166, and the core respects masks. | There is no arbitrary RAM round-trip or guarantee that a code issued is admissible. A complete export can be imported without writing **any** RGB; the direct kernel does not offer the guarantees of the button. Both lose spelling of integers and do not escape text. |
| The file addresses ten actors and two separate reserve lists; the code applies to the current slot and does not contain Studio placement, `slotId` or execution data. | In the reserve the code is nested with another delimiter; undo/exchange also does not invert [20]. In the local lists [5] and [59-68] are lost when loading; scene coordinates lose fractions and asset sanitation can change already read data. [Local map including overwritten destinations](save-format.md). |

**Recommendation for engine (not observed behavior):** distinguish three operations: *read the string*, *apply policy* and *update editor*. In **legacy** compatibility, keep the destination [20], masks, bindings and gates of the selected path; to simulate a paste do not use the trusted path of reserve slots. In **strict/healed**, validate arity, text without both delimiters before exporting, whole/representable integers and RGB, reporting slot and index before applying anything. Separate "valid hex" from "admitted by the original UI". Apply [20] to `headOrderFrame` only as **explicit migration**, do not write both destinations silently. Preserve the original before correcting a reservation or normalizing a rank; unaccredited domains do not authorize a clamp. To not filter a map pose, defer the broadcast until restoring or exporting a copy of the stable state of the same actor; do not infer the previous pose of an already serialized 603. **UNVERIFIED:** real accessibility of intercalation with hidden controls, effective delivery by clipboard, render and physical persistence; AIR/Ruffle was not executed.

<a id="palette"></a>
## Exact palette accepted on offline import

`MainTimeline.importsnippet` membership set, not a visible color description. The **table is not UI** code or order: Concatenate the first digit of each row with **each** five-digit suffix of that row. Read from top to bottom and from left to right gives the 334 different values in order ASCII (the source list has 337 entries, three repeated). Useful also to identify the subsets of the local healer. Playback control: SHA-256 of the 334 texts ASCII sorted by U+007C, without final jump: `c38cda6ef6100e01dc7b415db4a10a59bbb937fd93e8b6c9f6638369a2ba8d0e`.

| First | Suffixes |
|---|---|
| 0 | `0132C 0224F 02322 0232C 02A15 03274 03F4F 0413F 04322 04F02 0566B 06461 06B37 07591 07904 0918C 093B6 0984F 0BDB7 0C467 0F582 1449F 1A307 1B9E5 1ECE5 20025 20202 256C9 2D00A 36AF7 40041 4F50D 52700 8016D C0295` |
| 1 | `003C2 4002C 604FC 91919 9484D B384D E2C00 E4D3C` |
| 2 | `02D35 13233 23320 2352E 24D26 32535 4014F 4214D 4253A 52C3C 70021 7170F A000D E263F E311E F3848` |
| 3 | `03146 10000 3251D 32621 33333 51100 82B23 94E5D A027E A1E1E A1F17 A232B A3A00 A5403 A82FF B5838 B595B B5D51 CFF99 CFFF9 D3E62 FC4FF` |
| 4 | `1224D 13626 14D69 32A41 3338A 33E24 6291B 638FF 74F5B 83B62 9B3B6 BB68F C97D9 D0119 D2020 D223C F03AA F513A` |
| 5 | `08002 10244 13121 13D34 14943 1FF38 25270 27085 2806F 37E80 40000 41B00 4473C 478E0 58052 62D25 7598C 75B3A 7678C 82E2E 85858 C47BD D65B1 F4536` |
| 6 | `43C4A 43F61 46D7B 605D9 64430 8568C 94F43 B388A B4637 B6B00 B89AA C71A4 D653B D72AA D97AA EA8AA EAA8E` |
| 7 | `07453 1AA6D 20226 4674B 5B137 70463 780E0 807FF 96D68 9A600 B0000 B7B7B B8052 E705F F7EA6` |
| 8 | `03723 06AAA 2A1CB 32B01 3A5E0 44580 55944 589FF 6CBC5 74C12 7B6CB 993CB A624F A6E5E AAEFF ACEFF BCBA6 C3FFF C4A4A C5467 C5888 C664F C9167 E8D00 EFBFF` |
| 9 | `1FFB9 24ABE 38769 3A1B1 3CB8B 84E14 88DCB 89898 A8E54 DFF95 ED466 F0000 F396B F7554 F8F86` |
| A | `10686 17261 19E78 30337 39482 487FF 4AA6E 6434C 6701E 8D403 9B6DE A5F5F A657F A6BA9 A6D23 A7860 AA7CB BCBDE D3A03 DDED9 F9988 FDEC5` |
| B | `1522F 15482 1DEB5 1FFDA 2AEDB 4BFCD 5FF3C 6A687 8B700 8B8B8 B9178 BD4FF BEE00 CBBFF DE3FF F0000 FBE93` |
| C | `0B2DB 0CB8E 29831 2FDFF 49067 591CB 6903D 6B4A3 908A7 B8989 B8DA8 B9B84 BC686 BFFD0 DB6AB` |
| D | `00447 0B4DB 0C0A2 4AE91 4BDFF 4C6BC 4D4D4 4DEB2 7FF95 7FFEA 94A05 9DBBE BA846 BB0B0 BB2C6 BBCAC BD5AA EA275 EB25D EECFF` |
| E | `0E1FF 0F4FF 0FFFE 28740 2E000 8FFC2 8FFE2 9D3C0 9DBC0 BE0FF CC258 CECEC CF0FF DBDFF EC07A EE9FF` |
| F | `0B088 0DA72 3A050 3DABC 50655 5D9FF 5EAE2 7CCB7 7D095 7D4AA 7FFE2 CEF89 CFFCD F0000 F0BD4 F3C87 F3F3F F48DF F760B F8383 F93BC F93EC F9441 FAA80 FB266 FBB7B FBBDC FBF98 FC2C2 FD9C2 FDBEF FDEC4 FDEDE FE2D4 FE4BB FE7D9 FEB58 FEBD2 FF087 FF0E7 FF3A1 FF3E7 FF5D4 FF7C2 FF9E7 FFAB6 FFBDE FFC02 FFFFF` |

## Offline test cases

**All cases are read-derived; all data are** synthetic, without presets or user codes. Base for each test: [0-9] `T` text and its decimal index; [10-278] integer equal to the index except [20]=2; [279-444] color of the ordered ordinal palette $i-279$ with `0x` in RAM. Sentinels check the mappings and their order, **not the** drawing. Starting from a different receiver, full mode and 1 color except where indicated.

| Case | Operation and expected outcome |
|---|---|
| L58 - Derived from static inspection | Round-trip offline complete with initial order 2 on both actors: compare the **445** tokens to the base (RGB without prefix), import by button and reexport. Same string and 445 equal character values; `legacyPetShadow=2` was also written. The equality of [20] is by precondition, not proof that the importer restored order. |
| L59 - Derived from static inspection | Issuer [20]=3; receiver with order 1 and legacy shadow 8. After import: 1 order, 3 shadow; when reissue [20]=1. Local Contrast: Reread the same [20] in a main order 3 without touching the shadow. Verify [216] separately. |
| L60 - Derived from static inspection | Profile `Ñandú ¦ "A"` and name with spaces on both sides: keep them by the isolated codec. Replace name with `A` + U+007C + `B` in RAM: 445 separators and rejection in UI, there is no reversible escape. Repeat with `X***Y` name without bar: this time there is 444, but content rejection. |
| L61 - Derived from static inspection | Remove the last **field and its** bar: 443 bars, rejection and actor intact. Separately, keep that bar and empty [444]: 444 bars but pallet rejection. In direct call entrusted with color, different results: `0xundefined` and `0x`. |
| L62 - Derived from static inspection | Add a bar and `COLA`: 445 bars, unallocated rejection. In direct core, the tail is ignored and the projection matches the input without tail. |
| L63 - Derived from static inspection | In an entry with valid palette, empty [0] and [43], place `texto` in [44], `-3.9` in [107], `2147483648` in [108], pose 604 and flag [224]=9. After the kernel there are empty text, 0, 0, -3, -2147483648, 604 and 9. Do not extrapolate a rendering result. |
| L64 - Derived from static inspection | Switch only [444] to `ffffff`, `123456`, `0xFFFFFF` or vacuum: the four inputs fail **also with `colchoice=2`**. `FFFFFF` Control: Supports input; with 2 color retains even the previous RGB of [444]. |
| L65 - Derived from static inspection | Test copy 2/1 (clothing/color): [57] and [411] change, [202] and [421] do not. In 3/1 change [204], [215] and [297], not [248] or [298]. In 4/3, change [281] and [444], not [20], [279] or [280]. |
| L66 - Derived from static inspection | With 52 pose, 2 order and 5/6 scales, enter the 4 map. Invoke both emitters separately before return: [14,15,16,20] = 1,1,603,4. Import the code in receiver with 3 command: pose 603, order 3, shadow legacy 4. Upon return the producer recovers 5,6,52,2; no string already issued changes. Contrast: closure with sanitation before saving -> 603/1. Clickable reachability: **UNVERIFIED**. |

<a id="field-order"></a>
## Field order for all 445 positions

Each row indicates **the source of both writers and the local destination**. The last name is the exact member under `character` in the [schema](character-state.schema.json), checked by `x-index` and `x-original`. For full code destination use the same row except [20] -> `runtime.legacyPetShadow`; for partial copy first apply mask. Type and conversion by index are listed above; `slotId`, `studio`, `runtime` and `frameRequests` are not added at the end. Defaults are those of each member, **no** values to insert if a token is missing.

| Index | Original (without slot suffix) | Member of `character` |
|---:|---|---|
| 0 | `namex` | `displayName` |
| 1 | `birthday` | `birthdayText` |
| 2 | `age` | `ageText` |
| 3 | `profile` | `biography` |
| 4 | `creator` | `creatorName` |
| 5 | `favcolor` | `favoriteColor` |
| 6 | `favfood` | `favoriteFood` |
| 7 | `location` | `locationText` |
| 8 | `personality` | `personalityText` |
| 9 | `occupation` | `occupationText` |
| 10 | `avatar` | `avatarId` |
| 11 | `club` | `clubId` |
| 12 | `title` | `titleId` |
| 13 | `icon` | `iconId` |
| 14 | `heightx` | `figureWidthStep` |
| 15 | `heighty` | `figureHeightStep` |
| 16 | `pose` | `poseId` |
| 17 | `rotation` | `figureRotation` |
| 18 | `flip` | `editorFacing` |
| 19 | `shadow` | `shadowId` |
| 20 | `headlayer` | `headOrderFrame` |
| 21 | `objectshadow` | `objectShadowId` |
| 22 | `fronthair` | `frontHairId` |
| 23 | `rearhair` | `rearHairId` |
| 24 | `backhair` | `looseHairId` |
| 25 | `ponytail` | `ponytailId` |
| 26 | `ahoge` | `tuftId` |
| 27 | `eyes1x` | `eye1Id` |
| 28 | `eyes2x` | `eye2Id` |
| 29 | `eyebrows1x` | `brow1Id` |
| 30 | `eyebrows2x` | `brow2Id` |
| 31 | `pupil1x` | `pupil1Id` |
| 32 | `pupil2x` | `pupil2Id` |
| 33 | `mouth` | `mouthId` |
| 34 | `glasses` | `glassesId` |
| 35 | `accessory1x` | `faceExtra1Id` |
| 36 | `accessory2x` | `faceExtra2Id` |
| 37 | `accessory3x` | `faceExtra3Id` |
| 38 | `hat` | `hatId` |
| 39 | `other1x` | `headExtra1Id` |
| 40 | `other2x` | `headExtra2Id` |
| 41 | `other3x` | `headExtra3Id` |
| 42 | `other4x` | `headExtra4Id` |
| 43 | `shirt` | `shirtId` |
| 44 | `shirtex` | `jacketId` |
| 45 | `sleeves1x` | `nearSleeveId` |
| 46 | `sleeves2x` | `farSleeveId` |
| 47 | `pants1x` | `nearPantsId` |
| 48 | `pants2x` | `farPantsId` |
| 49 | `socks1x` | `nearSockId` |
| 50 | `socks2x` | `farSockId` |
| 51 | `shoes1x` | `nearShoeId` |
| 52 | `shoes2x` | `farShoeId` |
| 53 | `belt1x` | `belt1Id` |
| 54 | `belt2x` | `belt2Id` |
| 55 | `gloves1x` | `nearGloveId` |
| 56 | `gloves2x` | `farGloveId` |
| 57 | `wrist1x` | `nearWristwearId` |
| 58 | `wrist2x` | `farWristwearId` |
| 59 | `cape` | `capeId` |
| 60 | `scarf1x` | `scarf1Id` |
| 61 | `scarf2x` | `scarf2Id` |
| 62 | `wings1x` | `wing1Id` |
| 63 | `wings2x` | `wing2Id` |
| 64 | `tail` | `tailId` |
| 65 | `shoulder1x` | `nearShoulderId` |
| 66 | `shoulder2x` | `farShoulderId` |
| 67 | `weapon1x` | `nearPropId` |
| 68 | `weapon2x` | `farPropId` |
| 69 | `weaponsize1x` | `nearWeaponSizeStep` |
| 70 | `weaponsize2x` | `farWeaponSizeStep` |
| 71 | `shield` | `shieldId` |
| 72 | `eyecam` | `eyeCameraMode` |
| 73 | `eyehigh` | `eyeHighlightMode` |
| 74 | `headshape` | `headShapeId` |
| 75 | `nose` | `noseId` |
| 76 | `blush` | `blushId` |
| 77 | `headsize` | `headWidthStep` |
| 78 | `headsizey` | `headHeightStep` |
| 79 | `headflip` | `headOrientationFrame` |
| 80 | `blushpos` | `blushPositionStep` |
| 81 | `nosepos` | `nosePositionStep` |
| 82 | `hand1x` | `nearHandId` |
| 83 | `hand2x` | `farHandId` |
| 84 | `propsize1x` | `nearPropScaleStep` |
| 85 | `propsize2x` | `farPropScaleStep` |
| 86 | `proprot1x` | `nearPropRotation` |
| 87 | `proprot2x` | `farPropRotation` |
| 88 | `shieldsize` | `shieldScaleStep` |
| 89 | `shieldrot` | `shieldRotation` |
| 90 | `knee1x` | `nearKneeId` |
| 91 | `knee2x` | `farKneeId` |
| 92 | `logo` | `logoId` |
| 93 | `logopos` | `logoPositionStep` |
| 94 | `faceshadow` | `faceShadowId` |
| 95 | `tint` | `bodyTintStep` |
| 96 | `displayoutline` | `showOutlines` |
| 97 | `special` | `effect1Id` |
| 98 | `specialsizex` | `effect1ScaleStepX` |
| 99 | `specialsizey` | `effect1ScaleStepY` |
| 100 | `specialtint` | `effect1TintStep` |
| 101 | `objectpose` | `objectPoseId` |
| 102 | `petequip` | `equippedPetSlot` |
| 103 | `blinkani` | `blinkSpeedStep` |
| 104 | `wingsani` | `wingAnimation` |
| 105 | `capeani` | `capeAnimation` |
| 106 | `tailani` | `tailAnimation` |
| 107 | `leyexpos` | `eye1OffsetX` |
| 108 | `leyeypos` | `eye1OffsetY` |
| 109 | `leyesize` | `eye1ScaleStepX` |
| 110 | `leyesizey` | `eye1ScaleStepY` |
| 111 | `leyerot` | `eye1Rotation` |
| 112 | `reyexpos` | `eye2OffsetX` |
| 113 | `reyeypos` | `eye2OffsetY` |
| 114 | `reyesize` | `eye2ScaleStepX` |
| 115 | `reyesizey` | `eye2ScaleStepY` |
| 116 | `reyerot` | `eye2Rotation` |
| 117 | `lpupilxpos` | `pupil1OffsetX` |
| 118 | `lpupilypos` | `pupil1OffsetY` |
| 119 | `lpupilsize` | `pupil1ScaleStepX` |
| 120 | `lpupilsizey` | `pupil1ScaleStepY` |
| 121 | `lpupilrot` | `pupil1Rotation` |
| 122 | `rpupilxpos` | `pupil2OffsetX` |
| 123 | `rpupilypos` | `pupil2OffsetY` |
| 124 | `rpupilsize` | `pupil2ScaleStepX` |
| 125 | `rpupilsizey` | `pupil2ScaleStepY` |
| 126 | `rpupilrot` | `pupil2Rotation` |
| 127 | `leyebrowxpos` | `brow1OffsetX` |
| 128 | `leyebrowypos` | `brow1OffsetY` |
| 129 | `leyebrowsize` | `brow1ScaleStepX` |
| 130 | `leyebrowsizey` | `brow1ScaleStepY` |
| 131 | `leyebrowrot` | `brow1Rotation` |
| 132 | `reyebrowxpos` | `brow2OffsetX` |
| 133 | `reyebrowypos` | `brow2OffsetY` |
| 134 | `reyebrowsize` | `brow2ScaleStepX` |
| 135 | `reyebrowsizey` | `brow2ScaleStepY` |
| 136 | `reyebrowrot` | `brow2Rotation` |
| 137 | `mouthxpos` | `mouthOffsetX` |
| 138 | `mouthypos` | `mouthOffsetY` |
| 139 | `mouthsize` | `mouthScaleStepX` |
| 140 | `mouthsizey` | `mouthScaleStepY` |
| 141 | `mouthrot` | `mouthRotation` |
| 142 | `nosexpos` | `noseOffsetX` |
| 143 | `noseypos` | `noseOffsetY` |
| 144 | `nosesize` | `noseScaleStepX` |
| 145 | `nosesizey` | `noseScaleStepY` |
| 146 | `noserot` | `noseRotation` |
| 147 | `hatxpos` | `hatOffsetX` |
| 148 | `hatypos` | `hatOffsetY` |
| 149 | `hatsize` | `hatScaleStepX` |
| 150 | `hatsizey` | `hatScaleStepY` |
| 151 | `hatrot` | `hatRotation` |
| 152 | `glassesxpos` | `glassesOffsetX` |
| 153 | `glassesypos` | `glassesOffsetY` |
| 154 | `glassessize` | `glassesScaleStepX` |
| 155 | `glassessizey` | `glassesScaleStepY` |
| 156 | `glassesrot` | `glassesRotation` |
| 157 | `other1xpos` | `headExtra1OffsetX` |
| 158 | `other1ypos` | `headExtra1OffsetY` |
| 159 | `other1size` | `headExtra1ScaleStepX` |
| 160 | `other1sizey` | `headExtra1ScaleStepY` |
| 161 | `other1rot` | `headExtra1Rotation` |
| 162 | `other2xpos` | `headExtra2OffsetX` |
| 163 | `other2ypos` | `headExtra2OffsetY` |
| 164 | `other2size` | `headExtra2ScaleStepX` |
| 165 | `other2sizey` | `headExtra2ScaleStepY` |
| 166 | `other2rot` | `headExtra2Rotation` |
| 167 | `other3xpos` | `headExtra3OffsetX` |
| 168 | `other3ypos` | `headExtra3OffsetY` |
| 169 | `other3size` | `headExtra3ScaleStepX` |
| 170 | `other3sizey` | `headExtra3ScaleStepY` |
| 171 | `other3rot` | `headExtra3Rotation` |
| 172 | `other4xpos` | `headExtra4OffsetX` |
| 173 | `other4ypos` | `headExtra4OffsetY` |
| 174 | `other4size` | `headExtra4ScaleStepX` |
| 175 | `other4sizey` | `headExtra4ScaleStepY` |
| 176 | `other4rot` | `headExtra4Rotation` |
| 177 | `acc1xpos` | `faceExtra1OffsetX` |
| 178 | `acc1ypos` | `faceExtra1OffsetY` |
| 179 | `acc1size` | `faceExtra1ScaleStepX` |
| 180 | `acc1sizey` | `faceExtra1ScaleStepY` |
| 181 | `acc1rot` | `faceExtra1Rotation` |
| 182 | `acc2xpos` | `faceExtra2OffsetX` |
| 183 | `acc2ypos` | `faceExtra2OffsetY` |
| 184 | `acc2size` | `faceExtra2ScaleStepX` |
| 185 | `acc2sizey` | `faceExtra2ScaleStepY` |
| 186 | `acc2rot` | `faceExtra2Rotation` |
| 187 | `acc3xpos` | `faceExtra3OffsetX` |
| 188 | `acc3ypos` | `faceExtra3OffsetY` |
| 189 | `acc3size` | `faceExtra3ScaleStepX` |
| 190 | `acc3sizey` | `faceExtra3ScaleStepY` |
| 191 | `acc3rot` | `faceExtra3Rotation` |
| 192 | `capesize` | `capeScaleStepX` |
| 193 | `capesizey` | `capeScaleStepY` |
| 194 | `caperot` | `capeRotation` |
| 195 | `tailsize` | `tailScaleStepX` |
| 196 | `tailsizey` | `tailScaleStepY` |
| 197 | `tailrot` | `tailRotation` |
| 198 | `wingxpos` | `wingPairOffsetX` |
| 199 | `wingypos` | `wingPairOffsetY` |
| 200 | `wingsize` | `wingPairScaleStepX` |
| 201 | `wingsizey` | `wingPairScaleStepY` |
| 202 | `wingrot` | `wingPairRotation` |
| 203 | `facepreset` | `expressionPresetId` |
| 204 | `highlights` | `hairHighlightFrame` |
| 205 | `fronthairxpos` | `frontHairOffsetX` |
| 206 | `fronthairypos` | `frontHairOffsetY` |
| 207 | `fronthairxscale` | `frontHairScaleStepX` |
| 208 | `fronthairyscale` | `frontHairScaleStepY` |
| 209 | `ahogexpos` | `tuftOffsetX` |
| 210 | `ahogeypos` | `tuftOffsetY` |
| 211 | `ahogexscale` | `tuftScaleStepX` |
| 212 | `ahogeyscale` | `tuftScaleStepY` |
| 213 | `fronthairrot` | `frontHairAngleFrame` |
| 214 | `backhairrot` | `looseHairRotation` |
| 215 | `ahogerot` | `tuftRotation` |
| 216 | `mypetshadowx` | `equippedPetShadowId` |
| 217 | `mypetposx` | `equippedPetDepthMode` |
| 218 | `mypetxposx` | `equippedPetOffsetX` |
| 219 | `mypetyposx` | `equippedPetOffsetY` |
| 220 | `mypetxscalex` | `equippedPetScaleStepX` |
| 221 | `mypetyscalex` | `equippedPetScaleStepY` |
| 222 | `mypetrotx` | `equippedPetRotation` |
| 223 | `displayhead` | `showHead` |
| 224 | `displayface` | `showFace` |
| 225 | `displayhair` | `showHair` |
| 226 | `displaybody` | `showBody` |
| 227 | `displayshoulder` | `showNearShoulder` |
| 228 | `displayhand` | `showNearHand` |
| 229 | `displaybackshoulder` | `showFarShoulder` |
| 230 | `displaybackhand` | `showFarHand` |
| 231 | `displaythigh` | `showNearThigh` |
| 232 | `displayfoot` | `showNearFoot` |
| 233 | `displaybackthigh` | `showFarThigh` |
| 234 | `displaybackfoot` | `showFarFoot` |
| 235 | `namefontx` | `nameFontId` |
| 236 | `chatfontx` | `chatFontId` |
| 237 | `bubblex` | `bubbleId` |
| 238 | `emotex` | `emoteId` |
| 239 | `chatstylex` | `chatStyleId` |
| 240 | `bgx` | `backgroundId` |
| 241 | `bgxposx` | `backgroundOffsetX` |
| 242 | `bgyposx` | `backgroundOffsetY` |
| 243 | `bgxscalex` | `backgroundScaleStepX` |
| 244 | `bgyscalex` | `backgroundScaleStepY` |
| 245 | `bgtintx` | `backgroundTintStep` |
| 246 | `fgx` | `foregroundId` |
| 247 | `fgtintx` | `foregroundTintStep` |
| 248 | `backhairxpos` | `looseHairOffsetX` |
| 249 | `backhairypos` | `looseHairOffsetY` |
| 250 | `backhairxscale` | `looseHairScaleStepX` |
| 251 | `backhairyscale` | `looseHairScaleStepY` |
| 252 | `ponytailxpos` | `ponytailOffsetX` |
| 253 | `ponytailypos` | `ponytailOffsetY` |
| 254 | `ponytailxscale` | `ponytailScaleStepX` |
| 255 | `ponytailyscale` | `ponytailScaleStepY` |
| 256 | `ponytailrot` | `ponytailRotation` |
| 257 | `capexpos` | `capeOffsetX` |
| 258 | `capeypos` | `capeOffsetY` |
| 259 | `tailxpos` | `tailOffsetX` |
| 260 | `tailypos` | `tailOffsetY` |
| 261 | `specialxpos` | `effect1OffsetX` |
| 262 | `specialypos` | `effect1OffsetY` |
| 263 | `special2x` | `effect2Id` |
| 264 | `specialxpos2x` | `effect2OffsetX` |
| 265 | `specialypos2x` | `effect2OffsetY` |
| 266 | `specialsizex2x` | `effect2ScaleStepX` |
| 267 | `specialsizey2x` | `effect2ScaleStepY` |
| 268 | `specialtint2x` | `effect2TintStep` |
| 269 | `specialrot` | `effect1Rotation` |
| 270 | `specialrot2x` | `effect2Rotation` |
| 271 | `propxpos1x` | `nearPropOffsetX` |
| 272 | `propypos1x` | `nearPropOffsetY` |
| 273 | `propxpos2x` | `farPropOffsetX` |
| 274 | `propypos2x` | `farPropOffsetY` |
| 275 | `shieldxpos` | `shieldOffsetX` |
| 276 | `shieldypos` | `shieldOffsetY` |
| 277 | `fhairani` | `frontHairAnimation` |
| 278 | `bhairani` | `backHairAnimation` |
| 279 | `skincolor1x` | `skinRgb1` |
| 280 | `skincolor2x` | `skinRgb2` |
| 281 | `rearhaircolor1x` | `rearHairRgb1` |
| 282 | `rearhaircolor2x` | `rearHairRgb2` |
| 283 | `rearhaircolor3x` | `rearHairRgb3` |
| 284 | `fronthaircolor1x` | `frontHairRgb1` |
| 285 | `fronthaircolor2x` | `frontHairRgb2` |
| 286 | `fronthaircolor3x` | `frontHairRgb3` |
| 287 | `backhaircolor1x` | `looseHairRgb1` |
| 288 | `backhaircolor2x` | `looseHairRgb2` |
| 289 | `backhaircolor3x` | `looseHairRgb3` |
| 290 | `ponytailcolor1x` | `ponytailRgb1` |
| 291 | `ponytailcolor2x` | `ponytailRgb2` |
| 292 | `ponytailcolor3x` | `ponytailRgb3` |
| 293 | `ahogecolor1x` | `tuftRgb1` |
| 294 | `ahogecolor2x` | `tuftRgb2` |
| 295 | `ahogecolor3x` | `tuftRgb3` |
| 296 | `hairacccolorx` | `hairAccessoryRgb` |
| 297 | `hairtipscolorx` | `hairTipsRgb` |
| 298 | `eye1color1x` | `eye1Rgb1` |
| 299 | `eye1color2x` | `eye1Rgb2` |
| 300 | `eye1color3x` | `eye1Rgb3` |
| 301 | `eye2color1x` | `eye2Rgb1` |
| 302 | `eye2color2x` | `eye2Rgb2` |
| 303 | `eye2color3x` | `eye2Rgb3` |
| 304 | `pupil1color1x` | `pupil1Rgb1` |
| 305 | `pupil1color2x` | `pupil1Rgb2` |
| 306 | `pupil2color1x` | `pupil2Rgb1` |
| 307 | `pupil2color2x` | `pupil2Rgb2` |
| 308 | `eyebrows1color1x` | `brow1Rgb1` |
| 309 | `eyebrows1color2x` | `brow1Rgb2` |
| 310 | `eyebrows2color1x` | `brow2Rgb1` |
| 311 | `eyebrows2color2x` | `brow2Rgb2` |
| 312 | `glassescolor1x` | `glassesRgb1` |
| 313 | `glassescolor2x` | `glassesRgb2` |
| 314 | `glassescolor3x` | `glassesRgb3` |
| 315 | `accessory1color1x` | `faceExtra1Rgb1` |
| 316 | `accessory1color2x` | `faceExtra1Rgb2` |
| 317 | `accessory1color3x` | `faceExtra1Rgb3` |
| 318 | `accessory2color1x` | `faceExtra2Rgb1` |
| 319 | `accessory2color2x` | `faceExtra2Rgb2` |
| 320 | `accessory2color3x` | `faceExtra2Rgb3` |
| 321 | `accessory3color1x` | `faceExtra3Rgb1` |
| 322 | `accessory3color2x` | `faceExtra3Rgb2` |
| 323 | `accessory3color3x` | `faceExtra3Rgb3` |
| 324 | `blushcolorx` | `blushRgb` |
| 325 | `logocolorx` | `logoRgb` |
| 326 | `nosecolor1x` | `noseRgb1` |
| 327 | `nosecolor2x` | `noseRgb2` |
| 328 | `mouthcolor1x` | `mouthRgb1` |
| 329 | `mouthcolor2x` | `mouthRgb2` |
| 330 | `mouthcolor3x` | `mouthRgb3` |
| 331 | `hatcolor1x` | `hatRgb1` |
| 332 | `hatcolor2x` | `hatRgb2` |
| 333 | `hatcolor3x` | `hatRgb3` |
| 334 | `other1color1x` | `headExtra1Rgb1` |
| 335 | `other1color2x` | `headExtra1Rgb2` |
| 336 | `other1color3x` | `headExtra1Rgb3` |
| 337 | `other2color1x` | `headExtra2Rgb1` |
| 338 | `other2color2x` | `headExtra2Rgb2` |
| 339 | `other2color3x` | `headExtra2Rgb3` |
| 340 | `other3color1x` | `headExtra3Rgb1` |
| 341 | `other3color2x` | `headExtra3Rgb2` |
| 342 | `other3color3x` | `headExtra3Rgb3` |
| 343 | `other4color1x` | `headExtra4Rgb1` |
| 344 | `other4color2x` | `headExtra4Rgb2` |
| 345 | `other4color3x` | `headExtra4Rgb3` |
| 346 | `shirtcolor1x` | `shirtRgb1` |
| 347 | `shirtcolor2x` | `shirtRgb2` |
| 348 | `shirtcolor3x` | `shirtRgb3` |
| 349 | `shirtexcolor1x` | `jacketRgb1` |
| 350 | `shirtexcolor2x` | `jacketRgb2` |
| 351 | `shirtexcolor3x` | `jacketRgb3` |
| 352 | `shoulder1color1x` | `nearShoulderRgb1` |
| 353 | `shoulder1color2x` | `nearShoulderRgb2` |
| 354 | `shoulder1color3x` | `nearShoulderRgb3` |
| 355 | `shoulder2color1x` | `farShoulderRgb1` |
| 356 | `shoulder2color2x` | `farShoulderRgb2` |
| 357 | `shoulder2color3x` | `farShoulderRgb3` |
| 358 | `sleeves1color1x` | `nearSleeveRgb1` |
| 359 | `sleeves1color2x` | `nearSleeveRgb2` |
| 360 | `sleeves1color3x` | `nearSleeveRgb3` |
| 361 | `sleeves2color1x` | `farSleeveRgb1` |
| 362 | `sleeves2color2x` | `farSleeveRgb2` |
| 363 | `sleeves2color3x` | `farSleeveRgb3` |
| 364 | `pants1color1x` | `nearPantsRgb1` |
| 365 | `pants1color2x` | `nearPantsRgb2` |
| 366 | `pants1color3x` | `nearPantsRgb3` |
| 367 | `pants2color1x` | `farPantsRgb1` |
| 368 | `pants2color2x` | `farPantsRgb2` |
| 369 | `pants2color3x` | `farPantsRgb3` |
| 370 | `belt1color1x` | `belt1Rgb1` |
| 371 | `belt1color2x` | `belt1Rgb2` |
| 372 | `belt1color3x` | `belt1Rgb3` |
| 373 | `belt2color1x` | `belt2Rgb1` |
| 374 | `belt2color2x` | `belt2Rgb2` |
| 375 | `belt2color3x` | `belt2Rgb3` |
| 376 | `gloves1color1x` | `nearGloveRgb1` |
| 377 | `gloves1color2x` | `nearGloveRgb2` |
| 378 | `gloves1color3x` | `nearGloveRgb3` |
| 379 | `gloves2color1x` | `farGloveRgb1` |
| 380 | `gloves2color2x` | `farGloveRgb2` |
| 381 | `gloves2color3x` | `farGloveRgb3` |
| 382 | `shoes1color1x` | `nearShoeRgb1` |
| 383 | `shoes1color2x` | `nearShoeRgb2` |
| 384 | `shoes1color3x` | `nearShoeRgb3` |
| 385 | `shoes2color1x` | `farShoeRgb1` |
| 386 | `shoes2color2x` | `farShoeRgb2` |
| 387 | `shoes2color3x` | `farShoeRgb3` |
| 388 | `socks1color1x` | `nearSockRgb1` |
| 389 | `socks1color2x` | `nearSockRgb2` |
| 390 | `socks1color3x` | `nearSockRgb3` |
| 391 | `socks2color1x` | `farSockRgb1` |
| 392 | `socks2color2x` | `farSockRgb2` |
| 393 | `socks2color3x` | `farSockRgb3` |
| 394 | `capecolor1x` | `capeRgb1` |
| 395 | `capecolor2x` | `capeRgb2` |
| 396 | `capecolor3x` | `capeRgb3` |
| 397 | `scarf1color1x` | `scarf1Rgb1` |
| 398 | `scarf1color2x` | `scarf1Rgb2` |
| 399 | `scarf1color3x` | `scarf1Rgb3` |
| 400 | `scarf2color1x` | `scarf2Rgb1` |
| 401 | `scarf2color2x` | `scarf2Rgb2` |
| 402 | `scarf2color3x` | `scarf2Rgb3` |
| 403 | `wings1color1x` | `wing1Rgb1` |
| 404 | `wings1color2x` | `wing1Rgb2` |
| 405 | `wings1color3x` | `wing1Rgb3` |
| 406 | `wings2color1x` | `wing2Rgb1` |
| 407 | `wings2color2x` | `wing2Rgb2` |
| 408 | `wings2color3x` | `wing2Rgb3` |
| 409 | `tailcolor1x` | `tailRgb1` |
| 410 | `tailcolor2x` | `tailRgb2` |
| 411 | `tailcolor3x` | `tailRgb3` |
| 412 | `weapon1color1x` | `nearPropRgb1` |
| 413 | `weapon1color2x` | `nearPropRgb2` |
| 414 | `weapon1color3x` | `nearPropRgb3` |
| 415 | `weapon2color1x` | `farPropRgb1` |
| 416 | `weapon2color2x` | `farPropRgb2` |
| 417 | `weapon2color3x` | `farPropRgb3` |
| 418 | `shieldcolor1x` | `shieldRgb1` |
| 419 | `shieldcolor2x` | `shieldRgb2` |
| 420 | `shieldcolor3x` | `shieldRgb3` |
| 421 | `wrist1color1x` | `nearWristwearRgb1` |
| 422 | `wrist1color2x` | `nearWristwearRgb2` |
| 423 | `wrist1color3x` | `nearWristwearRgb3` |
| 424 | `wrist2color1x` | `farWristwearRgb1` |
| 425 | `wrist2color2x` | `farWristwearRgb2` |
| 426 | `wrist2color3x` | `farWristwearRgb3` |
| 427 | `knee1color1x` | `nearKneeRgb1` |
| 428 | `knee1color2x` | `nearKneeRgb2` |
| 429 | `knee1color3x` | `nearKneeRgb3` |
| 430 | `knee2color1x` | `farKneeRgb1` |
| 431 | `knee2color2x` | `farKneeRgb2` |
| 432 | `knee2color3x` | `farKneeRgb3` |
| 433 | `faceshadowcolorx` | `faceShadowRgb` |
| 434 | `tintcolorx` | `bodyTintRgb` |
| 435 | `tintspecialcolorx` | `effect1TintRgb` |
| 436 | `namecolorx` | `nameRgb` |
| 437 | `chatcolorx` | `chatRgb` |
| 438 | `bubblecolorx` | `bubbleRgb` |
| 439 | `bubblecolor2x` | `bubbleSecondaryRgb` |
| 440 | `bgtintcolorx` | `backgroundTintRgb` |
| 441 | `bgcolor1x` | `backgroundPrimaryRgb` |
| 442 | `bgcolor2x` | `backgroundSecondaryRgb` |
| 443 | `fgtintcolorx` | `foregroundTintRgb` |
| 444 | `tintspecialcolor2x` | `effect2TintRgb` |
