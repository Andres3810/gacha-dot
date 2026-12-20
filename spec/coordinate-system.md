# From local bounds to stage coordinates

The [placement matrices](layer-tree.schema.json) and [manifest bounds](asset-manifest.schema.json) use the local coordinate space of each receiver.

* `a,b,c,d` coefficients are reasons without unit. `tx,ty` is **pixels**, not twips: the query decodes the binary matrix and checks the coefficients and division of both transfers by 20. Do not split the JSON again. Depths, IDs and frame indexes are not distances.
* In the symbol space, the origin is its record; X grows to the right, and down. In the 1:1 scale asset space, the origin is the top left corner of the exported local box, before placing it. The `[xmin,ymin,xmax,ymax]` ends are continuous coordinates, not inclusive Texel indices; width and height per subtraction, without adding one or rounding. It is an envelope of transformed leaf boxes and, for selectable children, of their frames. It does not represent the alpha outline or imply that there is a PNG. **NOT VERIFIED IN AIR:** border cover and correspondence with minimal raster trimming.
* The `pivot` is the position of the original **record measured from that corner**: $p=(-x_{min},-y_{min})$. The **8.435** composite keys are different; in all there is box and the pivot matches component to component. You can stay out of the box (see sleeve). Neither the center nor the position in the parent are the pivot.

**VERIFIED BY STATIC INSPECTION** ([matrix contract](layer-tree.schema.json), contrasted below): for a $u=(u_x,u_y)$ asset point, first $s=u-p$. The point in the parent is

$$M(s)=(a s_x+c s_y+t_x,\ b s_x+d s_y+t_y).$$

To get to the stage: apply in order the placement of the selector, that of his parent and so on to the actor on stage. Subtract the pivot **once**. In particular, $u=p$ ends up in $(t_x,t_y)$ in the immediate parent. In progress matrices are required **existing**, including changes in position, reflection and zoom of the AS3 ([tree](layer-tree.md)); the tree with root `chara` does not record a universal external placement.

**VERIFIED BY EXTRACTION - three numerical examples.** All frames in the string = 1; $u=(0,0)$ is tested, without overrides. Parent pairs:depth in order **to the root**. Last column in coordinates of `chara`, equivalent to **scenario if the root with** identity is placed. They are not measured positions in a capture. Each step was contrasted with the independent calculation in twips and rounded only to show.

| Route from `chara`; ID | Pivot px | Parents:depth | Point in immediate parent px | Scenario with root identity px |
|---|---|---|---|---|
| `char.char.body.shirt`; 11230 | (20,55; 24,90) | 11551:13 -> 24146:81 -> 24342:5 -> 24343:24 | (-20,60; -24,95) | (-23,80; -133,25) |
| `char.char.backfoot.knee`; 10691 | (13,45; 11,25) | 10692:27 -> 24146:53 -> 24342:5 -> 24343:24 | (-13,05; -29,30) | (-4,52814636; -55,30) |
| `char.char.backhand.sleeves`; 8670 | (11,95; -1,20) | 8671:13 -> 24146:24 -> 24342:5 -> 24343:24 | (9,20; -4,20) | (30,45; -90,25) |

**VERIFIED BY EXTRACTION:** The shirt starts with binary translation (-1,-1) twips; in the knee the ancestor 24146:53 uses $a=0.947418212890625$, $c=0.1574859619140625$; in the sleeve the first $a=-1$. The pivot sign does not replace that of the matrix.
