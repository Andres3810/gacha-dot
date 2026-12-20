use crate::{Error, SlotId};

macro_rules! field_group {
    ($kind:ident,$base:literal; $($variant:ident => ($name:literal,$original:literal),)+) => {
        #[repr(usize)]
        #[derive(Debug,Copy,Clone,PartialEq,Eq)]
        pub enum $kind { $($variant,)+ }
        impl $kind {
            pub const ALL: &'static [Self] = &[$(Self::$variant,)+];
            pub const fn index(self) -> usize { $base + self as usize }
            pub const fn name(self) -> &'static str { match self { $(Self::$variant => $name,)+ } }
            pub const fn original(self) -> &'static str { match self { $(Self::$variant => $original,)+ } }
        }
    }
}
include!("contract.rs");

pub const FIELD_COUNT: usize = 445;

#[derive(Debug, Copy, Clone, PartialEq, Eq)]
pub enum Field {
    Text(TextField),
    Number(NumberField),
    Color(ColorField),
}

impl Field {
    pub fn catalog() -> impl Iterator<Item = Self> {
        TextField::ALL
            .iter()
            .copied()
            .map(Self::Text)
            .chain(NumberField::ALL.iter().copied().map(Self::Number))
            .chain(ColorField::ALL.iter().copied().map(Self::Color))
    }

    pub fn from_index(index: usize) -> Option<Self> {
        if index >= FIELD_COUNT {
            return None;
        }
        Self::catalog().nth(index)
    }

    pub fn from_name(name: &str) -> Option<Self> {
        Self::catalog().find(|f| f.name() == name)
    }

    pub fn index(self) -> usize {
        match self {
            Self::Text(f) => f.index(),
            Self::Number(f) => f.index(),
            Self::Color(f) => f.index(),
        }
    }

    pub fn name(self) -> &'static str {
        match self {
            Self::Text(f) => f.name(),
            Self::Number(f) => f.name(),
            Self::Color(f) => f.name(),
        }
    }

    pub fn original(self) -> &'static str {
        match self {
            Self::Text(f) => f.original(),
            Self::Number(f) => f.original(),
            Self::Color(f) => f.original(),
        }
    }

    /// Bounds of the editor control, not of the local or offline decoder.
    pub fn bounds(self) -> (Option<i32>, Option<i32>) {
        use NumberField::*;
        match self {
            Self::Number(f) => match button_range(f) {
                Some((min, max)) => (Some(min), Some(max)),
                None => (
                    match f {
                        IconId => Some(1),
                        NearGloveId | FarGloveId | NearPropId | FarPropId => Some(0),
                        _ => None,
                    },
                    None,
                ),
            },
            _ => (None, None),
        }
    }
}
pub(crate) fn valid_rgb(s: &str) -> bool {
    s.len() == 8 && s.starts_with("0x") && s.as_bytes()[2..].iter().all(u8::is_ascii_hexdigit)
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Rgb(String);
impl Rgb {
    pub fn parse(s: &str) -> Result<Self, Error> {
        if valid_rgb(s) {
            Ok(Self(s.into()))
        } else {
            Err(Error::new(
                "rgb",
                None,
                None,
                "expected 0x and six hex digits",
            ))
        }
    }
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

/// `None` is an AVM2 undefined value, never the string "undefined".
pub type RawCharacter = Fields<Option<String>, Option<String>>;
pub type Character = Fields<String, Rgb>;
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Fields<T, C> {
    pub(crate) texts: [T; 10],
    pub(crate) numbers: [i32; 269],
    pub(crate) colors: [C; 166],
}
macro_rules! indexed {
    ($field:ident,$group:ident,$value:ty) => {
        impl<T, C> std::ops::Index<$field> for Fields<T, C> {
            type Output = $value;
            fn index(&self, f: $field) -> &Self::Output {
                &self.$group[f as usize]
            }
        }
        impl<T, C> std::ops::IndexMut<$field> for Fields<T, C> {
            fn index_mut(&mut self, f: $field) -> &mut Self::Output {
                &mut self.$group[f as usize]
            }
        }
    };
}
indexed!(TextField, texts, T);
indexed!(NumberField, numbers, i32);
indexed!(ColorField, colors, C);

impl RawCharacter {
    pub fn initial(slot: SlotId) -> Self {
        Self {
            texts: TEXT_DEFAULT_1.map(|s| Some(s.into())),
            numbers: if slot.get() == 1 {
                NUMBER_DEFAULT_1
            } else {
                NUMBER_DEFAULT_2
            },
            colors: COLOR_DEFAULT_1.map(|s| Some(s.into())),
        }
    }
    pub fn checked(&self, slot: SlotId) -> Result<Character, Error> {
        for f in TextField::ALL {
            if self[*f].is_none() {
                return Err(Error::new(
                    "character",
                    Some(slot.get()),
                    Some(f.index()),
                    "undefined text",
                ));
            }
        }
        for f in ColorField::ALL {
            if !self[*f].as_deref().is_some_and(valid_rgb) {
                return Err(Error::new(
                    "character",
                    Some(slot.get()),
                    Some(f.index()),
                    "invalid RGB",
                ));
            }
        }
        Ok(Fields {
            texts: self.texts.clone().map(Option::unwrap),
            numbers: self.numbers,
            colors: self.colors.clone().map(|s| Rgb(s.unwrap())),
        })
    }
}
