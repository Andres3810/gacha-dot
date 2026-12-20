use crate::{
    codec::{arity, int32, integer, legacy_sanitize, numeric, safe_text, validate_reserve},
    *,
};
use std::collections::BTreeMap;

pub const SAVE_NAME: &str = "gachaclub_save";
pub const RESERVE_COUNT: usize = 90;
#[derive(Clone, Debug, PartialEq)]
pub enum DataValue {
    Null,
    Number(f64),
    Text(String),
}
pub type SaveData = BTreeMap<String, DataValue>;
pub fn save_gate_is_open(data: &SaveData) -> bool {
    match data.get("firsttime") {
        Some(DataValue::Number(n)) => *n == 2.,
        Some(DataValue::Text(s)) => numeric(s) == 2.,
        _ => false,
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Reload {
    Normal,
    Special,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LoadStatus {
    Initialized,
    Loaded,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EditorEvent {
    CloseUi,
    CloseCustomizer,
    Studio,
    StudioAndSave,
    EnterHome,
    LeaveHome,
    Pause,
    Resume,
    Back,
    MenuKey,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Reserve {
    pub label: Option<String>,
    pub code: Option<String>,
}
#[derive(Clone, Debug)]
pub struct ReserveTemplate(String);
impl ReserveTemplate {
    pub fn new(code: &str) -> Result<Self, Error> {
        validate_reserve(code, 1)?;
        Ok(Self(
            code.split_once('|')
                .expect("validated template")
                .1
                .to_owned(),
        ))
    }
    fn at(&self, n: usize) -> Reserve {
        let label = format!("Default{n}");
        Reserve {
            code: Some(format!("{label}|{}", self.0)),
            label: Some(label),
        }
    }
}

/// Untyped columns of other subsystems are supplied by the caller, never invented by the core.
#[derive(Clone, Debug)]
pub struct Layouts {
    main: Vec<String>,
    scene: Vec<String>,
    snapshots: [Option<String>; 15],
    backgrounds: [i32; 15],
}
fn columns(key: &str, s: &str, n: usize, mode: CompatMode) -> Result<Vec<String>, Error> {
    let values: Vec<_> = s.split('|').map(str::to_owned).collect();
    if mode == CompatMode::Strict {
        arity(key, None, values.len(), n)?;
    }
    Ok(values)
}
impl Layouts {
    pub fn new(
        main: &str,
        scene: &str,
        snapshots: [String; 15],
        backgrounds: [i32; 15],
    ) -> Result<Self, Error> {
        for (i, s) in snapshots.iter().enumerate() {
            arity("extrascenestring", Some(i + 1), s.split('|').count(), 1163)?;
            if s.contains('¦') {
                return Err(Error::new(
                    "extrascenestring",
                    None,
                    Some(i),
                    "unescaped scene delimiter",
                ));
            }
        }
        Ok(Self {
            main: columns("mainstring", main, 475, CompatMode::Strict)?,
            scene: columns("scenestring", scene, 403, CompatMode::Strict)?,
            snapshots: snapshots.map(Some),
            backgrounds,
        })
    }
}
#[derive(Clone, Debug)]
pub struct InitialState {
    pub layout: Layouts,
    pub reserve_template: ReserveTemplate,
    pub editor_blink: BlinkSeed,
    pub studio_blinks: [BlinkSeed; 10],
}
#[derive(Clone, Debug)]
pub struct Game {
    actors: Vec<Actor>,
    pub context: Context,
    pub reserves: [Reserve; RESERVE_COUNT],
    layout: Layouts,
    pub first_time: i32,
    pub selection: i32,
}
impl InitialState {
    pub fn game(&self) -> Game {
        Game {
            actors: self
                .studio_blinks
                .iter()
                .enumerate()
                .map(|(i, &seed)| Actor::new(SlotId::new(i as i32 + 1).unwrap(), seed))
                .collect(),
            context: Context::new(self.editor_blink),
            reserves: std::array::from_fn(|i| self.reserve_template.at(i + 1)),
            layout: self.layout.clone(),
            first_time: 1,
            selection: 1,
        }
    }
    /// Legacy exposes earlier assignments on failure; strict commits only after full validation.
    pub fn load_into(
        &self,
        game: &mut Game,
        data: &SaveData,
        mode: CompatMode,
        reload: Reload,
    ) -> Result<LoadStatus, Error> {
        if mode == CompatMode::Strict {
            let mut stage = self.game();
            let status = stage.read(data, mode, reload)?;
            *game = stage;
            Ok(status)
        } else {
            *game = self.game();
            game.read(data, mode, reload)
        }
    }
}
fn value(
    data: &SaveData,
    key: &str,
    mode: CompatMode,
    slot: Option<usize>,
) -> Result<String, Error> {
    match data.get(key) {
        Some(DataValue::Text(s)) => Ok(s.clone()),
        Some(DataValue::Number(n)) if mode == CompatMode::Legacy => Ok(n.to_string()),
        _ => Err(Error::new(
            key,
            slot,
            None,
            "missing, null or non-string key",
        )),
    }
}
fn coord(
    s: Option<&str>,
    key: &str,
    slot: usize,
    i: usize,
    mode: CompatMode,
) -> Result<f64, Error> {
    let n = numeric(s.unwrap_or(""));
    if mode == CompatMode::Strict {
        return integer(key, Some(slot), i, s, mode).map(f64::from);
    }
    Ok(f64::from(int32(n)))
}
const SCENE_FIELDS: [NumberField; 6] = [
    NumberField::PoseId,
    NumberField::HeadOrientationFrame,
    NumberField::NearHandId,
    NumberField::FarHandId,
    NumberField::FigureRotation,
    NumberField::ShadowId,
];
fn read_scene(
    actors: &mut [Actor],
    v: &[String],
    snapshot: bool,
    mode: CompatMode,
) -> Result<(), Error> {
    let key = if snapshot {
        "extrascenestring"
    } else {
        "scenestring"
    };
    let get = |i| v.get(i).map(String::as_str);
    for (j, a) in actors.iter_mut().enumerate() {
        let num = |i| integer(key, Some(j + 1), i, get(i), mode);
        a.studio.actor_presence = num(23 + j)?;
        a.studio.studio_facing = num(33 + j)?;
        if mode == CompatMode::Strict {
            safe_text(
                key,
                Some(j + 1),
                43 + j,
                get(43 + j)
                    .ok_or_else(|| Error::new(key, Some(j + 1), Some(43 + j), "missing chat"))?,
            )?;
        }
        a.studio.chat_text = get(43 + j).map(str::to_owned);
        a.studio.studio_zoom_step = num(53 + j)?;
        a.studio.scene_x = coord(get(63 + j), key, j + 1, 63 + j, mode)?;
        a.studio.scene_y = coord(get(73 + j), key, j + 1, 73 + j, mode)?;
        if snapshot {
            for (k, &f) in SCENE_FIELDS.iter().enumerate() {
                a.character[f] = num(1063 + k * 10 + j)?;
            }
        }
    }
    Ok(())
}
fn overlay_scene(
    actors: &[Actor],
    v: &[String],
    snapshot: bool,
    mode: CompatMode,
) -> Result<String, Error> {
    let (key, n) = if snapshot {
        ("extrascenestring", 1163)
    } else {
        ("scenestring", 403)
    };
    let mut v = output_columns(v, n, key)?;
    for (j, a) in actors.iter().enumerate() {
        let s = &a.studio;
        let chat = s.chat_text.as_deref();
        if mode == CompatMode::Strict {
            safe_text(
                key,
                Some(j + 1),
                43 + j,
                chat.ok_or_else(|| Error::new(key, Some(j + 1), Some(43 + j), "missing chat"))?,
            )?;
            for (i, c) in [(63 + j, s.scene_x), (73 + j, s.scene_y)] {
                if c != f64::from(int32(c)) {
                    return Err(Error::new(
                        key,
                        Some(j + 1),
                        Some(i),
                        "coordinate not losslessly reloadable as int32",
                    ));
                }
            }
        }
        v[23 + j] = s.actor_presence.to_string();
        v[33 + j] = s.studio_facing.to_string();
        v[43 + j] = chat.unwrap_or("undefined").into();
        v[53 + j] = s.studio_zoom_step.to_string();
        v[63 + j] = s.scene_x.to_string();
        v[73 + j] = s.scene_y.to_string();
        if snapshot {
            for (k, &f) in SCENE_FIELDS.iter().enumerate() {
                v[1063 + k * 10 + j] = a.character[f].to_string();
            }
        }
    }
    Ok(v.join("|"))
}
fn output_columns(v: &[String], n: usize, key: &str) -> Result<Vec<String>, Error> {
    // Unknown missing non-actor fields have no documented defaults or coercion.
    v.get(..n).map(<[String]>::to_vec).ok_or_else(|| {
        Error::new(
            key,
            None,
            Some(v.len()),
            "missing opaque columns for serialization",
        )
    })
}

impl Game {
    pub fn actor(&self, slot: SlotId) -> &Actor {
        &self.actors[slot.get() - 1]
    }
    pub fn actor_mut(&mut self, slot: SlotId) -> &mut Actor {
        &mut self.actors[slot.get() - 1]
    }
    fn active(&self) -> Result<usize, Error> {
        SlotId::new(self.selection)
            .map(|s| s.get() - 1)
            .map_err(|_| Error::new("mainstring", None, Some(9), "invalid active slot"))
    }
    pub fn active_parts(&mut self) -> Result<(&mut Context, &mut Actor), Error> {
        let i = self.active()?;
        Ok((&mut self.context, &mut self.actors[i]))
    }
    fn read(
        &mut self,
        data: &SaveData,
        mode: CompatMode,
        reload: Reload,
    ) -> Result<LoadStatus, Error> {
        if !save_gate_is_open(data) {
            return Ok(LoadStatus::Initialized);
        }
        let key = "mainstring";
        self.layout.main = columns(key, &value(data, key, mode, None)?, 475, mode)?;
        for (i, n) in [(0, &mut self.first_time), (9, &mut self.selection)] {
            *n = integer(
                key,
                None,
                i,
                self.layout.main.get(i).map(String::as_str),
                mode,
            )?;
        }
        if mode == CompatMode::Strict {
            self.active()?;
        }
        let key = "scenestring";
        self.layout.scene = columns(key, &value(data, key, mode, None)?, 403, mode)?;
        read_scene(&mut self.actors, &self.layout.scene, false, mode)?;
        for a in &mut self.actors {
            let s = a.slot().get();
            let key = format!("charstring{s}");
            decode_local_slot(a, &value(data, &key, mode, Some(s))?, mode)?;
        }
        if reload == Reload::Normal {
            for (key, sep) in [("extranamestring", '|'), ("extraslotstring", '¦')] {
                let raw = value(data, key, mode, None)?;
                let v: Vec<_> = raw.split(sep).collect();
                if mode == CompatMode::Strict {
                    arity(key, None, v.len(), 90)?;
                }
                for j in 0..90 {
                    let dest = match (mode, j) {
                        (CompatMode::Legacy, 5) => 6,
                        (CompatMode::Legacy, 59..=68) => j + 10,
                        _ => j,
                    };
                    let t = v.get(j).copied();
                    if key == "extranamestring" {
                        if mode == CompatMode::Strict {
                            safe_text(key, Some(j + 1), j, t.unwrap())?;
                        }
                        self.reserves[dest].label = t.map(str::to_owned);
                    } else {
                        if mode == CompatMode::Strict {
                            validate_reserve(t.unwrap(), j + 1)?;
                        }
                        self.reserves[dest].code = t.map(str::to_owned);
                    }
                }
            }
            let key = "extrascenestring";
            let raw = value(data, key, mode, None)?;
            let v: Vec<_> = raw.split('¦').collect();
            if mode == CompatMode::Strict {
                arity(key, None, v.len(), 30)?;
            }
            for j in 0..15 {
                let t = v.get(j).copied();
                if mode == CompatMode::Strict {
                    arity(key, Some(j + 1), t.unwrap().split('|').count(), 1163)?;
                }
                self.layout.snapshots[j] = t.map(str::to_owned);
                self.layout.backgrounds[j] =
                    integer(key, None, 15 + j, v.get(15 + j).copied(), mode)?;
            }
        }
        Ok(LoadStatus::Loaded)
    }
    pub fn save_into(&self, data: &mut SaveData, mode: CompatMode) -> Result<(), Error> {
        self.context.allow_output(mode, "gachaclub_save", None)?;
        if mode == CompatMode::Strict {
            self.active()?;
        }
        let mut changes = SaveData::new();
        changes.insert("firsttime".into(), DataValue::Number(2.));
        let mut put = |key: &str, s: String| {
            changes.insert(key.into(), DataValue::Text(s));
        };
        let mut main = output_columns(&self.layout.main, 475, "mainstring")?;
        main[0] = self.first_time.to_string();
        main[9] = self.selection.to_string();
        put("mainstring", main.join("|"));
        put(
            "scenestring",
            overlay_scene(&self.actors, &self.layout.scene, false, mode)?,
        );
        for a in &self.actors {
            put(
                &format!("charstring{}", a.slot().get()),
                encode_local_slot(a, &self.context, mode)?,
            );
        }
        let mut names = Vec::new();
        let mut codes = Vec::new();
        for (j, r) in self.reserves.iter().enumerate() {
            if mode == CompatMode::Strict {
                safe_text(
                    "extranamestring",
                    Some(j + 1),
                    j,
                    r.label.as_deref().ok_or_else(|| {
                        Error::new("extranamestring", Some(j + 1), Some(j), "undefined label")
                    })?,
                )?;
                validate_reserve(
                    r.code.as_deref().ok_or_else(|| {
                        Error::new("extraslotstring", Some(j + 1), Some(j), "undefined code")
                    })?,
                    j + 1,
                )?;
            }
            names.push(r.label.as_deref().unwrap_or("undefined"));
            codes.push(r.code.as_deref().unwrap_or("undefined"));
        }
        put("extranamestring", names.join("|"));
        put("extraslotstring", codes.join("¦"));
        let mut scenes = Vec::new();
        for (j, s) in self.layout.snapshots.iter().enumerate() {
            let s = s.as_deref().unwrap_or("undefined");
            if mode == CompatMode::Strict {
                arity("extrascenestring", Some(j + 1), s.split('|').count(), 1163)?;
                if s.contains('¦') {
                    return Err(Error::new(
                        "extrascenestring",
                        Some(j + 1),
                        None,
                        "unescaped scene delimiter",
                    ));
                }
            }
            scenes.push(s.to_owned());
        }
        scenes.extend(self.layout.backgrounds.map(|n| n.to_string()));
        put("extrascenestring", scenes.join("¦"));
        data.extend(changes);
        Ok(())
    }
    fn scene_index(n: usize) -> Result<usize, Error> {
        if (1..=15).contains(&n) {
            Ok(n - 1)
        } else {
            Err(Error::new(
                "extrascenestring",
                Some(n),
                None,
                "scene outside 1..15",
            ))
        }
    }
    fn snapshot(&self, j: usize, mode: CompatMode) -> Result<Vec<String>, Error> {
        columns(
            "extrascenestring",
            self.layout.snapshots[j].as_deref().ok_or_else(|| {
                Error::new("extrascenestring", Some(j + 1), None, "undefined snapshot")
            })?,
            1163,
            mode,
        )
    }
    pub fn capture_scene(&mut self, n: usize, mode: CompatMode) -> Result<(), Error> {
        self.context.allow_output(mode, "extrascenestring", None)?;
        let j = Self::scene_index(n)?;
        self.layout.snapshots[j] = Some(overlay_scene(
            &self.actors,
            &self.snapshot(j, mode)?,
            true,
            mode,
        )?);
        Ok(())
    }
    pub fn apply_scene(&mut self, n: usize, mode: CompatMode) -> Result<(), Error> {
        let j = Self::scene_index(n)?;
        let v = self.snapshot(j, mode)?;
        if mode == CompatMode::Strict {
            let mut stage = self.actors.clone();
            read_scene(&mut stage, &v, true, mode)?;
            self.actors = stage;
        } else {
            read_scene(&mut self.actors, &v, true, mode)?;
        }
        Ok(())
    }
    /// Explicit editor boundary, separate from decoding. Strict reports rather than repairing.
    pub fn sanitize_active(&mut self, mode: CompatMode) -> Result<bool, Error> {
        let i = self.active()?;
        let a = &mut self.actors[i];
        self.context.allow_output(mode, "character", Some(i + 1))?;
        if mode == CompatMode::Legacy {
            return Ok(legacy_sanitize(&mut a.character));
        }
        a.character.checked(a.slot())?;
        if !(1..=3).contains(&a.character[NumberField::HeadOrderFrame]) {
            return Err(Error::new(
                "character",
                Some(i + 1),
                Some(20),
                "not an ordinary head order",
            ));
        }
        Ok(false)
    }
    pub fn select(&mut self, slot: SlotId, mode: CompatMode) -> Result<(), Error> {
        let old = self.selection;
        self.selection = slot.get() as i32;
        if let Err(e) = self.sanitize_active(mode) {
            self.selection = old;
            return Err(e);
        }
        Ok(())
    }
    /// Only effects on the phase-one model; there is no compositor, audio or filesystem here.
    pub fn editor_event(
        &mut self,
        event: EditorEvent,
        data: &mut SaveData,
        mode: CompatMode,
    ) -> Result<(), Error> {
        use EditorEvent::*;
        match event {
            CloseUi => self.context.close_ui(),
            CloseCustomizer | Studio | StudioAndSave => {
                self.sanitize_active(mode)?;
                if event == CloseCustomizer {
                    self.context.close_ui();
                }
                if event != Studio {
                    self.save_into(data, mode)?;
                }
            }
            EnterHome => {
                if mode == CompatMode::Legacy {
                    self.context.editor.body_map.mode = MapMode::Normal;
                }
                self.sanitize_active(mode)?;
                self.context.editor.body_map = BodyMap::default();
                self.context.editor.editor_zoom = Zoom::One;
            }
            LeaveHome | Pause | Resume | Back | MenuKey => (),
        }
        Ok(())
    }
    pub fn use_reserve(
        &mut self,
        n: usize,
        exchange: bool,
        choice: ImportChoice,
        colors: ColorChoice,
        mode: CompatMode,
    ) -> Result<(), Error> {
        let i = self.active()?;
        let j = n
            .checked_sub(1)
            .filter(|&j| j < 90)
            .ok_or_else(|| Error::new("extraslotstring", Some(n), None, "reserve outside 1..90"))?;
        let code = self.reserves[j].code.clone().ok_or_else(|| {
            Error::new("extraslotstring", Some(n), None, "undefined reserve code")
        })?;
        let outgoing = if exchange {
            Some(Reserve {
                label: self.actors[i].character[TextField::DisplayName].clone(),
                code: Some(export_offline(&self.actors[i], &self.context, mode)?),
            })
        } else {
            None
        };
        if mode == CompatMode::Strict {
            validate_reserve(&code, n)?;
        }
        if let Some(r) = outgoing {
            self.reserves[j] = r;
        }
        import_direct(&mut self.actors[i], &code, mode, choice, colors)
    }
}
