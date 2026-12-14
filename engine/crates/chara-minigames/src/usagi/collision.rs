//! Closed stage-grid rectangles at nominal 900 x 500. Each translation is
//! rounded at its own level, not once after concatenating the whole chain.

use super::Side;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Quality {
    Low,
    Medium,
}

/// Position read back from a display setter. Logical positions are separate.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Twips(pub i64);

impl Twips {
    pub fn from_pixels(px: f64) -> Self {
        Self((20.0 * px).trunc() as i64)
    }

    pub fn pixels(self) -> f64 {
        self.0 as f64 / 20.0
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Clip {
    pub x: Twips,
    pub y: Twips,
    pub mirrored: bool,
    pub visible: bool,
    pub has_geometry: bool,
}

/// Two axis-aligned intervals in local pixels, child offset already scaled
/// by the parent, and total scale. A missing shape is `None`, not [0, 0].
#[derive(Clone, Copy, Debug)]
pub struct Shape {
    pub local: [[f64; 2]; 2],
    pub origin: [f64; 2],
    pub child_offset: [f64; 2],
    pub scale: [f64; 2],
}

impl Quality {
    fn quantize(self, v: f64) -> f64 {
        let q = match self {
            Self::Low => 1.0,
            Self::Medium => 2.0,
        };
        (v * q).round_ties_even() / q
    }

    fn interval(self, shape: &Shape, axis: usize) -> [i64; 2] {
        let c = self.quantize(shape.origin[axis]) + self.quantize(shape.child_offset[axis]);
        let [a, b] = shape.local[axis].map(|e| self.quantize(c + e * shape.scale[axis]) as i64);
        [a.min(b), a.max(b)]
    }

    pub fn overlaps(self, a: Option<Shape>, b: Option<Shape>) -> bool {
        let (Some(a), Some(b)) = (a, b) else {
            return false;
        };
        (0..2).all(|axis| {
            let [a0, a1] = self.interval(&a, axis);
            let [b0, b1] = self.interval(&b, axis);
            a0 <= b1 && b0 <= a1
        })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Target {
    Aim,
    Wall(Side),
}

/// A single consultation, not a post-tick mask. Slots are one-based.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Query {
    pub slot: u8,
    pub target: Target,
    pub quality: Quality,
    pub ground: Twips,
    pub world_x: i64,
    pub clip: Clip,
}

const LOCAL: [[f64; 2]; 2] = [[-18.0, 18.0]; 2];
const UNIT: f64 = 65536.0;
const BOX_X: f64 = 120512.0 / UNIT;

impl Query {
    pub fn intersects(self) -> bool {
        let sign = if self.clip.mirrored { -1.0 } else { 1.0 };
        let runner = self.clip.has_geometry.then_some(Shape {
            local: LOCAL,
            origin: [self.clip.x.pixels(), self.clip.y.pixels()],
            child_offset: [sign * 0.5, -10.95],
            scale: [sign * BOX_X, 244782.0 / UNIT],
        });
        let target = match self.target {
            Target::Aim => Shape {
                local: LOCAL,
                origin: [448.9, 256.5],
                child_offset: [0.0; 2],
                scale: [88762.0 / UNIT, 187412.0 / UNIT],
            },
            Target::Wall(side) => {
                const W: f64 = 67348.0 / UNIT;
                let (anchor, sx) = match side {
                    Side::Left => (8281, W),
                    Side::Right => (45874, -W),
                };
                Shape {
                    local: LOCAL,
                    origin: [(self.ground.0 as f64 + anchor as f64) / 20.0, 242.85],
                    child_offset: [2.0 * sx, -16.45 * W],
                    scale: [sx * BOX_X, W * (522390.0 / UNIT)],
                }
            }
        };
        self.quality.overlaps(runner, Some(target))
    }
}
