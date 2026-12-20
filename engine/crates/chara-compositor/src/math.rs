#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Matrix {
    pub a: f64,
    pub b: f64,
    pub c: f64,
    pub d: f64,
    pub tx: f64,
    pub ty: f64,
}
impl Matrix {
    pub const IDENTITY: Self = Self {
        a: 1.,
        b: 0.,
        c: 0.,
        d: 1.,
        tx: 0.,
        ty: 0.,
    };
    pub fn local(x: f64, y: f64, sx: f64, sy: f64, degrees: f64) -> Self {
        let (sin, cos) = degrees.to_radians().sin_cos();
        Self {
            a: sx * cos,
            b: sx * sin,
            c: -sy * sin,
            d: sy * cos,
            tx: x,
            ty: y,
        }
    }
    pub fn point(self, x: f64, y: f64) -> (f64, f64) {
        (
            self.a * x + self.c * y + self.tx,
            self.b * x + self.d * y + self.ty,
        )
    }
    pub fn compose(self, child: Self) -> Self {
        let (tx, ty) = self.point(child.tx, child.ty);
        Self {
            a: self.a * child.a + self.c * child.b,
            b: self.b * child.a + self.d * child.b,
            c: self.a * child.c + self.c * child.d,
            d: self.b * child.c + self.d * child.d,
            tx,
            ty,
        }
    }
    pub fn for_crop(mut self, pivot: (f64, f64)) -> Self {
        (self.tx, self.ty) = self.point(-pivot.0, -pivot.1);
        self
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct ColorTransform {
    pub multipliers: [f64; 4],
    pub offsets: [f64; 4],
}
impl ColorTransform {
    pub const IDENTITY: Self = Self {
        multipliers: [1.; 4],
        offsets: [0.; 4],
    };
    pub fn tint(rgb: u32, step: i32) -> crate::Result<Self> {
        if !(0..=20).contains(&step) {
            return crate::invalid(format!("tint step {step} outside 0..20"));
        }
        Ok(Self::with_tint(rgb, f64::from(step) / 20.))
    }
    pub(crate) fn with_tint(rgb: u32, t: f64) -> Self {
        let [r, g, b] =
            [16, 8, 0].map(|shift| (f64::from((rgb >> shift) & 255u32) * t + 0.5).floor());
        Self {
            multipliers: [1. - t, 1. - t, 1. - t, 1.],
            offsets: [r, g, b, 0.],
        }
    }
    pub fn compose(self, child: Self) -> Self {
        Self {
            multipliers: std::array::from_fn(|i| self.multipliers[i] * child.multipliers[i]),
            offsets: self.apply(child.offsets),
        }
    }
    pub fn apply(self, rgba: [f64; 4]) -> [f64; 4] {
        std::array::from_fn(|i| self.multipliers[i] * rgba[i] + self.offsets[i])
    }
}
