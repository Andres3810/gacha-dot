# Character colors: from the slot to the layer tree

**Color contract for the engine and viewer.** The reference is the active slot in the full-body Editor after a full offline import including color, followed by a full refresh with no map active. It is not the slot icon. The tables distinguish the **stored RGB**, the **transform written** and the **live member receiving it**. They contain all the color information required for implementation.

`[i]` is the index from scratch in 445 tokens, not a button or frame number. The original format key is retained without the slot suffix; the clean name is the `character` member in `CharacterState`. Routes begin **below the root of the** actor and retain repeated names. Traceability: [local save](save-format.md), [code order](code-format.md#field-order), [Passes and actor structure](character-mapping.md), [duplicate name](homonyms-resolution.md) and Runtime Oracle. The writes and lists were verified by reading; the placements and fillers indicated, in art; only what the synthetic oracle measured is described as being observed in execution.

## 1. Color and compositing mathematics

Be $u$ the RGB converted to unmarked integer. `Color.setTint` takes $T_R,T_G,T_B$ from bits 16-23, 8-15 and 0-7 respectively; ignores high byte. For each $j$ component of RGB, with $t$ intensity:

$$
m_j=1-t,qquad b_jLoft\lloor T_jt+\tfrac12\right\rfloor,\qquad v'_j=m_jv_j+b_j.
$$

First it's rounded **the offset**, with the draw upwards; do not round the pair or round the whole mixture in place. The method does not limit $t$ or modify multiplier or offset **alpha**. A new transform starts in RGBA identity: $(1,1,1,1)$ multipliers, $(0,0,0,0)$ offsets. In the paints of the pass, $m_A=1$, $b_A=0$: neither force nor high byte are opacity. Replacing the local **transform** includes assigning that alpha pair; it does not remove the drawing coverage or those transformed into other levels.

1. Solve the frame and live members of the actor. In Editor you enter the color block if `adjustmentGate` (`adjustonly`) is worth 1 **or** `updateScope` (`updateall`) is worth 2. `geometryGate` (`coloronly`) limits geometric writing, not this block. An adjustment-only pass, not complete, can leave the previous color intact.
2. Prepare part colours with $t=1$ and assign the local transformation of each section 2 destination. Within the block neither the ID visibility nor the RGB part is tested. Repeat the **pass replaces**, does not accumulate. A member without writing retains its local colour alive, not necessarily that of a sibling of the same name.
3. Still in the block, assign in order the parents of the body group, the front FX container and the rear FX (section 3). Then the visibility of groups and outlines is processed, separated from the color. Draw only by strings of effectively visible instances. Hide does not undo the transformed or re-recoup the saved state.
4. In a string, apply **child and then parent**: $m=m_pm_h$, $b=m_pb_h+b_p$ per component. Also include the transformed living authors of nodes that the pass did not replace. FX and body are sibling branches: the fact of writing FX later does not make it a filter of the figure.

**Numerical control.** Base `204060`, parent `010305` at step 10: the parent has $m=0.5$ and $(1,2,3)$ offsets; they leave $(17,34,51)$ before rasterizing. In the nested color probe, the measured concatenate gave $(0.5,0.5,0.25,1)$ multipliers, $(23,14,31,0)$ offsets and `FF373E3F` interior pixel (ARGB). It is evidence of order, not a proof of all rounding of the rasterizer (section 7).

**Empty, invalid and absent.** Drawing consumes live value, does not query the wheel or search for the nearest RGB. The offline button rejects the entire entry if a RGB does not literally belong to your list. An unvalidated import kernel that does copy that field puts `0x`: empty -> `0x`, missing index -> `0xundefined`; an incoming prefix is duplicated. The local reader retains empty string, damaged string or the `undefined` value for missing index, without prefixing. A missing whole slot key does not amount to an missing index nor does it guarantee that the load ends. Only the sanitizer has section 5 replacements, including the exceptional [444]. **UNVERIFIED (V3)**: native result visible if a malformed RGB arrives on the pass; do not postulate black, transparency, previous value or a default of the scheme.

## 2. Part table: 159 transform keys and 206 targets

There are **155 fields RGB different**, all indices [279-433]. [296] feeds three transformed `c4` and [297] three `c3` with destination: that gives **159** applied transformation keys, not 159 tokens RGB. A transformed one can have several receptors. The table is sorted by index to audit the format, not by depth or drawing order. The eleven positions [434-444] are explained in section 3 and section 6; they are not omitted rows.

**Condition:** `P` = write whenever the pass block described in section 1 is executed, also in a hidden member. `P/O` = same RGB assignment, plus a **back and independent** script of visibility by [96] (outline). `P/R` = same allocation, fleck reflection with visibility/frame by [204]; the RGB remains the tip. The last column identifies the [inventory of duplicate name](homonyms-resolution.md) cases; the marks are explained immediately after the table. `-` does not affirm uniqueness for any execution history.

| Member of `character` | Original RGB key | Original transform | Literal path from the actor | Condition | Duplicate name |
|---|---|---|---|---|---|
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.backfoot.skinc.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.backhand.handx.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.backshoulder.skinc.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.backthigh.skinc.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.body.skinc.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.foot.skinc.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.handx.handx.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.head.head.skinc.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.shoulder.skinc.c1` | P | - |
| [279] `skinRgb1` | `skincolor1x` | `skinc1x` | `char.char.thigh.skinc.c1` | P | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.backfoot.skinc.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.backhand.handx.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.backshoulder.skinc.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.backthigh.skinc.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.body.skinc.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.foot.skinc.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.handx.handx.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.head.head.skinc.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.shoulder.skinc.c2` | P/O | - |
| [280] `skinRgb2` | `skincolor2x` | `skinc2x` | `char.char.thigh.skinc.c2` | P/O | - |
| [281] `rearHairRgb1` | `rearhaircolor1x` | `rearhairc1x` | `char.char.head.head.rearhair.c1` | P | - |
| [282] `rearHairRgb2` | `rearhaircolor2x` | `rearhairc2x` | `char.char.head.head.rearhair.c2` | P/O | - |
| [283] `rearHairRgb3` | `rearhaircolor3x` | `rearhairc5x` | `char.char.head.head.rearhair.c5` | P | - |
| [284] `frontHairRgb1` | `fronthaircolor1x` | `fronthairc1x` | `char.char.head.head.fronthair.fronthair.fronthair.c1` | P | - |
| [285] `frontHairRgb2` | `fronthaircolor2x` | `fronthairc2x` | `char.char.head.head.fronthair.fronthair.fronthair.c2` | P/O | - |
| [286] `frontHairRgb3` | `fronthaircolor3x` | `fronthairc5x` | `char.char.head.head.fronthair.fronthair.fronthair.c5` | P | - |
| [287] `looseHairRgb1` | `backhaircolor1x` | `backhairc1x` | `char.char.backhair.backhair.backhair.backhair.c1` | P | - |
| [288] `looseHairRgb2` | `backhaircolor2x` | `backhairc2x` | `char.char.backhair.backhair.backhair.backhair.c2` | P/O | - |
| [289] `looseHairRgb3` | `backhaircolor3x` | `backhairc5x` | `char.char.backhair.backhair.backhair.backhair.c5` | P | - |
| [290] `ponytailRgb1` | `ponytailcolor1x` | `ponytailc1x` | `char.char.backhair.backhair.ponytail.ponytail.c1` | P | - |
| [291] `ponytailRgb2` | `ponytailcolor2x` | `ponytailc2x` | `char.char.backhair.backhair.ponytail.ponytail.c2` | P/O | - |
| [292] `ponytailRgb3` | `ponytailcolor3x` | `ponytailc5x` | `char.char.backhair.backhair.ponytail.ponytail.c5` | P | - |
| [293] `tuftRgb1` | `ahogecolor1x` | `ahogec1x` | `char.char.head.head.ahoge.ahoge.c1` | P | - |
| [294] `tuftRgb2` | `ahogecolor2x` | `ahogec2x` | `char.char.head.head.ahoge.ahoge.c2` | P/O | - |
| [295] `tuftRgb3` | `ahogecolor3x` | `ahogec5x` | `char.char.head.head.ahoge.ahoge.c5` | P | - |
| [296] `hairAccessoryRgb` | `hairacccolorx` | `backhairc4x` | `char.char.backhair.backhair.backhair.backhair.c4` | P | - |
| [296] `hairAccessoryRgb` | `hairacccolorx` | `ponytailc4x` | `char.char.backhair.backhair.ponytail.ponytail.c4` | P | - |
| [296] `hairAccessoryRgb` | `hairacccolorx` | `rearhairc4x` | `char.char.head.head.rearhair.c4` | P | - |
| [297] `hairTipsRgb` | `hairtipscolorx` | `ponytailc3x` | `char.char.backhair.backhair.ponytail.ponytail.c3` | P | - |
| [297] `hairTipsRgb` | `hairtipscolorx` | `fronthairc3x` | `char.char.head.head.fronthair.fronthair.fronthair.c3` | P/R | - |
| [297] `hairTipsRgb` | `hairtipscolorx` | `rearhairc3x` | `char.char.head.head.rearhair.c3` | P | - |
| [298] `eye1Rgb1` | `eye1color1x` | `eye1c1x` | `char.char.head.head.eye1.eye1.c1` | P | - |
| [299] `eye1Rgb2` | `eye1color2x` | `eye1c2x` | `char.char.head.head.eye1.eye1.c2` | P | - |
| [300] `eye1Rgb3` | `eye1color3x` | `eye1c3x` | `char.char.head.head.eye1.blinkx.c3` | P | - |
| [300] `eye1Rgb3` | `eye1color3x` | `eye1c3x` | `char.char.head.head.eye1.eye1.c3` | P | Eye |
| [301] `eye2Rgb1` | `eye2color1x` | `eye2c1x` | `char.char.head.head.eye2.eye2.c1` | P | - |
| [302] `eye2Rgb2` | `eye2color2x` | `eye2c2x` | `char.char.head.head.eye2.eye2.c2` | P | - |
| [303] `eye2Rgb3` | `eye2color3x` | `eye2c3x` | `char.char.head.head.eye2.blinkx.c3` | P | - |
| [303] `eye2Rgb3` | `eye2color3x` | `eye2c3x` | `char.char.head.head.eye2.eye2.c3` | P | Eye |
| [304] `pupil1Rgb1` | `pupil1color1x` | `pupil1c1x` | `char.char.head.head.eye1.eye1.pupil.pupil.c1` | P | - |
| [305] `pupil1Rgb2` | `pupil1color2x` | `pupil1c2x` | `char.char.head.head.eye1.eye1.pupil.pupil.c2` | P/O | - |
| [306] `pupil2Rgb1` | `pupil2color1x` | `pupil2c1x` | `char.char.head.head.eye2.eye2.pupil.pupil.c1` | P | - |
| [307] `pupil2Rgb2` | `pupil2color2x` | `pupil2c2x` | `char.char.head.head.eye2.eye2.pupil.pupil.c2` | P/O | - |
| [308] `brow1Rgb1` | `eyebrows1color1x` | `eyebrows1c1x` | `char.char.head.head.eyebrow1.eyebrow1.c1` | P | - |
| [309] `brow1Rgb2` | `eyebrows1color2x` | `eyebrows1c2x` | `char.char.head.head.eyebrow1.eyebrow1.c2` | P/O | - |
| [310] `brow2Rgb1` | `eyebrows2color1x` | `eyebrows2c1x` | `char.char.head.head.eyebrow2.eyebrow2.c1` | P | - |
| [311] `brow2Rgb2` | `eyebrows2color2x` | `eyebrows2c2x` | `char.char.head.head.eyebrow2.eyebrow2.c2` | P/O | - |
| [312] `glassesRgb1` | `glassescolor1x` | `glassesc1x` | `char.char.head.head.glasses.c1` | P | - |
| [313] `glassesRgb2` | `glassescolor2x` | `glassesc2x` | `char.char.head.head.glasses.c2` | P/O | - |
| [314] `glassesRgb3` | `glassescolor3x` | `glassesc3x` | `char.char.head.head.glasses.c3` | P | - |
| [315] `faceExtra1Rgb1` | `accessory1color1x` | `accessory1c1x` | `char.char.head.head.accessory1.c1` | P | - |
| [316] `faceExtra1Rgb2` | `accessory1color2x` | `accessory1c2x` | `char.char.head.head.accessory1.c2` | P/O | - |
| [317] `faceExtra1Rgb3` | `accessory1color3x` | `accessory1c3x` | `char.char.head.head.accessory1.c3` | P | - |
| [318] `faceExtra2Rgb1` | `accessory2color1x` | `accessory2c1x` | `char.char.head.head.accessory2.c1` | P | - |
| [319] `faceExtra2Rgb2` | `accessory2color2x` | `accessory2c2x` | `char.char.head.head.accessory2.c2` | P/O | - |
| [320] `faceExtra2Rgb3` | `accessory2color3x` | `accessory2c3x` | `char.char.head.head.accessory2.c3` | P | - |
| [321] `faceExtra3Rgb1` | `accessory3color1x` | `accessory3c1x` | `char.char.head.head.accessory3.c1` | P | - |
| [322] `faceExtra3Rgb2` | `accessory3color2x` | `accessory3c2x` | `char.char.head.head.accessory3.c2` | P/O | - |
| [323] `faceExtra3Rgb3` | `accessory3color3x` | `accessory3c3x` | `char.char.head.head.accessory3.c3` | P | - |
| [324] `blushRgb` | `blushcolorx` | `blushcx` | `char.char.head.head.blush` | P | - |
| [325] `logoRgb` | `logocolorx` | `logocx` | `char.char.body.logo.c1` | P | - |
| [326] `noseRgb1` | `nosecolor1x` | `nosec1x` | `char.char.head.head.nose.c1` | P | - |
| [327] `noseRgb2` | `nosecolor2x` | `nosec2x` | `char.char.head.head.nose.c2` | P | - |
| [328] `mouthRgb1` | `mouthcolor1x` | `mouthc1x` | `char.char.head.head.mouth.c1` | P | - |
| [329] `mouthRgb2` | `mouthcolor2x` | `mouthc2x` | `char.char.head.head.mouth.c2` | P/O | - |
| [330] `mouthRgb3` | `mouthcolor3x` | `mouthc3x` | `char.char.head.head.mouth.c3` | P | Mouth |
| [331] `hatRgb1` | `hatcolor1x` | `hatc1x` | `char.char.head.head.hat.c1` | P | - |
| [332] `hatRgb2` | `hatcolor2x` | `hatc2x` | `char.char.head.head.hat.c2` | P/O | - |
| [333] `hatRgb3` | `hatcolor3x` | `hatc3x` | `char.char.head.head.hat.c3` | P | - |
| [334] `headExtra1Rgb1` | `other1color1x` | `other1c1x` | `char.char.head.head.other1.c1` | P | - |
| [335] `headExtra1Rgb2` | `other1color2x` | `other1c2x` | `char.char.head.head.other1.c2` | P/O | - |
| [336] `headExtra1Rgb3` | `other1color3x` | `other1c3x` | `char.char.head.head.other1.c3` | P | - |
| [337] `headExtra2Rgb1` | `other2color1x` | `other2c1x` | `char.char.head.head.other2.c1` | P | - |
| [338] `headExtra2Rgb2` | `other2color2x` | `other2c2x` | `char.char.head.head.other2.c2` | P/O | - |
| [339] `headExtra2Rgb3` | `other2color3x` | `other2c3x` | `char.char.head.head.other2.c3` | P | - |
| [340] `headExtra3Rgb1` | `other3color1x` | `other3c1x` | `char.char.head.head.other3.c1` | P | - |
| [341] `headExtra3Rgb2` | `other3color2x` | `other3c2x` | `char.char.head.head.other3.c2` | P/O | - |
| [342] `headExtra3Rgb3` | `other3color3x` | `other3c3x` | `char.char.head.head.other3.c3` | P | - |
| [343] `headExtra4Rgb1` | `other4color1x` | `other4c1x` | `char.char.head.head.other4.c1` | P | - |
| [344] `headExtra4Rgb2` | `other4color2x` | `other4c2x` | `char.char.head.head.other4.c2` | P/O | - |
| [345] `headExtra4Rgb3` | `other4color3x` | `other4c3x` | `char.char.head.head.other4.c3` | P | - |
| [346] `shirtRgb1` | `shirtcolor1x` | `shirtc1x` | `char.char.belt.shirt.c1` | P | - |
| [346] `shirtRgb1` | `shirtcolor1x` | `shirtc1x` | `char.char.body.shirt.c1` | P | Shirt |
| [347] `shirtRgb2` | `shirtcolor2x` | `shirtc2x` | `char.char.belt.shirt.c2` | P/O | - |
| [347] `shirtRgb2` | `shirtcolor2x` | `shirtc2x` | `char.char.body.shirt.c2` | P/O | - |
| [348] `shirtRgb3` | `shirtcolor3x` | `shirtc3x` | `char.char.belt.shirt.c3` | P | - |
| [348] `shirtRgb3` | `shirtcolor3x` | `shirtc3x` | `char.char.body.shirt.c3` | P | - |
| [349] `jacketRgb1` | `shirtexcolor1x` | `shirtexc1x` | `char.char.belt.jacket.c1` | P | - |
| [349] `jacketRgb1` | `shirtexcolor1x` | `shirtexc1x` | `char.char.body.jacket.c1` | P | - |
| [350] `jacketRgb2` | `shirtexcolor2x` | `shirtexc2x` | `char.char.belt.jacket.c2` | P/O | - |
| [350] `jacketRgb2` | `shirtexcolor2x` | `shirtexc2x` | `char.char.body.jacket.c2` | P/O | - |
| [351] `jacketRgb3` | `shirtexcolor3x` | `shirtexc3x` | `char.char.belt.jacket.c3` | P | - |
| [351] `jacketRgb3` | `shirtexcolor3x` | `shirtexc3x` | `char.char.body.jacket.c3` | P | - |
| [352] `nearShoulderRgb1` | `shoulder1color1x` | `shoulder1c1x` | `char.char.shoulder.shoulder.c1` | P | - |
| [353] `nearShoulderRgb2` | `shoulder1color2x` | `shoulder1c2x` | `char.char.shoulder.shoulder.c2` | P/O | - |
| [354] `nearShoulderRgb3` | `shoulder1color3x` | `shoulder1c3x` | `char.char.shoulder.shoulder.c3` | P | - |
| [355] `farShoulderRgb1` | `shoulder2color1x` | `shoulder2c1x` | `char.char.backshoulder.shoulder.c1` | P | - |
| [356] `farShoulderRgb2` | `shoulder2color2x` | `shoulder2c2x` | `char.char.backshoulder.shoulder.c2` | P/O | - |
| [357] `farShoulderRgb3` | `shoulder2color3x` | `shoulder2c3x` | `char.char.backshoulder.shoulder.c3` | P | - |
| [358] `nearSleeveRgb1` | `sleeves1color1x` | `sleeves1c1x` | `char.char.handx.sleeves.c1` | P | - |
| [358] `nearSleeveRgb1` | `sleeves1color1x` | `sleeves1c1x` | `char.char.shoulder.sleeves.c1` | P | - |
| [359] `nearSleeveRgb2` | `sleeves1color2x` | `sleeves1c2x` | `char.char.handx.sleeves.c2` | P/O | - |
| [359] `nearSleeveRgb2` | `sleeves1color2x` | `sleeves1c2x` | `char.char.shoulder.sleeves.c2` | P/O | - |
| [360] `nearSleeveRgb3` | `sleeves1color3x` | `sleeves1c3x` | `char.char.handx.sleeves.c3` | P | Sleeve |
| [360] `nearSleeveRgb3` | `sleeves1color3x` | `sleeves1c3x` | `char.char.shoulder.sleeves.c3` | P | - |
| [361] `farSleeveRgb1` | `sleeves2color1x` | `sleeves2c1x` | `char.char.backhand.sleeves.c1` | P | - |
| [361] `farSleeveRgb1` | `sleeves2color1x` | `sleeves2c1x` | `char.char.backshoulder.sleeves.c1` | P | - |
| [362] `farSleeveRgb2` | `sleeves2color2x` | `sleeves2c2x` | `char.char.backhand.sleeves.c2` | P/O | - |
| [362] `farSleeveRgb2` | `sleeves2color2x` | `sleeves2c2x` | `char.char.backshoulder.sleeves.c2` | P/O | - |
| [363] `farSleeveRgb3` | `sleeves2color3x` | `sleeves2c3x` | `char.char.backhand.sleeves.c3` | P | Sleeve |
| [363] `farSleeveRgb3` | `sleeves2color3x` | `sleeves2c3x` | `char.char.backshoulder.sleeves.c3` | P | - |
| [364] `nearPantsRgb1` | `pants1color1x` | `pants1c1x` | `char.char.body.pants.c1` | P | - |
| [364] `nearPantsRgb1` | `pants1color1x` | `pants1c1x` | `char.char.foot.pants.c1` | P | - |
| [364] `nearPantsRgb1` | `pants1color1x` | `pants1c1x` | `char.char.thigh.pants.c1` | P | - |
| [365] `nearPantsRgb2` | `pants1color2x` | `pants1c2x` | `char.char.body.pants.c2` | P/O | - |
| [365] `nearPantsRgb2` | `pants1color2x` | `pants1c2x` | `char.char.foot.pants.c2` | P/O | - |
| [365] `nearPantsRgb2` | `pants1color2x` | `pants1c2x` | `char.char.thigh.pants.c2` | P/O | - |
| [366] `nearPantsRgb3` | `pants1color3x` | `pants1c3x` | `char.char.body.pants.c3` | P | - |
| [366] `nearPantsRgb3` | `pants1color3x` | `pants1c3x` | `char.char.foot.pants.c3` | P | - |
| [366] `nearPantsRgb3` | `pants1color3x` | `pants1c3x` | `char.char.thigh.pants.c3` | P | - |
| [367] `farPantsRgb1` | `pants2color1x` | `pants2c1x` | `char.char.backfoot.pants.c1` | P | - |
| [367] `farPantsRgb1` | `pants2color1x` | `pants2c1x` | `char.char.backthigh.pants.c1` | P | - |
| [368] `farPantsRgb2` | `pants2color2x` | `pants2c2x` | `char.char.backfoot.pants.c2` | P/O | - |
| [368] `farPantsRgb2` | `pants2color2x` | `pants2c2x` | `char.char.backthigh.pants.c2` | P/O | - |
| [369] `farPantsRgb3` | `pants2color3x` | `pants2c3x` | `char.char.backfoot.pants.c3` | P | - |
| [369] `farPantsRgb3` | `pants2color3x` | `pants2c3x` | `char.char.backthigh.pants.c3` | P | - |
| [370] `belt1Rgb1` | `belt1color1x` | `belt1c1x` | `char.char.belt.belt1.c1` | P | - |
| [371] `belt1Rgb2` | `belt1color2x` | `belt1c2x` | `char.char.belt.belt1.c2` | P/O | - |
| [372] `belt1Rgb3` | `belt1color3x` | `belt1c3x` | `char.char.belt.belt1.c3` | P | Belt |
| [373] `belt2Rgb1` | `belt2color1x` | `belt2c1x` | `char.char.belt.belt2.c1` | P | - |
| [374] `belt2Rgb2` | `belt2color2x` | `belt2c2x` | `char.char.belt.belt2.c2` | P/O | - |
| [375] `belt2Rgb3` | `belt2color3x` | `belt2c3x` | `char.char.belt.belt2.c3` | P | Belt |
| [376] `nearGloveRgb1` | `gloves1color1x` | `gloves1c1x` | `char.char.handx.handx.glove.c1` | P | - |
| [377] `nearGloveRgb2` | `gloves1color2x` | `gloves1c2x` | `char.char.handx.handx.glove.c2` | P/O | - |
| [378] `nearGloveRgb3` | `gloves1color3x` | `gloves1c3x` | `char.char.handx.handx.glove.c3` | P | - |
| [379] `farGloveRgb1` | `gloves2color1x` | `gloves2c1x` | `char.char.backhand.handx.glove.c1` | P | - |
| [380] `farGloveRgb2` | `gloves2color2x` | `gloves2c2x` | `char.char.backhand.handx.glove.c2` | P/O | - |
| [381] `farGloveRgb3` | `gloves2color3x` | `gloves2c3x` | `char.char.backhand.handx.glove.c3` | P | - |
| [382] `nearShoeRgb1` | `shoes1color1x` | `shoes1c1x` | `char.char.foot.shoe.c1` | P | - |
| [383] `nearShoeRgb2` | `shoes1color2x` | `shoes1c2x` | `char.char.foot.shoe.c2` | P/O | - |
| [384] `nearShoeRgb3` | `shoes1color3x` | `shoes1c3x` | `char.char.foot.shoe.c3` | P | Shoes |
| [385] `farShoeRgb1` | `shoes2color1x` | `shoes2c1x` | `char.char.backfoot.shoe.c1` | P | - |
| [386] `farShoeRgb2` | `shoes2color2x` | `shoes2c2x` | `char.char.backfoot.shoe.c2` | P/O | - |
| [387] `farShoeRgb3` | `shoes2color3x` | `shoes2c3x` | `char.char.backfoot.shoe.c3` | P | Shoes |
| [388] `nearSockRgb1` | `socks1color1x` | `socks1c1x` | `char.char.foot.socks.c1` | P | - |
| [388] `nearSockRgb1` | `socks1color1x` | `socks1c1x` | `char.char.thigh.socks.c1` | P | - |
| [389] `nearSockRgb2` | `socks1color2x` | `socks1c2x` | `char.char.foot.socks.c2` | P/O | - |
| [389] `nearSockRgb2` | `socks1color2x` | `socks1c2x` | `char.char.thigh.socks.c2` | P/O | - |
| [390] `nearSockRgb3` | `socks1color3x` | `socks1c3x` | `char.char.foot.socks.c3` | P | - |
| [390] `nearSockRgb3` | `socks1color3x` | `socks1c3x` | `char.char.thigh.socks.c3` | P | - |
| [391] `farSockRgb1` | `socks2color1x` | `socks2c1x` | `char.char.backfoot.socks.c1` | P | - |
| [391] `farSockRgb1` | `socks2color1x` | `socks2c1x` | `char.char.backthigh.socks.c1` | P | - |
| [392] `farSockRgb2` | `socks2color2x` | `socks2c2x` | `char.char.backfoot.socks.c2` | P/O | - |
| [392] `farSockRgb2` | `socks2color2x` | `socks2c2x` | `char.char.backthigh.socks.c2` | P/O | - |
| [393] `farSockRgb3` | `socks2color3x` | `socks2c3x` | `char.char.backfoot.socks.c3` | P | - |
| [393] `farSockRgb3` | `socks2color3x` | `socks2c3x` | `char.char.backthigh.socks.c3` | P | - |
| [394] `capeRgb1` | `capecolor1x` | `capec1x` | `char.char.cape.cape.cape.c1` | P | - |
| [395] `capeRgb2` | `capecolor2x` | `capec2x` | `char.char.cape.cape.cape.c2` | P/O | - |
| [396] `capeRgb3` | `capecolor3x` | `capec3x` | `char.char.cape.cape.cape.c3` | P | - |
| [397] `scarf1Rgb1` | `scarf1color1x` | `scarf1c1x` | `char.char.scarf.scarf1.c1` | P | - |
| [398] `scarf1Rgb2` | `scarf1color2x` | `scarf1c2x` | `char.char.scarf.scarf1.c2` | P/O | - |
| [399] `scarf1Rgb3` | `scarf1color3x` | `scarf1c3x` | `char.char.scarf.scarf1.c3` | P | - |
| [400] `scarf2Rgb1` | `scarf2color1x` | `scarf2c1x` | `char.char.scarf.scarf2.c1` | P | - |
| [401] `scarf2Rgb2` | `scarf2color2x` | `scarf2c2x` | `char.char.scarf.scarf2.c2` | P/O | - |
| [402] `scarf2Rgb3` | `scarf2color3x` | `scarf2c3x` | `char.char.scarf.scarf2.c3` | P | - |
| [403] `wing1Rgb1` | `wings1color1x` | `wings1c1x` | `char.char.wings.wing1.wing.c1` | P | - |
| [404] `wing1Rgb2` | `wings1color2x` | `wings1c2x` | `char.char.wings.wing1.wing.c2` | P/O | - |
| [405] `wing1Rgb3` | `wings1color3x` | `wings1c3x` | `char.char.wings.wing1.wing.c3` | P | - |
| [406] `wing2Rgb1` | `wings2color1x` | `wings2c1x` | `char.char.wings.wing2.wing.c1` | P | - |
| [407] `wing2Rgb2` | `wings2color2x` | `wings2c2x` | `char.char.wings.wing2.wing.c2` | P/O | - |
| [408] `wing2Rgb3` | `wings2color3x` | `wings2c3x` | `char.char.wings.wing2.wing.c3` | P | - |
| [409] `tailRgb1` | `tailcolor1x` | `tailc1x` | `char.char.tail.tail.tail.c1` | P | - |
| [410] `tailRgb2` | `tailcolor2x` | `tailc2x` | `char.char.tail.tail.tail.c2` | P/O | - |
| [411] `tailRgb3` | `tailcolor3x` | `tailc3x` | `char.char.tail.tail.tail.c3` | P | - |
| [412] `nearPropRgb1` | `weapon1color1x` | `weaponc1x` | `char.char.weapon.weapon.c1` | P | Prop |
| [413] `nearPropRgb2` | `weapon1color2x` | `weaponc2x` | `char.char.weapon.weapon.c2` | P/O | Prop |
| [414] `nearPropRgb3` | `weapon1color3x` | `weaponc3x` | `char.char.weapon.weapon.c3` | P | Prop |
| [415] `farPropRgb1` | `weapon2color1x` | `backweaponc1x` | `char.char.backweapon.weapon.c1` | P | - |
| [416] `farPropRgb2` | `weapon2color2x` | `backweaponc2x` | `char.char.backweapon.weapon.c2` | P/O | - |
| [417] `farPropRgb3` | `weapon2color3x` | `backweaponc3x` | `char.char.backweapon.weapon.c3` | P | - |
| [418] `shieldRgb1` | `shieldcolor1x` | `shieldc1x` | `char.char.shield.shield.c1` | P | - |
| [419] `shieldRgb2` | `shieldcolor2x` | `shieldc2x` | `char.char.shield.shield.c2` | P/O | - |
| [420] `shieldRgb3` | `shieldcolor3x` | `shieldc3x` | `char.char.shield.shield.c3` | P | - |
| [421] `nearWristwearRgb1` | `wrist1color1x` | `wrist1c1x` | `char.char.handx.handx.wrist.c1` | P | - |
| [422] `nearWristwearRgb2` | `wrist1color2x` | `wrist1c2x` | `char.char.handx.handx.wrist.c2` | P/O | - |
| [423] `nearWristwearRgb3` | `wrist1color3x` | `wrist1c3x` | `char.char.handx.handx.wrist.c3` | P | - |
| [424] `farWristwearRgb1` | `wrist2color1x` | `wrist2c1x` | `char.char.backhand.handx.wrist.c1` | P | - |
| [425] `farWristwearRgb2` | `wrist2color2x` | `wrist2c2x` | `char.char.backhand.handx.wrist.c2` | P/O | - |
| [426] `farWristwearRgb3` | `wrist2color3x` | `wrist2c3x` | `char.char.backhand.handx.wrist.c3` | P | - |
| [427] `nearKneeRgb1` | `knee1color1x` | `knee1c1x` | `char.char.foot.knee.c1` | P | - |
| [428] `nearKneeRgb2` | `knee1color2x` | `knee1c2x` | `char.char.foot.knee.c2` | P/O | - |
| [429] `nearKneeRgb3` | `knee1color3x` | `knee1c3x` | `char.char.foot.knee.c3` | P | - |
| [430] `farKneeRgb1` | `knee2color1x` | `knee2c1x` | `char.char.backfoot.knee.c1` | P | - |
| [431] `farKneeRgb2` | `knee2color2x` | `knee2c2x` | `char.char.backfoot.knee.c2` | P/O | - |
| [432] `farKneeRgb3` | `knee2color3x` | `knee2c3x` | `char.char.backfoot.knee.c3` | P | - |
| [433] `faceShadowRgb` | `faceshadowcolorx` | `faceshadowcx` | `char.char.head.head.faceshadow` | P | - |

**Channel check:** 71 `c1`, 70 `c2`, 55 `c3`, 3 `c4`, 5 `c5`, 1 `blush` and 1 `faceshadow`. Do not create `char.char.backhair.backhair.backhair.backhair.c3` as a destination: `backhairc3x` is prepared with [297], but **neither** of the two passes assigns it to that member, even if it exists in art. The same distinguishes preparing `tintcx`, `tintspecialcx`, `tintspecial2cx` to 100 % of applying tints with their real strength in section 3. Pet and object temporals prepared in the body pass also do not add routes to this table.

### Resolving duplicate member names

Keep **both** siblings in the draw list. A script follows **a single** member of the living parent; it is not search by name, select a ID or dye all matching children. The duplicate name probe distinguished simultaneous highs (upper member, lower search) from a posterior discharge below (the member passed to the new inferior). Do not turn it into "always gain the greater depth". In the prop, solve first `char.char.weapon`, then your member `weapon`, and only within it the channel. The repetitions in the table below are **snapshots of the same conflict**, not additional destinations.

| Marker | Parent (ID) | Local frame | Member | Bottom: ID @ depth | Top: ID @ depth |
|---|---:|---:|---|---|---|
| Hand handle | 8670 | 3 | `c3` | 199 @ 1 | 8320 @ 5 |
| Shoes | 10608 | 49 | `c3` | 199 @ 1 | 10371 @ 5 |
| Shoes | 10608 | 50 | `c3` | 199 @ 1 | 10377 @ 5 |
| Shoes | 10608 | 51 | `c3` | 199 @ 1 | 10383 @ 5 |
| Shoes | 10608 | 52 | `c3` | 199 @ 1 | 10389 @ 5 |
| Shoes | 10608 | 53 | `c3` | 199 @ 1 | 10393 @ 3 |
| Torso shirt | 11230 | 63 | `c1` | 11018 @ 1 | 11024 @ 3 |
| Belt | 12256 | 68 | `c3` | 199 @ 1 | 11954 @ 6 |
| Mouth | 16228 | 114 | `c3` | 199 @ 1 | 15435 @ 5 |
| Inner eye | 16487 | 1 | `c3` | 16486 @ 10 | 199 @ 12 |
| Inner eye | 16487 | 2 | `c3` | 16486 @ 10 | 199 @ 12 |
| Inner eye | 16487 | 3 | `c3` | 16486 @ 10 | 199 @ 12 |
| Eye, variant 89 | 17121 | 1 | `c3` | 199 @ 7 | 17120 @ 10 |
| Eye, variant 90 | 17125 | 1 | `c3` | 199 @ 7 | 17124 @ 10 |
| Eye, variant 91 | 17129 | 1 | `c3` | 199 @ 7 | 17128 @ 10 |
| Eye, variant 92 | 17133 | 1 | `c3` | 199 @ 7 | 17132 @ 10 |
| External Prop | 24240 | 1 | `weapon` | 9433 @ 1 | 24206 @ 240 |
| External Prop | 24338 | 4 | `weapon` | 9433 @ 1 | 24337 @ 226 |
| External Prop | 24338 | 5 | `weapon` | 9433 @ 1 | 24337 @ 226 |
| External Prop | 24338 | 6 | `weapon` | 9433 @ 1 | 24337 @ 226 |
| External Prop | 24338 | 7 | `weapon` | 9433 @ 1 | 24337 @ 226 |

They are **15 pairs `c3`, 1 pairs `c1` and 5 pairs of container `weapon`**. On the four parents without class for whom the [previous inventory](homonyms-resolution.md) left access open: the **structural crossing** of this stage does locate nominal placements. Under `char.char.head.head` (24144), `eye1` is 17487 and `eye2` is 17405. In both, the 89, 90, 91 and 92 outer frames place **their inner eye member**, deep 3, with 17121, 17125, 17129 and 17133 IDs, respectively; it is not `blinkx`. This identifies the two potential paths of section 2, **no** which instance survived the jump or which of the `c3` actually received the writing. Effective gaming access in these four cases and specific receiver in the 21 snapshots: **UNVERIFIED (V1)**.

## 3. Group and effect tints

There is only one **group tint parametrized by the character**, distributed to **20 destinations**, and **two independent FX tints**, with **each destination**. There are no additional regulators for 'skin', 'head' or 'clothing'. The base RGBs of the skin are in [279, 280]. The pet, background and foreground have other owners and do not enter this count.

| Tint | Slot RGB -> internal status | Slot Pass -> internal status | Pass domain | Factor |
|---|---|---|---|---|
| Body | [434] `tintcolorx` -> `bodyTintRgb` | [95] `tint` -> `bodyTintStep` | whole 0-20 | $k/20$ |
| FX front | [435] `tintspecialcolorx` -> `effect1TintRgb` | [100] `specialtint` -> `effect1TintStep` | whole 0-20 | $k/20$ |
| FX rear | [444] `tintspecialcolor2x` -> `effect2TintRgb` | [268] `specialtint2x` -> `effect2TintStep` | whole 0-20 | $k/20$ |

| Tint | Node receiving local transformation, in writing order |
|---|---|
| Body | `char.char.head` |
| Body | `char.char.backhair` |
| Body | `char.char.shoulder` |
| Body | `char.char.backshoulder` |
| Body | `char.char.foot` |
| Body | `char.char.thigh` |
| Body | `char.char.backthigh` |
| Body | `char.char.backfoot` |
| Body | `char.char.handx` |
| Body | `char.char.backhand` |
| Body | `char.char.body` |
| Body | `char.char.belt` |
| Body | `char.char.scarf` |
| Body | `char.char.cape` |
| Body | `char.char.tail` |
| Body | `char.char.wings` |
| Body | `char.char.weapon` |
| Body | `char.char.backweapon` |
| Body | `char.char.shield.shield` |
| Body | `char.shadow` |
| FX front | `char.fx` |
| FX rear | `char.fx2` |

Each destination receives a new transformed, **even at the 0** step, which writes identity on the parent; it does not mean leaving the previous tint. The steps are resolved by 21 express cases, without saturation. Out of 0-20 the shared time is not updated `tintStrength` (`tintcol`, initialised to 0); allocation to destination **yes** It's made with its living value. For example, 10 body and FX front 21 leave the front with force 0.5, but with **its own RGB**. In a reconstruction without history, that time is not known if the first step is already invalid (section 7, V3). The pass buttons of both FX travel through 1-20; the drawing pass also treats the 0 on the record.

The skin, head and **garments retain** their local base colours. A parent at 100 % dominates the RGB visible under it without rewriting the child; the 0 % again sees the child, with the alpha corresponding to the art. The shield is dyed **inside**; do not upload the tint to `char.char.shield`, to the entire `char.char` pose or to the whole `char` figure. `char.chatx`, `char.emote` and `pet` are left out of this tint.

[97] `special` (`effect1Id`) and [263] `special2x` (`effect2Id`) select **children** `char.fx.fx` and `char.fx2.fx`: ID positive -> show and order that frame; zero or negative -> hide without jump. Do not confuse this with 0 tint passage: writing to **** container is done even with the hidden child. With ID positive and step 0 you can see the art without this tint; with ID 0 and step 20 the container is tinted even if the child is not drawn. No one gets the tint from the other or the shade.

## 4. Outlines, shadows and special cases

**Outlines.** When [96] `displayoutline` (`showOutlines`) is 1, **each of the 67** `P/O` receivers in section 2 is locally visible. Any other value hides them. Visibility is written *after* colors, even when the Editor skips its color block. Each `P/O` row identifies its own RGB. Do not darken the `c1` fill programmatically, generate strokes or copy another part's outline. The ten skin paths share [280]. Of the 70 `c2` entries, [299] inner eye 1, [302] inner eye 2 and [327] nose keep their dedicated RGB and **do not receive** this visibility write. A stroke within another channel follows that channel's transform and its ancestors; [96] does not search the geometry for strokes. The pet outline is not among the 67.

**Soil Shadow.** [19] `shadow` (`shadowId`) is not a RGB or an alpha. If positive, `char.shadow` is displayed and the frame is ordered; otherwise it is hidden without jumping. In the map modes 2, 3 and 4 the Editor hides it later. In the 25 frames of the figure is at depth 3, with local $(-1.3,-0.2)$ translation, without additional scale of placement and with transformation of identity autoral color. The 173 symbol has ten frames; each places a single shape, with transformed interior identity color. The geometric matrices of frames are of art, not deduced from tint. Here are the original **fillers**, before section 3; alpha is an internal fill cover byte, not an interface percentage:

| `shadow` frame | Shape | Solid RGB | Filling Alpha |
|---|---:|---|---:|
| 1 | 169 | `000000` | 153 |
| 2 | 169 | `000000` | 153 |
| 3 | 169 | `000000` | 153 |
| 4 | 169 | `000000` | 153 |
| 5 | 170 | `000000` | 153 |
| 6 | 169 | `000000` | 153 |
| 7 | 171 | `000000` | 153 |
| 8 | 172 | `000000` | 76 |
| 9 | 172 | `000000` | 76 |
| 10 | 172 | `000000` | 76 |

There is no independent opacity field or RGB for that shadow. On the black, the RGB of the filling after the body tint is the rounded offset of section 1; **no** convert the shadow into an opaque oval at step 20. The composite pixel on a background is another magnitude.

**Flush and face shadow.** [324] and [433] stain 1 full clips `char.char.head.head.blush` and `char.char.head.head.faceshadow` hard. They keep the alpha of the fillings and then receive the tint from the head. A constant opacity is not applied to the flush or a trimming mask on the face. [76] `blush` selects the flush, 0 hides it; [80] `blushpos` changes its Y, not the intensity. [94] `faceshadow` chooses the facial shadow; with [224] `displayface` in 1, it is only shown if [94] is positive; with the face disabled it is hidden. [224] does not switch the flush. In art, both clips have ten frames with transformed color interior identity. The table gives the alpha **before rasterizing**: `position:alpha` are stopped in scale 0-255, not pixels. The matrices, geometries and coverings of each frame fill are preserved.

| Frame | Flushing: radial or solid filling | Facial shadow: linear or solid filling |
|---:|---|---|
| 1 | radial  x 2, 81:117 -> 248:0 | linear, 13:76 -> 226:0 |
| 2 | radial  x 2, 88:156 -> 248:0 | linear, 13:76 -> 226:0 |
| 3 | radial, 92:181 -> 248:0 | linear, 14:114 -> 226:0 |
| 4 | radial, 92:181 -> 248:0 | linear, 16:153 -> 226:0 |
| 5 | solid, 194 | linear, 16:140 -> 226:0 |
| 6 | radial  x 2, 87:99 -> 248:0 | linear, 45:178 -> 226:0 |
| 7 | radial  x 2, 92:125 -> 248:0 | linear, 45:204 -> 226:0 |
| 8 | solid, 150 | linear, 78:255 -> 255:0 |
| 9 | solid, 255 | linear, 78:255 -> 255:0 |
| 10 | radial, 76:48 -> 248:0 | solid, 255 |

**Eyes, pupils and shines.** Do not derive the second eye from the first when rendering. Each eye uses its three RGBs and lends **only its third** to the `blinkx.c3` on its side. Pupils have two own RGBs on each side [304-307], without additional group tint; their `c2` do respond to [96]. The selectors [31, 32] in zero hide their clips; neither [72] (camera) nor [203] (preset) change the source RGB. `char.char.head.head.eye1.highlight` and `char.char.head.head.eye2.highlight2` **do not have RGB script from**: use the art and its placement, then the head tint. Do not make white dots: there are white, almost white fillers and variants with black; there are placements with alpha 0 multiplier even when the member is visible. [73] `eyehigh` allows brightness in 1. When closing during a blink, shines and interiors are hidden, they do not repaint; when reopening, the visibility of the brightness depends again on [73].

**Hair.** In the five pieces the third RGB itself goes to `c5`, not to `c3`. The bang reflex uses [297] still hidden and **never** [286]; [204] `highlights` affects frame and visibility, not tint value. [296] does not apply to bangs or `ahoge`. A channel present in art but without a row in section 2 does not acquire color by name.

**Equipped Pet.** The `pet` root is sibling to `char`. If [102] `petequip` (`equippedPetSlot`) is less than 1 hides and these colors are not written. If **is positive it reads that** inventory record, not the actor slot number or additional tokens to [444]. After selecting `petx`, the assignments are:

| Original inventory data | Transformed / factor | Path from the actor | Additional condition |
|---|---|---|---|
| `petcolor1x` | `pet1cx`, 1 | `pet.c1` | none |
| `petcolor2x` | `pet2cx`, 1 | `pet.c2` | none |
| `petcolor3x` | `pet3cx`, 1 | `pet.c3` | none |
| `petcolor4x` | `pet4cx`, 1 | `pet.c4` | RGB even if it is hidden; `petoutlinex` = 1 shows the outline, another value hides it |
| `pettintcolorx` + `pettintx` | set tint, $k/20$ for 0-20 | `pet` | after the four channels, same intensity time |

`pet.shadow` does not have RGB on its part; it receives the tint from the ancestor `pet`, **no** the `char.shadow`. [216] `mypetshadowx` positive the sample and asks for that frame; in another case it is hidden. `pet.chatpos` hides as marker. Lack of inventory: **UNVERIFIED (V4)** for that particular pet, do not use the skin of the actor or other pet colors. In Studio, equipped pets receive the same assignments; independent pets use their own record and relative routes `pet.c1`, `pet.c2`, `pet.c3`, `pet.c4`, `pet` under each `pet1` scene root to `pet20`, with their own `petshadow`. They do not add bodily destinies.

## 5. Fixed palettes and color combination validation

There are three different operations: **choose** a RGB on the wheel, **support** an offline text and **correct** certain RGB from a slot already loaded. No palette is a render index table. In RAM the normal value is `0xRRGGBB`; in the following lists only the six digits are shown. The prints are SHA-256 of the ASCII tokens in the order indicated, joined by `|`, without prefix or final jump. Block line jumps are just separation between tokens.

### Selector de UI: 336 buttons, 336 distinct RGB values

Button order, from **1**; each row contains 21 consecutive values. The selector saves the RGB of the button in the chosen field. In reverse search a color without matching gives the indicator position **337**: it is not a new RGB or a field substitution. Print in button order: `b6ac4ea4357186be4a005c265a3db176aac7724b051d0d12c00524f2b24a08df`.

```text
F7FFE2 E8FFE2 D7FFEA E0FFFE E0F4FF DEECFF E0E1FF EBE0FF F5D9FF FFDBEF FFDEDE FFE7D9 FFFBDE FCFFCD FFF9E7 FFF3E7 FFF0E7 FFDEC4 ECF0FF EEE9FF FFFFFF
E8FFC2 CBFFD0 B1FFDA C2FDFF BDE3FF BBD4FF BCBBFF D4BDFF EDBDFF FFBBDC FFC2C2 FFD9C2 FFF7C2 FFFAB6 FFF5D4 FFEBD2 FFE2D4 F0B088 B4BFCD AAA7CB ECECEC
D7FF95 9DFF95 91FFB9 8EFBFF 8ACEFF 8AAEFF 8589FF A487FF FF93EC FF93BC FF8383 FFAA80 FFF087 FFF3A1 FFE4BB F3DABC F7CCB7 DEA275 93A1B1 7F7EA6 D4D4D4
B5FF3C 51FF38 3CFF99 3CFFF9 3FC4FF 3A82FF 4638FF 8C3FFF FF48DF FF3C87 FF3F3F FF9441 FFEB58 FCEF89 F7D4AA FFBF98 D4AE91 C49067 646D7B 525270 B8B8B8
BBEE00 04F50D 00F582 01ECE5 01B9E5 036AF7 1604FC 7807FF FF0BD4 F50655 FF0000 FF760B FFFC02 F0DA72 F7D095 FFBB7B BB9178 9F7554 474F5B 303146 989898
A8D403 02D00A 00C467 00BDB7 0093B6 0256C9 1003C2 6605D9 C908A7 D00447 BF0000 D94A05 E2E000 ECC258 EEC07A FFB266 A17261 855944 2F3848 232535 7B7B7B
79A600 01A307 00984F 00918C 007591 01449F 0C0295 4F03AA A10686 A30337 9F0000 AD3A03 B8B700 DBA846 DEB25D F3A050 8A624F 664430 4D2020 224D26 585858
508002 007904 006B37 006461 00566B 003274 08016D 3A027E 770463 720226 7B0000 832B01 8E8D00 C29831 C6903D E28740 6B4637 513121 4D223C 1E4D3C 333333
3A5403 004F02 004322 00413F 003F4F 00224F 040041 24014F 510244 4D0119 540000 541B00 6B6B00 A6701E AA6D23 B1522F 562D25 46291B 41224D 19484D 191919
1E2C00 052700 002A15 002322 00232C 00132C 020025 14002C 270021 2A000D 310000 351100 3A3A00 984E14 874C12 803723 3A1F17 27170F 24214D 1B384D 020202
D4DEB2 B1DEB5 AFDEC5 ADDED9 ABCBDE A9B6DE B2AEDB C0B2DB D0B4DB DBB2C6 DBB0B0 DBBCAC DBD5AA D9DBBE E9DBC0 E9D3C0 F5EAE2 CDB6AB 5D65B1 B15482 844580
C0CB8E 93CB8B 8BCBA6 86CBC5 87B6CB 82A1CB 8993CB 988DCB C591CB CB8DA8 CB8989 CB9B84 CBC686 BFBE93 D0C0A2 C6B4A3 D4C6BC AF9988 5C47BD 9F396B 924ABE
A4AA6E 71AA6D 6EAA8E 6EA8AA 6D97AA 6B89AA 6D72AA 806AAA AA6BA9 AA657F AA5F5F AA7860 B19A63 A19E78 B6A687 A39482 9F8F86 8A6E5E 43338A A6434C 6B388A
7B8052 558052 52806F 537E80 527085 57678C 57598C 68568C 8C5888 8C5467 8C4A4A 8C664F 9A8E54 8C9167 938769 7E705F 796D68 694F43 83A5E0 4C97D9 5478E0
575B3A 3B5838 3B5D51 3B595B 394E5D 414D69 3D3E62 483B62 643F61 643C4A 582E2E 5F4536 6D653B 707453 74674B 54473C 514943 513D34 7780E0 49B3B6 4BB68F
2E311E 223320 22352E 213233 202D35 252C3C 24253A 2E263F 432A41 3A232B 3A1E1E 33251D 433E24 4F513A 413626 382B23 352E2B 332621 6C71A4 9ED466 75B137
```

### Offline import: 334 distinct RGB values

Complete list in order ASCII for membership test. It is exactly the UI **minus `B19A63` (265 button) and `352E2B` (332 button)**; there are no exclusive importer colors. The original validation sequence has **337 inputs**: in the button order replaces 265 with another copy of `AA7860`, 332 with another copy of `382B23` and adds another final copy of `75B137`. The token text is compared, never its ordinal. Set print ordered: `c38cda6ef6100e01dc7b415db4a10a59bbb937fd93e8b6c9f6638369a2ba8d0e`; 337 footprint entries in your order: `aa64d77a8e7f8c71a65c36abfd9b88ee20c2d7d5ceca4ed9d9d08a4a2e1541cf`.

```text
00132C 00224F 002322 00232C 002A15 003274 003F4F 00413F 004322 004F02 00566B 006461 006B37 007591 007904 00918C 0093B6 00984F 00BDB7 00C467 00F582 01449F 01A307 01B9E5 01ECE5 020025 020202 0256C9 02D00A 036AF7 040041 04F50D 052700 08016D 0C0295
1003C2 14002C 1604FC 191919 19484D 1B384D 1E2C00 1E4D3C
202D35 213233 223320 22352E 224D26 232535 24014F 24214D 24253A 252C3C 270021 27170F 2A000D 2E263F 2E311E 2F3848
303146 310000 33251D 332621 333333 351100 382B23 394E5D 3A027E 3A1E1E 3A1F17 3A232B 3A3A00 3A5403 3A82FF 3B5838 3B595B 3B5D51 3CFF99 3CFFF9 3D3E62 3FC4FF
41224D 413626 414D69 432A41 43338A 433E24 46291B 4638FF 474F5B 483B62 49B3B6 4BB68F 4C97D9 4D0119 4D2020 4D223C 4F03AA 4F513A
508002 510244 513121 513D34 514943 51FF38 525270 527085 52806F 537E80 540000 541B00 54473C 5478E0 558052 562D25 57598C 575B3A 57678C 582E2E 585858 5C47BD 5D65B1 5F4536
643C4A 643F61 646D7B 6605D9 664430 68568C 694F43 6B388A 6B4637 6B6B00 6B89AA 6C71A4 6D653B 6D72AA 6D97AA 6EA8AA 6EAA8E
707453 71AA6D 720226 74674B 75B137 770463 7780E0 7807FF 796D68 79A600 7B0000 7B7B7B 7B8052 7E705F 7F7EA6
803723 806AAA 82A1CB 832B01 83A5E0 844580 855944 8589FF 86CBC5 874C12 87B6CB 8993CB 8A624F 8A6E5E 8AAEFF 8ACEFF 8BCBA6 8C3FFF 8C4A4A 8C5467 8C5888 8C664F 8C9167 8E8D00 8EFBFF
91FFB9 924ABE 938769 93A1B1 93CB8B 984E14 988DCB 989898 9A8E54 9DFF95 9ED466 9F0000 9F396B 9F7554 9F8F86
A10686 A17261 A19E78 A30337 A39482 A487FF A4AA6E A6434C A6701E A8D403 A9B6DE AA5F5F AA657F AA6BA9 AA6D23 AA7860 AAA7CB ABCBDE AD3A03 ADDED9 AF9988 AFDEC5
B1522F B15482 B1DEB5 B1FFDA B2AEDB B4BFCD B5FF3C B6A687 B8B700 B8B8B8 BB9178 BBD4FF BBEE00 BCBBFF BDE3FF BF0000 BFBE93
C0B2DB C0CB8E C29831 C2FDFF C49067 C591CB C6903D C6B4A3 C908A7 CB8989 CB8DA8 CB9B84 CBC686 CBFFD0 CDB6AB
D00447 D0B4DB D0C0A2 D4AE91 D4BDFF D4C6BC D4D4D4 D4DEB2 D7FF95 D7FFEA D94A05 D9DBBE DBA846 DBB0B0 DBB2C6 DBBCAC DBD5AA DEA275 DEB25D DEECFF
E0E1FF E0F4FF E0FFFE E28740 E2E000 E8FFC2 E8FFE2 E9D3C0 E9DBC0 EBE0FF ECC258 ECECEC ECF0FF EDBDFF EEC07A EEE9FF
F0B088 F0DA72 F3A050 F3DABC F50655 F5D9FF F5EAE2 F7CCB7 F7D095 F7D4AA F7FFE2 FCEF89 FCFFCD FF0000 FF0BD4 FF3C87 FF3F3F FF48DF FF760B FF8383 FF93BC FF93EC FF9441 FFAA80 FFB266 FFBB7B FFBBDC FFBF98 FFC2C2 FFD9C2 FFDBEF FFDEC4 FFDEDE FFE2D4 FFE4BB FFE7D9 FFEB58 FFEBD2 FFF087 FFF0E7 FFF3A1 FFF3E7 FFF5D4 FFF7C2 FFF9E7 FFFAB6 FFFBDE FFFC02 FFFFFF
```

### Two sets used for literal comparisons in memory

**A - `checkskin`, 54 values**, in order of declaration. To compare, put `0x` before each token. Six-digit print: `f416cc63f8b6a50e7990988ee10ca310262513800bd4b71277b973f533bfb279`.

```text
CB9B84 FFDBEF FFDEDE FFE7D9 FFFBDE FCFFCD FFF9E7 FFF3E7 FFF0E7 FFDEC4 FFC2C2 FFD9C2 FFF7C2 FFFAB6 FFF5D4 FFEBD2 FFE2D4 F0B088
FFF3A1 FFE4BB F3DABC F7CCB7 FCEF89 F7D4AA FFBF98 D4AE91 F0DA72 F7D095 FFBB7B ECC258 EEC07A FFB266 DBA846 DEB25D F3A050 C29831
C6903D E28740 DBB2C6 DBB0B0 DBBCAC DBD5AA D9DBBE E9DBC0 E9D3C0 F5EAE2 CDB6AB CBC686 BFBE93 D0C0A2 C6B4A3 D4C6BC B6A687 A39482
```

**B - `checkskin2`, 42 values**, same convention. Footprint: `57034f315d076df6e0c1f84089ea86196df95d99a1890a829fc3c12b239f8c07`.

```text
CB9B84 AA7860 8C664F F0B088 DEA275 D4AE91 C49067 BB9178 9F7554 A17261 855944 8A624F 664430 6B4637
513121 A6701E AA6D23 B1522F 562D25 46291B 984E14 874C12 803723 3A1F17 27170F AF9988 9F8F86 8A6E5E
938769 7E705F 796D68 694F43 5F4536 74674B 54473C 514943 513D34 33251D 413626 382B23 352E2B 332621
```

A and B overlap in `CB9B84`, `F0B088` and `D4AE91`. `352E2B` belongs to B even if the offline glue rejects it. `B19A63` does not belong to any.

**Active slot healer.** Accurate comparison of strings, including `0x` and box. If [279] `skincolor1x` belongs to A, check **independently** each row. The garment is not required to be visible, its selector to be positive, or both RGB to be the same. If the skin only belongs to B, this rule does not correct anything.

| Comparative field | Condition | Only writing for that garment |
|---|---|---|
| [346] `shirtcolor1x` (`shirtRgb1`) | RGB in A or B | [346] -> `0x020202` |
| [349] `shirtexcolor1x` (`jacketRgb1`) | RGB in A or B | [349] -> `0x020202` |
| [364] `pants1color1x` (`nearPantsRgb1`) | RGB in A or B | [364] -> `0x020202` |
| [367] `pants2color1x` (`farPantsRgb1`) | RGB in A or B | [367] -> `0x020202` |

If there are substitutions, request **a full soda after the four tests**not a pixel filter or a slot rejection. The skin, the secondary color and the outline are not written. Another independent combination correction: **only** if [444] `tintspecialcolor2x` compares equal to the literal text `undefined`, is replaced by `0x020202`. It does not cover the missing value, empty chain or `0xundefined`; this repair does not itself activate the request for refreshment of the four garments.

**When It Happens.** Call it the home entry, character change, customizer closing before saving, both entries to Studio, randomator closing and wheel lock if your `col` control is between 178 and 180 inclusive. Neither divide the local save, nor validate/import the code by the button, nor the drawing pass call for themselves the combination healer. Do not automatically heal on each render or sweep all slots when opening Studio.

**Wheel lock, not RAM writing.** The following `col` numbers identify the **field being edited**; they are not `CharacterState` indexes or RGB ordinals. The wheel thus decides when opening or changing the channel:

| Edit Control | Living values you consult | Priority action |
|---|---|---|
| 64 shirt, 67 jacket, 79 pants close, 82 pants far away (main) | skin [279] | Skin in A -> Block A; if not, skin in B -> Block B; if not, restore. |
| 1 Main skin | the four garments [346, 349, 364, 367] | Some in A -> block A; only if none is in A and any are in B -> block B; if not, restore. |
| Any other controls | None of those RGBs. | Restore. |

Block A puts the `blockcolor` indicator into 1 frame and displaces X=1000 exactly the buttons of A; lock B uses 2 frame and those of B. It does not merge the sets or restore the buttons of the other lock first. Restore uses 3 frame and replaces the positions of both sets. It is a physical restriction of the UI, **no** correcting the record to `0x020202`; whether or not a combination passes through the wheel does not decide to belong to the offline list.

## 6. Differences between Editor, Studio and loading

| Context | What is written or preserved |
|---|---|
| Editor, full body | Slot active; section 2, section 3, then [96] and map visibility. [204] = 0 hidden `c3` bangs **without asking for** frame; with another value shows it and asks for that frame. In both cases the RGB remains in [297]. There's no paddle or healer on the pass. |
| Studio, present body | If `updateall` = 2 travels `char1` to `char10`; if not, only the chosen actor. The body block requires `scenechar` = 2 for that actor; it does not use the Editor's partial adjustment gate. Same sequence of 206 assignments, same 20 + 2 tint destinations and the same 67 outlines. With [204] = 0 hides `c3` **and does ask for the 0** frame; the RGB rule does not change. It does not apply the visibility override of the Editor's map. Accessing Studio may have previously healed the active slot; it is not a divergence of color calculation. |
| Editor's icon, outside the actor tree | Under `leftchar.charx.char`: `head` take [279], `c1` [281], `c2` [282], `c3` [297], `c5` [283], `eye1` [298], `eye2` [301]. Use the prepared transforms, ask [13] for its own icon and [204] for its `c3` even in 0. It does not replace the body or add seven rows to section 2. |
| Offline button | After the arity and content filter of the [code](code-format.md#import), **the 166 tokens** [279-444] must be in the 334 RGB of section 5, even if none is to be copied. No prefix, spaces or box normalization. A bug rejects **all** without assigning actor fields. When accepting in home full range is fixed, body refreshes, animation, pet and background; there is no skin/clothing correction implied in that sequence. |
| Code core and reserve slots | Only indexes whose mask allows writing receive the `0x` prefix. Others retain the previous RGB; reserve slots can call the kernel without validation of the button. Export code cuts the first two characters of each RGB; a value chosen in UI is not a reimport guarantee. |
| Local Saved `charstringN` | The reader copies [279-444] as it is for each loaded main slot. It does not check the offline list, it does not normalize the prefix, it does not replace the RGB of UI; to heal the selected **** is a later step. In the local [20] it goes to the head order; in the full code goes to `legacyPetShadow`, not to that order nor to the shadow RGB. Two loads can therefore show a different occlusion with identical transformed. |

**Masks RGB exact kernel**inclusive intervals. The success of the full mode force button, but does not force `colchoice` to 1. Partial modalities are not palettes or select which parts to draw.

| `importchoice` | `colchoice` = 1 | `colchoice` = 2 | `colchoice` = 3 |
|---|---|---|---|
| 1, complete | [279-444] | none | [279-444] |
| 2, clothing | [346-411] | none | none |
| 3, hair | [281-297] | none | none |
| 4, color only | [281-444] | none | [281-444] |
| 10, rejection | none | none | none |

**Completing the 166 RGB fields.** Add the eight fields below to the 155 in section 2 and the three in section 3. These are valid format data and must be validated even when rendering without a background or chat. They do not represent skin, clothing or effects. Chat paths are relative to the actor; background and foreground paths are **outside** the actor.

| [i] Original key -> internal state | Pass and target |
|---|---|
| [436] `namecolorx` -> `nameRgb` | Studio: `namecx` is prepared for 100 % in the non-empty dialog branch. With a non-empty name, the live transform is assigned to `char.chatx.namex.namex`, not to `namex2`; not assuming that it was recalculated if the dialog is empty. |
| [437] `chatcolorx` -> `chatRgb` | Studio, non-empty dialog: `chatcx` to 100 % over `char.chatx.chatx.chatx.chatx`. |
| [438] `bubblecolorx` -> `bubbleRgb` | Same branch: `bubblecx` to 100 % over `char.chatx.chatx.chatx.c1`. |
| [439] `bubblecolor2x` -> `bubbleSecondaryRgb` | Same branch: `bubblec2x` to 100 % over `char.chatx.chatx.chatx.c2`. This `c2` does not respond to [96]. |
| [440] `bgtintcolorx` -> `backgroundTintRgb` | Editor: `bgx` tint, step [245] `bgtintx` (`backgroundTintStep`), $k/20$. |
| [441] `bgcolor1x` -> `backgroundPrimaryRgb` | Editor: `bgcol.bg1` to 100 %. |
| [442] `bgcolor2x` -> `backgroundSecondaryRgb` | Editor: `bgcol.bg2` to 100 %. |
| [443] `fgtintcolorx` -> `foregroundTintRgb` | Editor: `fggo` tint, step [247] `fgtintx` (`foregroundTintStep`), $k/20$. |

In the Studio chat pass, the actors present are crossed; an empty `char.chatx.chatx` hidden dialogue instead of repainting their three channels. In the canonical editor the chat is hidden. On the Editor's background pass, the ID [240] `bgx` between 2 and 30 also selects that `bgcol` frame; it does not prevent the table's writing. The Studio Background reads **scene data**, not the four slot RGBs: `scenebgcolor1` and `scenebgcolor2` -> `bgcolx.bg1` and `bgcolx.bg2`; `scenebg` between 2 and 30 requests that frame to `bgcolx`, in the other branch `scenebgtintcolor` and `scenebgtint` dye `bgxx`; with `scenefg` >= 2, `scenefgtintcolor` and `scenefgtint` dye `fggo2`. For those tints the proven domain is also 0-20 and $t=k/20$. None of them dye the actor by inheritance.

**Contrast cases** (consequences of rules, no captures):

* [96] = 2, shirt [347] = `0xABCBDE`, eye [299] = `0x1003C2`: both transformed are written. The `c2` of the shirt is hidden; [96] does not touch the `c2` eye.
* [286] = `0x020202`, [297] = `0xFFFFFF`, [204] = 0: `c5` of bangs receives the first and `c3` receives the second. The local `c3` is hidden; the extra frame order in Studio does not reverse the RGB.
* `0xFFDBEF` skin and `0xF0B088` shirt, both supported offline: the complete glue with color copies both; **only when invoking the** healer becomes the `0x020202` shirt. Switching only the shirt to `352E2B` in the offline text causes rejection without assigning anything; in a local `0x352E2B` save it is kept until the active slot is restored.

## 7. Unverified behavior

**Critics when exact parity of the static render offline is required:**

* **V1 - Live receiver. UNVERIFIED:**effective sibling of the 15 `c3`, the `c1` and the five `weapon` in the game. The operation is known per member and, for the four eyes without class, its nominal route; the operation on those living parents was not observed. A snapshot or frame number does not reconstruct all the highs, replacements and rewinds. Includes the actual result of orders that retain a previous occupant. It affects only the cases that require such a story; it does not justify coloring both siblings.
* **V2 - Final pixel. UNVERIFIED:**bit-to-bit parity of the actor in the game, intermediate quantification, saturation, rounding of fractions when rasterizing, premultiplied alpha, antialiasing and mixing with background. The child -> parent order and the opaque vector of section 1 were measured. The RGB, alphas and section 4 autologous stops are not screen pixel measurements; neither was the final appearance of the `c3` with unallocated rear hair captured.
* **V4 - Pet without registration. UNVERIFIED:**species, four RGB, effective tint and outline of a positive pet from only the 445 tokens. It requires your inventory record; it does not block the actor without a pet or the one who has the record.

**Non-blocker for valid offline code, 0-20 steps and known receiver:**

* **V3 - Damaged inputs or missing background. UNVERIFIED:**color visible after RGB coercion malformed and final diagnosis of runtime if the local load does not end. For an invalid step, the rule 'preserve the time' is known; its concrete prior value cannot be verified from an isolated string. These limitations matter when emulating damaged data, they do not authorize a silent fallback. The textual rejection of the button and explicit replacements of the sanitizer are determined.
