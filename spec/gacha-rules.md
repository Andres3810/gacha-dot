# Gacha draw rules

Static inspection of AIR version 1.0.1, ABI arm64-v8a, SWF SHA-256 `e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37`. Rates were determined from guards, jumps, reads and writes in `MainTimeline`, not inferred from artwork or estimated from samples. The [stage layout](gacha-ui.md) and [private index](gacha-data.schema.json) separate presentation from the economy.

## Banners and purchases

There are **18 selectable pages**, not 18 algorithms. `frame6` initializes the page 1. `changegachaset` circularly runs five groups of four buttons; in the last one only the first two are visible. `changegachabt1x`...`changegachabt4x` select the page. The numerical reserve destinations of these methods do not credit active banners. No date, server or event condition was found on this route.

| Page | Effective draw | Currency |  x 1 |  x 10 |  x 40 | Internal modes in that order |
|---|---|---|---:|---:|---:|---|
| 1 | Standard | Gems | 5 | 50 | 200 | 1, 2, 3 |
| 2, 3, 4, 5, 6 | Reinforcement of water, wind, fire, light, darkness, respectively | Gems | 5 | 50 | 200 | 6, 7, 8 |
| 7 | Units only | Tickets | 1 | 10 | Not available | 4, 5 |
| 8 | Materials or ticket | Gold | 1.000 | 10.000 | 40.000 | 9, 10, 11 |
| 9-18 | Ten fixed selections of prominent characters, in order 1-10 | Gems | 5 | 50 | 200 | 6, 7, 8 |

29928:7/8 **internal art labels do not match** with the means of payment. The table describes what `gachabt1x/2x/3x` and `frame65` do. The third ticket status receiver is out of the picture; there is no 40 ticket mode. Invoking the third handler artificially does not prove that there is such a purchase.

In the selector **balance is supported equal to the price**. Below: click, notice 29984:2, no debit, RNG or saved purchase. In results, `pullagainbtx` again checks the balance of the **same mode**: if it does not reach, it remains there, without firing that warning. If you reach it, go through 64 and return to 65. There is no volume discount or payment with Bits.

## Outcome distribution and random number consumption

`frame65` cleans the 40 temporary spaces of category, pet, unit and revelation; sets quantity, subtracts the cost **once**, adds the amount to `o5` **except when paying gold**, and calls `startgacha`. The `gpull1` (standard), `gpull2` (tickets), `gpull3` (both reinforcements) and `gpull4` (gold) functions process the boxes in order from 1. For each, the first uniform number $u$ determines $r=1+\lfloor1000u\rfloor$, with $0\le u<1$. Inclusive boundaries:

| Family | $r$ schemes -> reward / next selection |
|---|---|
| Standard | 1-800 common pet (80%); 801-900 special pet (10%); 901-990 elemental pool (9%); 991-1000 special unit pool (1%). |
| Elemental | 1-800 and 801-900 as above; 901-940 general elemental pool (4%); 941-990 pool for **the element of the current page** (5%); 991-996 fixed first featured unit (0.6%); 997-1000 special pool (0.4%). |
| Featured | 1-800 and 801-900 as above; 901-960 general elemental pool (6%); 961-990 featured positions 2, 3 and 4 with equal probability (3% total); 991-996 fixed position 1 (0.6%); 997-1000 special pool (0.4%). |
| Tickets | 1-900 elemental bank (90 %); 901-1000 special bank (10 %). Guarantee **** unit, no new unit and no special unit. |
| Gold | 1-810 grade material 1 (81 %); 811-960 grade 2 (15 %); 961-996 grade 3 (3,6 %); 997-1000 one ticket (0,4 %). He doesn't deliver units or pets. |

Each uniform selection uses a new **** sample, with zero base index $\lfloor nu\rfloor$. Chest: directly bypass the scroll in the corresponding bank (common 120 and special 30). General elemental bank: first one of five elements equivable in the order of the banner table; then a uniform scroll within **that** bank. Special bank: first one of two families equivable, corruption or DJ, then displacement within the chosen one. Do not flatten banks: their lengths differ. Reinforcement of element: **only** scroll on known bank. Three highlights: **only** indexes between three; first highlight: **no additional RNG**. Gold: within the grade, a second draw between improvement, skill and awakening, in that order; the ticket does not consume that draw. All IDs and sizes are read from the generated index. The odds of different pathways that converge on a ID are added up.

`switchgachachar` writes identifiers for up to five previews and boost selectors. Previous views **are not the** pool: tickets do not choose between their four thumbnails, the standard page is also not limited to yours, and the elemental branch of 5 % does not select from five highlights. The index retains the order and supports repetitions in the previews. The drawn stars, an edge or `rchar` **do not represent a** numerical rarity in the draw. There is no star draw, cumulative pity or special treatment of the 10 or 40 boxes in these four loops. `o5` does not intervene in the choice. The rear cosmetic RNG of the bubbles does not change the already calculated receipt. **UNVERIFIED:** implementation/seed of the overall RNG of AIR, temporal parity or empirical distribution in devices.

To play the choice without a table of units in the repository: in `gpull1`...`gpull3` the seven adjoining banks start in $1+36k$ for $k=0\ldots6$ (water, wind, fire, light, darkness, corruption and DJ). **No** have 36 results each: `frame11` fixes its widths in **30, 27, 26, 27, 28, 27 and 26**. In each branch, only the offset within that width is added at the beginning. The two pet banks start at 1 and 121. Only the private index contains specific selections by banner. This distinction explains why 277 units and intermediate reserves are not drawn.

## Acquisition, limits and persistence

* $i$ unit: if `c` of the ID is less than 20, it increases by one. First acquisition -1 -> 0; repeated 0...19 -> 1...20. Reach 20 **no** converts that copy into gold; a post-stop draw accumulates **2.000** of gold and leaves the counter intact. XP, active/passive level, formation or appearance is not written. Each box sees the inventory updated by the above.
* Pet: 0 -> 1 when obtained; increases to 100. A copy already at the top accumulates **200** gold in the common branch or **500** in the special. The presentation of the letter checks ID <=150, which covers both **and** draw banks: do not make that border decision as a sorter of the draw.
* Gold: The prize increases exactly one grade material or `o3` in one. There is no compensation for LB on this route. `startgacha` pays the compensation sum to `o2` **after all the lot** and calls once to `savex`, before even the first touch of the invocation. Skip, accelerate or close results do not pay back or save the prize.
* Logical save: `ostring` [0,1,2,3,4] = gems, gold, tickets, Bits, unpaid gold draw counter. `cstring` and `pstring` use ID-1 index for copies and pet level. In `mainstring` [15-17], [18-20], [21-23] are the three degrees of improvement, skill and awakening respectively. `xpstring`, `skstring` and `pastring` do not receive progress by draw. General serialization does not imply that all its fields have changed. **UNVERIFIED:** physical writing, disk atomization and rereading after killing the process; see [save](save-format.md).
* From **277** [combat_data](combat-data.md) IDs, the unit rewards union contains different **191**; none of the featured add a ID outside of the seven banks in this version. The intersection with **28** purchases destinations of `arcadehsopp_11560.startbuy` is **empty**. Exchange and gacha do share `c` and interpretation of LB, not its catalog or currency. The [Bits swap](../engine/crates/) is directed purchase, not another banner.

## Deterministic test vectors for an engine without the SWF

Use a queue of **already bounded** integers: first $r$ base one, then zero base scrolls for the respective draws. Consume exactly the indicated queue; do not use RNG for a fixed destination. IDs and balances of these tests are synthetic. Example: elements with banks `[11,12]`, `[21]`, `[31]`, `[41]`, `[51]`; specials `[61]`, `[71,72]`; reinforcement of page 2 on the first element, prominent position 1 = 81; outstanding 2-4 = `[21,31,41]`.

| Action/input | Expected result |
|---|---|
| Standard, 4 gems,  x 1, empty tail | Denied; same balances, inventory and counter, zero samples and zero saved. |
| Standard, 5 gems, `c21=-1`, tail `[901,1,0]` | ID 21, LB 0; 0 gems, counter +1, one saved before revealing. |
| Elemental, `[940,1,0]`, `[941,1]`, `[990,0]`, `[991]`, `[996]`, `[997,1,1]` in standalone draws | 21, 12, 11, 81, 81 and 72; respective consumptions 3, 2, 2, 1, 1, 3. |
| Featured, `[960,2,0]`, `[961,2]`, `[990,0]`, `[991]` | 31, 41, 21, 81 IDs; the fixed draw does not require a second sample. |
| Ticket  x 10, 10 tickets, `c21=19`, repeat `[900,1,0]` ten times | Ten times 21; first box reaches 20, nine conversions = gold 18.000; counter +10, tickets 0. No tenth warranty or new one saved by Skip. With `[901,0,0]` in  x 1 comes out 61. |
| Pets already at 100, standard with `[800,0]`, `[801,0]`, `[900,0]` | First compensates 200; each of the following two, 500. No inventory changes. |
| Gold  x 1, 1.000 gold, 17 counter, `[997]` | Gold 0, tickets +1, counter still in 17; `[996,2]` instead increases only 3 grade awakening. Borders 810/811 and 960/961 change degrees. |
| Standard  x 40, 200 gems, repeat `[1,0]` 40 times, initial pet 0 | 40 level, zero units and zero compensation, 80 samples, counter +40 and one saved. |
