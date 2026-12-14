# Resolving duplicate actor instance names

**Finding.** In 17 of the 21 snapshots, a game operation uses **direct property access**: 11 access `c3`, one accesses `c1` and five access `weapon`. Each of the other four contains two `c3` instances, but access to that particular parent is **unverified**. No actor operation was found that selects between those siblings by a name search or index. How the program accesses the instance and which instance was bound on entry to the frame are separate questions.

## Inventory and access paths

One row for `(padre, frame local, nombre)`. The two central columns give **ID definition @ local depth**, from back to front; they are not indexes or indicate order of high. Of the 15 pairs `c3`, the 199 is below in 12 and above in three. The classification describes the code site, not that it was executed in that frame.

| Parent | Frame | Name | Bottom: ID @ depth | Top: ID @ depth | Operation |
|---:|---:|---|---|---|---|
| 8670 | 3 | `c3` | 199 @ 1 | 8320 @ 5 | Hand-sleeved tint |
| 10608 | 49 | `c3` | 199 @ 1 | 10371 @ 5 | Shoe tint |
| 10608 | 50 | `c3` | 199 @ 1 | 10377 @ 5 | Shoe tint |
| 10608 | 51 | `c3` | 199 @ 1 | 10383 @ 5 | Shoe tint |
| 10608 | 52 | `c3` | 199 @ 1 | 10389 @ 5 | Shoe tint |
| 10608 | 53 | `c3` | 199 @ 1 | 10393 @ 3 | Shoe tint |
| 11230 | 63 | `c1` | 11018 @ 1 | 11024 @ 3 | Torso shirt tint |
| 12256 | 68 | `c3` | 199 @ 1 | 11954 @ 6 | Belt tint |
| 16228 | 114 | `c3` | 199 @ 1 | 15435 @ 5 | Mouth tint |
| 16487 | 1 | `c3` | 16486 @ 10 | 199 @ 12 | Inner eye tint |
| 16487 | 2 | `c3` | 16486 @ 10 | 199 @ 12 | Inner eye tint |
| 16487 | 3 | `c3` | 16486 @ 10 | 199 @ 12 | Inner eye tint |
| 17121 | 1 | `c3` | 199 @ 7 | 17120 @ 10 | UNVERIFIED Access |
| 17125 | 1 | `c3` | 199 @ 7 | 17124 @ 10 | UNVERIFIED Access |
| 17129 | 1 | `c3` | 199 @ 7 | 17128 @ 10 | UNVERIFIED Access |
| 17133 | 1 | `c3` | 199 @ 7 | 17132 @ 10 | UNVERIFIED Access |
| 24240 | 1 | `weapon` | 9433 @ 1 | 24206 @ 240 | Front Prop and its descendants |
| 24338 | 4 | `weapon` | 9433 @ 1 | 24337 @ 226 | Front Prop and its descendants |
| 24338 | 5 | `weapon` | 9433 @ 1 | 24337 @ 226 | Front Prop and its descendants |
| 24338 | 6 | `weapon` | 9433 @ 1 | 24337 @ 226 | Front Prop and its descendants |
| 24338 | 7 | `weapon` | 9433 @ 1 | 24337 @ 226 | Front Prop and its descendants |

**Colors - VERIFIED BY STATIC INSPECTION.** `MainTimeline.updatechar` (editor) and `MainTimeline.updatestudiochar` (Studio) assign the transformation to **member** of the active clip. The 1c parents' intersection and the [Channel map](color-bindings.tsv) distinguish hand sleeves (`sleevehand_2109`) from shoulder sleeves, shoes on each foot (`shoe_3447`), waist shirt torso (`bodyshirt_3751`), both belts (`beltbelt_4152`), mouth (`expressionmouths_5834`) and inner eye (`sallnteeys_6473`). These classes declare a single member with the name in dispute; their frame methods stop the clip, do not choose a sibling. The inner eye and blinking clip receive separate scripts from the color on the same side, not a search for all `c3`s in the eye.

**Four parents without associated class.** Data from 1c credit the pair of children, but not the incoming string from an actor member to those four IDs. [actor routes](layer-bindings.tsv)s identify members, not all dictionary variants that occupy them. Writing to the eye or blinking alone does not prove that one of these four is his parent on that route. Nor is it deduced "never touch" for missing a class of its own: the writer may be outside. Even to accredit that chain, preserve both and not generate a tint by the mere presence of the name.

**Prop - VERIFIED BY STATIC INSPECTION.** `charposenew8_9806` and `charposenew10_9871` declare a single `weapon` outside. `MainTimeline.updatechar` and `MainTimeline.updatestudiochar` use that member for visibility and dyeing of the container. For the front frame order (`weapon1x`), the settings corresponding to the pose and color channels follow the second **** member `weapon` within the first. `MainTimeline.frame11` reads the inner child length for maximum. Do not choose the container for your child's length or content; the rear prop has another route.

**Control of alternatives.** In 1.207 files AS3 was not found `getChildAt`. The only explicit call to `getChildByName`, in `p.removeTextField`, looks for a text click assistant. `p.setTextField` uses the text index to place that auxiliary; `MainTimeline.depthgo` runs through a set of scene objects and rearranges them, does not run through the children of a garment or pose. Choosing the studio actor by slot also does not change the path of access to the sibling. These controls rule out those sites, not all possible indirect access.

## Compositor rule

Keep **two live instances** in the parent's ordered list and separately **a member reference** per living parent and name. The ID identifies the definition; neither the ID, nor visibility, nor the snapshot row are the reference. Do not filter hidden children when solving names. For the tint rows, write only once on the member; for prop rows, solve each stretch within the already chosen parent. Do not spread, mix subtrees or search the other sibling if a descendant is missing.

| Entry sequence | Direct property access | Search by name in the live list |
|---|---|---|
| Two highs in the first frame of a new parent, as in the 2 Probe | The superior. It was observed with a declared member and dynamic parent; in the dynamic, also investing the order of the tags. | The lower one, in the same mounts. |
| In dynamic parent, the superior already exists and the lower duplicate name enters the next frame | The newly added inferior, even if the superior remains present. | The lower one. |
| Only the snapshot is known, or the jump, replacement or rewind sequence does not match the above | **UNVERIFIED** which reference was linked. Do not rebuild the member by always choosing the one of greater depth. | It is a different query; do not use it as a substitute for the member. |

The 2 Probe measured those accesses with two `c3` in Flash Player 32 Debugger, not with the game. Applying the distinction to `c1` and `weapon` is a **composer rule derived from** reading, not another measurement. An index designates a position in the list of children, not a depth SWF; drawing both in order does not imply operating on both. Even in 1 frame, distinguish creation from parent back to frame. **Effective receiver in the game, per row: UNVERIFIED.** To close it, record both siblings' entry, discharges and references before and after a single operation; on the prop, also register the parent of the inner child. A pixel or isolated frame number does not identify the receiver.

## Synthetic cases L67-L73, derived from static inspection

They are expectations for the composer, not tests executed on the game. Except as indicated, each comparison starts with two different local marks and without prior writing.

| Case | Preparation and operation | Outcome that distinguishes implementations |
|---|---|---|
| L67 | Synthetic sleeve: High combined 199 below and 8320 above, declared `c3` member. Change the tint to property. | Just change 8320; a search per name would point to 199. Two instances remain. |
| L68 | Synthetic Eye: High joint of 16486 below and 199 above. Make a write by access in two new mounts. | By property changes only 199; by search, only 16486. Inverting IDs with respect to L67 does not reverse the rule. |
| L69 | In a dynamic parent leave first 8320 above; add 199 below in the next frame and repeat the tint per property. | Just change 199. The final list has the same order as in L67, but the member does not have the same receiver. |
| L70 | Synthetic shirt with `c1` in two depths: 11018 below and 11024 above, both new in the first frame. | The tint per member changes only 11024; the other retains its transformation. The rule does not depend on being called `c3`. |
| L71 | Synthetic pose with two new `weapon` containers in the first frame, each with a distinguishable inner child stopped in 1. Ask 3 inside; then hide the outside per member. | Only the interior of the superior reaches 3; only its container changes local visibility. The lower container and your child retain their values. |
| L72 | In dynamic assembly of joint highs, reverse the order of tags; use 2 and 7 depths without other siblings. | In both commands the member selects the top and the bottom search. The 0 and 1 indices list respectively lower and higher; they are not 2 and 7. |
| L73 | Give the composer only the row of 17125, no incoming path or history; repeat with the row of shirt, which does have route. | In the first one the two placements are preserved and a writing is not invented. In the second one we know the writing per member, but not its living recipient. There is no justification for dyeing both or declaring that 199 won. |
