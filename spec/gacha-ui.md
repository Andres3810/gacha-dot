# Gacha stage layout and pointer input

Version 1.0.1 arm64-v8a, SWF `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`. The stage is **900 x 500** at 24 fps. Coordinate pairs are stage registration points `(x,y)`, not PNG centers. The effective state at each `ShowFrame` and the methods that subscribe to pointer input were identified. The bundle holds the **local** matrices and depths for each frame of the 15 trees; the extraction does not add a screen or compositor to the viewer.

## Input and selection

In Home: `ui.navigation` 25905:1/2, stage depth 696, child depth 71 `gachabt` (24589), registry (449,80;467,15). `bottomselel_10870.gachabtx` requests selection 4; `menupickgo` visits the label `gacha`, **frame 57**. The 4 header and frame of 25886 are updated. There is no BGM playback of your own when opening the menu. From the selector, `homebt` in depth 65 requests selection 1 -> `home`, frame 11. `quitbtg` when leaving **results** returns first to 57, not directly to Home.

The physical snapshots **57-60 are the same**. Composition of the selector by increasing depth:

| Dept | Scenario Symbol and Recording | Use |
|---:|---|---|
| 1 | 28917 (449,05;298,95) | Background already available as `arcade_menu.backdrop`. |
| 4 | 29852 (123,90;310,45) | Preview, 84 frames. `changebt` 24589 (106,40;254,40) or callback in 84 advance `switchgachachar`; portrait 25546, name, element, active and passive in 29851. It's not a reward. |
| 40 | 29867 (-220;293,05) | In gold page it changes to 2 frame, with nine material counts; it replaces the unit preview. |
| 91 | 29949 (569,75;234,55) | 29928:1...18 = illustration/banner text; 29948:1/2/3 = gem controls/tickets/gold; 4277 local depth information receiver 35 (643,65;95,55). |
| 127, 129 | 4277 (842,70;301,30), (296,20;300,60) | `ratesbt`, `collectionbt`, X/Y scale 189632/86644 over 65536. These are different placements of the 29949 information button. `frame57` links **to** nesting, not these two. `petcollectionbta` is linked to 21: it does not credit a collection access here. |
| 131 | 29976 (794,60;251,25) | Five card states. Four 4277 receivers in X 794,90; Y 131,75 / 201,80 / 272,40 / 342,45. Next/previous arrows (833,40;407,60) / (733,90;406,35). The arrows change the group, do not automatically buy or choose a card. |
| 668, 671 | 28771 (712,70;36,80), 29979 (711,10;35,30) | `screens` shared plate at 50925/65536 scale and two frame header text. `frame57` changes the variant with language >=9 and assigns translation; do not extract two images from text. |
| 694, 696, 774 | 24496 (-224,10;148,85), 25905 (450,10;466,10), 25541 (8;6,50) | Founding, navigation and economic bar existing. |
| 812, 814 | 29984 (1119,50;310,80), 30030 (1000,45;267,25) | Insufficient warning and information window. Do not recenter its root: children have offsets. |
| 4973, 5153 | 28729 (1004,90;118,90), 28734 (1121;-74,75) | Profile and load of `ui`. |

In 57, 64 and 65 the five global siblings are maintained: 5155 -> 24492 (1080,30; 592,50), 5157 -> 24496 (-224,40; 148,85), 5159 -> 24501 (985,60; 611,55), 5163 -> 24505 (-89,30; 252,45; 66672/65536 scale), 5177 -> 24506 (0; 0). The first two already have roles in `arcade_play`/`screens`; the others are global, **no** Gacha exclusive roots. Except for explicit scales, the matrices of these siblings and stage tables have a linear identity part.

**Purchases and rates.** `frame57` binds `MOUSE_DOWN` to `gachabt1/2/3` inside 29948 (depths 20/22/24). Gem and gold registration points: X 297.71 / 449.60 / 601.70, Y 395.56. Tickets: (427.56,396.50), (581.52,396.50), **(1008.68,395.77)** offstage. `gachainfobt` -> `ratesbtx` requests frame page+1 on 30030. There are **10 physical frames**: 1 closed; 2 standard; 3-7 elemental; 8 tickets; 9 gold; 10 featured. Pages 10-18 request a frame beyond the last. AIR behavior is **unverified**; do not invent nine more panels. Elemental rate artwork does not distinguish the fixed 0.6% path from the remaining 0.4% as `gpull3` does. Use the [rules](gacha-rules.md) for probabilities. Close control 24590 is at local depth 37, (667.10,126) when open; `rateshsop_11584.closebtx` returns to 1. `notennough_11582` starts stopped, enters 2, selects the currency variant (1/2/3), then returns to 1 at 36.

**Do not confuse contiguous frames with purchase screens.** 61-63 have another composition: 30064 sorting art in (450,30;252,30), with sorting receivers, and 25166 actor; they are neither confirmation nor Gacha result. There is no `frame61` handler in `MainTimeline` and no 61 destination on the draw path. 64 (`pullagain`) only displays the 30065 leaf in (0;0) and global leaves before moving to 65. **65-68** share the `pull` composition; visible changes occur in their children.

## Summons and results

| Dept in 65 | ID: registration | States and recipients |
|---:|---|---|
| 1 | 30067: (0;0) | Direct background leaf, not a tree. |
| 2 | 30115: (19,25;234,15) | Three physical distributions: 1/10/40 cards 30104 plus 1/10/40 covers 30114. The single card is in (453,55;238,10); the ten goes from (239,40;180,10) to (660,55;290,65); in  x 40, from (58,70;96,10) to (843,15;369,30). Use the arrays by box, not a rounded grid. |
| 562 | 30131: (448,85;457,50) | Shares, balance and gold for excess. At final rest (12 frame): exit 4277 (94,60;457,40), repeat 4277 (802,35;458,05); `quitbtg` and `pullagainbtx`. Balance 30126: gems/tickets/gold; 30119: eight variants of the button. |
| 589 | 30133: (450;18) | Lot title 30132, no prize picker. |
| 594, 596 | 30135: (1123,30;231,60), 30137: (1128,05;-21,85) | Speed up, handler `speedbtaa` of the parent; `secretchatbt_11604.chatbtx` requests another chat clip. **UNVERIFIED** that path out of the plane allows to open an ordinary conversation. |
| 602 | 30166: (1065,10;448,15) | Disk Summoning, 170 frames. In 2 you expect 4277 touch; in 3 you show Skip. From 11 a second 4277 jumps to `skipp` (149). 30143 disk: normal variants, fairy and special appearance; 31/32, 37, 47, 68, 72, 84 and 96 consult the indicators calculated during the draw or show/hidden companions and bubbles. |
| 684 | 30183: (1169,85;393,95) | Unity revelation, 72 frames. In 2 portrait 25546, name 30178, counter and item 30181, background/halo per element. In 3 hides grid and title. Your 4277 jumps into the local 61 frame; in 72 resumes the grid and returns to 1. |
| 709, 713 | 30186: (846,20;25,15), 29984: (1119,50;310,80) | Global Skip and Warning. The second one is set, but the insufficient repeat handler doesn't fire it. |

`showgacha` in 30166:141 or :162 displays title/grey, enables acceleration and waits for 16 frame deliveries. Then spat 3 revelations delivered or accelerated 1. 30114 coverage uses 30113:1...8 for type/element and ends in its own 9 frame. For `rchar` >=2, the loop is interrupted during large disclosure; it ends when you reach the 2/11/41 counter. `skipbtga` forces all coverages to a close, hides the big disclosure and displays actions; **no** generates prizes. The 30104:1 card uses 26968 for pet, :2 uses 28705 for unit, :3 uses 30103 for material/ticket. The 30102 frame has **11** frames. The grid writes the status when processing each box; the large disclosure rereads the live counter at the end of the batch and compares the visual maximum against **100**, not against the acquisition cap 20. Do not implement that default presentation as if it were an inventory rule. No numerical star selector was credited in these writes.

## Provenance and audio

The **15 new tree roots** are 29852, 29867, 29949, 29976, 29979, 29984, 30030, 30115, 30131, 30133, 30135, 30137, 30166, 30183 and 30186; the **two direct leaves** 30065 and 30067 are added. Do not export 30064 as Gacha. Within the closures, 25546, 26968, 28705, 29432, 24518 and 199/4277/24589/24590 receivers are already listed in previous trees; 28933 was not in the previous closings even if the item is a shared property. `texts` resolves the 154 IDs without baking: 93 `DefineText`, 20 `DefineText2`, 41 `DefineEditText`. `fonts` provides the sources of the dictionary and `audio` the sounds. None require duplication for Gacha.

Against [sound inventory](audio-inventory.tsv): The navigation click, banner selection, fees/closure, purchase request and output uses **80** if the SFX is enabled. Entering 57 does not start 65: retains the previous channel (usually **30** from Home). Supported purchase -> 2 music track, **65** resource. The grid and its results do not choose another BGM; exiting with `quitbtg` asks for track 1, **30**. Repeating is not another musical selection from the menu. **There is no SFX for proven oddity**: the disk handlers, Skip, loop, letter and result opening do not request it. **35/34/33** variants of `summonsfx` are ordered from combat assets; **49/67/68** are from `summoneffects_11726`, not audio evidence of the capsule. There is also no timeline `StartSound` to justify supplementing them. **UNVERIFIED:** audible mix, physical event delivery or raster parity with AIR. The film was not executed.
