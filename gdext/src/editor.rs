use super::{draw_reply, optional, read_file, reply, Result};
use chara_compositor::{
    animation::{evaluate_at, AnimationClip, EvaluatedAnimPose, Part, MAX_CLIP_BYTES},
    AnimGeometry, AnimRect, EditorTimelines, LayerTree, Matrix, PetAppearance, Registrations,
    TimelineRole,
};
use chara_core::{
    AnimationReceivers, BlinkSeed, ColorChoice, EditorReserve, EditorSession, Field, FieldValue,
    ImportChoice, Rgb, TextField, EDITOR_SLOTS, FIELD_COUNT, PALETTE, RESERVE_COUNT, UI_PALETTE,
};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct CharaEditorSession {
    editor: EditorSession,
    trees: EditorTimelines,
    receivers: Option<AnimationReceivers>,
    clip: Option<AnimationClip>,
    geometry: AnimGeometry,
    playback: Option<(LayoutKey, Registrations)>,
    layout_version: i64,
}

#[derive(PartialEq)]
struct LayoutKey {
    slot: usize,
    frames: [Option<u16>; 5],
    visibility: Vec<(Part, bool)>,
}
impl LayoutKey {
    fn new(slot: usize, p: &EvaluatedAnimPose) -> Self {
        Self {
            slot,
            frames: [
                p.base_pose,
                p.eyes_frame,
                p.mouth_frame,
                p.hand_left_frame,
                p.hand_right_frame,
            ],
            visibility: p
                .parts
                .iter()
                .filter_map(|(k, d)| d.visible.map(|v| (*k, v)))
                .collect(),
        }
    }
}
fn transform(m: Matrix) -> Transform2D {
    Transform2D::from_cols(
        Vector2::new(m.a as f32, m.b as f32),
        Vector2::new(m.c as f32, m.d as f32),
        Vector2::new(m.tx as f32, m.ty as f32),
    )
}

fn response(f: impl FnOnce() -> Result<VarDictionary>) -> VarDictionary {
    let result = f();
    if let Err(e) = &result {
        if let Some(e) = e.downcast_ref::<chara_core::Error>() {
            return vdict! {"ok" => false, "error" => e.to_string(), "key" => e.key.as_str(),
            "slot" => &optional(e.slot.map(|s| s as i64 - 1)), "index" => &optional(e.index.map(|i| i as i64))};
        }
    }
    reply(result)
}

fn string(v: &Variant) -> Result<GString> {
    if v.get_type() != VariantType::STRING {
        return Err("expected String".into());
    }
    Ok(v.try_to::<GString>()?)
}
fn integer(v: &Variant) -> Result<i64> {
    if v.get_type() != VariantType::INT {
        return Err("expected int".into());
    }
    Ok(v.try_to::<i64>()?)
}
fn slot(v: &Variant) -> Result<usize> {
    usize::try_from(integer(v)?)
        .ok()
        .filter(|i| *i < EDITOR_SLOTS)
        .ok_or_else(|| "expected slot in 0..9".into())
}
fn parse_clip(json: &Variant) -> Result<AnimationClip> {
    let s = string(json)?;
    if s.len() > MAX_CLIP_BYTES {
        return Err("clip exceeds 1 MiB".into());
    }
    Ok(AnimationClip::parse(&s.to_string())?)
}
fn seconds(v: &Variant) -> Result<f64> {
    let n = match v.get_type() {
        VariantType::INT => integer(v)? as f64,
        VariantType::FLOAT => v.try_to::<f64>()?,
        _ => return Err("expected seconds as int or float".into()),
    };
    if !n.is_finite() {
        return Err("expected finite seconds".into());
    }
    Ok(n)
}
fn reserve_index(v: &Variant) -> Result<usize> {
    usize::try_from(integer(v)?)
        .ok()
        .filter(|i| *i < RESERVE_COUNT)
        .ok_or_else(|| "expected reserve in 0..89".into())
}
fn reserve_summary(i: usize, r: &EditorReserve) -> VarDictionary {
    vdict! {"reserve" => i as i64, "label" => r.label(), "displayName" => r.display_name(), "iconId" => r.icon_id()}
}
fn field(v: &Variant) -> Result<Field> {
    match v.get_type() {
        VariantType::STRING => Field::from_name(&string(v)?.to_string()),
        VariantType::INT => usize::try_from(integer(v)?)
            .ok()
            .and_then(Field::from_index),
        _ => return Err("expected canonical field name or index".into()),
    }
    .ok_or_else(|| "unknown field name or index".into())
}

fn import_options(mask: &Variant, colors: &Variant) -> Result<(ImportChoice, ColorChoice)> {
    let choice = match string(mask)?.to_string().as_str() {
        "full" => ImportChoice::Full,
        "clothes" => ImportChoice::Clothes,
        "hair" => ImportChoice::Hair,
        "colors" => ImportChoice::Colors,
        _ => return Err("unknown import mask".into()),
    };
    let colors = match integer(colors)? {
        1 => ColorChoice::One,
        2 => ColorChoice::Two,
        3 => ColorChoice::Three,
        _ => return Err("expected color choice in 1..3".into()),
    };
    Ok((choice, colors))
}

fn pet_appearance(record: &VarDictionary) -> Result<PetAppearance> {
    let get = |key: &str| record.get(key).ok_or_else(|| format!("missing pet {key}"));
    let color = |key: &str| -> Result<u32> {
        let rgb = Rgb::parse(&string(&get(key)?)?.to_string())?;
        Ok(u32::from_str_radix(&rgb.as_str()[2..], 16)?)
    };
    let mut colors = [0; 4];
    for (i, value) in colors.iter_mut().enumerate() {
        *value = color(&format!("color{}", i + 1))?;
    }
    let outline = get("outline")?;
    if outline.get_type() != VariantType::BOOL {
        return Err("expected pet outline bool".into());
    }
    Ok(PetAppearance {
        model: integer(&get("model")?)?.try_into()?,
        colors,
        outline: outline.try_to::<bool>()?,
        tint_step: integer(&get("tint_step")?)?.try_into()?,
        tint_rgb: color("tint_rgb")?,
    })
}
fn edit(key: &Variant, v: &Variant) -> Result<(Field, FieldValue)> {
    let f = field(key)?;
    let value = match f {
        Field::Number(_) => FieldValue::Integer(integer(v)?.try_into()?),
        Field::Color(_) => FieldValue::Rgb(Rgb::parse(&string(v)?.to_string())?),
        Field::Text(_) => FieldValue::Text(string(v)?.to_string()),
    };
    Ok((f, value))
}
fn variant(value: FieldValue) -> Variant {
    match value {
        FieldValue::Text(s) => s.to_variant(),
        FieldValue::Integer(n) => n.to_variant(),
        FieldValue::Rgb(rgb) => rgb.as_str().to_variant(),
    }
}

#[godot_api]
impl CharaEditorSession {
    #[func]
    fn set_mod_catalog(&mut self, entries: Variant) -> VarDictionary {
        response(|| {
            self.editor
                .set_mod_catalog(super::mod_catalog::parse(entries)?);
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_effective_range(&self, category: Variant) -> VarDictionary {
        response(|| super::mod_catalog::range(self.editor.mod_catalog(), category))
    }
    #[func]
    fn load_timelines(&mut self, role: Variant, path: Variant) -> VarDictionary {
        response(|| {
            let role = match string(&role)?.to_string().as_str() {
                "actor" => TimelineRole::Actor,
                "backdrop" => TimelineRole::Backdrop,
                "base" => TimelineRole::Base,
                "foreground" => TimelineRole::Foreground,
                _ => return Err("unknown timeline role".into()),
            };
            let path = string(&path)?;
            let tree =
                LayerTree::read_bytes(&read_file(&path)?).map_err(|e| format!("{path}:{e}"))?;
            self.trees.load(role, tree)?;
            if role == TimelineRole::Actor {
                self.geometry = AnimGeometry::default();
                self.receivers = None;
                self.editor.restart_animation();
            }
            Ok(VarDictionary::new())
        })
    }

    #[func]
    fn set_compat_mode(&mut self, mode: Variant) -> VarDictionary {
        response(|| {
            self.editor.mode = string(&mode)?.to_string().parse()?;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_active_slot(&self) -> i64 {
        self.editor.active_slot() as i64
    }
    #[func]
    fn set_active_slot(&mut self, index: Variant) -> VarDictionary {
        response(|| {
            self.editor.set_active_slot(slot(&index)?)?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_slot_summary(&self, index: Variant) -> VarDictionary {
        response(|| {
            let i = slot(&index)?;
            Ok(
                vdict! {"slot" => i as i64, "active" => self.editor.active_slot() == i,
                "displayName" => &variant(self.editor.get_field(i,Field::Text(TextField::DisplayName))?),
                "code_applied" => self.editor.code_applied(i)?},
            )
        })
    }
    #[func]
    fn get_reserve_summaries(&self) -> VarDictionary {
        let summaries: Array<VarDictionary> = self
            .editor
            .reserves()
            .iter()
            .enumerate()
            .map(|(i, r)| reserve_summary(i, r))
            .collect();
        vdict! {"ok" => true, "summaries" => &summaries}
    }
    #[func]
    fn get_reserve_summary(&self, index: Variant) -> VarDictionary {
        response(|| {
            let i = reserve_index(&index)?;
            Ok(reserve_summary(i, self.editor.reserve(i)?))
        })
    }
    #[func]
    fn get_reserve_code(&self, index: Variant) -> VarDictionary {
        response(|| Ok(vdict! {"code" => self.editor.reserve_code(reserve_index(&index)?)?}))
    }
    #[func]
    fn get_reserve_fields(&self, index: Variant) -> VarDictionary {
        response(|| {
            let c = self.editor.reserve(reserve_index(&index)?)?.fields();
            let mut fields = VarDictionary::new();
            for f in Field::catalog() {
                match f {
                    Field::Text(t) => {
                        fields.set(f.name(), c[t].as_deref().ok_or("missing reserve text")?)
                    }
                    Field::Number(n) => fields.set(f.name(), c[n]),
                    Field::Color(rgb) => {
                        fields.set(f.name(), c[rgb].as_deref().ok_or("missing reserve RGB")?)
                    }
                }
            }
            Ok(vdict! {"fields" => &fields})
        })
    }
    #[func]
    fn swap_reserve(&mut self, active: Variant, reserve: Variant) -> VarDictionary {
        response(|| {
            let i = slot(&active)?;
            self.editor.swap_reserve(i, reserve_index(&reserve)?)?;
            if self.editor.active_slot() == i {
                self.receivers = None;
            }
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn copy_reserve(
        &mut self,
        active: Variant,
        reserve: Variant,
        scope: Variant,
        color_policy: Variant,
    ) -> VarDictionary {
        response(|| {
            let i = slot(&active)?;
            let (choice, colors) = import_options(&scope, &color_policy)?;
            self.editor
                .copy_reserve(i, reserve_index(&reserve)?, choice, colors)?;
            if self.editor.active_slot() == i {
                self.receivers = None;
            }
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn copy_slot(&mut self, source: Variant, destination: Variant) -> VarDictionary {
        response(|| {
            self.editor.copy_slot(slot(&source)?, slot(&destination)?)?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn reset_slot(&mut self, index: Variant) -> VarDictionary {
        response(|| {
            self.editor.reset_slot(slot(&index)?)?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_field(&self, index: Variant, key: Variant) -> VarDictionary {
        response(|| {
            Ok(vdict! {"value" => &variant(self.editor.get_field(slot(&index)?,field(&key)?)?)})
        })
    }
    #[func]
    fn set_field(&mut self, index: Variant, key: Variant, value: Variant) -> VarDictionary {
        response(|| {
            let i = slot(&index)?;
            let (f, v) = edit(&key, &value)?;
            self.editor.set_field(i, f, v)?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn set_fields(&mut self, index: Variant, fields: Variant) -> VarDictionary {
        response(|| {
            let i = slot(&index)?;
            if fields.get_type() != VariantType::DICTIONARY {
                return Err("expected field Dictionary".into());
            }
            let d = fields.try_to::<AnyDictionary>()?;
            if d.len() > FIELD_COUNT {
                return Err("too many editor fields".into());
            }
            // Only scalar keys and scalar values. Never stringify or descend into a container.
            let edits = d
                .iter_shared()
                .map(|(k, v)| edit(&k, &v))
                .collect::<Result<Vec<_>>>()?;
            self.editor.set_fields(i, edits)?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_adjustment(&self, index: Variant, key: Variant) -> VarDictionary {
        response(|| {
            let Field::Number(f) = field(&key)? else {
                return Err("expected adjustment field".into());
            };
            let a = self.editor.adjustment(slot(&index)?, f)?;
            Ok(
                vdict! {"value" => Vector2i::new(a.value, i32::from(a.flips)), "percent" => &optional(chara_compositor::adjust_percent(f,a.value).map(i64::from))},
            )
        })
    }
    #[func]
    fn set_adjustments(&mut self, index: Variant, edits: Variant) -> VarDictionary {
        response(|| {
            let d = edits.try_to::<AnyDictionary>()?;
            if d.len() > FIELD_COUNT {
                return Err("too many adjustments".into());
            }
            let mut rows = Vec::with_capacity(d.len());
            for (k, v) in d.iter_shared() {
                let Field::Number(f) = field(&k)? else {
                    return Err("expected adjustment field".into());
                };
                let v = v.try_to::<Vector2i>()?;
                rows.push((
                    f,
                    chara_core::Adjustment {
                        value: v.x,
                        flips: v.y.try_into()?,
                    },
                ));
            }
            self.editor.set_adjustments(slot(&index)?, &rows)?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_all_fields(&self, index: Variant) -> VarDictionary {
        response(|| {
            let i = slot(&index)?;
            let mut fields = VarDictionary::new();
            for f in Field::catalog() {
                fields.set(f.name(), &variant(self.editor.get_field(i, f)?));
            }
            let mut adjust = VarDictionary::new();
            for (key, a) in self.editor.iter_adjustments(i)? {
                adjust.set(key as i64, Vector2i::new(a.value, i32::from(a.flips)));
            }
            Ok(vdict! {"fields" => &fields,"adjust" => &adjust})
        })
    }
    #[func]
    fn get_field_catalog(&self) -> Array<VarDictionary> {
        let mut catalog = Array::new();
        for f in Field::catalog() {
            let kind = match f {
                Field::Text(_) => "text",
                Field::Number(_) => "int",
                Field::Color(_) => "rgb",
            };
            let (min, max) = self.editor.mod_catalog().field_bounds(f);
            catalog.push(&vdict! {"index" => f.index() as i64,"name" => f.name(),"original" => f.original(),"type" => kind,"min" => &optional(min),"max" => &optional(max)});
        }
        catalog
    }
    #[func]
    fn get_ui_palette(&self) -> VarDictionary {
        let ui: PackedStringArray = UI_PALETTE.iter().map(|s| GString::from(*s)).collect();
        let offline: PackedStringArray = PALETTE.iter().map(|s| GString::from(*s)).collect();
        vdict! {"ui" => &ui,"offline" => &offline}
    }
    #[func]
    fn export_offline_code(&self, index: Variant) -> VarDictionary {
        response(|| Ok(vdict! {"code" => self.editor.export_offline_code(slot(&index)?)?}))
    }
    #[func]
    fn import_offline_code(
        &mut self,
        index: Variant,
        code: Variant,
        mask: Variant,
        colors: Variant,
    ) -> VarDictionary {
        response(|| {
            let (choice, colors) = import_options(&mask, &colors)?;
            self.editor.import_offline_code(
                slot(&index)?,
                &string(&code)?.to_string(),
                choice,
                colors,
            )?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn apply_club_preset(
        &mut self,
        index: Variant,
        code: Variant,
        mask: Variant,
        colors: Variant,
    ) -> VarDictionary {
        response(|| {
            let (choice, colors) = import_options(&mask, &colors)?;
            self.editor.apply_club_preset(
                slot(&index)?,
                &string(&code)?.to_string(),
                choice,
                colors,
            )?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_scene_state(&self) -> VarDictionary {
        let scene = self.editor.scene();
        vdict! {"background" => scene.background,"base_frame" => &optional(scene.base_frame()),"foreground" => scene.foreground,"mode" => self.editor.mode.as_str()}
    }
    #[func]
    fn set_background(&mut self, frame: Variant) -> VarDictionary {
        response(|| {
            self.editor.set_background(integer(&frame)?.try_into()?)?;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn set_foreground(&mut self, frame: Variant) -> VarDictionary {
        response(|| {
            self.editor.set_foreground(integer(&frame)?.try_into()?)?;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn export_save_payload(&self) -> VarDictionary {
        response(|| Ok(vdict! {"payload" => self.editor.export_save_payload()?}))
    }
    #[func]
    fn import_save_payload(&mut self, payload: Variant) -> VarDictionary {
        response(|| {
            self.editor
                .import_save_payload(&string(&payload)?.to_string())?;
            self.receivers = None;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn advance_animation_ticks(&mut self, ticks: Variant) -> VarDictionary {
        response(|| {
            let n = u16::try_from(integer(&ticks)?).map_err(|_| "expected ticks in 0..65535")?;
            if n == 0 || self.editor.animation_paused() {
                return Ok(vdict! {"changed" => false});
            }
            let targets = match &mut self.receivers {
                Some(targets) => targets,
                empty => empty.insert(self.trees.animation_receivers(&self.editor)?),
            };
            Ok(vdict! {"changed" => self.editor.advance_animation_ticks(n, targets)})
        })
    }
    #[func]
    fn set_animation_paused(&mut self, paused: Variant) -> VarDictionary {
        response(|| {
            if paused.get_type() != VariantType::BOOL {
                return Err("expected bool".into());
            }
            self.editor.set_animation_paused(paused.try_to::<bool>()?);
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn is_animation_paused(&self) -> bool {
        self.editor.animation_paused()
    }
    #[func]
    fn reset_animation(&mut self, seed: Variant) -> VarDictionary {
        response(|| {
            self.editor
                .reset_animation(BlinkSeed::new(integer(&seed)?.try_into()?)?);
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn compose_character(&self, index: Variant) -> VarDictionary {
        response(|| draw_reply(self.trees.compose_character(&self.editor, slot(&index)?)?))
    }
    #[func]
    fn validate_animation_json(&self, json_text: Variant) -> VarDictionary {
        response(|| {
            parse_clip(&json_text)?;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn load_animation_json(&mut self, json_text: Variant) -> VarDictionary {
        response(|| {
            self.clip = Some(parse_clip(&json_text)?);
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn clear_animation(&mut self) -> VarDictionary {
        self.clip = None;
        self.playback = None;
        vdict! {"ok"=>true}
    }
    #[func]
    fn compose_animated_actor(&self, slot_index: Variant, t_sec: Variant) -> VarDictionary {
        response(|| {
            draw_reply(self.trees.compose_animated_actor(
                &self.editor,
                slot(&slot_index)?,
                self.clip.as_ref(),
                seconds(&t_sec)?,
            )?)
        })
    }
    #[func]
    fn sample_animator(
        &mut self,
        slot_index: Variant,
        t_sec: Variant,
        layout_version: Variant,
    ) -> VarDictionary {
        response(|| {
            let slot = slot(&slot_index)?;
            let t = seconds(&t_sec)?;
            let version = integer(&layout_version)?;
            let clip = self.clip.as_ref().ok_or("no clip loaded")?;
            let pose = evaluate_at(clip, t)?;
            let key = LayoutKey::new(slot, &pose);
            let mut result = VarDictionary::new();
            if version == 0
                || version != self.layout_version
                || self.playback.as_ref().is_none_or(|(old, _)| old != &key)
            {
                let layout = self.trees.anim_layout(&self.editor, slot, &pose)?;
                result = draw_reply(layout.json)?;
                let names = |parts: Vec<Part>| {
                    parts
                        .into_iter()
                        .map(|p| GString::from(p.name()))
                        .collect::<PackedStringArray>()
                };
                result.set("owners", &names(layout.owners));
                result.set(
                    "mask_owners",
                    &layout
                        .mask_owners
                        .into_iter()
                        .map(names)
                        .collect::<Array<PackedStringArray>>(),
                );
                self.playback = Some((key, layout.registrations));
                self.layout_version += 1;
            }
            let reg = &self.playback.as_ref().unwrap().1;
            let joints = reg.sample(&pose);
            let mut warps = VarDictionary::new();
            let mut alphas = VarDictionary::new();
            let mut rest = VarDictionary::new();
            for (&p, &m) in &reg.0 {
                warps.set(p.name(), transform(joints[&p].warp));
                alphas.set(p.name(), joints[&p].opacity());
                if result.contains_key("draw_list") {
                    rest.set(p.name(), transform(m));
                }
            }
            for r in &clip.regions {
                let joint = reg.region(r, joints[&r.parent], &pose);
                warps.set(r.id.as_str(), transform(joint.warp));
                alphas.set(r.id.as_str(), joint.opacity());
            }
            result.set("rest", &rest);
            result.set("warps", &warps);
            result.set("alphas", &alphas);
            result.set("version", self.layout_version);
            Ok(result)
        })
    }
    #[func]
    fn set_anim_geometry(&mut self, rects: Variant) -> VarDictionary {
        response(|| {
            let rows = rects.try_to::<AnyDictionary>()?;
            if rows.len() > 131072 {
                return Err("too many geometry entries".into());
            }
            let mut g = AnimGeometry::default();
            for (k, v) in rows.iter_shared() {
                if v.get_type() != VariantType::RECT2 {
                    return Err("expected local Rect2".into());
                }
                let r = v.try_to::<Rect2>()?;
                let b = AnimRect::from_xywh(
                    r.position.x.into(),
                    r.position.y.into(),
                    r.size.x.into(),
                    r.size.y.into(),
                )?;
                if k.get_type() == VariantType::INT {
                    let id = u16::try_from(integer(&k)?)?;
                    if id == 0 {
                        return Err("expected positive symbol id".into());
                    }
                    g.leaves.insert(id, b);
                } else {
                    let s = string(&k)?;
                    if s.len() > 140 {
                        return Err("invalid geometry resource key".into());
                    }
                    let s = s.to_string();
                    if !s.split_once('/').is_some_and(|(r, c)| {
                        r.contains(':') && matches!(c, "image" | "base" | "sub" | "outline")
                    }) {
                        return Err("expected mod resource key".into());
                    }
                    g.mods.insert(s, b);
                }
            }
            self.geometry = g;
            Ok(VarDictionary::new())
        })
    }
    #[func]
    fn get_anim_part_anchors(&self, slot_index: Variant, t_sec: Variant) -> VarDictionary {
        response(|| {
            let mut parts = VarDictionary::new();
            for a in self.trees.anim_part_anchors(
                &self.editor,
                slot(&slot_index)?,
                self.clip.as_ref(),
                seconds(&t_sec)?,
                &self.geometry,
            )? {
                let [x, y] = a.pivot;
                let [x0, y0] = a.bounds.min;
                let [x1, y1] = a.bounds.max;
                parts.set(
                    a.region_id.as_deref().unwrap_or(a.part.name()),
                    &vdict! {"pivot"=>&varray![x,y],"box"=>&varray![x0,y0,x1,y1],"local_to_plane"=>transform(a.local_to_plane)},
                );
            }
            Ok(vdict! {"anchors"=>&parts})
        })
    }
    #[func]
    fn compose_preview(&self, index: Variant, record: Variant, standing: bool) -> VarDictionary {
        response(|| {
            let pet = if record.is_nil() {
                None
            } else {
                if record.get_type() != VariantType::DICTIONARY {
                    return Err("expected pet Dictionary".into());
                }
                Some(pet_appearance(&record.try_to::<VarDictionary>()?)?)
            };
            draw_reply(self.trees.compose_preview(
                &self.editor,
                slot(&index)?,
                pet.as_ref(),
                standing,
            )?)
        })
    }
    #[func]
    fn compose_slot_bar(&self, engine: Variant) -> VarDictionary {
        response(|| {
            let engine = engine
                .try_to::<Gd<super::CharaEngine>>()
                .map_err(|_| "expected CharaEngine")?;
            let engine = engine.bind();
            let tree = engine.movie.as_ref().ok_or("timelines not loaded")?.tree();
            draw_reply(chara_compositor::compose_slot_bar(tree, &self.editor)?)
        })
    }
    #[func]
    fn compose_background(&self) -> VarDictionary {
        response(|| draw_reply(self.trees.compose_background(&self.editor)?))
    }
    #[func]
    fn compose_foreground(&self) -> VarDictionary {
        response(|| draw_reply(self.trees.compose_foreground(&self.editor)?))
    }
}
