# Home and the editor: portraits, controls and state changes

Home and the editor share the `home` stage (frame 11, `mapx=5`). **Selecting a slot changes the character; opening a card changes its tools; the bottom bar changes sections.** The slot portrait, profile avatar and full-size actor are three distinct representations. A first-frame screenshot cannot establish the relationships among them.

**Evidence.** The functions of `MainTimeline` and interface clips were contrasted with the placements, masks, color transformations and shapes of SWF SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`. IDs are **CharacterID**; `ID:frame` denotes a local state, numbered from 1. Coordinates are logical pixels, not window pixels. "Nominal" describes the SWF before executing scripts; "clicking" describes the path registered for `MOUSE_DOWN`, not a pointer test in AIR.

## Global press effect (`gocir`, 24492)

**What triggers it.** In the main 5 frame, a `MOUSE_DOWN` receiver is installed on stage. `MainTimeline.tappinz` restarts **the same instance as** in the 1 frame, places its record in the current mouse coordinates and takes it in front of the other children. Neither the clip nor their children receive the mouse. Movement and liberation are not triggers; two pulsations do not create two stelae. With `mapx=34` (Studio, main frame 91) routine does not work. The load and export can hide `gocir`; `done` makes it visible again. It is not the system cursor or the environmental hoop of Home (24517).

**What is drawn.** The SWF input APK ARM64 matches the previous SHA-256. `gocir` is positioned from the main 1 frame to the 96, at depth **5155**, scale 1 and nominal registration **(1080,30; 592,50)**, off-stage. In **24492:1-10** there is one form per deep 1 frame, identity matrix: **24482-24491** in that order. Each uses the **121** bitmap as a filler and retains its own box relative to the record; it does not focus the atlas on the click. The **frame 11 is empty** and its callback stops the timeline. A nominal 24 fps are ten drawing intervals, not eleven nor one loop. Static reading does not measure latency or certify the presentation moment in AIR.

**Intentional difference of the viewer.** Each left pressure or touch contact, also simultaneous, creates **its own** flash; each is released upon reaching the empty frame. The autoload does not consume the input or duplicate it with your emulated event. Draw `arcade_play.click` from the scene bundle, without reopening it; if the role is missing, it does not invent a chart. The scale is that of the centered plane of **900 x 500**, but the limit is *viewport*: also in the bands the record falls where it is pressed. A change of scene with the same bundle keeps the flashes in progress; changing or removing the bundle discards the previous ones. The [focal test](../viewer/tests/pointer_overlay.gd) delivers events to Home's viewport, Customizer and a game. Only its graphical execution checks the framebuffer; `--external-bundle` allows to repeat it against local data.

**Local playback.** Use a test `APPDATA` and a different empty directory by execution. With `--script res://tests/pointer_overlay.gd -- --test-dir <directorio>` the synthetic fixture is generated; add `--external-bundle <bundle>` to read the unwritten delta on it, or `--without-dll` to a copy of the viewer without the library to test the backup. Before `--script`, use `--headless` for input and life cycle, or `--rendering-method gl_compatibility` to check pixels as well. No captures are saved.

## How thumbnails are composed

**The ten slots.** `charbar` (25837) contains ten instances `charslot1`...`charslot10` of **25833**, in two columns, numbered by rows. Each superposes 25682 (1 depth), `char` **25831** (2) and `namex` 25832, editable text in the dictionary (19). The portrait is placed on a uniform scale **0,908188**, with local translation **(+0,05; -6,95)**; the **0,835861** slot in the bar and this **0,970261** in Home. Cumulative nominal portrait scale: **0,736543**. There is no `clipDepth` in this tree: the frame does not trim the actor or icon. The big actor is not drawn to a bitmap, his head is not trimmed and an image of the slot is not loaded.

`MainTimeline.changechar()` orders the `selectx` (25836) frame to the `slot` marker, and runs through **the ten** records, not just the new one. For each `i` index, type `namex[i]`, select `icon[i]` in 25831 and `highlights[i]` in your `c3` child. Apply seven 1 intensity tints:

| 25831 receiver | Same slot colour |
|---|---|
| `head` | `skincolor1x` |
| `eye1`, `eye2` | `eye1color1x`, `eye2color1x`, independently |
| `c1`, `c2` | `rearhaircolor1x`, `rearhaircolor2x` |
| `c3`, `c5` | **`hairtipscolorx`**, **`rearhaircolor3x`**, respectively |

25831 (`personthing_10811`) has **14 frames**, nine frame placements: 25684 head, two 25687 eye instances, two nameless shapes and four hair channels. The maximum number of icons is `charslot1.char.totalFrames`. In 13 variants `c3` has five states; in the **12** icon, the four hair channels are the 199 symbol of a frame, placed with `visible=false`. The highlight order doesn't create hair. The 25836 marker is independent: 1-10 frames move the same 25835 outline; the 11 is empty, there is no eleventh character. The ten `slotbtN` are 24589 transparent controls located **over** the marker: `slotbtNx` assigns `slot=N` and calls `changechar()`.

**Cool and compact variant.** After updating the grid, `changechar()` requests full update (`updateall=2`), actor, animation, pet, background, top bar, compact miniature, zoom and validation. If `custpage=17` refreshes the editable profile, it also updates the right panel portrait in Home. `miniupdatechar()` only copies name, icon, highlight and seven active slot tints to `leftchar.charx`; then calls `custpageupdate()`. She also calls it `updatechar()` in Home. The body view has its own `customiconupdate()`: apply the icon and seven tints to `custx.charicon`, without selecting the `c3` frame in that function. Its icon arrows use `holddown=63` and travel 1-14 in a circular way; **do not change** slot.

The compact selector is 25842 -> `charx` 25841 -> `char` 25831 (**0,777481** scale, **+9,45 translation; -0,30**), with `namex` 25840 and two 24589 controls. In **25842:1** the child is on a 0,523758 scale, in (-2; -26,3), with **alpha 0**; in **25842:2** passes on a 1 scale, in (444,65; -52), with **alpha 1**. With the origin of his parent this brings the child from (-229,05; 55,7) to **(217,6; 30)**. The ten slots are not moved to the editor. `leftbt` -> `leftbts` back 1 -> 10; `rightbt` -> `rightbts` advance 10 -> 1. Both call `changechar()` and, only in presets (`custpage=1`), `updatesnippet()` and make Undo visible.

### Top avatar: a different source and three masks

`topbarupdate()` orders **`avatar[slot]`**, not `icon[slot]`, from `avatars` child **25447** of `topbar` **25541**. It's a catalog portrait bank without the character tints. In the profile editor, `avatarbtx` opens the selector **28000:2**; `avataroshoi_11258.pageupdatex()` presents 15 pages of 18 positions. `avatarupdatex()` writes $18(p-1)+k$ for page $p$ and box $k$, refreshes profile and top bar and closes selector. **1-270** indices are indexed along this route, in front of **277 physical frames** in 25447: 270-277 frames repeat the placement of the 25446 portrait.

| Container | Nominal crop geometry (local depth, extreme included) |
|---|---|
| 25541 Bar | **25168** mask, depth 3 to 13; its only effective occupant is `avatars` at depth 4, scale 1, origin **(40,85; 19,15)**. Mask box in bar coordinates: **(-4,35; -3,15) to (87,35; 61,05)**. The figures and title are outside the range. |
| Avatar 25447, the 277 frames | **25169** mask, depth 1 to 7, identity, local box **(-50,85; -45,45) to (52,25; 57,65)**. Second mask **25170**, depth 2 to 5, scale **0,467270**, translation **(-51,10; -51,40)**. The 3 depths (portrait) and 4 (25172 outline) pass through both; the 6 (25173 edge), only by 25169 within the avatar; the 8 (25174) is out of both, **no** from the mask of the bar. |

The two image and outline layers share **matrix in each** frame, not a universal framing. In 227 of 277 it is scale **0,347641**, translation **(-60,65; -54,55)**; there are **48** matrices. Example: in 10 frame the form 25183 is placed to **0,440353**, in **(-90,25; -58,95)**. Separate also the *atlas* cropping: in 1 and 2 frames the forms 25171 and 25175 select areas other than the same bitmap 123; the origin of its filling goes from (0; 0) to (-341,8; 0) to local px. Do not scale the entire leaf into a square box. All three isolated mask shapes have internal alpha **2/255** to 1 x : they delimit coverage, do not attenuate portrait to 0,8 %.

## What changes on opening, closing and enlarging

| Transition | `char` 25166 Actor and `adjustx` 25576 Side | Interface Status |
|---|---|---|
| Entry to Home | Nominally actor **(311,7; 410,85)** at 1 scale; lateral **(514; 252,95)**; reward `freegemsbt` **(87; 414)**. `zoomin=1` is initialized. `changechar()` applies `zoomgo()` (Y=425), **no** writes X=317. | `custpage=0`, `openbg=1`, `bodymapmode=1`, `fullbt` hidden in 1; main navigation with 1 selection. With `firsttime=1` the tutorial opens first; its first closure calls `changechar()`. `openedit`/`openpetpage` can open a category directly when you return: the scenario frame alone does not guarantee the visible grid. |
| `opencust()` | Actor **X=154**, Side **X=298**; reward **(85; 46)**. It doesn't change on its own and not even the actor's scale. | `botnav:3`, `leftchar:2`; hide news, gift, `beatshome` environmental animation, top bar and ten slots. Also disables the gift mouse. The target card and script choose `custpage`; this function does not select the category. |
| `closecust()` | Actor **X=317**, Side **X=514**; reward **(85; 411)**. Don't restart the zoom. | `custpage=0`, `botnav:1`, `leftchar:1`; displays news, gift (re-enable mouse), top bar and slots; `beatshome` only if `lag=2`. The `custbox_10886.closebtx` closing button also refreshes the character, validates, processes the ad counter, saves with `savex()` and returns to `custx:1`. |

**Actor zoom, not interface zoom.** `zoominbtf` y `zoomoutbtf` They travel. 1-5 with a twist on both ends. `zoomgo()` Write the scales and the Y **absolutes** packaging: `scaleY` is the magnitude indicated and `scaleX` has the same positive sign if `flip[slot]=1`; in another case it is negative. Does not type X or scale slots, backgrounds or bar.

| `zoomin` | 1 | 2 | 3 | 4 | 5 | 10 (export) | 11 (body maps) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Scale magnitude | 1,1 | 1,5 | 2 | 2,5 | 3 | 2,5 | 1,3 |
| And the actor | 425 | 480 | 555 | 630 | 710 | 900 | 460 |

### Five side buttons, from top to bottom

`adjustx` places five times the 25574 plate (form 25573), **a** form 25575 with the five pictograms and **five** receptors 4277 (form 4276, filled with alpha 0). From top to bottom you can distinguish person with more sign, landscape, eye, magnifying glass with more and magnifying glass with less. The first opens the reserves, does not add an eleventh slot; the eye hides the interface, not the actor. The same controls are retained when moving the side in editing.

| Control, depth -> `MainTimeline` public service | Action and return |
|---|---|
| `slotsbt`, 12 -> `slotsbtf` | Reset zoom **1**, open `clonego` **28161:2**, move the actor to **X=107** and hide the rest of the ordinary interface. Exchange/copy panel with ten assets and 90 reserves (2 x 45); open **no** exchanges nothing. `switchclone_11280.closebtx` closes it, returns to `opencust` or `closecust` according to `custpage`, calls `changechar` and `showall`. It doesn't recover the previous zoom. |
| `bgbt`, 14 -> `bgbtf` | `openbg=2`, open `bggo` **28303:2**, update panel, hide **also the actor**. The foreground mode uses `openbg=3`, frame 3. When closing from Home, `bgsstudio_11288.closebtx` returns to `openbg=1`, `fggo:1`, `showall()` and `bggo:1`; it does not impose a new X or zoom. |
| `visiblebt`, 16 -> `visiblebtf` | `hidego()` leaves the view clean to quality `BEST`, **X=451**; hide news/gift, side, environment, bars, reward and editor. In normal mode it retains the zoom and displays the chosen foreground only if `fgx[slot]>1`. Visually enable `fullbt` **28345:2**: its transparent zone covers the stage. `fullbtx` returns `LOW` quality if `lag=1`, if not `MEDIUM`, and `hidereturn()` recomposes Home/edit according to `custpage`, removes the foreground and hides `fullbt:1`. It doesn't change the system window mode. |
| `zoominbt`, 18 -> `zoominbtf` | Next step; **5 -> 1**, do not saturate at maximum. |
| `zoomoutbt`, 20 -> `zoomoutbtf` | Previous step; **1 -> 5**, do not saturate at the minimum. |

`showall()` re-shows actor, editor, side, compact selector and navigation; only returns news/gift, conditioned environment, top and ten slots if `custpage=0`. Both `showall()` and `hidereturn()` make `freegemsbt` visible only with `app=2` (mobile); `opencust`/`closecust` by themselves **reposition it**, do not do that check. `freegemsbt.adbt` -> `freegemsbtx` requires `adrewardready=1` and `mainadtimer<2`; `playrewardad()` checks platform and availability. It's not `topbar.gembt` or a reward for pressing it.

Two special uses do not belong to the 1-5 cycle. When entering the [body map](character-state.md#map-override-inputs-and-outputs), `hidego` supports pose, zoom, X/Y heights and head order: 2/3 modes -> 601/602 poses and 11 zoom; 4 mode -> 603 pose, 4 order and 2 zoom. Force heights and posture to 1, update and stop animation. `hidereturn()` recovers the five back-up values in the current slot if the mode was >1. Separately, **`export()`** uses zoom **10**, calls `hidego`, takes the actor to **X=500** and draws the stage to a bitmap **1000 x 1000** for PNG; `done()` returns zoom, presentation and hidden layers. This is a capture, **no** thumbnail procedure.

## What each area displays and what pressing it does

Top **: identity and economy.** In 25541 the dark plate 25167 and the chrome bitmap 24415 are not account data. Above they are going to avatar, `titlex` 25525 (72 frames, chosen by `title[slot]`), slot name, global level and two currencies with different graphics (24414 gem and 24413 gold). `topbarupdate()` presents `o1` and `o2` as zero if they are not positive, groups thousands and doubles name/level/both balances in fields displaced for contrast. The XP number is **which is missing**; the express length **is achieved**: if $g=xp-xphigh$, it asks for the entire $xpneed-g$ and assigns $g/xpneed$ to `xpbar.scaleX`, without multiplying by the nominal X scale or applying a limit in this routine. `profilebt` -> `topbar_10770.profilebtx` opens the summary **28729:2**; its closure returns to 1. `gembt` exists as 24589, but **did not find a** linked action for it in Home. Don't make up a store.

**Right: information above, edition below.** The gift **25572** -> `giftbta` opens **28074:2**, does not claim the prize. In news **25568**, `bannerbt` -> `newsxda` opens **28117:2**; `newsrightbt` -> `newsxd` reproduces the carousel from 2. `changenews()` assigns to `news1`/`news2` the current page and the next one (1-6, circular), under 25557 mask (19 depth to 28); it does not change category. The forward button exists even when its rated center is outside the width of 900: X-1069,48 in 1-10 frames, X-862,36 in 11-62. With `lag=2` it is started on the `start` label (12); with `lag=1`, in 1 stopped. The right monitor, `newsx.tabletx` **25555**, uses the same `avatar[slot]` index but **another** bank (`char` **25546**, 276 frames), at scale 1,082306, at (-183,25; -202,4), alpha **51/256**, under mask 25543 (5 to 11). It is a attenuated background image; it is not the top avatar or a tenth card.

**Home Cards: nine entries to the editor, not nine global destinations.** Color Wallpapers form **one way, 25556, in `newsx`**. The nine pictograms are in Sibling `custx` **28001:1**: they are dyed white (RGB to zero multipliers, 255 offsets; preserved alpha). `thetext` 25952 adds nine pairs of localized labels; nine transparent 24589 instances receive the clicks. When `newsx` is hidden, the colour support disappears even if `custx` is still on the scene. The colour column describes samples of the isolated background to 1 x , not a required flat color for each pixel.

The **Customization** header is the static text **25549**, within **25568 -> 25555 -> 25554**. It does not belong to the nine pairs of `thetext` localized signs or receive a card press.

| Card (reading order) / background | Pictogram | Button -> `custbox_10886` function | Destination in 28001; `custpage` input |
|---|---:|---|---|
| Presets / blue cyan | 25898 | `cpresetsbt` -> `cpresetsbtx` | `Presets` (2); 1 |
| Body / green | 25911 | `cbodybt` -> `cbodybtx` | `Body` (6); 2 |
| Head/yellow | 25909 | `cheadbt` -> `cheadbtx` | `Hair` (11); 3 before possible redirection by `headon` |
| Clothing/orange | 25913 | `cclothesbt` -> `cclothesbtx` | `Hats` (39); 6 before possible redirection by `clotheson` |
| Hand accessories / pink red | 11260 | `cpropsbt` -> `cpropsbtx` | `specialon=1`, `Props` (77); 11 |
| Chat/violet | 25954 | `cchatbt` -> `cchatbtx` | `specialon=4`, passes through `Props` to `chat` (90); 15 |
| Pets / blue | 25915 | `cpetsbt` -> `cpetsbtx` | `specialon=5`, passes through `Props` to `pets` (94); 12 |
| Objects / turquoise | 25956 | `cobjectsbt` -> `cobjectsbtx` | `specialon=6`, passes through `Props` to `objects` (100); 25 |
| Profile / blue grey | 25907 | `cprofilebt` -> `cprofilebtx` | `Profilea` (108); 17. Edit the character; **no** opens the summary 28729. |

They all call `opencust()`. Within the editable profile, `fprofilebtx` opens a third view **28179:2**, hides the editor controls and places the actor in **X=182**. `homeprofili_11286.closebtx` returns to 1, **X=154**, and shows back those controls (including the untested reward of `app` at that close).

Lower **: navigation and selection.** In **25905:1** the 25843 base and the 24412 bitmap provide continuity to the seven zones; they are not seven editor cards. The independent pictograms carry a common **RGB(171,178,227)** tint over two 25883 passes with alpha **49/256** multipliers and **125/256** multipliers. The `tex` 25872 group contains seven pairs of labels; with `languagex>=9` selects the second type variant, as does `thetext` on cards. The `selectx` 25886 marker indicates the destination with a single moving outline (1-7; 8 empty). The frames 1 y 2 of 25905 They have the same 20 Nominal placements; navigation listeners are installed in 1. In particular, **25905:2 is not the** editing bar.

**Phone** is an Options label, not an eighth button of Home navigation. The empty 8 frame of the scoreboard also does not represent that destination.

| 25905:1 receivers (all 24589) | Public action in `bottomselel_10870` |
|---|---|
| `homebt` | `homebtx`: 1, `home` destination, only if `mapx!=5`. It doesn't close the editor by this way. |
| `studiobt` | `studiobtx`: Valid, `pickstudiochar=0` fixed and Studio loaded. `addloadingloop()` starts 3 counter; to the third `ENTER_FRAME`, `loadingloop()` requests 2 destination to `menupickgo()`. |
| `unitsbt`, `gachabt`, `battlebt`, `minigamesbt`, `optionsbt` | `unitsbtx`, `gachabtx`, `battlebtx`, `minigamesbtx`, `optionsbtx`: destinations 3, 4, 5, 6, 7 -> `units`, `gacha`, `battlepick`, `minigames`, `options`, respectively. The entry to combat opens the selection, does not start a game. |

In **25905:3** only four controls remain. `studiobts` 25890 -> `studiobtxs`: valid, retains the slot index if `scenechar[slot]=2` (if not, 0), program the load and save. `undobt` 25893 -> `undobtx` -> `pressundo()`: initially hidden, restores the supported code and hides again. `standbt` 25901 -> `standbtx`: alternate `standx` 1/2, changes its own frame, complete update force of the actor and his animation. `savebt` 25904 -> `savegg` -> `export()`: only visible with `app=1` (desktop); exports PNG, not character data. `menupickgo()` when leaving Home calls `deletehome()`, switches destination and returns `menupick` to 1. Leaving the screen is not the same as `closecust()`.

**UNVERIFIED:** frame actually presented between callbacks, hit testing and focus on each platform, final colors after AIR composition, differences by source/antialiasing, ad delivery and save dialog result. The above dimensions, samples, destinations and assignments allow to contrast these behaviors, but they do not demonstrate that all nominal controls are achievable simultaneously.

## Character profile: editing, inspection and offline codes

In **28001:108**, the five editing surfaces choose name, birthday, age, biography and author. Pointer receiver is not text. The original activates **27847:2** and assigns its result to the chosen field; in pet mode type the name of the entity, not the slot name. In the original logic, Enter does not finish the biography as short fields end. In the client, editing over the box that already presents the value, confirming with Enter or external click, inserting a line with Shift+Enter and canceling with Escape are **** interaction decisions, no tag properties or parity demonstrated with the AIR keyboard.

**More details** shows the child **27964:2** inside 108. The five additional fields use the same text definition in different instances. Opening or closing this subpanel does not change the identity of the player or the active slot. **View record** instead uses the stage sibling **28179:2** read-only, with actor in X=182; closing returns X=154 and editor controls. The name, author, birthday, age, biography and five favorites/details are read from the slot; avatar, title and club use their selectors, not the thumbnail icon. The friendship identifier is a separate fact: do not invent one for an offline profile.

**** Transfer: from 108 **28413:2** is opened to import or **:3** to export; the *offline* import branch goes from 2 to **5**. In 3, `codesnippet` (28378) and `copyallbt` correspond to the local code and its copy; in 5, `importsnippet` (28410) and `importbt` receive the code and apply it. The customer can go directly to the offline state. Focus, selection, glue or closure should not matter anything on their own. Client compatibility and copying options follow the [code contract](code-format.md); they are not online gaming services.

**Account:** from the top bar, open presents 28729:2; press its closure returns to 1 without saving the slot. The original consults identity and biography of the character. The viewer allows you to edit the **local** identity only in the two existing boxes: `namex` and `profilex.textx`. When editing, the replaced leaf disappears; Enter, exiting focus or pressing out confirms that field in the identity file, Escape discards it and Shift+Enter inserts a line into the biography. The title remains the slot badge: the title string of previous identities is not overwritten. No Save, language, permanent ads, tabs, records or a native panel on 28729 are added. The artless form keeps your save explicit and slot/record query. 108 is used to edit the character, not this account panel.
