use crate::{
    animation::{EvaluatedAnimPose, Part, PartDelta, Region},
    invalid, DrawCommand, DrawList, Error, Instance, Matrix, Player, Result,
};
use std::collections::BTreeMap;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct AnimRect {
    pub min: [f64; 2],
    pub max: [f64; 2],
}
impl AnimRect {
    pub fn from_xywh(x: f64, y: f64, w: f64, h: f64) -> Result<Self> {
        if ![x, y, w, h, x + w, y + h].iter().all(|n| n.is_finite()) || w <= 0. || h <= 0. {
            return invalid("invalid local geometry rectangle");
        }
        Ok(Self {
            min: [x, y],
            max: [x + w, y + h],
        })
    }
    fn union(self, b: Self) -> Self {
        Self {
            min: std::array::from_fn(|i| self.min[i].min(b.min[i])),
            max: std::array::from_fn(|i| self.max[i].max(b.max[i])),
        }
    }
    fn intersect(self, b: Self) -> Option<Self> {
        let r = Self {
            min: std::array::from_fn(|i| self.min[i].max(b.min[i])),
            max: std::array::from_fn(|i| self.max[i].min(b.max[i])),
        };
        (r.min[0] < r.max[0] && r.min[1] < r.max[1]).then_some(r)
    }
}
#[derive(Default)]
pub struct AnimGeometry {
    pub leaves: BTreeMap<u16, AnimRect>,
    pub mods: BTreeMap<String, AnimRect>,
}
#[derive(Debug)]
pub struct PartAnchor {
    pub part: Part,
    pub region_id: Option<String>,
    pub pivot: [f64; 2],
    pub bounds: AnimRect,
    pub local_to_plane: Matrix,
}

#[derive(Clone, Copy)]
pub struct Joint {
    pub warp: Matrix,
    pub pivot: Option<[f64; 2]>,
    pub alpha: f64,
    hidden: bool,
}
impl Joint {
    const REST: Self = Self {
        warp: Matrix::IDENTITY,
        pivot: None,
        alpha: 1.,
        hidden: false,
    };
    fn child(
        mut self,
        registration: Option<Matrix>,
        rest_pivot: [f64; 2],
        delta: Option<&PartDelta>,
    ) -> Self {
        self.pivot = None;
        let Some(w) = registration else {
            return self;
        };
        let [ox, oy] = delta.map_or([0.; 2], |d| d.pivot_offset);
        let (x, y) = w.point(rest_pivot[0] + ox, rest_pivot[1] + oy);
        if let Some(d) = delta {
            let mut warp = Matrix::IDENTITY;
            if d.rot_deg != 0. || d.scale_x != 1. || d.scale_y != 1. {
                let angle = if w.a != 0. || w.b != 0. {
                    w.b.atan2(w.a)
                } else {
                    (-w.c).atan2(w.d)
                };
                let sign = if w.a * w.d < w.b * w.c { -1. } else { 1. };
                let axes = Matrix::local(0., 0., 1., sign, angle.to_degrees());
                let transpose = Matrix {
                    b: axes.c,
                    c: axes.b,
                    ..axes
                };
                warp = axes
                    .compose(Matrix::local(0., 0., d.scale_x, d.scale_y, d.rot_deg))
                    .compose(transpose)
                    .for_crop((x, y));
                warp.tx += x;
                warp.ty += y;
            }
            warp.tx += d.dx;
            warp.ty += d.dy;
            self.warp = self.warp.compose(warp);
            self.alpha *= d.alpha;
            self.hidden |= d.visible == Some(false);
        }
        self.pivot = Some(self.warp.point(x, y).into());
        self
    }
    pub fn opacity(&self) -> f64 {
        if self.hidden {
            0.
        } else {
            self.alpha
        }
    }
}
#[derive(Default)]
pub struct Registrations(pub BTreeMap<Part, Matrix>);
impl Registrations {
    pub fn sample(&self, pose: &EvaluatedAnimPose) -> BTreeMap<Part, Joint> {
        let mut joints = BTreeMap::new();
        for &p in Part::ALL {
            let parent = p.parent().map_or(Joint::REST, |p| joints[&p]);
            joints.insert(
                p,
                parent.child(self.0.get(&p).copied(), [0.; 2], pose.parts.get(&p)),
            );
        }
        joints
    }
    pub fn region(&self, region: &Region, parent: Joint, pose: &EvaluatedAnimPose) -> Joint {
        parent.child(
            self.0.get(&region.parent).copied(),
            region.pivot,
            pose.regions.get(&region.id),
        )
    }
}
pub(crate) struct Rig<'a> {
    pose: &'a EvaluatedAnimPose,
    joints: BTreeMap<Part, Joint>,
    owners: BTreeMap<u64, Part>,
    bindings: BTreeMap<u64, Part>,
    pub registrations: Registrations,
}
impl<'a> Rig<'a> {
    pub fn new(player: &Player<'_>, pose: &'a EvaluatedAnimPose) -> Result<Self> {
        let mut rig = Self {
            pose,
            joints: BTreeMap::new(),
            owners: BTreeMap::new(),
            bindings: BTreeMap::new(),
            registrations: Registrations::default(),
        };
        for &part in Part::ALL {
            let mut registration = None;
            for route in part.routes() {
                let mut n = player.root();
                let mut w = n.matrix;
                let mut found = true;
                for key in route.split('.').filter(|k| !k.is_empty()) {
                    let Some(child) = n.member(key)? else {
                        found = false;
                        break;
                    };
                    n = child;
                    w = w.compose(n.matrix);
                }
                if found {
                    registration.get_or_insert(w);
                    rig.bindings.insert(n.id(), part);
                }
            }
            if let Some(w) = registration {
                rig.registrations.0.insert(part, w);
            }
        }
        rig.joints = rig.registrations.sample(pose);
        fn owners(n: &Instance, parent: Part, rig: &mut Rig<'_>) {
            let part = rig.bindings.get(&n.id()).copied().unwrap_or(parent);
            rig.owners.insert(n.id(), part);
            for child in n.children() {
                owners(child, part, rig);
            }
        }
        owners(player.root(), Part::Root, &mut rig);
        Ok(rig)
    }
    fn draw<T>(
        &self,
        player: &Player<'_>,
        mut emit: impl FnMut(Part, DrawCommand) -> T,
    ) -> DrawList<T> {
        player.draw_with(
            |n| {
                !self.joints[&self.owners[&n.id()]].hidden
                    && self
                        .bindings
                        .get(&n.id())
                        .and_then(|p| self.pose.parts.get(p))
                        .and_then(|d| d.visible)
                        .unwrap_or(n.visible)
            },
            |n, mut cmd| {
                let part = self.owners[&n.id()];
                let j = self.joints[&part];
                if j.warp != Matrix::IDENTITY {
                    cmd.world = j.warp.compose(cmd.world);
                }
                cmd.color.multipliers[3] *= j.alpha;
                cmd.color.offsets[3] *= j.alpha;
                emit(part, cmd)
            },
        )
    }
    pub fn draw_list(&self, player: &Player<'_>) -> DrawList {
        self.draw(player, |_, cmd| cmd)
    }
    pub fn rest_list(&self, player: &Player<'_>) -> DrawList<(Part, DrawCommand)> {
        player.draw_with(
            |n| {
                !self.joints[&self.owners[&n.id()]].hidden
                    && self
                        .bindings
                        .get(&n.id())
                        .and_then(|p| self.pose.parts.get(p))
                        .and_then(|d| d.visible)
                        .unwrap_or(n.visible)
            },
            |n, cmd| (self.owners[&n.id()], cmd),
        )
    }
    pub fn anchors(
        &self,
        player: &Player<'_>,
        geo: &AnimGeometry,
        regions: &[Region],
    ) -> Result<Vec<PartAnchor>> {
        let list = self.draw(player, |part, cmd| (part, cmd));
        let mut masks = Vec::new();
        let mut bounds = BTreeMap::new();
        for group in &list.masks {
            let mut rect = None;
            for (_, cmd) in group {
                if let Some(b) = geometry(cmd, geo, &masks)? {
                    rect = Some(rect.map_or(b, |r: AnimRect| r.union(b)));
                }
            }
            masks.push(rect);
        }
        for (part, cmd) in &list.commands {
            if let Some(b) = geometry(cmd, geo, &masks)? {
                let mut p = Some(*part);
                while let Some(part) = p {
                    bounds
                        .entry(part)
                        .and_modify(|r: &mut AnimRect| *r = r.union(b))
                        .or_insert(b);
                    p = part.parent();
                }
            }
        }
        let mut anchors = Vec::new();
        for (part, bounds) in bounds {
            if let Some(pivot) = self.joints[&part].pivot {
                if !pivot.iter().all(|n| n.is_finite()) {
                    return invalid("non-finite part pivot");
                }
                anchors.push(PartAnchor {
                    part,
                    region_id: None,
                    pivot,
                    bounds,
                    local_to_plane: self.joints[&part].warp.compose(self.registrations.0[&part]),
                });
            }
        }
        for r in regions {
            if !anchors
                .iter()
                .any(|a| a.part == r.parent && a.region_id.is_none())
            {
                continue;
            }
            let j = self
                .registrations
                .region(r, self.joints[&r.parent], self.pose);
            if j.opacity() == 0. {
                continue;
            }
            let xf = j.warp.compose(self.registrations.0[&r.parent]);
            let mut bounds: Option<AnimRect> = None;
            for [x, y] in &r.polygon {
                let p = xf.point(*x, *y).into();
                let b = AnimRect { min: p, max: p };
                bounds = Some(bounds.map_or(b, |v| v.union(b)));
            }
            if let (Some(bounds), Some(pivot)) = (bounds, j.pivot) {
                anchors.push(PartAnchor {
                    part: r.parent,
                    region_id: Some(r.id.clone()),
                    bounds,
                    pivot,
                    local_to_plane: xf,
                });
            }
        }
        Ok(anchors)
    }
}
fn geometry(
    cmd: &DrawCommand,
    geo: &AnimGeometry,
    masks: &[Option<AnimRect>],
) -> Result<Option<AnimRect>> {
    let a = cmd.color.offsets[3];
    if a.max(a + 255. * cmd.color.multipliers[3]) <= 0. {
        return Ok(None);
    }
    if cmd.world.a * cmd.world.d == cmd.world.b * cmd.world.c {
        return Ok(None);
    }
    let r = match &cmd.mod_resource {
        Some(key) => geo
            .mods
            .get(key)
            .ok_or_else(|| Error(format!("missing mod geometry: {key}")))?,
        None => geo
            .leaves
            .get(&cmd.symbol_id)
            .ok_or_else(|| Error(format!("missing leaf geometry: {}", cmd.symbol_id)))?,
    };
    let mut rect = None;
    for x in [r.min[0], r.max[0]] {
        for y in [r.min[1], r.max[1]] {
            let p: [f64; 2] = cmd.world.point(x, y).into();
            if !p.iter().all(|n| n.is_finite()) {
                return invalid("non-finite part bounds");
            }
            let b = AnimRect { min: p, max: p };
            rect = Some(rect.map_or(b, |r: AnimRect| r.union(b)));
        }
    }
    for &i in &cmd.masks {
        rect = rect.zip(masks[i]).and_then(|(a, b)| a.intersect(b));
    }
    Ok(rect)
}
