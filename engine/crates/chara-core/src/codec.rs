use crate::{
    fields::valid_rgb,
    Actor, BlinkSeed, CharacterState, CompatMode, Context, Error,
    NumberField::{PoseId, ShirtId},
    RawCharacter, SlotId, TextField, View, FIELD_COUNT, PALETTE,
};

pub(crate) fn arity(
    key: &str,
    slot: Option<usize>,
    len: usize,
    expected: usize,
) -> Result<(), Error> {
    if len == expected {
        Ok(())
    } else {
        Err(Error::new(
            key,
            slot,
            Some(len.min(expected)),
            "wrong token count",
        ))
    }
}
pub(crate) fn safe_text(key: &str, slot: Option<usize>, i: usize, s: &str) -> Result<(), Error> {
    if s.contains(['|', '¦']) {
        Err(Error::new(key, slot, Some(i), "unescaped delimiter"))
    } else {
        Ok(())
    }
}
pub fn check_profile_input(
    field: TextField,
    text: &str,
    mask: impl FnOnce(&str) -> String,
) -> Result<(), Error> {
    let i = field.index();
    safe_text("profile", None, i, text)?;
    if text.encode_utf16().count() > [24, 12, 5, 300, 24, 24, 24, 24, 24, 24][i] {
        return Err(Error::new(
            "profile",
            None,
            Some(i),
            "profile input too long",
        ));
    }
    if mask(text).contains("***") {
        return Err(Error::new("profile", None, Some(i), "content rejected"));
    }
    Ok(())
}

pub(crate) fn numeric(s: &str) -> f64 {
    let s = s.trim_matches(|c: char| c.is_whitespace() || c == '\u{feff}');
    if s.is_empty() {
        return 0.;
    }
    if let Some(hex) = s.strip_prefix("0x").or_else(|| s.strip_prefix("0X")) {
        if hex.is_empty() {
            return f64::NAN;
        }
        return hex
            .chars()
            .try_fold(0., |v, c| c.to_digit(16).map(|d| 16. * v + f64::from(d)))
            .unwrap_or(f64::NAN);
    }
    s.parse().unwrap_or(f64::NAN)
}
pub(crate) fn int32(n: f64) -> i32 {
    if !n.is_finite() {
        0
    } else {
        (n.trunc() % 4294967296.) as i64 as i32
    }
}
/// Logical AVM2 integer conversion on save-token load (not on RAM arithmetic or emission).
pub fn load_int32_token(text: &str) -> i32 {
    int32(numeric(text))
}
pub(crate) fn integer(
    key: &str,
    slot: Option<usize>,
    i: usize,
    s: Option<&str>,
    mode: CompatMode,
) -> Result<i32, Error> {
    match mode {
        CompatMode::Legacy => Ok(load_int32_token(s.unwrap_or(""))),
        CompatMode::Strict => s
            .and_then(|v| v.parse::<i32>().ok())
            .ok_or_else(|| Error::new(key, slot, Some(i), "expected signed 32-bit integer")),
    }
}
#[derive(Clone, Copy, PartialEq, Eq)]
enum Format {
    Local,
    Offline,
    Reserve,
}
impl Format {
    fn key(self, slot: usize) -> std::borrow::Cow<'static, str> {
        match self {
            Self::Local => format!("charstring{slot}").into(),
            Self::Offline => "offline".into(),
            Self::Reserve => "extraslotstring".into(),
        }
    }
}
fn strict_token(fmt: Format, key: &str, slot: usize, i: usize, s: &str) -> Result<(), Error> {
    let slot = Some(slot);
    match i {
        0..=9 => safe_text(key, slot, i, s),
        10..=278 => integer(key, slot, i, Some(s), CompatMode::Strict).map(drop),
        _ if (fmt == Format::Local && valid_rgb(s))
            || (fmt != Format::Local
                && s.len() == 6
                && s.bytes().all(|c| c.is_ascii_hexdigit())) =>
        {
            Ok(())
        }
        _ => Err(Error::new(key, slot, Some(i), "invalid RGB token")),
    }
}
fn encode(actor: &Actor, ctx: &Context, mode: CompatMode, fmt: Format) -> Result<String, Error> {
    let slot = actor.slot().get();
    ctx.allow_output(mode, &fmt.key(slot), Some(slot))?;
    encode_fields(&actor.character, slot, mode, fmt)
}

pub(crate) fn validate_fields(c: &RawCharacter, key: &str, slot: usize) -> Result<(), Error> {
    let slot = Some(slot);
    for (i, t) in c.texts.iter().enumerate() {
        safe_text(
            key,
            slot,
            i,
            t.as_deref()
                .ok_or_else(|| Error::new(key, slot, Some(i), "undefined text"))?,
        )?;
    }
    for (i, rgb) in c.colors.iter().enumerate() {
        if !rgb.as_deref().is_some_and(valid_rgb) {
            return Err(Error::new(key, slot, Some(279 + i), "invalid RGB"));
        }
    }
    Ok(())
}

fn encode_fields(
    c: &RawCharacter,
    n: usize,
    mode: CompatMode,
    fmt: Format,
) -> Result<String, Error> {
    let key = fmt.key(n);
    let slot = Some(n);
    if mode == CompatMode::Strict {
        validate_fields(c, &key, n)?;
    }
    let mut parts = Vec::with_capacity(FIELD_COUNT);
    for t in &c.texts {
        parts.push(t.as_deref().unwrap_or("undefined").to_owned());
    }
    parts.extend(c.numbers.iter().map(i32::to_string));
    for (j, t) in c.colors.iter().enumerate() {
        let i = 279 + j;
        parts.push(match fmt {
            Format::Local => t.as_deref().unwrap_or("undefined").to_owned(),
            Format::Offline | Format::Reserve => {
                let s = t
                    .as_deref()
                    .ok_or_else(|| Error::new(&key, slot, Some(i), "cannot slice undefined RGB"))?;
                if mode == CompatMode::Strict {
                    s[2..].to_owned()
                } else {
                    let units: Vec<_> = s.encode_utf16().skip(2).collect();
                    String::from_utf16(&units).map_err(|_| {
                        Error::new(&key, slot, Some(i), "RGB slice has an unpaired surrogate")
                    })?
                }
            }
        });
    }
    Ok(parts.join("|"))
}
pub(crate) fn encode_reserve(c: &RawCharacter, n: usize) -> Result<String, Error> {
    encode_fields(c, n, CompatMode::Strict, Format::Reserve)
}
pub fn encode_local_slot(actor: &Actor, ctx: &Context, mode: CompatMode) -> Result<String, Error> {
    encode(actor, ctx, mode, Format::Local)
}
pub fn export_offline(actor: &Actor, ctx: &Context, mode: CompatMode) -> Result<String, Error> {
    encode(actor, ctx, mode, Format::Offline)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ImportChoice {
    Full,
    Clothes,
    Hair,
    Colors,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ColorChoice {
    One,
    Two,
    Three,
}
impl ImportChoice {
    pub(crate) fn writes(self, i: usize, colors: ColorChoice) -> bool {
        match self {
            Self::Full => i < 279 || colors != ColorChoice::Two,
            Self::Clothes => {
                (43..=66).contains(&i)
                    || (192..=201).contains(&i)
                    || (colors == ColorChoice::One && (346..=411).contains(&i))
            }
            Self::Hair => {
                (22..=26).contains(&i)
                    || (204..=215).contains(&i)
                    || (colors == ColorChoice::One && (281..=297).contains(&i))
            }
            Self::Colors => colors != ColorChoice::Two && i >= 281,
        }
    }
}
fn decode(
    actor: &mut Actor,
    parts: &[&str],
    fmt: Format,
    mode: CompatMode,
    choice: ImportChoice,
    colors: ColorChoice,
) -> Result<(), Error> {
    let slot = actor.slot().get();
    if let Some(shadow) =
        decode_fields(&mut actor.character, slot, parts, fmt, mode, choice, colors)?
    {
        actor.legacy_pet_shadow = Some(shadow);
    }
    Ok(())
}

fn decode_fields(
    c: &mut RawCharacter,
    slot: usize,
    parts: &[&str],
    fmt: Format,
    mode: CompatMode,
    choice: ImportChoice,
    colors: ColorChoice,
) -> Result<Option<i32>, Error> {
    let key = fmt.key(slot);
    if mode == CompatMode::Strict {
        arity(&key, Some(slot), parts.len(), FIELD_COUNT)?;
        for (i, &s) in parts.iter().enumerate() {
            strict_token(fmt, &key, slot, i, s)?;
        }
    }
    let mut shadow = None;
    for i in 0..FIELD_COUNT {
        if !choice.writes(i, colors) {
            continue;
        }
        let s = parts.get(i).copied();
        match i {
            0..=9 => c.texts[i] = s.map(str::to_owned),
            10..=278 => {
                let n = integer(&key, Some(slot), i, s, mode)?;
                if i == 20 && fmt == Format::Offline && mode == CompatMode::Legacy {
                    shadow = Some(n);
                } else {
                    c.numbers[i - 10] = n;
                }
            }
            _ => {
                c.colors[i - 279] = match fmt {
                    Format::Local => s.map(str::to_owned),
                    Format::Offline | Format::Reserve => {
                        Some(format!("0x{}", s.unwrap_or("undefined")))
                    }
                }
            }
        }
    }
    Ok(shadow)
}
pub(crate) fn decode_reserve(c: &mut RawCharacter, n: usize, code: &str) -> Result<(), Error> {
    let parts = code.splitn(FIELD_COUNT + 1, '|').collect::<Vec<_>>();
    decode_fields(
        c,
        n,
        &parts,
        Format::Reserve,
        CompatMode::Strict,
        ImportChoice::Full,
        ColorChoice::One,
    )
    .map(drop)
}
pub fn decode_local_slot(actor: &mut Actor, s: &str, mode: CompatMode) -> Result<(), Error> {
    decode(
        actor,
        &s.splitn(FIELD_COUNT + 1, '|').collect::<Vec<_>>(),
        Format::Local,
        mode,
        ImportChoice::Full,
        ColorChoice::One,
    )
}
/// The trusted path used by reserve, partial-copy and undo operations; no UI palette or vocabulary gate.
pub fn import_direct(
    actor: &mut Actor,
    s: &str,
    mode: CompatMode,
    choice: ImportChoice,
    colors: ColorChoice,
) -> Result<(), Error> {
    decode(
        actor,
        &s.splitn(FIELD_COUNT + 1, '|').collect::<Vec<_>>(),
        Format::Offline,
        mode,
        choice,
        colors,
    )
}
pub fn import_pasted(
    actor: &mut Actor,
    s: &str,
    mode: CompatMode,
    colors: ColorChoice,
    mask: impl FnOnce(&str) -> String,
) -> Result<(), Error> {
    import_pasted_choice(actor, s, mode, ImportChoice::Full, colors, mask)
}

/// Apply the same three paste gates even when the caller selects only part of the slot.
pub fn import_pasted_choice(
    actor: &mut Actor,
    s: &str,
    mode: CompatMode,
    choice: ImportChoice,
    colors: ColorChoice,
    mask: impl FnOnce(&str) -> String,
) -> Result<(), Error> {
    let slot = Some(actor.slot().get());
    let parts: Vec<_> = s.splitn(FIELD_COUNT + 1, '|').collect();
    arity("offline", slot, parts.len(), FIELD_COUNT)?;
    if mask(s).contains("***") {
        return Err(Error::new("offline", slot, None, "content rejected"));
    }
    for (i, v) in parts.iter().enumerate().skip(279) {
        if PALETTE.binary_search(v).is_err() {
            return Err(Error::new(
                "offline",
                slot,
                Some(i),
                "color not in offline palette",
            ));
        }
    }
    decode(actor, &parts, Format::Offline, mode, choice, colors)
}

/// Inputs for a fresh, stopped editor preview (slot 1, blink seed 25).
pub enum EditorInput<'a> {
    Offline(&'a str),
    Manual {
        code: Option<&'a str>,
        pose: Option<i32>,
        shirt: Option<i32>,
    },
}

impl EditorInput<'_> {
    pub fn state(self, mode: CompatMode) -> Result<CharacterState, Error> {
        let seed = BlinkSeed::new(25)?;
        let mut actor = Actor::new(SlotId::new(1)?, seed);
        match self {
            Self::Offline(text) => {
                let text = text.trim_start();
                let text = text.strip_prefix('\u{feff}').unwrap_or(text).trim();
                import_pasted(&mut actor, text, mode, ColorChoice::One, str::to_owned)?;
            }
            Self::Manual { code, pose, shirt } => {
                if let Some(code) = code {
                    import_direct(&mut actor, code, mode, ImportChoice::Full, ColorChoice::One)?;
                }
                if let Some(n) = pose {
                    actor.character[PoseId] = n;
                }
                if let Some(n) = shirt {
                    actor.character[ShirtId] = n;
                }
            }
        }
        actor.state(&Context::new(seed), View::Editor)
    }
}

pub(crate) fn validate_reserve(s: &str, slot: usize) -> Result<(), Error> {
    let parts: Vec<_> = s.splitn(FIELD_COUNT + 1, '|').collect();
    arity("extraslotstring", Some(slot), parts.len(), FIELD_COUNT)?;
    for (i, &v) in parts.iter().enumerate() {
        strict_token(Format::Offline, "extraslotstring", slot, i, v)?;
    }
    Ok(())
}

const ROTATIONS: [usize; 28] = [
    86, 87, 89, 111, 116, 121, 126, 131, 136, 141, 146, 151, 156, 161, 166, 171, 176, 181, 186,
    191, 194, 197, 202, 214, 215, 256, 269, 270,
];
const A: [usize; 54] = [
    199, 224, 233, 236, 240, 241, 245, 246, 248, 251, 252, 254, 260, 261, 262, 263, 264, 265, 267,
    272, 276, 277, 279, 283, 285, 286, 287, 288, 291, 292, 293, 294, 296, 297, 309, 310, 312, 313,
    314, 315, 316, 317, 318, 319, 320, 322, 324, 325, 326, 327, 328, 329, 330, 331,
];
const B: [usize; 41] = [
    54, 61, 62, 65, 69, 82, 87, 101, 102, 103, 111, 114, 122, 127, 129, 131, 143, 148, 153, 155,
    161, 164, 167, 168, 176, 182, 185, 193, 194, 196, 203, 209, 210, 215, 217, 227, 238, 245, 252,
    266, 285,
];
fn in_set(c: Option<&str>, set: &[usize]) -> bool {
    c.and_then(|c| c.strip_prefix("0x"))
        .and_then(|c| PALETTE.binary_search(&c).ok())
        .is_some_and(|i| set.contains(&i))
}
pub(crate) fn legacy_sanitize(c: &mut RawCharacter) -> bool {
    use crate::{ColorField::*, NumberField::*};
    if !(1..=3).contains(&c[HeadOrderFrame]) {
        c[HeadOrderFrame] = 1;
    }
    if c[Effect2TintRgb].as_deref() == Some("undefined") {
        c[Effect2TintRgb] = Some("0x020202".into());
    }
    if ROTATIONS.iter().any(|i| c.numbers[i - 10] == 1) {
        c[Eye1Rotation] = 0;
    }
    let mut refresh = false;
    if in_set(c.colors[0].as_deref(), &A) {
        for f in [ShirtRgb1, JacketRgb1, NearPantsRgb1, FarPantsRgb1] {
            let t = c[f].as_deref();
            if t == Some("0x352E2B") || in_set(t, &A) || in_set(t, &B) {
                c[f] = Some("0x020202".into());
                refresh = true;
            }
        }
    }
    refresh
}
