use crate::{
    bindings::SELECTORS, CharacterPlan, ColorTransform, DrawCommand, DrawList, Matrix,
    PetAppearance,
};
use chara_core::{
    Character, ColorField, ModCatalog, ModCategory, ModEntry, ModImages, ModMode, NumberField,
};

/// Auto channels share a cropped canvas. Raw channels retain their original centers.
pub fn compose_mod_item(
    entry: &ModEntry,
    colors: [u32; 3],
    outline: bool,
    tint: ColorTransform,
) -> DrawList {
    let scale = entry.scale
        * entry.fit_size.map_or(1., |[w, h]| {
            let [x, y] = entry.category.fit_box();
            (f64::from(x) / f64::from(w)).min(f64::from(y) / f64::from(h))
        });
    let lift = match (entry.category, entry.fit_size) {
        (ModCategory::Hat, Some([_, h])) => f64::from(h) * scale * 0.25,
        _ => 0.,
    };
    let world = Matrix::local(
        entry.offset[0],
        entry.offset[1] - lift,
        if entry.flip_x { -scale } else { scale },
        scale,
        0.,
    );
    let mut commands = Vec::new();
    let mut emit = |key: &str, color| {
        commands.push(DrawCommand {
            mod_resource: Some(format!("{}/{key}", entry.reference)),
            symbol_id: 0,
            is_image: true,
            world,
            color,
            masks: vec![],
        })
    };
    match entry.images {
        ModImages::Image => emit("image", ColorTransform::IDENTITY),
        ModImages::Layers => {
            for (key, rgb) in ["base", "sub", "outline"].into_iter().zip(colors) {
                if key != "outline" || outline {
                    emit(key, tint.compose(ColorTransform::with_tint(rgb, 1.)));
                }
            }
        }
    }
    DrawList {
        commands,
        masks: vec![],
    }
}

pub(super) fn palette(c: &Character, base: ColorField) -> [u32; 3] {
    // Actor RGB2 carries the outline, RGB3 the secondary fill (hair uses c5).
    [0, 2, 1].map(|i| {
        u32::from_str_radix(&c[ColorField::ALL[base as usize + i]].as_str()[2..], 16)
            .expect("typed RGB")
    })
}

impl CharacterPlan {
    pub(super) fn apply_mods(
        &mut self,
        c: &Character,
        catalog: &ModCatalog,
        pet: Option<&PetAppearance>,
        eyes_closed: bool,
    ) {
        if catalog.is_empty() {
            return;
        }
        for &(route, f) in SELECTORS {
            let Some((cat, base)) = ModCategory::binding(f) else {
                continue;
            };
            let node = self.node(route);
            // Use the effective expression, not the stored eye when a preset substitutes it.
            let Some(entry) = node
                .frames
                .last()
                .and_then(|n| i32::try_from(*n).ok())
                .and_then(|n| catalog.get(cat, n))
            else {
                continue;
            };
            node.frames.clear();
            if cat == ModCategory::Eyes && eyes_closed {
                node.frames.push(if entry.mode == ModMode::Override {
                    i64::from(entry.target_id)
                } else {
                    1
                });
                continue;
            }
            node.replacement = Some(
                compose_mod_item(
                    entry,
                    palette(c, base),
                    c[NumberField::ShowOutlines] == 1,
                    ColorTransform::IDENTITY,
                )
                .commands,
            );
        }
        if let Some((p, entry)) =
            pet.and_then(|p| Some((p, catalog.get(ModCategory::Pet, i32::from(p.model))?)))
        {
            let node = self.node("pet");
            node.frames.clear();
            node.replacement = Some(
                compose_mod_item(
                    entry,
                    [p.colors[0], p.colors[1], p.colors[3]],
                    p.outline,
                    ColorTransform::IDENTITY,
                )
                .commands,
            );
        }
    }
}
