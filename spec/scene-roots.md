# Visual roots

**Inspected binary:** SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`. Names and uses in `MainTimeline` were cross-checked against `SymbolClass`, placements, moves, removals and `ShowFrame` in the dictionary and main timeline. Screen numbers are **stage frames**, never CharacterIDs. A screen can contain several siblings with no enclosing clip. The [bundle](bundle-format.md) selects artwork roots, not the entire stage.

**How to read tables.** Root IDs are `DefineSprite` except the 30335 plate. " - " means **without** linked class, not without symbol. The `gacha_club_fla.` prefix is omitted except for `chara`, whose name is not prefixed. Box = `(xmin, ymin; xmax, ymax)` in local pixels 1x, rounded to 0,01 for presentation. The declared bounds of shapes, bitmaps and texts of all frames were joined together, applying matrices by level and mask ranges. It includes hidden children and hitboxes; it is not an alpha cut or the final screen size. The same definition can be placed many times. Layers = effective direct placements per frame, not number of rasterized leaves.

## Home, Studio and the Customizer

| Block/Instance | CharacterID: class | Frames | Local box | Layers and use |
|---|---|---:|---|---|
| Home Actor/Packaging | 24343 `chara` / 25166 `charhome_85` | 2 / 2 | -1043,03, -1038,40; 945,30, 845,47 (both) | They're different symbols. Both place body 24342, pet 2143 and hitbox 199. In the first frame, 24, 295 and 318 deps. The `character` module uses 24343, not the Home screen. |
| Colourable base | 24708 `backgreenscreen_57` | 30 | -519,70, -280,20; 516,40, 280,20 | Two clips per frame, `bg1` and `bg2`. Don't confuse with the image bank. |
| Background Home and Studio | 25165 `allbgs_84` | **495** | -535,55, -334,80; 537,32, 327,90 | 456 frames with a bitmap, 10 fill form with a direct bitmap and empty 29 (2-30); all non-empty to 1 depth, no direct sprite. For example, 24709 uses the `bgset4` fill bitmap. The bitmap of a filler is not an additional placement. |
| Close-up / interior selector | 25649 `foregrounds_10787` / 25648 `allforegrounds_10789` | 2 / 40 | -630,90, -353,30; 801,70, 348,15 / -630,90, -353,30; 614,80, 348,15 | The second frame of the wrapper places `fgx`. Inside there are 1-24 frame placements: clips, shapes and text; **no** are 40 PNG flat. |
| Top Bar | 25541 `topbar_10770` | 1 | -10,86, -8,53; 530,18, 67,58 | 22 layers: avatar, title, XP, coins, texts and controls. Keep chrome and portrait; name, level and figures are dynamic. |
| Slotbar / slot / selection | 25837 - / 25833 - / 25836 `selectchar_10866` | 1 / 1 / 11 | -53,50, -195,80; 79,80, 114,05 / -38,55, -36,25; 38,55, 36,28 / -34,48, -30; 95,04, 275,25 | 22 layers in the bar: background, ten slots, selection and ten 24589 controls. Inside each slot: 25682 frame shape, 25831 thumbnail and 25832 name field. |
| Lower navigation | 25905 `bottomselel_10870` | 3 | -569,49, -95,51; 506,45, 52,65 | 4-20 layers: base, bitmap `botbarpi`, group of labels, selection and buttons. |
| Customizer | 28001 `custbox_10886` | **112** | -1015,10, -290,80; 391,45, 381,50 | 22-104 layers; categories in the first frame, then panels, previews and controls. Do not use the common hitbox as an icon. |
| Background Selector | 28303 `bgsstudio_11288` | 3 | -1119,45, -83; 189,50, 456,25 | 2-60 layers: samples, page, selector, scale/translation controls and tint. It's not a second bank of backgrounds. |
| Palette / channels / marker | 28343 `colorwheelbox_11297` / 28327 `seelctsoclors_11300` / 28330 `colorpiicck_11303` | 2 / 7 / 337 | -160,65, -83,05; 1139,77, 581,95 / -150,29, -18,95; 226,76, 15,80 / -14,97, -15,86; 609,38, 500,79 | Closed/open panel, 3/353 placements; 336 color buttons in the second. The channels contain samples and labels; the marker has selection states, not 337 different colors accredited. |

**Shared backgrounds:** in Home (11 screen), `bgcol` and `bgx` are 24708 and 25165; in Studio (91), `bgcolx` and `bgxx` are the same IDs. `fggo` and `fggo2` place the same 25649; `bggo` and `bggo2`, the same 28303. The reading distinguishes the request by slot from the order by scene, as well as translation, scale and tint. **UNVERIFIED:** frame and mix visible after each user sequence.

**Icons versus controls.** In the first frame of 28001, the positions of the nine controls (all 24589) were contrasted with those of their graphs, in grid. In order of reading: 25898 presets, 25911 body, 25909 head; 25913 clothes, 11260 props, 25954 chat; 25915 pets, 25956 objects, 25907 profile. They are graphic clip IDs, not nine kinds of button. The label group is another child (25952). Frames, icons, states and samples can be composed from v2; native controls should be given focus, pulsation, hit testing, input and localized or variable text. For selectable colors use the [pallet contract](color-palettes.md), do not infer RGB from the frame index. **UNVERIFIED:** exact look with original font, pointer states and runnertime accessibility.

### Siblings of Home and the editor

The [stage plane](ui-layout.md) and its [exact table](ui-layout.tsv) identify **39 placements**, not 39 modules. Home and the editor share the main 11 frame. `custx` 28001 already contains the **nine** input menu accesses and states with a **six** header categories; no missing a sprite for six large cards. `adjustx`, the editor side selector and **novelty and gift blocks yes** are siblings previously absent. Neither the actor preview nor the top avatar graph is obtained from 28303. See [portrait mechanism and actions](ui-interactions.md) and [map of controls and fields](ui-customizer.md).

Unique CharacterID counts on the **closure all** frames: sprites (including root), PNG leaves, non-rasterized text leaves. Columns are not summable between rows. Short class under `gacha_club_fla`; " - " = no class link.

| Rol UI: instance | ID: class | Frames | Sprites / PNG / texts | What it provides |
|---|---|---:|---:|---|
| `top_bar`: `topbar` | 25541 `topbar_10770` | 1 | 7 / 358 / 9 | Avatar profile, title, XP, level and amounts. |
| `slots`: `charbar` | 25837 - | 1 | 61 / 99 / 1 | Ten instances of the same slot, not ten PNG. |
| `navigation`: `botnav` | 25905 `bottomselel_10870` | 3 | 19 / 18 / 35 | Navigation or controls under the actor. |
| `customizer`: `custx` | 28001 `custbox_10886` | 112 | 9646 / 13385 / 554 | Categories, subpages, selectors and previews. |
| `background_picker`: `bggo` | 28303 `bgsstudio_11288` | 3 | 33 / 119 / 23 | Background/front selector, not actor frame. |
| `palette`: `colorbox` | 28343 `colorwheelbox_11297` | 2 | 15 / 17 / 14 | Channels, samples and controls. |
| `home_beats`: `beatshome` | 24517 - | 32 | 1 / 16 / 0 | Decorative animation, conditioned by the configuration. |
| `news_banner`: `newsx` | 25568 `newsbanner_10776` | 62 | 8 / 289 / 1 | Tablet, portrait and carousel on the right half. |
| `gift_button`: `giftbt` | 25572 `gachahbt_10783` | 1 | 3 / 2 / 1 | Access to gifts next to the banner. |
| `tool_strip`: `adjustx` | 25576 - | 1 | 3 / 3 / 0 | Reserve slots, background, concealment, two zooms. |
| `free_gems`: `freegemsbt` | 25680 `freegemsbt_10807` | 2 | 3 / 27 / 3 | Reward block under slots; switch places when editing. |
| `editor_slot`: `leftchar` | 25842 `elfttchar_10868` | 2 | 59 / 97 / 2 | Displays a slot with name and arrows in edit. |
| `gift_panel`: `giftopen` | 28074 `gfitsopen_11268` | 2 | 16 / 41 / 33 | List, claim and confirmation of gifts. |
| `news_panel`: `newsopen` | 28117 `newsopen_11278` | 8 | 5 / 26 / 20 | Detailing/pagination of news. |
| `slot_exchange`: `clonego` | 28161 `switchclone_11280` | 2 | 72 / 121 / 23 | Exchange with reserve slots. |
| `home_profile`: `homeprofile` | 28179 `homeprofili_11286` | 2 | 11 / 397 / 17 | Character file with biographical data. |
| `restore_ui`: `fullbt` | 28345 `fullbt_11309` | 2 | 2 / 1 / 1 | Return surface after hiding UI. |
| `release_input`: `letgo` | 28347 `lletosog_11310` | 2 | 2 / 1 / 1 | Release surface during maintained adjustment. |
| `code_panel`: `importx` | 28413 `importexpoort_11311` | 5 | 23 / 337 / 59 | Import/export panel; not PNG capture. |
| `ad_panel`: `watchadx` | 28456 `watchadz_11321` | 2 | 16 / 40 / 21 | Ad/reward dialogue. |
| `ad_wait`: `pleasewaitad` | 28460 `pleasewaitad_11332` | 2 | 1 / 1 / 2 | Wait for the announcement. |
| `tutorial`: `tutorialopen` | 28645 `tutorialll_11338` | 9 | 45 / 70 / 36 | Help; can be opened to first income. |
| `music_transition`: `djtrans` | 28654 `musictransit_11378` | 196 | 4 / 3 / 1 | Transition animation, not audio file. |
| `rating`: `rategamego` | 28671 `rateigoamego_11382` | 3 | 7 / 9 / 11 | Valuation dialogue. |
| `player_profile`: `profilego` | 28729 `profillesec_11384` | 2 | 18 / 432 / 31 | Player profile, resources and units; other than 28179. |
| `loading`: `loadingx` | 28734 `loadingscree_11391` | 10 | 2 / 1 / 1 | Load transition. |

The plane also records four scene placements (three backgrounds and the actor wrapper), two work fields, two hidden diagnostic controls and five persistent global layers. They do not duplicate as `ui` roles. Exporting a panel does not implement the external service you could access. **UNVERIFIED:** services, final visibility in AIR and real-time transitions.

## Arcade and combat

The [plan of the four minigames and the](minigames-ui.md) expands the historical roles of 6.5a: it confirms bubble matrices, the two HUD runners, the memory board siblings and the preparation, confirmation and results frames.

**Games and Store Selection (6.9d.3).** In the 900 x 500 plane of the 50 frame, the 28917 background is recorded in (449,05; 298,95). The 29752 clip in (449,30; 251,05) contains the **joint illustration** 29742 and nine text passes; there are no four independent card sprites. The centers of the recipients of dance, pets, runners and memory are respectively in (133,35; 164,65), (348,55; 164,65), (560,25; 164,55) and (137,95; 343,65). Store: (775,50; 252,20). The 29755 counter is in (756,20; 407,65), the 29758 header in (711,10; 34,60). The sixth selection of the bottom bar is requested and the header is updated. The entrance to 50 does not ask for another track: it retains the previous BGM; in the ordinary tour from Home is the role `title` (30).

The card leads in the original to the 54 record: 29813 selects the game and 29821 the difficulty. 29838 shows **a single** record for the chosen difficulty; there is no global Easy/Hard selector in 50. The port advances the consultation of the eight records to the menu and retains the difficulty in each game. The 29786 store (1099,65; 292,55) opens in its 2 frame. The eight posts share 29777 and use 28728 -> 28705 for portrait (frame = ID unit); the 25170 cover mask should not be interpreted as opacity. The [prices and pages](../engine/crates/) contract is not inferred from the design terms. The background of Memory is 30524, with a 30523 shape, sibling of the board in 76. The combat selection of the port reuses the sand, without attributing parity with the selectors of the original. **UNVERIFIED:** pixel equivalence with AIR or existence of a Bits/gemes rate outside the audited store.

| Block | CharacterID: class | Frames | Local box | Layers and use |
|---|---|---:|---|---|
| Memory: board | 30526 `cardsgame_11701` | 6 | -337,08, -278,97; 630,32, 341,55 | 36 layers: 18 cards and 18 controls. |
| Memory: letter/faces | 30525 `cardsmmemroy_11702` / 25546 `allportraits_10778` | **9 / 276** | -52,40, -123,27; 53,03, 86,16 / -2,60, -2,50; 348,25, 504,60 | Back: 1 frame, with cover to 4 depth. Front: 5 frame, only `cardx` a depth 1. Each face is in two ways; do not confuse the face ID with that of a leaf. [Mechanics and boundaries](../viewer/minigames/memory_match.gd). |
| Mascot and Usagi: shared plate | 30335 - | Not applicable | -64,70, -34,70; 963,80, 588,30 | `DefineShape`, placed directly to 1 depth on the 72 and 74 screens. It indexates like leaf, not as a frame sprite. |
| Mascot: HUD / hollow | 30348 - / 30355 `rabbitbour_11664` | 1 / 84 | -530,70, -344,40; 527,60, 263,30 / -87,95, -160,64; 84,95, 35,60 | 72 display: HUD 22 layers; 14 hollow instances, 4-5 layers each, `bunny` child 30350. The buttons are different instances. [Mechanics](../viewer/minigames/mascot_whack.gd). |
| Dance: stage / HUD | 30190 - / 30258 - | 1 / 1 | -23,85, -331,45; 1052,75, 343,85 / -229,85, -9,70; 229,90, 49,70 | 70 display: a 30189 form on stage, seven layers in the HUD. |
| Dance: Lemo / Yuni | 30226 `lemooanni_11630` / 30232 `yuniannii_11631` | 70 / 70 | -167,06, -318,46; 146,40, 51,40 / -147,60, -333,31; 129,46, 19,34 | One form per frame and five different forms per dancer. They're not 140 bitmaps. |
| Dance: left / right panel / indication | 30214 `lefltdnance_11624` / 30207 `inpuutboox_11622` / 30249 `hshhowah_11636` | 21 / 21 / 17 | -102,90, -97,45; 109,30, 95 / -101,35, -91; 110,60, 91,39 / -38,35, -39,10; 41,70, 36,35 | A direct clip per frame; states are selected, the clock is not reconstructed from art. [Mechanics](../viewer/minigames/lemo_yuni_dance.gd). |
| Usagi: background / floor / front | 30358 - / 30364 - / 30384 - | 1 / 1 / 1 | -0,85, 1,80; 1746,75, 136,25 / -3,74, -1,50; 2837,18, 341,63 / -268,30, 195; 4306,65, 404,25 | 74 display: three siblings, with 1/5/11 layers. The floor contains both walls. |
| Usagi: target / HUD | 30372 `ladoorunnin_11672` / 30482 - | 34 / 1 | -72,76, -154,60; 59,08, 82,48 / -529,20, -59,05; 526,80, 431,05 | Objective of 2-3 layers with hitbox; HUD of 24 layers with chat, indicator and marker. [Mechanics](../viewer/minigames/usagi_vs_neko.gd). |
| Combat: sand | 30608 `batttlebg_11721` | 22 | -544,50, -351,90; 539,45, 350 | 84 display: 1-3 layers of shapes, bitmaps or clip according to the frame; the order is controlled by the scenario selection. |
| Combat: enemy post | 30877 `eneanimiaton_11723` | 135 | -465,66, -866,06; 500,54, 308,39 | Eight direct clips: enemy actor, bar, indicators, prizes and selection area. |
| Combat: group / HUD | 30901 - / 30931 - | 1 / 1 | -637,34, -678,30; 652,93, 109,51 / -97,70, -51,70; 925,70, 489,15 | 21 placements (seven posts, seven skills, seven controls) / 20 placements (values, wave and controls). [Combat contract](combat-core.md). |

**Combat Selection.** The 32 input uses 28917, 29333 and 29338; it is not the sand of the wave. History (37), Torres (40), Training (43) and Shadows (46-47) entries maintain 28917, but change their siblings, including 29342, 29485, 29342 and 29582/29342 respectively. The [Plan of Combat](combat-ui.md) identifies the siblings of the `combat_ui` delta, the 84 controls and the results of 90. The requested sand, its stalls, group and HUD remain independent in 84.

**Whack static positions (contrast of snapshots and 1x silhouettes).** In 30355 the 2 frame has the transparent occupant; the 9 is the end of the `popup` climb, before `late`, with the occupant above and without resolution effect. `duck` (75) does not select species. In both states the depth 3 places 30350; in depth 2 the form 30287 masks up to the 5 and the front lip is on 6. The inside of the rasterized mask has alpha **2/255**, the outside zero: it is cutting geometry, not opacity of the animal. Within 30350 the unlabelled frames **1/3/5** are respectively Bella (violet hair), Usa (pink rabbit) and yellow duck; its deep leaves 1 are 30293/30291/30288. Even frames show reactions, not normal pose. They are presentation selectors, not new game ticks.

**Dance sign (contrast of the eight placements with arrow tips).** In 30249 the child `dirx` is 30248 at depth 1. 1-4 frames draw up/right/down/left. The 5-8 isolated frames draw up/**left**/down/**right**: the glyph matrix transforms the top tip to negative X into 6 and positive into 8. To display the isolated clip on the right, mirror the entire bubble horizontally without changing the selection `address + 4` or keys. The exact global matrix of the original scenario is not deduced from this contrast.

**UNVERIFIED:** callback playback and animation phase of each instance in a game, layers added only in execution, end positions, matching effects sequence and pixel parity with AIR. The selected roots are base art, not a promise to export complete screens, voices, fonts, logic or every effect of the game.
