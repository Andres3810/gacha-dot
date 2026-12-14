# Combat engine contract

**Scope.** Given a collection and a formation, this contract determines HP, MP, status effects and the battle outcome. It is an MPL-2.0 interoperability specification based on static inspection, not a player trace. It complements the [gameplay inventory](../engine/crates/). The caller supplies each wave, encounter level, boss pattern and any initial values. Mode rules (5.1b) cover selecting encounters, unlocking stages, collecting rewards and the secret encounter. The examples do not require editor records, portraits, skill descriptions or the commercial catalog.

**Simulation unit:** a delivered event, not a second or an invented round. The same entry includes previous status (including caches and damage records), event, and printouts tagged in the order of consumption. The output is the new state and requests for animation, transition or booty; a request does not amount to your callback. The post/ID numbers start at 1; the string indices begin at 0. The `frame` numbers cited as methods are timeline anchors, not measured times. Formulas presuppose valid data. Do not substitute an unknown entry for zero or an invalid affinity for neutrality.

## 1. Inputs, state and loading policies

`MainTimeline.savex` writes; `MainTimeline.frame5` initializes and loads entire tokens. The suffix notation indicates an original name family, not a new format. `u` is ID unit, `m` ID pet, `s` placed and `t` training number.

| Original interface | Clean value (one per direction) |
|---|---|
| `mainstring[13]` (`xp`) | `accountXp`, only for the account level/DJ. |
| `mainstring[166]`, `[167]`, `[168]`, `[169]`, `[170]` (`party`, `petparty`, `automode`, `speedmode`, `repeatmode`) | `activeUnitTeam`, `activePetTeam`, `autoSetting`, `speedSetting`, `repeatSetting`, respectively. For all three switches, 1 is manual/normal/unrepeated; 2 activates the option. |
| `mainstring`, index $171+7(t-1)+(s-1)$, field `unit{s}x{t}` | `unitAt[t,s]`: ten formations of seven. ID 0 = empty. |
| `mainstring`, index $241+10(t-1)+(s-1)$, field `pet{s}x{t}` | `petAt[t,s]`: six independent formations of ten. ID 0 = empty. It is the **address written**. |
| `cstring`, `xpstring`, `skstring`, `pastring`, $u-1$ index (`c`, `xp`, `sk`, `pa` with `u` suffix) | `unitCopies[u]`, `unitXp[u]`, `activeRank[u]`, `passiveRank[u]`. They are 277 values per series. -1 = not obtained, 0 = obtained without duplicate; ordinary growth up to 20 copies. Both skill ranges start in 1 and the upgrade control offers up to 5. |
| `pstring`, $m-1$ index (`p` with `m` suffix) | `petStock[m]`, 150 amounts, not job IDs. |

`unitupdate2`, `addunitx`, `removeunit`, `addpet`, `premovebt`: Ordinary selection requires pose (pet: at least one). The first place cannot be removed by withdrawal control. When you add a ID other than the current one and the leader, if you were already in another position, it is exchanged with the displaced value. The post 1 can also be **replace**. There is no multiplier proper to the leader in the calculation: it contributes its passive like the other six; order does matter when acting. Pets don't attack. Add by equipped post, without deduplicating a loaded formation.

**Two reading policies for 5.2.** `Legacy` reproduces the writes in their order, on normal load defaults; `Strict` applies each token to the address issued by the writer. The latter is a decision of the port, not an observed conduct. The combat formulas for choosing `Strict` are not also corrected.

* Pets: `[252]` and then `[262]` write both the 2 position of the 2 team. Win `[262]`; the 2 position of the 3 team remains in 2. `Strict` retains `[252]` and `[262]` on their respective teams. Only the training pet counts **active**, for his ID, family and stock of their own; no quantities are transferred. The effect can be to change stat, magnitude or none (B04).
* Passive skills: `[5]` goes to unit 7; `[59]` through `[68]` go to 70...79. The eleven intermediate recipients then receive their own tokens. **6 and 60...69 remain at rank 1**; the other 266 final destinations load normally. `Strict` preserves all 277. XP, copies and passive or active skill IDs do not change. For an affected, equipped unit with saved rank $r$, `Strict` restores these contributions relative to `Legacy`: ATK **6, 64, 67**, DEF **61**, or critical rate **63, 68**: $2(r-1)$ points; critical multiplier **62**: the difference between the two rank entries for passive 4; HP **66**: $3(r-1)$ points; maximum MP **60, 65, 69**: $5(r-1)$, **with no speed change**. Add only units present during the passive pass. Apply the HP bonus before truncation and the MP bonus before rounding the opening balance. A save reissued after losing values no longer contains the originals (B05).

### Working state dictionary

All non-class symbols are `MainTimeline` members/methods. In each row lists on both sides are in the same order. Scalar and indexed records are **different**.

| Clean names | Original anchors |
|---|---|
| `unitLabel`, `unitElement`, `activeId`, `passiveId`, `unitBaseHp`, `unitBaseAtk`, `unitBaseDef` by ID | `unamex`, `uelementx`, `uskillx`, `upassivex`, `uhpx`, `uatkx`, `udefx` with suffix; initialization in `frame6`. |
| `accountLevel`; `unitLevel`, `xpSpan`, `xpStart`, `copyFactor`, `grownHp`, `grownAtk`, `grownDef` by ID | `levelnum`; `ulevel`, `xpneed`, `xphigh`, `cbonus`, `hp`, `atk`, `def` with suffix, `updatelevel`. |
| `slotUnit`, `slotLevel`, `slotElement`, `slotHpOnBuild`, `slotAtk`, `slotDef`, `slotActive`, `slotPassive`, `slotActiveRank`, `slotPassiveRank`, `slotCost` | `pchar`, `plevel`, `pelement`, `php`, `patk`, `pdef`, `pskill`, `ppassive`, `pskilllvl`, `ppaskilllvl`, `pskillmpx` with suffix, `statsupdate`. |
| `petValue[m]`; `hpPct`, `atkPct`, `defPct`, `critRate`, `critFactor`; `extraCapacity`, `speedUnits` | `petbonus`; `teamhpbuff`, `teamatkbuff`, `teamdefbuff`, `teamcritrate`, `teamcritdmg`; `unitmpbuff`, `unitmpboost`. |
| `allyHp`, `allyHpLimit`, `allyLife`; `enemyId`, `enemyElement`, `enemyHp`, `enemyHpLimit`, `enemyLife`, `enemyAtk`, `enemyDef`, `enemyAtkPct`, `enemyCritRate`, `enemyCritFactor` | `myhp`, `mymaxhp`, `alive`; `enemy`, `eele`, `enehp`, `enemaxhp`, `enealive`, `eneatk`, `enedef`, `eneatkbuff`, `enecrit`, `enecritdmg` per position. Flag of life: 2 alive, 1 inactive/fallen. |
| `teamMp`, `mpLimit`, `mpCountdown`, `mpSpeed`, `readyTicks[s]`, `readyThreshold` | `mymp`, `maxmp`, `mptimer`, `mplevel`, `skillcd` with suffix, `maxcdx`. |
| `side`, `cursor`, `markedEnemy`, `markedAlly`, `pendingCaster`, `bossPhase`, `bossOpening`, `monsterStun[e]`, `bossStun` | `attackturn`, `attackchar`, `selectenemy`, `selectme`, `skillpick`, `bossturn`, `bossfirst`, `stunmonster` with suffix, `stunboss`. |
| `hitScalar`, `hitBySlot[i]`, `skillPower`, `basicState`, `buffGate`, `areaGate`, `hitGate`, `dispatchGate`, `waveGate`, `inputGate` | `dmg` without/with suffix, `buffdamage`, `basicattack`, `onebuff`, `oneaoe`, `stopdmg`, `stopattack`, `wavecheck`, `battlebegin`. |
| `waveIndex`, `waveCount`, `outcome`, `bossMode`, `bossAction[1...4]`, `sideDelay`; `costByActive[id]` | `wave`, `maxwaves`, `winner`, `bosson`, `bossattack` with suffix, `timerdelay`; `mpbasex` with suffix. |

## 2. From XP to effective stats

**Data Contract.** The local provider provides 277 contiguous rows (ID 1...277) with the seven dictionary columns: one label and six integers. The tag doesn't affect combat. 277 IDs were checked in each column, not just the ends. 1 element...8, active 1...24, passive 1...6; observed **ranges**, not data generators: HP 1...400 (there is a row of HP 1), ATK 25...200, DEF 1...15. Do not fill in gaps from another catalog with those ends. The empty row is not a 1 level unit. A role field, rarity stars and rarity factor per unit consumed by these formulas is not credited. `raritybonus0` is a value of the vacuum, not evidence of a series. `ucritratex` and `ucritdmgx` are read to copy two individual values: **UNVERIFIED** a base pair defined by ID. None feed the critic of the Allied attack. Mechanical specialization is given by the pair of skills, not by an inferred class.

**XP.** `updatelevel` distinguishes the account (up to 200) from each unit (up to 100). Compact representation matched against **300 branches**: be $T_1=0$ the threshold and $w_1=100$ the width. For each non terminal level, $T_{j+1}=T_j+w_j$. For $j\ge2$ not terminal, $w_j=w_{j-1}+d_j$; $d_j$ according to the level **of the width being calculated**:

| $j$ | 2...25 | 26...50 | 51...75 | 76...100 | 101...150 | 151...199 |
|---|---:|---:|---:|---:|---:|---:|
| $d_j$ | 50 | 100 | 250 | 500 | 1000 | 2000 |

Select $T_j\le XP<T_{j+1}$; start and width are displayed separately, remaining XP $w_j-(XP-T_j)$. From 649950 (unit) or 9079950 (account) the terminal level is retained and the output width is the 99999999 sentinel, **no** one more level. `totalunitlevel` adds only the levels of possessed IDs; it does not increase damage. Alternatively, the provider can deliver `(level, inclusive start, exclusive or open end, exposed width)` rows with these same borders. No need to redistribute a XP table.

**Awakening.** `unitupdate` and `enhancescreen_11446.updateall` choose 1 star indicators...6 according to 1...50, 51...60, 61...70, 71...80, 81...90 and 91...100. `enhancescreen_11446.enhancego` uses the pre-improvement level to choose the stage; the XP top is the threshold of its last level: 78700, 127950, 202200, 303950, 451950 or 649950. With sufficient resources, `enhancescreen_11446.awakengo` in 50/60/70/80/90 assigns respectively 82500/134250/211000/316500/469500 XP, discounts materials and gold and recalculates level. There is no star multiplier or a second persistent level of awakening in the blow. The active range modifies the active; the passive, the passive contribution. None multiplies the individual base.

**Individual growth.** For $c$ copies use $g=1+c\cdot0.05$. For each $b$ base (HP, ATK, DEF), if the level is 1, the result is $\lfloor b g\rfloor$. From $L=2$ level it is $b+\lfloor (L b/k)g\rfloor$, with $k=10,10,50$, respectively. **No** multiply the entire sum by copies. DEF is a magnitude in percentage points. Use `Number` (binario64) operations in the order indicated; truncation to zero for integer conversions on this domain, floor where floor is indicated and $R(x)$ = nearest integer with draw to $+\infty$. Do not round intermediate percentages as the presentation does.

**Pets.** `updatepetlevel` calculates the value for ID; `statsupdate` adds those values per family to the ten active equipment positions. For entire stock $n\ge1$ define $q_k=\lfloor\min(n,100)/k\rfloor$. For the five legendary groups the value is **the double** of the common one in the same row.

| Channel | Common IDs | Legendary IDs | Common value |
|---|---|---|---|
| HP % | 1...24 | 121...126 | $3+q_{20}$ |
| ATK % | 25...48 | 127...132 | $2+q_{20}$ |
| DEF % | 49...72 | 133...138 | $1+q_{25}$ |
| Critical rate, points | 73...96 | 139...144 | $1+q_{50}$ |
| Critical damage, hundreds | 97...120 | 145...150 | $2+2q_{25}$ |

With stock 0 there is no writing in that routine. The previous value persists (by initializing the 150 inputs: $1+((m-1)\bmod 5)$). The adder checks the **ID**, does not recheck the stock. Do not confuse non-existent pet in a post (ID 0, does not sum) with valid ID pet equipped with inconsistent data.

**Recomposition order.** First current pets; then all passive HP Cache of posts **previous**; then, per post, read the other contributions of the cache and only then overwrite that post with the record of the current training. It doesn't filter for HP alive. A second recomposition without another change already uses the new IDs/ranges; do not invent a second call to hide the lag. On start without effective cache, no ID passive matches. `ppaskilllvlx` is not the field `ppaskilllvl` used in the calculation.

| ID passive cache, range $r$ | Input to the group |
|---|---|
| 1, 2, 3 | Relatively ATK, DEF, critical rate: $+2r$ points. |
| 4 | Add the $(0.1,0.2,0.3,0.4,0.5)$ input corresponding to $r$ to the multiplier. |
| 5 | HP: $+3r$ points. |
| 6 | Capacity: $+5r$ MP; speed: **+1 per** position with that passive, not by range. |

Sean $M_x$ and $S_x$ the pet and passive sums, respectively, for a $x$ channel. For HP%, ATK% and DEF% the bonus is $M_x+S_x$. The rate is $5+M_{tasa}+S_{tasa}$ and the critical multiplier is $1.5+M_{crit}\cdot0.01+S_{crit}$. For each new ID, `slotHpOnBuild` truncates $\mathrm{grownHp}\,(\mathrm{hpPct}\cdot0.01+1)$; ATK and DEF of the post are integers of `grownAtk`, `grownDef`, **without** built-in bonuses. `partyupdate` displays ATK bonified truncated and DEF as sum; do not use those labels to hit. Live and maximum HP are only initialized with the HP built on the first wave.

**Enemies.** `enemysetup` materializes five positions: zero leaves HP current and life inactive; positive activates the position. Wave interface: per position, ID, element, current/maximum HP, ATK, DEF, % ATK, rate and critical factor; in bosses, four action codes and four own/four group increments. An ordinary template starts with maximum = current. The supplier can deliver solved values, also a different maximum from the current one when the special preparation distinguishes them. Do not copy bases from the allied catalog. This is the common part of growth ($N$ = encounter level, $h=(ID-1)\bmod3$):

| IDs | $h$ | HP | ATK | DEF | Rate | Factor | % ATK |
|---|---:|---|---|---:|---:|---:|---:|
| 1...24 | 0 | $100+75N$ | $20+10N$ | 10 | 10 | 1.5 | 0 |
| 1...24 | 1 | $80+50N$ | $30+15N$ | 10 | 10 | 1.5 | 0 |
| 1...24 | 2 | $80+50N$ | $20+10N$ | 20 | 20 | 1.5 | 0 |
| 25...48 | 0 | $200+100N$ | $30+15N$ | 15 | 20 | 1.5 | 10 |
| 25...48 | 1 | $150+75N$ | $50+20N$ | 15 | 20 | 1.5 | 20 |
| 25...48 | 2 | $150+75N$ | $30+15N$ | 30 | 30 | 1.5 | 10 |
| 49 | - | $200+100N$ | $30+15N$ | 20 | 40 | 2 | 25 |
| 50 | - | $200+200N$ | $30+25N$ | 30 | 50 | 2 | 30 |
| 51 | - | $500+300N$ | $30+40N$ | 40 | 60 | 2.5 | 40 |

In 1...48, $1+\lfloor((ID-1)\bmod24)/3\rfloor$ element; in 49...51, shadow. There are also fixed branches 52, 53, 61, 62, 71, 72 and 121, and an overlap conditioned by **the ID of first place** in 81...120; they are not extrapolation by level or a dense catalog up to 121. The special values and mode source are 5.1b inputs, not default values for an unknown ID.

## 3. Elemental affinity and damage

Rows = **attacker**; columns = **defender**. The 64 pairs were matched separately **** in `checkelement`, `checkelement2`, `checkelementall` and `checkelementall2`: 256 assignments, without differences guiding the axes as well. In single output, the slope launcher element is used if there is, otherwise the cursor element; in area output, the launcher element. In entry the enemy of the cursor is used, in front of the selected ally or the area post.

| Attack/receive | Water 1 | Wind 2 | 3 Fire | 4 light | Darkness 5 | Corrupt 6 | DJ 7 | Shadow 8 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Water | 1 | 0.5 | 1.5 | 1 | 1 | 1.5 | 0.9 | 1.1 |
| Wind | 1.5 | 1 | 0.5 | 1 | 1 | 1.5 | 0.9 | 1.1 |
| Fire | 0.5 | 1.5 | 1 | 1 | 1 | 1.5 | 0.9 | 1.1 |
| Light | 1 | 1 | 1 | 1 | 1.5 | 1.5 | 0.9 | 1.1 |
| Darkness | 1 | 1 | 1 | 1.5 | 1 | 1.5 | 0.9 | 1.1 |
| Corrupt | 1.5 | 1.5 | 1.5 | 1.5 | 1.5 | 1.5 | 1.5 | 1.1 |
| DJ | 1 | 1 | 1 | 1 | 1 | 1.5 | 1 | 1.1 |
| Shadow | 1.1 | 1.1 | 1.1 | 1.1 | 1.1 | 1.1 | 1.1 | 1.1 |

For `attackenemy`, `attackme`, `skillatk` and `enemyskillatk`, be $A$ the attack of the position that works, $B$ its percentage bonus (from the group on leaving, from the enemy on entering). The gross defensive factor is:

* **Basic** output, single active or area: $F=(100-enemyDef)\cdot0.01$ per receiver.
* **Entry** Basic, Single Head or Head of Area: $F=(100-slotDef+defPct)\cdot0.01$ per receiver. The **positive sign** increases incoming damage; it is not $100-(slotDef+defPct)$. If $F\le0$ replaces it with $0.01$ in both directions, do not cut high values to 1.

By eligible impact, bypass $U_{100}=1+\lfloor100u\rfloor$, $0\le u<1$. If $U_{100}\le$ rate, $C$ = attacker critical factor; if not, $C=1$. Allies use the pair of the group; enemies their own pair. Tag: Critical prevails; without it, advantage if $E\ge1.2$, resistance if $E\le0.8$, normal in another case (includes 0.9 and 1.1). There is no additional precision draw or percentage dispersion of damage.

$$D=\max\big(1, R(A\,(B/100+1)\,F\,C\,E\,P)\big).$$

Multiply from left to right before rounding **once per impact and white**, not every factor nor the sum of impacts. $P=1$ in basic; in allied active, current power. In the first enemy, 3 pattern multiplies by 2 to a white, 2 pattern **divides by 2** the product to each live ally; 1 pattern is basic. In area **are calculated all** live results in order of position before applying them. `battlemenu` also **writes**: in the group and in each enemy occupied, % ATK, DEF group/enemy and rate below 1 pass to 0; DEF group/enemy reaches maximum 99; critical factor $\le1$ passes to 1. There is no rate/ATK/factor analogue ceiling on that pass. Do not cut the player's own DEF to 99.

**Random consumption.** $U_n$ designates the same transformation in 1...$n$. In basic ally: critical, then sound variant (1...2 if critical, 1...3 in another case), then apply HP. In basic/unique enemy: first white $U_7$, then critical and sound. Head area: critics only of living allies in order, then a variant of critical sound even if none were critical. Ally active: a $U_3$ invocation variant when launching; in `skillatk` only critics (in area, live enemies in order). The enemy invocation also draws variant. `battlesetup` also consumes an initial selection $U_7$. Variants are drawn even if audio is not requested to play in those routines. In cura/stun, see section 5. After the subtractions, each newly fallen enemy, per position, consumes gem, gold, if gold was right an integer 0...99 additional to the base amount, and then three successive chest draws ($U_{100}$ threshold tests). The liquidation is out. This orders **within a** event; it does not prescribe how to sow or intersect a global RNG.

## 4. Dispatch, MP and the clock

1. `frame84` opens the battle with scalar damage logs and seven indexed in 1, 1 power, without launcher, 1 phase pattern. Before `enemysetup`/`battlesetup`, fix **once** $\mathrm{mpLimit}=49+\mathrm{accountLevel}+\mathrm{extraCapacity}$, $\mathrm{teamMp}=R(\mathrm{mpLimit}/2)$, $\mathrm{mpSpeed}=\mathrm{speedUnits}$ using the latest addition available; initial account **50**, seven recharges **360/360**. Do not retroactively read bonuses from a subsequent pass. `updatemp` limits the balance to $[0,\mathrm{mpLimit}]$.
2. `battlesetup` recomposes stats, puts cursor in 1 and initial allied side if ordinary, enemy if boss. In the latter case it blocks allied skills; `eneanimiaton_11723.frame114` or `frame126` lift lock after sequence of **skill** enemy, not any basic. The `fightstarttran_11787` transition first enables entry and then requests the first dispatch.
3. `battleupdate` requires open dispatch and wave. Before the basic of **any** side, automatic, without initial locking, examine 1...7: present ID, HP >=1, recharge >=360, MP >= cost. Take the first eligible. Manual: `skillbt1x` and counterparts check these conditions, enabled battle, automatic shutdown and released opening; write a single slope launcher (another valid click replaces it), do not count yet. The dispatcher revalidates the **** life flag of the slope, not all button conditions. If you do not live, clean and re-send. `skillgo` indicates the selection, it does not execute the impact.
4. Without active, each side is moving through growing positions, without a run of initiative. Only ask for basic if ID positive and HP >0. A vacuum/fall advances the cursor without impact. `uniitx_11758` and `eneanimiaton_11723` separate impact and then: the basic impact advances the cursor after applying damage. The active ally does not advance the basic cursor. When you finish 7 allies or pass the enemy 5 you program `battledelay`: 15 normal events or fast 8, subtracting **one** per event. By beating alternate side, reset cursor to 1 and dispatch. The 100/50 auxiliary value written there does not replace the 15/8 of the next wait. When closing the enemy route, the pattern index advances, with a return from 4 to 1. Only the first enemy consults that pattern to launch an active; others ask for basic except stun.
5. Initial enemy target: first HP >=1. `eneselbt1x` and counterparts allow you to mark one present and alive while the battle is enabled, even in car. At drop the first HP >=1 is taken, not the next neighbor. The single enemy attack uses `selectmego`: start in $U_7$, move circularly through HP non-positive, until the first live (the seventh candidate is the last without another jump). Do not evenly bypass the list of live. The area does not use the mark to filter targets.
6. Per `mpgain` event registered **and** battle enabled: subtract normal $v=1$ or fast $v=2$ to the account; if <1 remains, add **2 MP**, limit and replace the account with $40-5\,mpSpeed$ (do not drag excess). Then, in **the seven posts**, even empty/fallen, if the previous recharge was <360, add $v$ without clamp: 359 can pass to 361. Ready light is evaluated in the other branch of the counter; do not use light as a logical condition. The button and dispatcher compare to >=360.
7. `activateskill` subtracts the cost, limits MP, restarts only recharging of the launcher to 0, unregisters `mpgain`, locks dispatch and opens the effect gate. `endskill` closes that gate, returns to 1 power, enables area and impacts, removes slope, records pulse, opens dispatch and, if wave is open, re-dispatches. The **active enemy** does not charge MP nor disregister that pulse. Speed changes attack, hit and launch clips and counter advance, not damage coefficients. Repeat active automatic and fast force in `battlemenu`. **UNVERIFIED** that wall time is divided by two or which event will be delivered first when you match.

## 5. Active skills, HP changes and status effects

**Power executed.** `skillgoani_11794` requests animation and then `gobuff` in different methods. With the open-acting gate, for **1** range $P=2$ (ID 1), $1.5$ (2...10), $1.2$ (11), $1$ (12...20) are typed. For **2 ranges...5 none of those branches writes** power: the previous one is maintained, usually 1 after input/end. Repeated comparisons with 1 range are not an ascending range table. This does not prevent applying the auxiliary effect corresponding to the actual range. Do not use `skilldescupdate` as a formula. It matters if the effect event has already occurred before an impact.

| Single ID / area (or support) | Single MP / area | `gobuff` enabled delivery effect, with $r$ range |
|---|---:|---|
| 1 / 11 | 10 / 15 | Just power. |
| 2 / 12 | 15 / 20 | Group: $+r$ ATK points. |
| 3 / 13 | 15 / 20 | Group: $+r$ DEF points. |
| 4 / 14 | 15 / 20 | Group: $+r$ rate and $+a_r$ critical factor. |
| 5 / 15 | 20 / 25 | Recover $5+5r$ MP with stopper. |
| 6 / 16 | 15 / 20 | Auxiliary healing in seven positions; fractions by rank: 0.12, 0.18, 0.22, 0.26, 0.30. See double application below. |
| 7 / 17 | 20 / 30 | Attempts to stun; scope of **** draws other than that of **** writing. |
| 8 / 18 | 15 / 20 | $-r$ % ATK enemy (only: marked; area: only live flags). |
| 9 / 19 | 15 / 20 | $-r$ DEF enemy (same filter). |
| 10 / 20 | 15 / 20 | $-r$ rate and $-a_r$ enemy factor (area runs through **all five**, without life filter). |
| 21 | 30 | Support healing; fractions: 0.40, 0.45, 0.50, 0.55, 0.60. |
| 22 | 30 | Group: $+r$ to % ATK, % DEF and rate, $+a_r$ to factor. |
| 23 | 30 | Five posts: $-r$ to % ATK, DEF and rate. Subtract 0.1 to the factor if the previous factor >=1 and $r\le4$; otherwise 0.2. |
| 24 | 5 | Recover $15+5r$ MP with stopper. **No** writes speed despite description. |

$a_r=0.1$ in 1...4 and $0.2$ ranges in 5. Changes are cumulative sums/restalls on the live value, not compound percentages, replacements or soft drinks of duration. `gobuff` ends with `battlemenu` normalization; it does not close its gate alone. Do not withdraw bonds to the N turns or when your supplier falls. The head, upon receiving `enemybuffgo` **in phase 1 and in head meeting**, adds to the 1 position the increases of the encounter and subtracts the decrement from the group; processes ATK/DEF/rate only if each set value >=1 and critical factor if >0, then normalizes. Finishing an active reset impact power, **no** these stats. In these routes there is no counter or application of absorbent shield, poison/DoT, tick damage, resurrection or stun ally; do not add those effects by an icon or a tag.

**Cure.** Before filtering lives, for each $i=1\ldots7$ in order, whether empty or dead, write in `hitBySlot[i]` $R(allyHpLimit[lanzador]\cdot f_r)+U_{slotLevel[lanzador]}$. Do not use ATK, element or critic. With healing impact type, `dodmg` adds that value only to the live flag ally and limits by **its own maximum**. It doesn't change the flag. The cure does not turn life negative on its own; there is a second independent stage:

**`dodmg` literal routing.** After possible cure, without early return, apply the first **** of these branches. This also matters if a click left a pitcher pending for a basic.

1. If allied side and no slope, **or** is ID 1 pending...10: subtract `hitScalar` from the marked enemy.
2. If `basicState` is worth 1 (ability), there is slope and ID 11...20: every enemy with live flag subtract its `hitBySlot`. In the ID 16 cure are the newly calculated **values for** allies, not a new attack on enemy defense.
3. If enemy side: with 2 pattern and 1 cursor subtract `hitBySlot` from each live ally; otherwise subtract `hitScalar` from the marked ally. The 21 cure delivered during that side also arrives here, even if it is not an offensive skill. On allied side the 21 without subtraction branch only cures.
4. Otherwise there is no second subtraction. Then process casualties and terminal conditions. The ID 6 does not write `hitScalar` when curing: you can subtract the last **scaler**, even before the impact of your clip. Coming out of this healing call, the ordinary type is restored. These effects are consequences of readings/writing, not guessing how "should" cure.

**Successive Impacts.** `summoneffects_11726` contains sequences of three single-impact calls and one end, while the area can report from multiple clips. `skillatk` requires impact gates and open area. After solving area closes the **area gate before** applies; after a single one leaves it open. Each single impact admitted recalculates and draws critical; do not divide by three. When any enemy falls while there is slope, `dodmg` closes the impact gate, avoiding applying the remaining ones to replacement. `playskillani` end schedule after 12 events for area with live white and 22 supports...24, 10 for 21; the `onetimergo` account subtracts one per delivery regardless of speed. Do not confuse clip end, active end and duration of a buff.

**Stun.** When starting battle, five monster flags and one boss flag are free (=1); slope =2. ID 7 consults the marked monster; ID 17 runs through 1...5 even without occupant. For each free flag, $U_{100}\le15+5r$ succeeds, but **only writes** if that index is 1 and the battle is not a boss. Then, if the boss flag is free, make **another** cast $U_{100}\le2r$, even in ordinary battle; only with boss writes the boss flag, regardless of the marked enemy. A flag already pending omits its own draw; it does not accumulate or prolong an accountant.

When dispatching an enemy present and with HP: in ordinary battle it acts if its flag is free; with boss it acts if the global flag of the boss is free **or** if it is companion (index >=2) and its own flag is free. If not, order stun clip, hide indicator and release monster flag (ordinary/accompanied) or boss (head of 1 post). That **branch does not advance the** cursor; `eneanimiaton_11723.frame133` resends. Do not model it as "lose exactly one turn": in the sequence delivered without another intervention the same position can already act (B14).

## 6. End of a wave and transitions between waves

In `dodmg`, after updating HP, five enemies with a live flag are first crossed: HP <1 passes to 0, death is requested, the mark is replaced if applicable, drop draws are resolved and the flag is disabled. Then the seven living allies are crossed: HP <1 passes to 0, fallen and without skill control. **Two independent tests**, not an exclusive priority: (1) if the five enemy HPs are <=0, block dispatch; last wave asks for victory (`winner` 2), another calls for transition. (2) If the seven allied HPs are <=0, block dispatch, write defeat (`winner` 1) and call for termination. If both preached are true, that is the sequence and the last write; it does not show what physical transition prevails. Without invoking the applicator, no victory is tested by drawing an empty bar.

| Between `wavecomplete` and the next `battlesetup` | What happens, no interspersed events |
|---|---|
| Wavestep | The pulse is removed, input and wave are closed. `fightstarttran_11787.frame65` increases the wave; `frame87` requests `enemysetup`, which calls `battlesetup`; `frame121` enables input and `frame132` dispatches. No `frame84` run again. |
| Allies | Current HP, maximum **and fallen** continue. Post record and bonuses are recalculated by `statsupdate`; this replaces group live bonuses/debuffs with pets and passive ones, even if the built-up HP would now be another. Do not fill in HP or match the maximum to recalculation. |
| MP and recharges | Keep balance, capacity, pulse rate, partial count and the seven recharges. The pulse is re-registered, effective only after rating. Don't give half a bar or leave everything ready to change gear. |
| Enemies | Identity, HP, life flags and stats of the new occupant are reconstructed according to template; previous ordinary modifiers do not apply to the new template. First positive HP is chosen and initial ally is drawn again. The stun indicator is hidden, but the **stun flags are not restarted** in these routines: an unused slope can affect the new occupant. |
| Dispatch | 1 cursor is replaced, side by side, 20 auxiliary delay, open gates/wave/impact and locked opening if boss. The **non-** pattern, slope, power and area gate phase receives the entry-to-battle reset; an end-of-ability callback is a different event. Neither is the accumulated booty restarted. |

`battlecomplete` removes the pulse and closes input and wave; transition uses the result to present victory/defeat. `exitbattle` exits into results or retry. Emitting the result is not accrediting XP, gold or materials.

## 7. Deterministic test vectors

They are synthetic cases of **events**, not captures or complete games. Each case is independent. For an isolated impact: side of the attacker, one live stand per side unless indicated, HP and maximum 1000 for unspecified targets, with no initial casualties or slope except for the specified launcher, open gates, normal manual mode, basic pattern; ATK 100, % ATK, DEF and 0 rate, 1.5 factor and water/water elements except replacement. A local active test already launched does not charge its cost again. In clearance tests, the non-listed posts are empty; in aggregation tests, the non-listed contributions are zero. An unmarked **** sound draw is worth 1 on your domain; in each downtime, the five booty tests are worth 100 with 0 thresholds, with no sixth amount draw. No ticks/clicks/callbacks implied. Final vectors compare integers exactly; only fractional multipliers are shown abbreviated (absolute read tolerance $10^{-12}$, **no** rounding the combat state).

**B01: Level Border and Awakening.** Bases (103,53,9), two duplicates: $g=1.10$. XP 99 -> level 1, floors (113.3,58.3,9.9); to 100 -> level 2, add the floors (22.66,11.66,0.396) to the base. On another record in 78700, authorize awakening with the required resources: XP assigned 82500 -> level 51, indicator 2. Output (two thirds, XP/level/indicator): `[[113,58,9],[125,64,9],[82500,51,2]]`.

**B02: Stabilized group.** One level unit 1, no duplicates, bases (200,80,10); six passive positions (ID:range) 1:3, 2:2, 3:4, 4:2, 5:4, 6:2, already cached. Pets (ID:stock) 1:40, 25:20, 49:25, 73:50, 145:75 -> contributions (5,3,2,2,16). HP $200(1+0.17)=234$; ATK 80 and DEF 10 remain. Group: ATK $3+6$, DEF $2+4$, $5+2+8$ rate, $1.5+0.16+0.2$ factor. 8 Level Account -> MP $49+8+10=67$, balance $R(33.5)=34$, speed 1. Output (position; group; deposit): `[[234,80,10],[9,6,15,1.86],[67,34,1]]`.

**B03: Change of equipment and photo of the MP.** Single position, HP grown 100; in passive cache 5:4, incoming 6:3, without pets. First pass: HP $100(1+0.12)$, extra capacity 0, speed 0. Log in with 1 account -> capacity 50, balance 25, speed fixed 0. Second pass in preparation: HP 100, extra $3\cdot5=15$, added speed 1. The deposit already created does not change. Output (two passes; deposit after): `[[112,0,0],[100,15,1],[50,25,0]]`.

**B04: Pet loading.** `[252]=41`, `[262]=73`; stock 41:60, 73:50, 2:20. Alternate active equipment 2 and 3, recompose after each choice. Without other relevant inputs, HP grew 100. ID 41 da $2+3=5$ ATK, 73 da $1+1=2$ rate, 2 da $3+1=4$ HP. Per team read (ID of 2, HP of the ally, % ATK, rate with 5 base). Output (Legality 2/3; Strict 2/3): `[[73,100,0,7],[2,104,0,5],[41,100,5,5],[73,100,0,7]]`.

**B05: The eleven passive skills.** Save rank 4 for the eleven affected units and 2 for the eleven intermediate recipients; leave the rest at 1. Load, select A=(6,60,61,62,63,66,67) or B=(64,65,68,69), stabilize and enter each battle separately with account level 1, base HP after growth 100 and no pet contribution. A has two ATK bonuses and one of each other channel: Legacy yields $2+2$ ATK, $2$ DEF, $5+2$ critical rate, $1.5+0.1$ critical multiplier, $3\%$ HP and $50+5$ MP; Strict uses rank 4 rather than 1. B has one ATK, one critical rate and two MP bonuses. With either policy, all intermediate recipients end at 2, not 4. Output for A (ATK%, DEF%, rate, factor, HP, capacity, balance, speed) and B (ATK%, rate, capacity, balance, speed), each in Legacy/Strict order: `[[4,2,7,1.6,103,55,28,1],[16,8,13,1.9,112,70,35,1],[2,7,60,30,2],[8,13,90,45,2]]`.

**B06: Critical Threshold and Defense.** Three independent basics: water, ATK 83, bonus 20, enemy DEF 25, rate 15, factor 2. Product before affinity/critical $83\cdot1.2\cdot0.75=74.7$. Fire, 15 draw -> $R(224.1)$; fire, 16 -> $R(112.05)$; wind, 16 -> $R(37.35)$. Output (damage of each): `[224,112,37]`.

**B07: Ally Defense and Boss Pattern.** Enemy ATK 100, 10 Bonus, 10 Rate, 1.5 Factor, DEF Ally 30, DEF Group 12, Neutral. By standalone variant: unique choose ally with 7 draw (just live 1), critical 10; critical area 10 for the only alive. $F=0.82$, critical product $135.3$ before pattern. Basic, 3 pattern and 2 pattern respectively give $R(135.3)$, $R(270.6)$ and $R(67.65)$. Output: `[135,271,68]`.

**B08: Full matrix.** In each of the four search engines, deliver the pairs (row, column) of section 3 in order of ID, one at a time. The expected result per pair is the cell, not the transpose. To test the application, ATK 100, neutralize all other factors and use critical 100 with 0 rate; in power impact 1, water -> DJ and water -> shadow give 90/110, both with normal labeling. Corrupt -> DJ and DJ -> corrupt dan 150/150; DJ -> water and water -> DJ are not symmetrical. Output (checked cells; four previous damages and DJ -> agua): `[256,90,110,150,150,100]`.

**B09: Allied area, single application.** ID 11 range 1: effect -> 1.2 power; ATK 60 water launcher, 30 rate, 2 factor. Live enemies 1 fire DEF 0 and 3 wind DEF 20, HP 500 each. Impact with critics (30,31) -> $60\cdot2\cdot1.5\cdot1.2=216$, $R(60\cdot0.8\cdot0.5\cdot1.2)=29$. Another impact callback before the end: closed area gate, no pull. Output (damage, HP): `[[216,29],[284,471]]`.

**B10: Power and multiple strokes.** Two independent releases of ID 1, ATK 30; in each initial power 1, deliver effect, three impacts (critical 100,100,100) and end. 1 Range writes 2: $1000-3\cdot60=820$. 5 range does not write: $1000-3\cdot30=910$. End returns power to 1 on both. Output (power during attack, final HP, power at completion): `[[2,820,1],[1,910,1]]`.

**B11: Individual Cure and Stop.** Ally Bando, ID 21 2 range, 1 8 level launcher; four positions (HP/max.) 50/201, 97/100, 0/300 drop, 100/300. Event effect, healing draws (1,8,5,2,4,6,7). Base $R(201\cdot0.45)=90$, cures calculated 91,98,95,92,94,96,97. The second saturate, the third still falls, the voids do not receive. Output (HP of the four): `[141,100,0,192]`.

**B12: The hybrid cure also applies a scaler.** Allied Bando, ID 6 range 1, 4 level launcher, ATK 20, HP 30/100; 20/40 companion, 80 enemy HP, `hitScalar` previous 17. Effect with draws (1,4,3,2,1,3,2) -> 12 base, 43 allies and 36; in the same call the enemy passes to $80-17=63$. First critical 100 posterior impact: $R(20\cdot1.5)=30$, 33 left. Output: `[43,36,63,33]`.

**B13: Accumulation, limits and replacement.** Group (ATK%, DEF%, rate, factor) of formation (2,10,5,1.5), already in combat (2,98,5,1.5) by previous increases. Deliver two 22 support effects range 3 (different pitches): add (3,3,3,0.1) each time and limit DEF to 99. Two 23 effects range 5 to enemy (7,8,9,1.3): subtract (5,5,5,0.2) at once and normalize. An end of skill does not eliminate changes; preparing another wave (initial selection 1) with the same formation and enemy template recovers the base, not the time value 98. Exit (group and enemy after two, new group and enemy): `[[8,99,11,1.7],[0,0,0,1],[2,10,5,1.5],[7,8,9,1.3]]`.

**B14: Stun does not amount to jumping a post.** ID 17 range 2, ordinary combat, enemies 1 and 2 alive, all flags free. Effect with (25,1,100,1,1; head 1): 25 and 4 thresholds; only 1 monster is written. Unlock enemy 1 -> stun clip and release flag, still cursor 1. Deliver continuation -> basic **same enemy**. In variant with boss: ID 7 2 rank marked in 2 companion, draws (1,4) -> only the global boss flag is pending. Output (1/2 flags after area; 1 flag and cursor when consuming; variant head flag): `[[2,1],[1,1],2]`.

**B15: Cost, pulse, saturation and fast recharge.** Account 11, a passive MP range 1 already added: maximum 65, balance 33, speed 1, 50 account, ready recharges. Manual: select ID 24 range 3 in position 1 and clear -> balance 28, recharge 0. A tick while the pulse is not recorded does not alter anything. Effect adds 30 -> 58, does not increase speed. End; pick fast. To the fast 25 ticks: first pulse, balance 60, account responded to 35, recharge 50. Then a regular tick and fast 154 -> recharge $50+1+308=359$, already saturated MP. Another fast -> 361 (2 position remained in 360); asking for skill costs the same. Output (after charging; after 25 rapids; final border MP/reloads): `[[28,0],[60,35,50],[65,359,361,360]]`.

**B16: Priority, white and change sides.** Ally 2 and 5 positions live, both with active ID 1, cost 10, ready; MP 10. In three independent dispatches: Auto choose 2; Manual, click 2 followed by 5 choose 5; with locked head opening does not launch any. In targeting test with those live ones, $U_7=1,3,7$ returns 2,5,2 respectively. In another with 2 and 4 enemies alive, first marks 2, click 4 -> 4; in 4 there is 1 HP, basic ally with critical 100 knocks it down, returns the brand to 2. A quick end-of-side wait with 8 counter -> after 7 deliveries remains 1, with the alternate octave and returns to cursor 1. Output (launchers; allied targets; enemy marks; counter before beating/cursor after): `[[2,5,0],[2,5,2],[2,4,2],[1,1]]`.

**B17: Intermediate Oil.** 1 Wave of 2, ordinary. Allied 1 in 37/100, another dropped in 0/80; tank 31/50, account 17, recharges (123,360), temporary ATK bonus 9 based on 0, stun slope in monster 1. Last enemy in position 1 with HP 9, basic ally ATK 10 critical 100 -> $R(10\cdot1.09)=11$, HP 0. Deliver transition, preparation (initial ally $U_7=2$), enable, without intermediate tick. New ID 1 Level 2 Template: HP $100+75\cdot2=250$, ATK $20+10\cdot2=40$. Without changing maximum allies or recovering the fallen one. Output (wave, HP allies, maximum drop; balance/account/CD1; ATK% group, HP/ATK enemy, flag stun): `[[2,37,0,80],[31,17,123],[0,250,40,2]]`.

**B18: Ultimate wave, defeat and double condition.** Three test applicator, last wave. (a) Unique enemy HP 3, live ally, basic 4 critical 100: 0, victory. (b) Unique ally HP 3, live enemy, basic 4, white draws 7 and critical 100: 0, defeat. (c) Inject both sides already without HP or live flags and apply 0 climb: you ask for victory and then defeat; the stored result is defeat. It does not state that (c) is normally achievable. Output (codes ordered on each trace; last third write): `[[2],[1],[2,1],1]`.

**B19: Rounding and flooring.** Basic neutral enemy ATK 3 with DEF own ally 120, DEF group bonus 0: non-positive factor -> 0.01; $R(0.03)=0$ -> minimal damage 1. Second case, basic ally ATK 3 against wind, attacking water, DEF 0 -> $R(1.5)=2$. 100 critics; first white $U_7=1$. Output: `[1,2]`.

**B20: Effects that reuse the curing vector.** (a) ID 16 range 1 during allied side, 2 level, 20/100 launcher; two live enemies with HP 60 and 80. Only deliver effect, draws (2,1,1,1,1,1,1): 12 base -> ally 34, enemies $60-14$ and $80-13$. (b) ID 21 range 1 during enemy side, basic pattern, ally marked = 20/100 launcher, level 1, climb previous 7. Seven draws of 1 -> cure 41 and then subtract 7, HP 54; no new enemy hit was asked. Output: `[[34,46,67],54]`.

**B21: Anticipated end of unique impacts.** ID 1 range 1, ATK 10; two living enemies, HP 15 and 40. Deliver effect and three unique callbacks, then end. First critic 100: $15-20\le0$, dies 1, the brand passes to 2, closes the damage gate. The following two calls do not draw critical or subtract HP. Fin opens the gate again. Output (HP, new brand, number of critics consumed): `[[0,40],2,1]`.

## 8. Unverified behavior

| Unverified | Discriminatory evidence and scope of the blockade |
|---|---|
| **UNVERIFIED: physical order of events** input, MP, delay, effect, impacts of multiple clips and end; click while there is a basic in flight, change of speed and loss of focus. | AVM2 probe: record event, cursor, slope, gates, MP/CD and HP before/after in the same frame, normal and fast. Blocks an autonomous dispatcher that promises parity, **no** the Rust reducer that receives sorted events. |
| **UNVERIFIED: effective sequence of clips per** element, number of callbacks delivered before a cut, re-entry after head stun/opening and after death by hybrid cure, end area against wave start, physical result of two terminal orders. | AVM2 probe with last enemy to 1 HP, another target next door in a second test, cures 6/16/21 on both sides, areas with multiple receivers and stun at first place. Also register scalar/indexed records and who lifts the lock. It blocks certifying an end-to-end battle; it does not change static branches or justify introducing a lost shift or a "fixed" cure. |
| **UNVERIFIED:** real cadence (FPS, clip duration, pause, player suspension) and normal/fast real time ratio. | AVM2 probe with separate event counter and wall clock; necessary before fixing a time adapter, not before implementing the logical tick. |
| **UNVERIFIED: RNG global** (seed, resolution, calls from other interspersed clips/audio/botin). | For game replay parity, instrument consumption and order in AVM2; a single trace does not demonstrate the algorithm. It does not block explicit draws by event or authorizes the choice of a PRNG compatible by intuition. |
| **UNVERIFIED: live status of** caches when entering each route, after loading/changing equipment without second pass, or after residual callbacks when switching waves. | AVM2 probe with two identified passes, both added MP, fixed tank and stun flags. It does not block transitions with explicit prior status; it does block universal initialization independent of the route. |
| **UNVERIFIED: role, scalar rarity and individual** critical fonts for the 277 rows. | Question of data/producers, not to complete ranges. They're not entries from the hit checked. Only to demand additional evidence if they want to be displayed as attributes; a synthetic probe does not create the catalog. |
| **UNVERIFIED: physical storage and rereading between** processes. | The two detours are closed at token level. Reopen in a compatible player if you intend to certify persistence; do not block `Legacy`/`Strict` logic. |
