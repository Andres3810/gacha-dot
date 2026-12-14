use crate::{draw::draw_layers, ColorTransform, DrawList, LayerTree, Matrix, Timeline};
use std::{collections::BTreeMap, fmt};

#[derive(Debug, PartialEq)]
pub struct ClipSnapshot {
    pub draw_list: DrawList,
    pub warnings: Vec<String>,
}

#[derive(Debug, PartialEq, Eq)]
pub enum ClipError {
    UnknownSymbol(u16),
    NotSprite(u16),
    DuplicateOverride(Vec<u16>),
}

impl fmt::Display for ClipError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::UnknownSymbol(id) => write!(f, "unknown root symbol {id}"),
            Self::NotSprite(id) => write!(f, "root symbol {id} is a drawable, not a timeline"),
            Self::DuplicateOverride(path) => {
                write!(f, "duplicate frame override at depths {path:?}")
            }
        }
    }
}

impl std::error::Error for ClipError {}

/// Draw a stopped snapshot in the root sprite's own coordinates. Children default to frame 1.
/// Each override addresses one visible nested sprite (including mask sprites) by its exact
/// sequence of placement depths from this root. Duplicate paths are errors. Unmatched paths
/// (including the empty root path, leaves and hidden sprites) warn in lexicographic order
/// after any clamp warnings in traversal order. No events or previous frames are evaluated.
pub fn compose_clip(
    tree: &LayerTree,
    root_sprite_id: u16,
    root_frame: i64,
    overrides: &[(&[u16], i64)],
) -> Result<ClipSnapshot, ClipError> {
    compose_colored_clip(tree, root_sprite_id, root_frame, overrides, &[])
}

pub(super) fn compose_colored_clip(
    tree: &LayerTree,
    root_sprite_id: u16,
    root_frame: i64,
    overrides: &[(&[u16], i64)],
    root_child_colors: &[(&str, ColorTransform)],
) -> Result<ClipSnapshot, ClipError> {
    compose_scoped_clip(tree, root_sprite_id, root_frame, overrides, |p, parent| {
        if parent.is_empty() {
            if let Some((_, color)) = root_child_colors
                .iter()
                .find(|(name, _)| Some(*name) == p.name.as_deref())
            {
                return *color;
            }
        }
        p.color
    })
}

pub(super) fn compose_scoped_clip(
    tree: &LayerTree,
    root_sprite_id: u16,
    root_frame: i64,
    overrides: &[(&[u16], i64)],
    color: impl Fn(&crate::Placement, &[u16]) -> ColorTransform,
) -> Result<ClipSnapshot, ClipError> {
    let root = tree.timeline(root_sprite_id).ok_or_else(|| {
        // v2 lists timelines, not a separate dictionary of leaf definitions.
        if tree
            .timelines()
            .flat_map(|t| &t.frames)
            .flat_map(|f| &f.placements)
            .any(|p| p.symbol_id == root_sprite_id)
        {
            ClipError::NotSprite(root_sprite_id)
        } else {
            ClipError::UnknownSymbol(root_sprite_id)
        }
    })?;
    let mut pending = BTreeMap::new();
    for &(path, requested) in overrides {
        if pending.insert(path, requested).is_some() {
            return Err(ClipError::DuplicateOverride(path.to_vec()));
        }
    }

    let mut warnings = Vec::new();
    let mut select = |timeline: &Timeline, path: &[u16], requested| {
        let frame = timeline.clamp_frame(requested);
        if i64::from(frame) != requested {
            warnings.push(format!(
                "frame clamped: depths {path:?} (ID {}): {requested} -> {frame}",
                timeline.symbol_id
            ));
        }
        usize::from(frame) - 1
    };
    let index = select(root, &[], root_frame);
    let draw_list = draw_layers(
        root.frames[index].placements.iter(),
        Matrix::IDENTITY,
        ColorTransform::IDENTITY,
        |p, parent| (p, p.visible != Some(false), p.matrix, color(p, parent)),
        |p, path| {
            let t = tree.timeline(p.symbol_id)?;
            let index = pending
                .remove(path)
                .map_or(0, |requested| select(t, path, requested));
            Some(t.frames[index].placements.iter())
        },
        |_, _| None,
        |_, cmd| cmd,
    );
    for (path, requested) in pending {
        warnings.push(format!(
            "unmatched frame override: depths {path:?}, requested {requested}"
        ));
    }
    Ok(ClipSnapshot {
        draw_list,
        warnings,
    })
}
