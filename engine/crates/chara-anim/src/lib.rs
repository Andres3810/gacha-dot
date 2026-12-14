//! Absolute-second OC clips. No clock, asset access or mutable character state.
pub mod json;
use json::{array, bool_value, number, text, uint, Kind, Value};
use std::collections::BTreeMap;

#[derive(Debug, PartialEq, Eq)]
pub struct Error(pub String);
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(&self.0)
    }
}
impl std::error::Error for Error {}
pub type Result<T> = std::result::Result<T, Error>;
fn invalid<T>(message: impl Into<String>) -> Result<T> {
    Err(Error(message.into()))
}

pub const MAX_CLIP_BYTES: usize = 1_048_576;
pub const MAX_REGIONS: usize = 32;
pub type Point = [f64; 2];

fn slug(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 64
        && s.as_bytes()[0].is_ascii_alphanumeric()
        && s.bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(b, b'-' | b'_'))
}
fn point(v: &Value) -> Result<Point> {
    let [x, y] = array(v)? else {
        return invalid("expected a pair of coordinates");
    };
    Ok([bounded(x, -4096., 4096.)?, bounded(y, -4096., 4096.)?])
}
#[derive(Debug)]
pub struct Region {
    pub id: String,
    pub name: String,
    pub parent: Part,
    pub polygon: Vec<Point>,
    pub pivot: Point,
    pub cut_parent: bool,
}
impl Region {
    fn read(v: &Value) -> Result<Self> {
        let o = Object::read(
            v,
            &[
                "region_id",
                "name",
                "parent_part",
                "polygon",
                "pivot",
                "cut_parent",
            ],
        )?;
        let id = text(o.get("region_id")?)?;
        let name = text(o.get("name")?)?;
        let parent = text(o.get("parent_part")?)?;
        let parent =
            Part::named(&parent).ok_or_else(|| Error(format!("unknown region parent {parent}")))?;
        if !slug(&id) || Part::named(&id).is_some() || name.chars().count() > 128 {
            return invalid("invalid region id or name");
        }
        let vertices = array(o.get("polygon")?)?;
        if !(3..=128).contains(&vertices.len()) {
            return invalid("polygon needs 3..128 vertices");
        }
        let polygon = vertices.iter().map(point).collect::<Result<Vec<_>>>()?;
        let n = polygon.len();
        let cross = |a: Point, b: Point, c: Point| {
            (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        };
        let mut area = 0.;
        for i in 0..n {
            let a = polygon[i];
            let b = polygon[(i + 1) % n];
            if polygon[..i].contains(&a) {
                return invalid("repeated polygon vertex");
            }
            area += cross([0.; 2], a, b);
            for j in i + 2..n {
                if i == 0 && j == n - 1 {
                    continue;
                }
                let c = polygon[j];
                let d = polygon[(j + 1) % n];
                if (0..2)
                    .all(|k| a[k].min(b[k]) <= c[k].max(d[k]) && c[k].min(d[k]) <= a[k].max(b[k]))
                    && cross(a, b, c) * cross(a, b, d) <= 0.
                    && cross(c, d, a) * cross(c, d, b) <= 0.
                {
                    return invalid("intersecting polygon edges");
                }
            }
        }
        if area.abs() < 1e-8 {
            return invalid("degenerate polygon");
        }
        Ok(Self {
            id,
            name,
            parent,
            polygon,
            pivot: point(o.get("pivot")?)?,
            cut_parent: bool_value(o.get("cut_parent")?)?,
        })
    }
}

// Parent first. The first route is the registration point; aliases only bind artwork.
macro_rules! parts {
    ($($p:ident, $name:literal, $parent:expr, [$($route:literal),+];)+) => {
        #[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
        pub enum Part { $($p,)+ }
        impl Part {
            pub const ALL: &'static [Self] = &[$(Self::$p,)+];
            pub fn name(self) -> &'static str { match self { $(Self::$p => $name,)+ } }
            pub fn parent(self) -> Option<Self> { match self { $(Self::$p => $parent,)+ } }
            pub fn routes(self) -> &'static [&'static str] { match self { $(Self::$p => &[$($route),+],)+ } }
        }
    }
}
use Part::*;
impl Part {
    pub fn named(s: &str) -> Option<Self> {
        Self::ALL.iter().copied().find(|p| p.name() == s)
    }
}
parts! {
    Root, "root", None, [""];
    Torso, "torso", Some(Root), ["char.char.body", "char.char.scarf", "char.char.belt"];
    Head, "head", Some(Torso), ["char.char.head", "char.char.backhair"];
    EyeLeft, "eye_left", Some(Head), ["char.char.head.head.eye1"];
    PupilLeft, "pupil_left", Some(EyeLeft), ["char.char.head.head.eye1.eye1.pupil"];
    EyeRight, "eye_right", Some(Head), ["char.char.head.head.eye2"];
    PupilRight, "pupil_right", Some(EyeRight), ["char.char.head.head.eye2.eye2.pupil"];
    EyebrowLeft, "eyebrow_left", Some(Head), ["char.char.head.head.eyebrow1"];
    EyebrowRight, "eyebrow_right", Some(Head), ["char.char.head.head.eyebrow2"];
    Mouth, "mouth", Some(Head), ["char.char.head.head.mouth"];
    Blush, "blush", Some(Head), ["char.char.head.head.blush"];
    Shirt, "shirt", Some(Torso), ["char.char.body.shirt", "char.char.belt.shirt"];
    Skirt, "skirt", Some(Torso), ["char.char.belt.belt1", "char.char.belt.belt2"];
    FrontHair, "front_hair", Some(Head), ["char.char.head.head.fronthair"];
    RearHair, "rear_hair", Some(Head), ["char.char.head.head.rearhair"];
    BackHair, "back_hair", Some(Head), ["char.char.backhair.backhair.backhair.backhair"];
    Ponytail, "ponytail", Some(Head), ["char.char.backhair.backhair.ponytail.ponytail"];
    Ahoge, "ahoge", Some(Head), ["char.char.head.head.ahoge"];
    Hat, "hat", Some(Head), ["char.char.head.head.hat"];
    Glasses, "glasses", Some(Head), ["char.char.head.head.glasses"];
    ArmLeft, "arm_left", Some(Torso), ["char.char.shoulder"];
    HandLeft, "hand_left", Some(ArmLeft), ["char.char.handx"];
    PropLeft, "prop_left", Some(HandLeft), ["char.char.weapon"];
    Shield, "shield", Some(HandLeft), ["char.char.shield"];
    ArmRight, "arm_right", Some(Torso), ["char.char.backshoulder"];
    HandRight, "hand_right", Some(ArmRight), ["char.char.backhand"];
    PropRight, "prop_right", Some(HandRight), ["char.char.backweapon"];
    LegLeft, "leg_left", Some(Root), ["char.char.thigh"];
    FootLeft, "foot_left", Some(LegLeft), ["char.char.foot"];
    LegRight, "leg_right", Some(Root), ["char.char.backthigh"];
    FootRight, "foot_right", Some(LegRight), ["char.char.backfoot"];
    Wings, "wings", Some(Torso), ["char.char.wings"];
    Cape, "cape", Some(Torso), ["char.char.cape"];
    Tail, "tail", Some(Torso), ["char.char.tail"];
}

struct Object<'a>(&'a BTreeMap<String, Value>);
impl<'a> Object<'a> {
    fn read(v: &'a Value, allowed: &[&str]) -> Result<Self> {
        let Kind::Object(m) = &v.kind else {
            return invalid("expected object");
        };
        if let Some(k) = m.keys().find(|k| !allowed.contains(&k.as_str())) {
            return invalid(format!("unknown field {k}"));
        }
        Ok(Self(m))
    }
    fn get(&self, key: &str) -> Result<&'a Value> {
        self.0
            .get(key)
            .ok_or_else(|| Error(format!("missing {key}")))
    }
}
fn bounded(v: &Value, lo: f64, hi: f64) -> Result<f64> {
    let n = number(v)?;
    if !(lo..=hi).contains(&n) {
        return invalid(format!("byte {}: expected number in {lo}..{hi}", v.byte));
    }
    Ok(n)
}

#[derive(Debug, Copy, Clone)]
enum Curve {
    Step,
    Linear,
    EaseIn,
    EaseOut,
    EaseInOut,
}
impl Curve {
    fn weight(self, u: f64) -> f64 {
        match self {
            Self::Step => 0.,
            Self::Linear => u,
            Self::EaseIn => u * u,
            Self::EaseOut => u * (2. - u),
            Self::EaseInOut if u < 0.5 => 2. * u * u,
            Self::EaseInOut => 1. - 2. * (1. - u) * (1. - u),
        }
    }
}
#[derive(Debug)]
struct Key {
    t: f64,
    v: f64,
    curve: Curve,
}
const CHANNELS: [&str; 11] = [
    "dx",
    "dy",
    "rot_deg",
    "scale_x",
    "scale_y",
    "alpha",
    "visible",
    "eyes_frame",
    "mouth_frame",
    "hand_left_frame",
    "hand_right_frame",
];
#[derive(Debug)]
struct Track {
    pivot: [f64; 2],
    channels: [Vec<Key>; 11],
}
#[derive(Debug)]
pub struct AnimationClip {
    pub id: String,
    pub name: String,
    duration_sec: f64,
    pub fps_hint: u16,
    looping: bool,
    base_pose: Option<u16>,
    tracks: BTreeMap<Part, Track>,
    region_tracks: BTreeMap<String, Track>,
    pub regions: Vec<Region>,
}
impl AnimationClip {
    pub fn parse(input: &str) -> Result<Self> {
        if input.len() > MAX_CLIP_BYTES {
            return invalid("clip exceeds 1 MiB");
        }
        let value = json::parse(input)?;
        let o = Object::read(
            &value,
            &[
                "schema_version",
                "id",
                "name",
                "duration_sec",
                "fps_hint",
                "loop",
                "base_pose",
                "tracks",
                "custom_regions",
            ],
        )?;
        if uint(o.get("schema_version")?)? != 1 {
            return invalid("expected schema_version 1");
        }
        let id = text(o.get("id")?)?;
        if !slug(&id) {
            return invalid("invalid clip id");
        }
        let name = text(o.get("name")?)?;
        if name.chars().count() > 128 {
            return invalid("name exceeds 128 characters");
        }
        let duration_sec = bounded(o.get("duration_sec")?, 0.1, 300.)?;
        let fps_hint = uint(o.get("fps_hint")?)?;
        if !matches!(fps_hint, 24 | 30 | 60) {
            return invalid("invalid fps_hint");
        }
        let looping = bool_value(o.get("loop")?)?;
        let base_pose = match o.0.get("base_pose") {
            None
            | Some(Value {
                kind: Kind::Null, ..
            }) => None,
            Some(v) => {
                let n = uint(v)?;
                if !(1..=603).contains(&n) {
                    return invalid("base_pose outside 1..603");
                }
                Some(n)
            }
        };
        let rows = array(o.get("tracks")?)?;
        let mut regions = Vec::<Region>::new();
        if let Some(v) = o.0.get("custom_regions") {
            let items = array(v)?;
            if items.len() > MAX_REGIONS {
                return invalid("too many custom regions");
            }
            for item in items {
                let region = Region::read(item)?;
                if regions.iter().any(|other| other.id == region.id) {
                    return invalid("duplicate region id");
                }
                regions.push(region);
            }
        }
        if rows.len() > Part::ALL.len() + regions.len() {
            return invalid("too many part tracks");
        }
        let mut tracks = BTreeMap::new();
        let mut region_tracks = BTreeMap::new();
        let mut count = 0;
        let fields = [&["part", "pivot_offset"][..], &CHANNELS].concat();
        for row in rows {
            let o = Object::read(row, &fields)?;
            let label = text(o.get("part")?)?;
            let part = Part::named(&label);
            if part.is_none() && !regions.iter().any(|r| r.id == label) {
                return invalid(format!("unknown part {label}"));
            }
            let mut tr = Track {
                pivot: [0.; 2],
                channels: Default::default(),
            };
            if let Some(v) = o.0.get("pivot_offset") {
                let [x, y] = array(v)? else {
                    return invalid("pivot_offset needs two numbers");
                };
                tr.pivot = [bounded(x, -4096., 4096.)?, bounded(y, -4096., 4096.)?];
            }
            for (i, channel) in CHANNELS.into_iter().enumerate() {
                let Some(v) = o.0.get(channel) else { continue };
                let keys = array(v)?;
                count += keys.len();
                if keys.is_empty() || keys.len() > 1024 || count > 8192 {
                    return invalid("invalid key count (1..1024/channel, 8192/clip)");
                }
                if !match i {
                    7 | 8 => part == Some(Head),
                    9 => part == Some(HandLeft),
                    10 => part == Some(HandRight),
                    _ => true,
                } {
                    return invalid(format!("invalid {channel} on {label}"));
                }
                let mut last = -1.;
                for key in keys {
                    let k = Object::read(key, &["t", "v", "curve"])?;
                    let t = bounded(k.get("t")?, 0., duration_sec)?;
                    if t <= last {
                        return invalid(format!("{label}.{channel}: times must strictly increase"));
                    }
                    last = t;
                    let v = k.get("v")?;
                    let v = match i {
                        0 | 1 => bounded(v, -4096., 4096.)?,
                        2 => bounded(v, -3600., 3600.)?,
                        3 | 4 => bounded(v, -16., 16.)?,
                        5 => bounded(v, 0., 1.)?,
                        6 => f64::from(u8::from(bool_value(v)?)),
                        _ => {
                            let n = uint(v)?;
                            if n == 0 {
                                return invalid("frame must be positive");
                            }
                            f64::from(n)
                        }
                    };
                    let curve = match text(k.get("curve")?)?.as_str() {
                        "step" => Curve::Step,
                        "linear" if i < 6 => Curve::Linear,
                        "ease_in" if i < 6 => Curve::EaseIn,
                        "ease_out" if i < 6 => Curve::EaseOut,
                        "ease_in_out" if i < 6 => Curve::EaseInOut,
                        _ => return invalid(format!("invalid curve for {channel}")),
                    };
                    tr.channels[i].push(Key { t, v, curve });
                }
            }
            if tr.channels.iter().all(Vec::is_empty) {
                return invalid("track has no channels");
            }
            let prior = match part {
                Some(p) => tracks.insert(p, tr),
                None => region_tracks.insert(label.clone(), tr),
            };
            if prior.is_some() {
                return invalid(format!("duplicate track for {label}"));
            }
        }
        Ok(Self {
            id,
            name,
            duration_sec,
            fps_hint,
            looping,
            base_pose,
            tracks,
            region_tracks,
            regions,
        })
    }
}
#[derive(Debug)]
pub struct PartDelta {
    pub dx: f64,
    pub dy: f64,
    pub rot_deg: f64,
    pub scale_x: f64,
    pub scale_y: f64,
    pub alpha: f64,
    pub visible: Option<bool>,
    pub pivot_offset: [f64; 2],
}
#[derive(Default, Debug)]
pub struct EvaluatedAnimPose {
    pub base_pose: Option<u16>,
    pub parts: BTreeMap<Part, PartDelta>,
    pub regions: BTreeMap<String, PartDelta>,
    pub eyes_frame: Option<u16>,
    pub mouth_frame: Option<u16>,
    pub hand_left_frame: Option<u16>,
    pub hand_right_frame: Option<u16>,
}
fn sample(keys: &[Key], t: f64) -> Option<f64> {
    let end = keys.partition_point(|k| k.t <= t);
    let left = keys.get(end.checked_sub(1)?)?;
    Some(match keys.get(end) {
        None => left.v,
        Some(right) => {
            left.v + (right.v - left.v) * left.curve.weight((t - left.t) / (right.t - left.t))
        }
    })
}
pub fn evaluate_at(clip: &AnimationClip, t_sec: f64) -> Result<EvaluatedAnimPose> {
    if !t_sec.is_finite() {
        return invalid("expected finite seconds");
    }
    let t = if clip.looping {
        let r = t_sec.rem_euclid(clip.duration_sec);
        if r == clip.duration_sec {
            0.
        } else {
            r
        }
    } else {
        t_sec.clamp(0., clip.duration_sec)
    };
    let mut pose = EvaluatedAnimPose {
        base_pose: clip
            .base_pose
            .filter(|_| !clip.tracks.is_empty() || !clip.regions.is_empty()),
        ..Default::default()
    };
    for (part, region, tr) in clip
        .tracks
        .iter()
        .map(|(p, t)| (Some(*p), None, t))
        .chain(clip.region_tracks.iter().map(|(r, t)| (None, Some(r), t)))
    {
        let [dx, dy, rot, sx, sy, alpha, visible, eyes, mouth, left, right] =
            tr.channels.each_ref().map(|k| sample(k, t));
        let delta = PartDelta {
            dx: dx.unwrap_or(0.),
            dy: dy.unwrap_or(0.),
            rot_deg: rot.unwrap_or(0.),
            scale_x: sx.unwrap_or(1.),
            scale_y: sy.unwrap_or(1.),
            alpha: alpha.unwrap_or(1.),
            visible: visible.map(|v| v != 0.),
            pivot_offset: tr.pivot,
        };
        if let Some(p) = part {
            pose.parts.insert(p, delta);
        } else if let Some(r) = region {
            pose.regions.insert(r.clone(), delta);
        }
        for (out, v) in [
            (&mut pose.eyes_frame, eyes),
            (&mut pose.mouth_frame, mouth),
            (&mut pose.hand_left_frame, left),
            (&mut pose.hand_right_frame, right),
        ] {
            if let Some(v) = v {
                *out = Some(v as u16);
            }
        }
    }
    Ok(pose)
}
