use crate::{invalid, ColorTransform, Error, LayerTree, Matrix, Placement, Result};
use std::collections::BTreeMap;

#[derive(Clone, Default, Debug)]
pub struct Changes {
    pub visible: Option<bool>,
    pub matrix: Option<Matrix>,
    pub color: Option<ColorTransform>,
    pub ratio: Option<u16>,
    pub name: Option<String>,
    pub clip_depth: Option<u16>,
    pub has_image: bool,
}
impl Changes {
    pub(crate) fn apply(&self, p: &mut Placement) {
        if let Some(v) = self.visible {
            p.visible = Some(v);
        }
        if let Some(v) = self.matrix {
            p.matrix = v;
        }
        if let Some(v) = self.color {
            p.color = v;
        }
        if let Some(v) = self.ratio {
            p.ratio = Some(v);
        }
        if let Some(v) = &self.name {
            p.name = Some(v.clone());
        }
        if let Some(v) = self.clip_depth {
            p.clip_depth = Some(v);
        }
        p.is_image |= self.has_image;
    }
}
#[derive(Clone, Debug)]
pub enum Event {
    Place(Placement),
    Replace(Placement),
    Move(u16, Changes),
    Remove(u16),
}
/// Complete authored history. An omitted frame has no events, not unknown events.
pub type History = BTreeMap<(u16, u16), Vec<Event>>;
pub struct Movie {
    pub(crate) tree: LayerTree,
    pub(crate) history: Option<History>,
}
impl Movie {
    pub fn new(tree: LayerTree, history: History) -> Result<Self> {
        for &(s, n) in history.keys() {
            if n == 0
                || tree
                    .timeline(s)
                    .is_none_or(|t| usize::from(n) > t.frames.len())
            {
                return invalid(format!("history for unknown frame {s}:{n}"));
            }
        }
        for (&s, t) in &tree.timelines {
            let mut live = BTreeMap::new();
            for (i, f) in t.frames.iter().enumerate() {
                let n = (i + 1) as u16;
                for event in history.get(&(s, n)).into_iter().flatten() {
                    let (d, valid) = match event {
                        Event::Place(p) => (p.depth, live.insert(p.depth, p.clone()).is_none()),
                        Event::Replace(p) => (p.depth, live.insert(p.depth, p.clone()).is_some()),
                        Event::Move(d, changes) => {
                            let p = live
                                .get_mut(d)
                                .ok_or_else(|| Error(format!("{s}:{n} Move at empty depth {d}")))?;
                            changes.apply(p);
                            (*d, true)
                        }
                        Event::Remove(d) => (*d, live.remove(d).is_some()),
                    };
                    if !valid {
                        return invalid(format!("{s}:{n} invalid event at depth {d}"));
                    }
                }
                if !live.values().eq(&f.placements) {
                    return invalid(format!("{s}:{n} history does not produce v2 snapshot"));
                }
            }
        }
        Ok(Self {
            tree,
            history: Some(history),
        })
    }
    /// Static preview only: select authored snapshots, without claiming any placement events.
    pub fn from_snapshots(tree: LayerTree) -> Self {
        Self {
            tree,
            history: None,
        }
    }
    pub fn tree(&self) -> &LayerTree {
        &self.tree
    }
}
