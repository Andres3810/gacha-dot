use super::{draw_reply, Result};
use chara_compositor::{compose_mod_item, ColorTransform, DrawListV1Parameters, Movie};
use chara_core::{CompatMode, ModCatalog, ModCategory, ModEntry, ModImages, ModMode, Rgb};
use godot::prelude::*;

fn text(v: Variant, max: usize) -> Result<String> {
    if v.get_type() != VariantType::STRING {
        return Err("expected String".into());
    }
    let s = v.try_to::<GString>()?;
    if s.len() > max {
        return Err("string exceeds mod field limit".into());
    }
    Ok(s.to_string())
}
fn bool_value(v: Variant) -> Result<bool> {
    if v.get_type() != VariantType::BOOL {
        return Err("expected bool".into());
    }
    Ok(v.try_to::<bool>()?)
}
fn int(v: Variant) -> Result<i32> {
    if v.get_type() != VariantType::INT {
        return Err("expected int".into());
    }
    Ok(v.try_to::<i64>()?.try_into()?)
}
fn number(v: Variant) -> Result<f64> {
    Ok(match v.get_type() {
        VariantType::INT => v.try_to::<i64>()? as f64,
        VariantType::FLOAT => v.try_to::<f64>()?,
        _ => return Err("expected number".into()),
    })
}
fn category(v: Variant) -> Result<ModCategory> {
    ModCategory::parse(&text(v, 32)?).ok_or_else(|| "unknown mod category".into())
}
fn get(d: &AnyDictionary, k: &str) -> Result<Variant> {
    d.get(k).ok_or_else(|| format!("missing {k}").into())
}
fn dictionary(v: Variant) -> Result<AnyDictionary> {
    if v.get_type() != VariantType::DICTIONARY {
        return Err("expected Dictionary".into());
    }
    Ok(v.try_to::<AnyDictionary>()?)
}
fn array(v: Variant) -> Result<AnyArray> {
    if v.get_type() != VariantType::ARRAY {
        return Err("expected Array".into());
    }
    Ok(v.try_to::<AnyArray>()?)
}
fn parse_entry(v: Variant) -> Result<ModEntry> {
    let d = dictionary(v)?;
    if d.len() != 9 + usize::from(d.contains_key("fit_size")) {
        return Err("unexpected normalized mod fields".into());
    }
    let get = |k| get(&d, k);
    let channels = array(get("channels")?)?;
    let images = match (bool_value(get("tintable")?)?, channels.len()) {
        (false, 1) if text(channels.at(0), 8)? == "image" => ModImages::Image,
        (true, 3)
            if text(channels.at(0), 8)? == "base"
                && text(channels.at(1), 8)? == "sub"
                && text(channels.at(2), 8)? == "outline" =>
        {
            ModImages::Layers
        }
        _ => return Err("invalid tintable/channels combination".into()),
    };
    let offset = array(get("offset")?)?;
    if offset.len() != 2 {
        return Err("offset requires [x,y]".into());
    }
    Ok(ModEntry {
        reference: text(get("ref")?, 129)?,
        category: category(get("category")?)?,
        mode: match text(get("mode")?, 8)?.as_str() {
            "override" => ModMode::Override,
            "add" => ModMode::Add,
            _ => return Err("unknown mod mode".into()),
        },
        target_id: int(get("target_id")?)?,
        images,
        offset: [number(offset.at(0))?, number(offset.at(1))?],
        scale: number(get("scale")?)?,
        fit_size: match d.get("fit_size") {
            Some(v) => {
                let s = v.try_to::<Vector2i>()?;
                if s == Vector2i::ZERO {
                    None
                } else {
                    Some([s.x.try_into()?, s.y.try_into()?])
                }
            }
            None => None,
        },
        flip_x: bool_value(get("flip_x")?)?,
    })
}

pub(super) fn parse(entries: Variant) -> Result<ModCatalog> {
    let rows = array(entries)?;
    if rows.len() > ModCatalog::LIMIT {
        return Err("too many mod entries".into());
    }
    let entries = rows
        .iter_shared()
        .map(parse_entry)
        .collect::<Result<Vec<_>>>()?;
    Ok(ModCatalog::new(entries)?)
}
pub(super) fn range(catalog: &ModCatalog, name: Variant) -> Result<VarDictionary> {
    let category = category(name)?;
    let (min, max) = catalog.effective_range(category);
    Ok(vdict! {"min" => min,"max" => max,"vanilla_max" => category.vanilla_range().1})
}
pub(super) fn item(
    catalog: &ModCatalog,
    movie: Option<&Movie>,
    name: Variant,
    model: Variant,
    record: Variant,
) -> Result<VarDictionary> {
    let entry = catalog
        .get(category(name)?, int(model)?)
        .ok_or("no active mod for this item")?;
    let d = dictionary(record)?;
    if d.len() != 6 {
        return Err("expected six mod appearance fields".into());
    }
    let rgb = |key| -> Result<u32> {
        let value = Rgb::parse(&text(get(&d, key)?, 8)?)?;
        Ok(u32::from_str_radix(&value.as_str()[2..], 16)?)
    };
    let list = compose_mod_item(
        entry,
        [rgb("base")?, rgb("sub")?, rgb("outline")?],
        bool_value(get(&d, "show_outline")?)?,
        ColorTransform::tint(rgb("tint_rgb")?, int(get(&d, "tint_step")?)?)?,
    );
    let hash = movie.map_or(
        "0000000000000000000000000000000000000000000000000000000000000000",
        |m| m.tree().swf_sha256(),
    );
    draw_reply(list.encode_v1(
        hash,
        DrawListV1Parameters {
            mode: CompatMode::Strict,
            code_applied: false,
            pose: 0,
            shirt: 0,
        },
        [],
    )?)
}
