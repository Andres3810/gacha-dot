# Character Customizer 28001: frame and control map

**112 physical frames, 26 entries with logic and 693 press-handler registrations.** The [control table](ui-customizer.tsv) identifies each registration by **frame of registration and ordinal**. Its 1,001 rows distinguish variants with different targets. Individual controls were identified for **428 of the 445 fields** in the [character dictionary](character-state.md#dictionary-of-all-445-fields). The remaining 17 are listed below. A bulk import does not count as 445 individual controls.

## Locating a subsection

**Frame** is counted from 1 within the 28001 symbol. **Page** is the logical number communicated to the interface updater; **[index]** is a position from 0 within the *one* character record. They're not interchangeable. For example, the 82 frame opens the 14 page; its rear effect selector modifies [263], not [82] or [14].

| Inclusive frames | Page | Registrations | Subsection | What can be changed or opened |
|---|---:|---:|---|---|
| 1 | 0 | 10 | Entrada y cierre | Nine accesses: templates, body, head, clothing, props, dialogue, pets, objects and profile. Close back to 1, sane and save; thumbnail reads [10], does not edit. |
| 2–5 | 1 | 17 | Plantillas | Family, pagination, ten boxes, copy scope and color policy. Taking the snapshot of undoing when entering is a reading. See **Lot P**. |
| 6–10 | 2 | 23 | Cuerpo y pose | Icon [13]; body size [15 -> 14] or width only [14]; head [78 -> 77] or width only [77]; head orientation [79], hands [82,83], twist [17], mirror [18], shadow [19], skin [279,280]. Child 26707 chooses [16]. |
| 11–15 | 3 | 40 | Cabello | Five pieces: rear [23], front [22], loose [24], tail [25] and lock [26]. Gallery, steps, three channels per piece [281-295], two independent colors [296,297] and three joint applications. |
| 16–20 | 4 | 32 | Ojos | Shape and RGB of eyes [27,28; 298-303], pupils [31,32; 304-307] and eyebrows [29,30; 308-311]. The first control of each pair governs both sides; the second, only the second. |
| 21–25 | 21 | 27 | Rostro | Mouth [33; 328-330], nose [75; 326,327], flushing and position [76,80; 324], look [72], eye reflex [73], head shape [74], capillary reflex [204] and facial shadow [94; 433]. Only mouth and nose open gallery here. |
| 26–30 | 18 | 22 | Expresión | Twenty squares and two page arrows. Choose type **[203]**; the expression determines drawing orders, does not rewrite individual eye IDs. |
| 31–34 | 5 | 13 | Elegir ajuste de cabeza | Twelve targets with presence gate and a reset of the 60 bank fields. Select target opens 35 without writing its parameters. |
| 35–38 | 23 | 11 | Ajustar cabeza | Five pairs of arrows and one reset per target; see the lower matrix. |
| 39–43 | 6 | 43 | Adornos de cabeza | Hat [38; 331-333], glasses [34; 312-314] and four ornaments [39-42; 334-345]. |
| 44–48 | 7 | 35 | Adornos de cara y cuello | Three ornaments [35-37; 315-323], two scarves [60,61; 397-402], emblem [92; 325] and cyclical position of the emblem [93]. |
| 49–53 | 8 | 36 | Ropa de torso | Shirt [43; 346-348], jacket [44; 349-351], sleeves [45,46; 358-363], belts [53,54; 370-375]. |
| 54–58 | 9 | 36 | Ropa de piernas | Pants [47,48; 364-369], socks [49,50; 388-393], footwear [51,52; 382-387]. |
| 59–63 | 10 | 36 | Espalda y manos | Layer [59; 394-396], tail [64; 409-411], wings [62,63; 403-408], gloves [55,56; 376-381]. |
| 64–68 | 19 | 36 | Articulaciones | Manners [65,66; 352-357], wristbands [57,58; 421-426], knee pads [90,91; 427-432]. |
| 69–72 | 20 | 13 | Elegir ajuste de ropa | Twelve targets and reset of the 60 fields of this bank. Choose open 73. |
| 73–76 | 22 | 11 | Ajustar ropa | Five pairs of arrows and one reset per target. The two wings share **a** transformation. |
| 77–81 | 11 | 48 | Utilería | Near hand [67; 412-414], distant [68; 415-417], shield [71; 418-420]. Scale/turn: [84,86], [85,87], [88,89]; X/Y offset: [271,272], [273,274], [275,276], respectively. |
| 82–85 | 14 | 33 | Efectos y animación | Two layers reuse the same panel; body tint [95,434], blinking [103], wing animations/layer/tail [104-106] and front/posterior hair [277,278]. |
| 86–89 | 16 | 17 | Visibilidad y orden | Outline [96]; twelve switches [223-234]; head order [20]; three temporary parts views. It's not three ordinary poses. |
| 90–93 | 15 | 14 | Diálogo del personaje | Name and message sources, sandwich, emote and style [235-239]; RGB name, message and two sandwich channels [436-439]. There is no message content editor in these 14 controls. |
| 94–96 | 12 | 42 | Lista de mascotas | Twenty edit/copy boxes, twenty favorite and two mode controls. In editing, open a checkbox to set [102] and move to 97. Bookmark type your number, or 0 when unmarking it. |
| 97–99 | 13 | 39 | Detalle de mascota | The character record retains [216-222]; appearance, name and dialogue belong to the pet. Changing the model does not change the number of equipped pet. |
| 100–102 | 25 | 32 | Lista de objetos | Thirty squares and two mode controls. In editing the entity is chosen and 103 opened; in copy source and destination are chosen. **No character index.** |
| 103–107 | 26 | 15 | Detalle de objeto | Model, four RGB, intensity/RGB of tint, displacement Y, outline and shadow of the chosen entity. **No character index**, including shadow. |
| 108–112 | 17 | 12 | Perfil | Five main tickets [0-4], five additional tickets [5-9], avatar [10], club [11] and title [12]. Open query view, import and export are different actions. |

**Why these ranges are equivalent.** In the binary with SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`, the definition of 28001 declares 112 frames and contains 112 frame end marks. There are 25 entry tags after the first one. The 26 beginnings of the table match the high 26 frame logic. The other **86** only finish the frame: in the timeline of the panel they have no label, placement, removal or new high. A range expresses **the same composition and section**, not a new execution of its initializer in each frame nor the immobility of its children. Entering directly by number in the middle of the stretch is not the accredited ordinary navigation.

**Tips: selection within the panel.** The panel is still in 77 while opening `opencustom` **27315:2**. G50 y G51 use the family 37 of **27250**, but choose fields and colors **different**; G52 Use the family 38 The shield. There are 20 boxes per page and two navigation addresses; moving page does not change the computer. Select updates the piece without automatically closing; closing and removing are different actions. All three adjustment banks show scrolling, scaling and turning of each piece. **UNVERIFIED** a mirror or individual layer for one piece in 77: do not confuse them with general mirror [18], pet order [217] or front/poster effect switching of 82.

In pets and objects, the same gallery serves G53/G54; it does not write the ID of another piece of character. The **28343:2** wheel offers 336 boxes: four channels in `colorsx:5` for entity colors (C161-168); one in `:3` for tint (C175/176); four in `:6` for pet name, message and snack (C187-190). Choosing a color keeps the wheel open. The poses are chosen in the 26707 child of Body, not in the G gallery.

**Inherited navigation.** The closure (24590 symbol) remains placed from 1. In 11-38 the five head tabs are preserved: destinations 11, 16, 21, 26 and 31. In 39-76 seven are preserved: 39, 44, 49, 54, 59, 64 and 69. In 77-107 six are preserved: 77, 82, 86, 90, 94 and 100. They don't count at the top of each row again. When entering by 11 or 39 the last subsection of that family is consulted; 77 dispatches according to the special branch. Initial accesses to dialogue, pets and objects pass through 77 with 4, 5 and 6 branches. The registered logical pages are 0-23 and 25-26: **24 is not a subsection of 28001**.

## Checking a control in the TSV

The key is `(frame_alta, registro, variante)`: the ordinal starts in 1 and follows the pulsation log order of that initializer. A variant is a branch of the **itself** button (objective, layer or copy mode), not another control. Field names are the publics of the dictionary. The two writing columns are decimal lists of zero base indexes; they include demonstrated side copies. `escribe_al_pulsar` corresponds to the panel handler; `escribe_al_aplicar`, at the indicated step, confirmation or collaborator. They do not involve two delay frames. `-` means "without individual destination in this column"; a batch operation, reading, browsing, reorganisation or entity editing does not therefore become an individual writing. The gate refers to **to the** input button, not to all routes reaching the field.

### Physical identity: from panel to receiver to target

`control` describes the action. **`instancia_receptora` gives the exact public name**, relative to the 28001 panel, of the instance receiving the record. **`símbolos` describes the logical path of the work, not the physical path of the button.** In that column, **0 is a convention for the root of the document: there is no sprite with CharacterID 0**. It also does not designate the character index [0].

| TSV columns | How to read them |
|---|---|
| `instancia_receptora`, `CharacterID_ruta_receptora`, `depth_ruta_receptora` | From 28001 in `frame_alta`, browse the names separated by point. In the same position of both `>` lists are the CharacterID placed and its local **depth to his parent**. The last one is the receiver (wrapper control). The depths are not added. |
| `instancia_blanco_interno`, `CharacterID_ruta_interna`, `depth_ruta_interna` | Continuation **from the** receiver. The last ID is the structural white leaf or, if there is no accredited exclusive one, a placed component. `empty` is an existing placement without a public name, not such an instance. You don't invent a name for a form. |
| `frames_del_receptor`, `evidencia_hitbox` | `;` separates **alternatives aligned in the four internal route** columns and frames. The frame numbers here are **of the** receiver, not of the panel. `-` in an internal path indicates that the frame is empty. `NO VERIFICADO` in evidence distinguishes "identified components, without demonstrated exclusive hitbox" from an unsolved receiver. |

**Examples to contrast in the table:**

| High, record | Receiver: name (CharacterID @ depth) | Internal target (CharacterID @ depth) |
|---|---|---|
| 1, 1: closure | `closebt` (24590 @ 42) | Unnamed layer (24589 @ 4) -> nameless form (24588 @ 1). The layer is over the presentation and has alpha zero multiplier. **Neither 28001 nor 0 are your hitbox.** |
| 6, 13: head orientation | `posemore` (26721 @ 151) -> `leftheadrotbt` (24589 @ 21) | Form without name (24588 @ 1). The log is in the internal button, not in all `posemore`. |
| 94, 3: first pet | `studiopet1` (27771 @ 47) | `petbt` (4277 @ 9) -> nameless form (4276 @ 1). Do not confuse with the record 23: `petbt1` (4277 @ 271) is placed **directly in 28001** And mark the favorite. |

**Checkout result.** The 693 receivers per registry were solved in the dictionary and list of placements: 670 direct routes and 23 nested (11 body and 12 pet dialog). Each of the **1.001 rows**, including its variants, in the high frame and along its equivalent stretch. **932 rows** lead to a single leaf receiver and **41** to a layer of button superimposed on closure or pet. They are **structural** targets; no pointer tests were executed.

In the remaining **28 rows,** also verified the names, IDs and depths of the receiver and its contents. **UNVERIFIED** an exclusive target: in 26 reset rows a fixed shape is superimposed and the field `textx`, whose ID changes in the local 2 frame. In two copy selection rows, the indicator contains form and text in the local 1-20 frames (buckles) or 1-30 (objects), and no placement in 21 or 31, respectively. There are six records with variants, **no 28 unknown** receivers. The effective target under one point, the spread of the event and the effect of running overlaps are not deduced from a CharacterID.

### From the receiver to the data

| Path | What to follow from control to data |
|---|---|
| **H**: numerical step | The pulsation assembles a ID of operation and, normally, a sense. The root updater consumes both during pulsation and rearms the repeat waiting. The editor writes in the active slot (1-10), except for explicit owners. The 1/2 sense is that of the dispatch, **no** a universal sign; there are inverted axes, directionless cycle buttons and return limits. A ID H is not a record index. |
| **G**: gallery | The ID chooses one of 56 branches. The 27315 symbol offers 20 boxes per page; the piece is the plus 20 box for each previous page. Remove requests 0, not the first box. The excess of the last page is disabled and it is hidden to remove in the connected branches G26, G32, G33, G53 and G54. Choose page or close **no** select piece. |
| **C**: color | The button chooses a color ID. The root solves **field and owner**; the 28343 palette allows to change channel and the sample applies the RGB to the solved destination. A ID C is not the RGB, the sample number or the record index. The table describes the channel opened by that button; if it is switched inside the palette, the new channel will govern. There are restrictions on skin-dependent samples. |
| **Direct / Delegate** | A switch can write immediately; a text, pose, catalog or profile selector may not write until the choice. Restoration, copying, import and export operations have different contracts. |

**Verification examples.** `(16,1)` opens G6: at the press resets the expression [203] to 1 and **only when choosing** type both eyes [27,28]. `(16,2)` also resets [203], but G7 only writes [28]. In bilateral color, each sample on the first side replicates the same channel on the second; the inverse does not occur. This applies to eyes, pupils, eyebrows, sleeves, pants, socks, shoes, wings, gloves, shoulder straps, wristbands and knee pads, **no** for two belts, two scarves or two hand objects. Individual samples usually require present part. Gate exceptions: C28 writes [306] but consults [31], not [32]; C44 and C45 writes [319] and [320] but consults [35], not [36].

In hair, C142 applies [281,284,287,290,293]; C143 applies [283,286,289,292,295]; C155 applies [282,285,288,291,294]. They are three separate joint operations to open the individual sample of the back piece, even if they share the first field. The color reflection [297] is also not the drawing selection [204].

## Adjustments: resolve the target before the axis

On 31 or 69, check that the part ID is positive, select a target from 1-12 and open 35 or 73. The table gives the five indices **in order: X, Y, X scale, Y scale, rotation**. The TSV resolves each arrow by target, including its secondary destinations. An individual reset writes only the target's five fields. A group reset writes all 60 fields in the bank, even when the part is absent. It does not clear IDs or colors.

| Objective | Head: enabling part | Five 35 indices | Clothing: enabling part | Five 73 indices |
|---:|---|---|---|---|
| 1 | Flecillo [22] | 205,206,207,208,213 | Hat [38] | 147,148,149,150,151 |
| 2 | Chest [26] | 209,210,211,212,215 | Glasses [34] | 152,153,154,155,156 |
| 3 | Loose hair [24] | 248,249,250,251,214 | Head ornament 1 [39] | 157,158,159,160,161 |
| 4 | Coleta [25] | 252,253,254,255,256 | Head ornament 2 [40] | 162,163,164,165,166 |
| 5 | Mouth [33] | 137,138,139,140,141 | Head ornament 3 [41] | 167,168,169,170,171 |
| 6 | Nose [75] | 142,143,144,145,146 | Head ornament 4 [42] | 172,173,174,175,176 |
| 7 | Eye 1 [27] | 107,108,109,110,111 | 1 facial ornament [35] | 177,178,179,180,181 |
| 8 | Eye 2 [28] | 112,113,114,115,116 | 2 facial ornament [36] | 182,183,184,185,186 |
| 9 | Pupil 1 [31] | 117,118,119,120,121 | 3 facial ornament [37] | 187,188,189,190,191 |
| 10 | Pupil 2 [32] | 122,123,124,125,126 | Layer [59] | 257,258,192,193,194 |
| 11 | Ceja 1 [29] | 127,128,129,130,131 | Tail [64] | 259,260,195,196,197 |
| 12 | Ceja 2 [30] | 132,133,134,135,136 | Any of the wings [62] or [63] | 198,199,200,201,202 |

In 35, the arrows of the 7, 9 and 11 targets also write the corresponding axis of 8, 10 and 12: **X and twist change sign; and both scales are copied**. The arrow of the second member does not touch the first. Example: move the first eye in X type [107,112]; restore only that eye leaves [112] intact. The reset sets X/Y to 0, scales to 1 and turns to 0, except [213], whose reset value is 1.

## Other dynamic bindings

| Frame / symbol | Selection and Accredited Effect |
|---|---|
| 6 / 26707 | Twelve pose buttons and 50 pages: [16] = box + 12 x (page - 1), values 1-600. The two page arrows and the two family arrows navigate without writing the pose (14 families). The same widget in the studio directs [16] to the actor chosen there. |
| 26 / 28001 | [203] = box + 20 x (page - 1), two pages, 1-40. Contrast an expression selection with 1 reset by **** Eye Shape controls of 16. |
| 82 / 28001, 27315, 28343 | The two layer buttons don't write a record. For **piece, X, Y scale, X scale, Y scale, twist, intensity, RGB**, the front branch uses **[97,261,262,98,99,269,100,435]**, the rear **[263,264,265,266,267,270,268,444]**. Same surface, different destinations; they are not contiguous ranges. |
| 86 / 28001, root | The twelve switches follow the order [223-234]: head, face, hair, body, shoulder and hand close, shoulder and hand far away, thigh and foot close, thigh and foot far away. [20] 1 -> 2 -> 3 -> 1. All three map modes keep pose, zoom, width, height and order; write [16] = 601/602/603 and [14,15] = 1; only the third forces [20] = 4. Zoom is transient. [Entry and return](character-state.md#map-override-inputs-and-outputs): closing and sanitizing do not restore the backup. |
| 94 y 97 / 28001, 27847 | Two owners: [102] is the character's link to the pet; [216,217] are its shadow and order regarding the character and [218-222] its X/Y, scales and twist. The G53 gallery uses the pet derived from [102]; editing by steps, its four colors, tint, outline, name and dialog styles/colors use the chosen pet. In the ordinary flow open the box makes them match. In copy attributes are duplicated between two pets, not those fields of the character. The name keyboard in this mode **does not type [0]**. |
| 100 y 103 / 28001, 27315 | Box 1-30 -> object entity; G54, H217-219, H223 and the object RGB point there. Copy includes model, tint, Y, outline, shade and colors. Neither the cell number, H223, nor the model are [21] or [101]. |
| 108 / 27847, 27964, 28000 | Confirm name, birthday, age, biography and author writes [0-4], respectively. In 27964, confirm favorite color, food, place, personality and occupation writes [5-9]; **[5] is** text, not palette. The 28000 selector, in its views 2/3/4, writes avatar [10], title [12] or club [11] when choosing; the 2 template club does not change [11]. |
| 108 / 28413 | The import entry delegates the deed to the importer. The export one builds the code reading [0-444]; it does not write those 445 values or generate an image. Opening the query view (28179) is also not a text control. |

### Group P: presets and first-slot variants

In 2, the 26532 selector changes the catalog family, not the character club. There are ten boxes per page; the ID within the family is box + 10 x (page - 1). The 1 family has eight pages and 2-40 have one each; arrows cross the family border. The first box on the first page of the 1 family opens the 26526 randomized. In the 40 family, the first ordinary action opens a fact record (26618); applying from it returns to the copy path. The number of **non-** boxes shows that they all contain different or valid templates.

| Applied mode | Destinations of the local importer on the record; not individual buttons |
|---|---|
| 1: complete | [0-19] y [21-278]. The **token input 20** goes to an auxiliary shadow, not to `headOrderFrame` [20] or to [216]. With colour policy 1 or 3 are added [279-444]. Do not confuse with the local load of a slot, which does replace [20]. |
| 2: clothing | [43-66] and [192-201]; only with 1 policy are added [346-411]. It does not include, by name likeness, all clothing settings. |
| 3: hair | [22-26] and [204-215]; only with 1 policy are added [281-297]. |
| 4: color | With 1 or 3 policy apply [281-444]; **no** [279,280]. The inclusion control cycla policies 1 -> 2 -> 3 -> 1; when entering 3 selects 4 mode and when returning to 1 selects 1 mode. Changing policy does not yet apply a template. |

**Randomizer 26526.** These are sets of scripts of the **buttons form**, including values that are set to zero. They are not allowed ranges of IDs or a sample of the results.

| Form Control | Written Indices |
|---|---|
| General | [22-68], [71], [75,76], [90,91], [97], [263] |
| Head / only hair / only factions | Head: [22-34], [36,38,40,41,76]. Hair: [22-26]. Factions: [27-33,76]. |
| Top/subset/bottom subset | Clothing: [43-53,55,56,59,60,62-64]. Higher: [43-46,55,56,59,60]. Lower: [47-53,64]. |

Some second members take the value of the first **member of the 1** slot, not necessarily the active slot: do not generalize the bilateral rule of random arrows. In the same window, all three **handheld** batch color applications have verifiable masks. Be **B** the set of 46 indexes: 298, 301, 304, 306, 308, 310, 312, 315, 318, 321, 326 and all multiples of three displaced in one from 328 to 430 inclusive (328, 331, ..., 430). In the table, adding one or two means doing **to each** member, not taking the interval between ends.

| Manual lot | Fixed character destinations | Fields that add your scope selector |
|---|---|---|
| C178 (origin [346]) | B | 2 mode: [281,284,287,290,293,296,297]; 3 mode: [279]; 4 mode: both sets. |
| C179 (origin [347]) | B plus one per member | 2 mode: [282,285,288,291,294]; 3 mode: [280]; 4 mode: both sets. |
| C180 (origin [348]) | Remove 304,306,308,310,326 from B, add two to each remaining member and add [325]: 42 destinations. Two additional scripts to channels without position on the record are not counted. | 2 mode: [283,286,289,292,295,296]. |

1 mode does not add fields in any of the three batches. The other seven **Chromatic Random** buttons reach an applicator whose body is not recovered in the available reading: **UNVERIFIED** destinations and distribution. The fields of C178-180 are not attributed to them by analogy.

## Coverage and limits

### Equipped part, gallery and color swatch

For the audited hash the G1-G56 **thumbnails already have a graphical selector in UI**. They are not `character` captures, a PNG per button or 112 image pages. On the panel, the container of the current piece places `itemx` (27250). In the gallery, 27315:2 places twenty cells `itemx1`...`itemx20` (27307); its enabled frame contains the same 27250, separated from the button. First the **** family frame of 27250 is chosen; then, the **ID piece** in each `itemx` child and, if placed and directed, `itemx2`. The cell value is 20 x (page - 1) + ordinal from 1. The zero of removal does not consume a cell. The child matrix is part of the thumbnail (e.g. both sides of the eyebrows); do not center each sub-piece separately.

| Gallery (G) | 27250 family frames in that order | Content |
|---|---|---|
| 1-9 | 1, 2, 3, 4, 5, 6, 7, 8, 9 | Back, front, loose, ponytail and lock; eyes and pupils on both sides |
| 10-15 | 10, 10, 11, 39, 12, 13 | The eyebrow gallery features **both**; the equipped part uses 43 or 44. Mouth, nose, hat, glasses |
| 16-25 | 14 x 4, 15 x 3, 16 x 2, 17 | Head/face ornaments, scarves and emblem |
| 26-37 | 18, 19, 20, 21, 22, 22, 23, 23, 24, 24, 25, 25 | Shirt, jacket, sleeves, belts, pants, socks, shoes |
| 38-49 | 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 36 | Layer, tail, wings, gloves, shoulder straps, wristbands, knee pads |
| 50-56 | 37, 37, 38, 40, 41, 46, 46 | Props, shield, pet, object, front/back FX; on the panel these last four branches have their own container |

Secondary layers do not always have the same domain: 97/66 frames shirt, 57/53 jacket, 93/91 sleeves, 124/127 socks. Do not extend the last drawing or infer new pieces along the length of the bank. The data that limits navigation is different from the data that proves art. An absence of historical coverage after the last layer frame is **UNVERIFIED**, not license to duplicate it. If the main bank or an item is missing, it does not deliver art, keep the button accessible, numbered and selectable. Expressions, poses, templates, adjustment views and the identity selector are not G1-G56: do not extrapolate this recipe or withdraw its previous behavior.

**Color Box.** For each action row C of the [Control table](ui-customizer.tsv), the character's first `escribe_al_aplicar` position is the source of the RGB presentation on that branch; the others are copies when applied, not additional samples. There are **164 records/165 variants of the character**, 162 different fields (279-439 and 444); other 14 records belong to entities. To obtain the exact box is composed the matrix of each placement up to the **receiver leaf visual** in the active frame, with the 28001 record of the plane. The scale of the NO leaf is the scale of the push button. The edge is outside the ink leaf.

In G1-G52 pieces, except for the following exceptions, the initial field of the piece and successive channels are presented in `<contenedor>.colorx1.colorx`, `colorx2.colorx`, `colorx3.colorx`, only those that exist and have a link. Containers per G are, by groups of table: `rearhairx fronthairx backhairx ponytailx ahogex eyesx righteyex pupilsx rightpupilsx`; `eyebrowsx righteyebrowsx mouthx nosex hatx glassesx`; `other1x other2x other3x other4x accx1 accx2 accx3 scarfx1 scarfx2 logox`; `shirtx shirtexx sleevesx rightsleevex beltx1 beltx2 pantsx rightpantsx socksx rightsocksx shoesx rightshoesx`; `capex tailx wingsx rightwingsx glovesx rightglovesx shoulderx rightshoulderx wristsx rightwristsx kneex rightkneex`; `weaponx rightweaponx shieldx`. The TSV unambiguously identifies the C button and index even where the numbering or name of the button differ.

| Fields or action | Ink Path in 28001 |
|---|---|
| 279, 280 | `skinx.colorx.colorx`, `skinx.colorx2.colorx` |
| C142, C143, C155 | `allbasex.colorx.colorx` reads 281, `allfadex.colorx.colorx` reads **283**, `alloutlinex.colorx.colorx` reads **282** |
| 296, 297 | `hairaccx.colorx.colorx`, `hairhighx.colorx.colorx` |
| 324, 433 | `blushcolorx.colorx`, `faceshadowcolor.colorx.colorx` |
| 434; 435 o 444 | `tintcolor.colorx`; `tintspecialcolor.colorx` according to layer |
| 436-439 | `namecol`, `chatcol`, `bubblecol`, `bubblecol2`, each followed by `.colorx.colorx` |

The pet ink is in `petcol1`...`petcol4` and `tintpetcolor`; its dialog uses the four dialogue receivers under `petpopupchat`. The object is in `objectcol1`...`objectcol4` and `tintobjectcolor`. Each continues for `.colorx.colorx`. Only present the value of the chosen entity if known. **UNVERIFIED:** pixel-to-pixel equivalence with AIR, interactive tour of all IDs and color defaults of non-initialized entities.

* **Evidence of structure:** 26 beginnings + 86 continuations = **112/112**, no gaps or overlaps. For the 693 records, the receiver was contrasted with the frame placement; the internal 6 and 97 receivers were also contrasted with the 26721 and 27833 symbols. The 25 tags were used to check jumps, not to deduce character indices.
* **Link evidence:** the **693** pairs other than the first two columns of the TSV match the sum of "Highs". The binding of its writing columns contains **423** different indexes, including [16] by the map. Regular post credits [16] as well; the five additional 27964 entries provide [5-9]. Result: **428/445**, without adding readers, massive imports, healers or copies of entities. 693 does not include children's own highs or are 693 editable properties.
* **No individual control accredited in 28001 (17):** [21] character object shadow (H80 exists in the dispatch, but the 103 button uses H223); [69,70] sizes other than props scales [84,85]; [81] nose position other than [142,143]; [101] object pose; [240-247] and [440-443] belong to background/first plane, with separate selector 28303. They are not empty or out of format. The entire mask can write them down. **UNVERIFIED** that any index without a button here lacks an editor in the rest of the application.
* **UNVERIFIED running:** reach by click from each branch with any previous status, repeat or transition times, random results, persistence after closing the player and remote services. The composition of the panel, the destinies of its writings and the indicated static gates were verified by local reading. This map does not specify scenario geometry.

## Counters and editing indicators

**The initial text in a definition is not the editor state.** For the audited hash the main refresh writes to **133 text paths** in 28001: 127 numeric or status paths and six sample or name paths inside the two dialogue previews. The last six are not counters. Add **six** paths controlled by local navigation to the 127: preset page, pose page and family, expression page and two adjustment headings. Resolve the resulting 133 indicators by **section and instance**, not by looking for a button with the same name or reading a denominator from the artwork. Five profile fields and twenty pet names are data, not counters or translation keys. Continuation frames share their entry's contract and do not change the page index.

In the list of binary placements of the SWF **607 pairs path/frame** were cross-checked along the 112 frames: the 133 paths end in **124 different editable definitions**. The two 27315 and four 28000 leaves (three pagers and one club name) were also verified. This proves the physical identity of the field, not a AIR script.

| Entry into 28001 | Readings of indicators, in logical order |
|---|---|
| 2, 6, 26 | Templates: Family page (8 pages on the first; 1 pages on the other pages). Body: icon [13], body height [15] and head height [78], orientation [79], hands [82,83], shadow [19], turn [17] in degrees and mirror [18]. The heights are not the widths [14,77]. Poses: 12 page options about 50 and family according to **1,7,9,11,13,15,18,20,24,26,32,36,43,45** beginnings. The family arrow leads to the first page of the destination family. Expressions: 20 page about 2. Navigate does not equip; an off-page mark is not drawn in a box on another page. |
| 11, 16, 21 | Hair: [23,22,24,25,26]. Each eye, pupil and eyebrow has its own field: [27,28], [31,32], [29,30]. Face: mouth and nose [33,75], flush and position [76,80], look and shine [72,73], head shape [74], capillary reflex [204], facial shadow [94]. |
| 39, 44, 49, 54, 59, 64 | One counter per piece of G14-G49 according to the family table; in 44 also the emblem position [93]. Do not confuse two overlapping garments with two linked sides. In 54 there is a static discrepancy: the original script for the second leg sign reads the first, but its selector and gallery edit **[48]**. The viewer presents [47] and [48] independently to report the actual selection. |
| 31/35, 69/73 | Only one part is enabled in the target selectors. In detail: active target name and five readings of the [adjustments matrix](#adjustments-resolve-the-target-before-the-axis). X/Y positives bear sign; scales show step/maximum. [213] is **frame spin / 30**, not degrees. The other turns are presented in degrees. The two graphical scale witnesses follow their respective axes. |
| 77 | Three selectors [67,68,71]. The four adjustment texts reuse the same IDs in three instances: X/Y [271,272], [273,274], [275,276]; scale [84,85,88] and turn [86,87,89]. Show the actual scroll, do not add the sign of an initial example. |
| 82, 86, 90 | FX: the seven positions to even intensity of the previous layer table; **tint = step x 5 %**, also for [95]. Six independent indicators: [103-106,277,278]. Visibility and order are drawn with frames (no editable counters): [96], [223-234] and [20]. Chat: name/message, sandwich, emote, style [235-239]. Only the emote presents both the value and maximum **minus one** (0 represents absence). |
| 94/97, 100/103 | In 97: pet model equipped with [102], front/back order by [217], shadow [216], five settings [218-222]. Tint and four chat settings belong to the chosen pet. The original writing of the four character indexed chat labels by pet number; here they show **the same entity that edits those** arrows. In 103: model, vertical displacement, shadow and intensity of the chosen object, never character fields. For new local entities, the initial model is the ordinal, tints and Y object begin at zero, outline, object shadow and four pet styles in one. No copy of catalog names: the local name is displayed if it exists. In a copy the model is transferred, it is not recalculated from the target ordinal. |
| 108 and selectors | The five main data are read from the current slot. Identity selectors show current page and selection with 18 avatars, 24 titles or 20 clubs per page (15/3/2 pages in the multiple audited). The club name of the catalog is not reconstructed or redistributed. |

**Gallery 27315.** In the open view, the editables 27291/27293 report family and page, not 20 record values; the brand uses the local ordinal or its unmarked state. Cells do not contain a piece number editable. The native selector presents this information by means of title, pager, absolute ordinal and button selection status. It also displays selection/total, page-independent/total pages: exploring another page does not modify the first one. It's a viewer indicator, not another 27315 leaf. G1-G56 read the same domain as the pass and part choice; fixed maximums come from the session catalogue and the bank's dependents, available. In this UI, pets/objects offer 238/386 models. The viewer's access to the gloves or props bank does not prove what duplicate name is used by AIR. If the domain is not available, the value is retained without inventing a total. Colors, static text buttons, chat examples, thumbnails and ads are not new counters.


### Effects, dialogue, pets and objects

- **82, FX:** the two selectors are independent. [97] and [263] positive show and select the `fx` child of each container (113 models); zero hides it. The front item is drawn after the pose and the rear item before the shadow. X/Y, axis scales, parent rotation, intensity and RGB are detailed in [Other dynamic bindings](#other-dynamic-bindings). Zero intensity retains the colors of the drawing; **no** sets alpha zero. There is no additional amount or activation button.
- **90, Chat:** there are two different presentations. The actor shows the [238] emote from 2; the anchor depends on the head, mirror and exception of the 10 emote ([geometry](character-mapping.md)). The actor's chat is hidden in the Editor's pass. The **panel sample** has its own 2249 instance: [239] chooses the style, [237] the sandwich, [235,236] the name and message fonts and [436-439] the RGB of the name, message, fill and border. The length and number of lines of the message choose the inner variant; a line of 8-10 units uses the third. The client uses a short example of his own. Choosing a source or balloon **does not create a phrase in Home** or change the pose. The Studio dialog text is external to the 445 fields.
- **94/97, equipped pet:** [102] points to one of 20 records, not a species of among the selector's 238. [216] selects the shadow (0 the hidden), [217] the outer frame 1 in front / 2 behind, [218,219] add to the local record (-60,7), [220,221] are scales S and [222] degrees. The model, the four channels, the outline and the overall tint come from **that** record, not from the actor. In an initial inventory the models match the ordinals; changing the model or copying does not change the link. Delete the `chatpos` marker does not delete the pet or other appearances from the same leaf. An isolated **code does not credit** for the appearance of a pet from another inventory.
- **100/103, object:** the 30 tiles are independent of the character. The large sample uses the model, `c1`-`c4` channels, `c4` outline, 5 % step-by-step tint, 0-10 shadow and local Y = 176 + scroll position. The scroll arrows run -200...200 with return. X is retained from the register; the pass applies scales and turns of the entity, not the figure. In Studio there is also presence, coordinates, mirror, external scale and order by Y of the entity. In the **Home scenario there is no placement of the object being edited**; no link is created in [21], [101] or another token. There is object in the sample, not a new accessory in the hand. **UNVERIFIED:** rasterization parity, temporary Studio composition and visual correspondence of all models with AIR.

### Objects: two banks for two views in frame 103

The catalog box `objecta.objectx` (27851 -> 27249) and the large sample `objectbox.objectx` (27872 -> 4271) receive **the same model as the chosen entity**, not the character number or two copies of the icon. The second bank composes the pieces and shadow of the model. Its physical 400 frames do not extend the **386** models offered by the G54 gallery. The miniature 27849 mask and the large aperture 27871 have internal alpha **2/255**: used as geometric coverage. Applying it as opacity leaves a change of up to 2 levels per channel in the thumbnail without distinguishing the piece. When evaluating the selection, no change in the framebuffer is enough.

### Objects 103: showing the selection without closing the gallery


**Presentation.** The [object sample](../viewer/customizer/object_preview.gd) composes the model of the entity, not the illustration of the option. With G54 or the open palette, use the 27872 side record (-560, -10 on the panel); when closing, the detail is restored next to the actor. The extension of this side view to G54 and the adaptive frame are decisions of the viewer. The mask continues to delimit the sample. 1 scale is retained when possible; if not, it is reduced evenly and the record is adjusted only to include visible leaves, with four units of margin. **Then** applies Y: An intentional editing can move the object out of the opening. Outline, shadow and RGB follow the entity; change page does not equip. The character zoom, the saved model and the Home scenario are not changed.

### Objects 100: inventory, thumbnails and Copy

**Source & Owners** The entry indicated by the AIR descriptor of the APK 1.0.1 and its SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`, also present in the 28001 tree, was verified. The initialization of the 5 frame of the root assigns 30 records from ten fields, not 30 positions from the actor record. There are 30 initial models and 30 distinct color quartets. `savex` first saves the five numbers per object (model, intensity, Y, outline and shade) and then the five RGB per object (four channels and tint); when restoring **300/300** fields by position coincided. Horizontal/vertical scale and rotation are consulted separately in the scene presentation; they are not fields of this inventory or cloned. No scene values are assigned by deduction to an Object record. The viewer reads the new optional `modules.presets.objects` index; a local record takes priority over the default **your** box. Looking at a preset does not write its colors in the user file. An advertised invalid index is not treated as absent; a corrupt save is still protected against automatic save.

**Original drawing, by static reading.** `objpageupdatex` selects the model for each 1-30 box. In 28001:100 there are eight columns and four rows (eight, eight, eight and six objects). Each `studioobjectN` is 27852 at approximate scale 1,022; your child `objectx` is 27851 at 0,2754 scale. Inside are the 27849 mask at depth 1, the 27249 catalog illustration at depth 2 and the 20 depth edge. The mask reaches 19; the illustration uses the model frame between 386. **The application of the four RGBs to that illustration was not verified in the original list.** In 103, `objecta` uses 27851 again, while `objectbox` is 27872 and shows the different 4271 bank. The latter has physical 400 frames, not 400 models eligible. Four channels, `c4` concealment, shadow with ten frames or off, Y and tint intensity in steps of 5 % are credited there.

**Cause and decision of the viewer.** Frame selection was present; 27849 coverage in the local PNG is **0-2/255**, not the opacity of the object. Treated as ordinary opacity, **zero pixels** were played with difference RGB >=32 in **each of the 30 boxes** to 1180 x 760. Correcting only the coverage would recover the illustrations, but these do not represent a channel edition. The [grid](../viewer/customizer/object_grid.gd) composes the leaves of the 4271 model with the same look as 103, without dyeing the plate or cursor. In each mask adjusts the silhouette evenly and centered with margin; it retains the order of the leaves and draws the chosen shade. As inventory thumbnail does not apply depth shift Y: is saved and copied, and remains visible in the 103 scene sample. The 30 disjoint masks share a cover texture; no 30 viewer are created. The independent button record is kept, without deducing it from the thumbnail edge.

**Copy.** When entering edit and source mode is reset; the 31 frame of 27864 is empty. Copy switches the 27860 legend to its second state. The first click in a box saves the source and places the cursor in its frame; the next one copies the ten fields to the destination, refreshes the list, deletes the origin and returns to 31 **without leaving copy mode**. It doesn't change the character or enter 103. There is a different detail in the two cancellation paths: both the mode button and the indicator itself ask for **21**, not 31, and do not explicitly clean the origin. The 21 contains the mark in the 21 box: it does not represent an empty cursor. Go out and go back to 100 resets the status. **UNVERIFIED** the exact distribution of pointer events in AIR; Godot tests the superimposed receivers with clicks.
