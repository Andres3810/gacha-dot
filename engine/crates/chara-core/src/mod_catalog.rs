//! Validated logical catalog. No paths, image bytes or Godot values cross this boundary.
use crate::{ColorField, Field, NumberField};
use std::collections::{BTreeMap, BTreeSet};

macro_rules! categories {
    ($($cat:ident, $key:literal, [$(($field:ident,$rgb:ident)),*];)+) => {
        #[derive(Debug, Copy, Clone, PartialEq, Eq, PartialOrd, Ord)]
        pub enum ModCategory { $($cat,)+ }
        impl ModCategory {
            /// Clean-room design boxes in receiver-local nominal pixels, independent of atlas density.
            pub const fn fit_box(self) -> [u16; 2] {
                use ModCategory::*;
                match self {
                    Hat => [128, 72],
                    FrontHair => [136, 96],
                    RearHair | BackHair => [152, 144],
                    Ponytail => [128, 160],
                    Ahoge => [52, 44],
                    Eyes => [32, 24],
                    Mouth => [20, 12],
                    Glasses => [108, 40],
                    HeadAcc => [80, 56],
                    Shirt | Jacket => [48, 56],
                    Sleeves | Pants | Socks => [28, 44],
                    Shoes | Gloves => [28, 32],
                    Skirt => [72, 48],
                    Cape => [120, 128],
                    Scarf => [40, 32],
                    Wings | Tail => [96, 80],
                    PropLeft | PropRight | Shield => [64, 88],
                    Pet => [112, 128],
                    Object => [128, 128],
                }
            }

            pub fn parse(name: &str) -> Option<Self> {
                match name { $($key => Some(Self::$cat),)+ _ => None }
            }
            pub const fn name(self) -> &'static str {
                match self { $(Self::$cat => $key,)+ }
            }
            pub const fn fields(self) -> &'static [(NumberField, ColorField)] {
                match self { $(Self::$cat => &[$((NumberField::$field, ColorField::$rgb)),*],)+ }
            }
            pub const fn binding(f: NumberField) -> Option<(Self,ColorField)> {
                match f { $($(NumberField::$field => Some((Self::$cat,ColorField::$rgb)),)*)+ _ => None }
            }
        }
    };
}

categories! {
    FrontHair, "front_hair", [(FrontHairId,FrontHairRgb1)];
    RearHair, "rear_hair", [(RearHairId,RearHairRgb1)];
    BackHair, "back_hair", [(LooseHairId,LooseHairRgb1)];
    Ponytail, "ponytail", [(PonytailId,PonytailRgb1)];
    Ahoge, "ahoge", [(TuftId,TuftRgb1)];
    Hat, "hat", [(HatId,HatRgb1)];
    HeadAcc, "head_acc", [(HeadExtra1Id,HeadExtra1Rgb1),(HeadExtra2Id,HeadExtra2Rgb1),(HeadExtra3Id,HeadExtra3Rgb1),(HeadExtra4Id,HeadExtra4Rgb1)];
    Glasses, "glasses", [(GlassesId,GlassesRgb1)];
    Eyes, "eyes", [(Eye1Id,Eye1Rgb1),(Eye2Id,Eye2Rgb1)];
    Mouth, "mouth", [(MouthId,MouthRgb1)];
    Shirt, "shirt", [(ShirtId,ShirtRgb1)];
    Jacket, "jacket", [(JacketId,JacketRgb1)];
    Sleeves, "sleeves", [(NearSleeveId,NearSleeveRgb1),(FarSleeveId,FarSleeveRgb1)];
    Pants, "pants", [(NearPantsId,NearPantsRgb1),(FarPantsId,FarPantsRgb1)];
    Skirt, "skirt", [(Belt1Id,Belt1Rgb1),(Belt2Id,Belt2Rgb1)];
    Socks, "socks", [(NearSockId,NearSockRgb1),(FarSockId,FarSockRgb1)];
    Shoes, "shoes", [(NearShoeId,NearShoeRgb1),(FarShoeId,FarShoeRgb1)];
    Gloves, "gloves", [(NearGloveId,NearGloveRgb1),(FarGloveId,FarGloveRgb1)];
    Scarf, "scarf", [(Scarf1Id,Scarf1Rgb1),(Scarf2Id,Scarf2Rgb1)];
    Cape, "cape", [(CapeId,CapeRgb1)];
    Wings, "wings", [(Wing1Id,Wing1Rgb1),(Wing2Id,Wing2Rgb1)];
    Tail, "tail", [(TailId,TailRgb1)];
    PropLeft, "prop_left", [(NearPropId,NearPropRgb1)];
    PropRight, "prop_right", [(FarPropId,FarPropRgb1)];
    Shield, "shield", [(ShieldId,ShieldRgb1)];
    Pet, "pet", [];
    Object, "object", [];
}

impl ModCategory {
    /// The port uses the high-water mark of the documented heterogeneous glove/prop banks.
    pub fn vanilla_range(self) -> (i32, i32) {
        match self {
            Self::Pet => (1, 238),
            Self::Object => (1, 386),
            Self::Gloves => (0, 18),
            Self::PropLeft | Self::PropRight => (0, 288),
            _ => {
                let (lo, hi) = Field::Number(self.fields()[0].0).bounds();
                (lo.expect("category minimum"), hi.expect("category maximum"))
            }
        }
    }
}

#[derive(Copy, Clone, Debug, PartialEq, Eq)]
pub enum ModMode {
    Add,
    Override,
}

/// The normalized `channels` and `tintable` pair maps to a single unambiguous value.
#[derive(Copy, Clone, Debug, PartialEq, Eq)]
pub enum ModImages {
    Image,
    Layers,
}

#[derive(Clone, Debug)]
pub struct ModEntry {
    pub reference: String,
    pub category: ModCategory,
    pub mode: ModMode,
    pub target_id: i32,
    pub images: ModImages,
    pub offset: [f64; 2],
    pub scale: f64,
    /// Common visible texel extent of all channels; None retains the raw canvas origin.
    pub fit_size: Option<[u16; 2]>,
    pub flip_x: bool,
}

#[derive(Default, Debug)]
pub struct ModCatalog {
    entries: BTreeMap<(ModCategory, i32), ModEntry>,
    maxima: BTreeMap<ModCategory, i32>,
}

impl ModCatalog {
    pub const LIMIT: usize = 16_384;

    pub fn new(entries: Vec<ModEntry>) -> Result<Self, &'static str> {
        if entries.len() > Self::LIMIT {
            return Err("too many mod entries");
        }
        let mut catalog = Self::default();
        let mut seen = BTreeSet::new();
        for e in entries {
            let slug = |s: &str| {
                !s.is_empty()
                    && s.len() <= 64
                    && s.as_bytes()[0].is_ascii_alphanumeric()
                    && s.bytes().all(|b| {
                        b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(b, b'-' | b'_')
                    })
            };
            if !e
                .reference
                .split_once(':')
                .is_some_and(|(a, b)| slug(a) && slug(b))
                || !seen.insert(e.reference.clone())
            {
                return Err("invalid or duplicate mod reference");
            }
            if !e
                .offset
                .iter()
                .all(|v| v.is_finite() && v.abs() <= 1_000_000.)
                || !e.scale.is_finite()
                || !(0. < e.scale && e.scale <= 10_000.)
                || e.fit_size
                    .is_some_and(|s| s.iter().any(|n| !(1..=4096).contains(n)))
            {
                return Err("invalid mod transform");
            }
            let (_, vanilla) = e.category.vanilla_range();
            match e.mode {
                ModMode::Override if !(1..=vanilla).contains(&e.target_id) => {
                    return Err("override requires a positive vanilla ID")
                }
                ModMode::Add => {
                    let maximum = catalog.maxima.entry(e.category).or_insert(vanilla);
                    if e.target_id != *maximum + 1 {
                        return Err("add IDs must follow category order without gaps");
                    }
                    *maximum = e.target_id;
                }
                ModMode::Override => (),
            }
            catalog.entries.insert((e.category, e.target_id), e);
        }
        Ok(catalog)
    }
    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }
    pub fn get(&self, category: ModCategory, id: i32) -> Option<&ModEntry> {
        self.entries.get(&(category, id))
    }
    pub fn effective_range(&self, category: ModCategory) -> (i32, i32) {
        let (min, max) = category.vanilla_range();
        (min, self.maxima.get(&category).copied().unwrap_or(max))
    }
    pub fn field_bounds(&self, f: Field) -> (Option<i32>, Option<i32>) {
        if let Field::Number(n) = f {
            if let Some((category, _)) = ModCategory::binding(n) {
                if let Some(&max) = self.maxima.get(&category) {
                    return (f.bounds().0, Some(max));
                }
            }
        }
        f.bounds()
    }
}
