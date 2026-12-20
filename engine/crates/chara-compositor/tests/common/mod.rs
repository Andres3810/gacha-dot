#![allow(dead_code)]
use chara_compositor::*;
use std::collections::BTreeMap;

pub fn p(depth: u16, symbol: u16, name: &str) -> Placement {
    Placement {
        depth,
        symbol_id: symbol,
        name: (!name.is_empty()).then(|| name.to_owned()),
        matrix: Matrix::IDENTITY,
        color: ColorTransform::IDENTITY,
        visible: None,
        ratio: None,
        clip_depth: None,
        is_image: false,
    }
}
pub fn frame(placements: Vec<Placement>) -> Frame {
    Frame {
        labels: vec![],
        placements,
    }
}
pub fn tl(symbol_id: u16, frames: Vec<Frame>) -> Timeline {
    Timeline {
        symbol_id,
        class_name: None,
        frames,
    }
}
pub fn tree(ts: Vec<Timeline>) -> LayerTree {
    LayerTree::new("a".repeat(64), 1, ts).unwrap()
}
pub fn movie(ts: Vec<Timeline>, extra: History) -> Movie {
    let mut h = History::new();
    for t in &ts {
        h.insert(
            (t.symbol_id, 1),
            t.frames[0]
                .placements
                .iter()
                .cloned()
                .map(Event::Place)
                .collect(),
        );
    }
    h.extend(extra);
    Movie::new(tree(ts), h).unwrap()
}
pub fn ids(list: &DrawList) -> Vec<u16> {
    list.commands.iter().map(|d| d.symbol_id).collect()
}
pub fn tint(rgb: u32) -> ColorTransform {
    ColorTransform::tint(rgb, 20).unwrap()
}
pub fn dot(path: &str) -> Vec<&str> {
    if path.is_empty() {
        vec![]
    } else {
        path.split('.').collect()
    }
}
pub fn approx(a: f64, b: f64) {
    assert!((a - b).abs() < 1e-9, "{a} != {b}");
}

/// Hand-authored literal paths, no manifest. Each terminal sprite has a unique drawable square.
pub fn rig(routes: &[(&str, u16)], labels: &[(&str, u16, &str)]) -> Movie {
    let mut paths = BTreeMap::from([(String::new(), (1u16, 1u16))]);
    for &(route, n) in routes {
        let mut current = String::new();
        for k in dot(route) {
            if !current.is_empty() {
                current.push('.');
            }
            current.push_str(k);
            let id = paths.len() as u16 + 1;
            paths.entry(current.clone()).or_insert((id, 1));
        }
        paths.get_mut(&current).unwrap().1 = n;
    }
    let mut defs = vec![];
    for (route, &(id, n)) in &paths {
        let mut children = vec![];
        for (child, &(s, _)) in &paths {
            let (parent, name) = child.rsplit_once('.').unwrap_or(("", child));
            if parent == route && !name.is_empty() {
                children.push(p(children.len() as u16 + 1, s, name));
            }
        }
        if children.is_empty() {
            children.push(p(1, 5000 + id, ""));
        }
        let mut frames = vec![frame(children); usize::from(n)];
        for &(r, f, label) in labels {
            if r == route {
                frames[usize::from(f) - 1].labels.push(label.into());
            }
        }
        defs.push(tl(id, frames));
    }
    movie(defs, History::new())
}
