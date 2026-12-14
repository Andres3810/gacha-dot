use crate::{
    json::{self, Kind, Value},
    ColorTransform, Error, Matrix, Result,
};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Debug, PartialEq)]
pub struct Placement {
    pub depth: u16,
    pub symbol_id: u16,
    pub name: Option<String>,
    pub matrix: Matrix,
    pub color: ColorTransform,
    pub clip_depth: Option<u16>,
    pub visible: Option<bool>,
    pub ratio: Option<u16>,
    pub is_image: bool,
}
#[derive(Clone, Debug, PartialEq, Default)]
pub struct Frame {
    pub labels: Vec<String>,
    pub placements: Vec<Placement>,
}
#[derive(Clone, Debug, PartialEq)]
pub struct Timeline {
    pub symbol_id: u16,
    pub class_name: Option<String>,
    pub frames: Vec<Frame>,
}
impl Timeline {
    pub(crate) fn clamp_frame(&self, requested: i64) -> u16 {
        requested.clamp(1, self.frames.len() as i64) as u16
    }
}
#[derive(Debug)]
pub struct LayerTree {
    pub(crate) root: u16,
    sha: String,
    pub(crate) timelines: BTreeMap<u16, Timeline>,
}

use chara_anim::json::{array, bool_value, number, text, uint, Checked, Issue};
trait ObjectFields {
    fn object<const N: usize>(&self, keys: [&str; N]) -> Checked<[&Value; N]>;
}
impl ObjectFields for Value {
    fn object<const N: usize>(&self, keys: [&str; N]) -> Checked<[&Value; N]> {
        let Kind::Object(map) = &self.kind else {
            return Err(self.issue("expected object"));
        };
        for key in keys {
            if !map.contains_key(key) {
                return Err(self.issue(format!("missing {key}")));
            }
        }
        if map.len() != N {
            let (key, value) = map
                .iter()
                .find(|(k, _)| !keys.contains(&k.as_str()))
                .unwrap();
            return Err(value.issue(format!("unknown field {key}")));
        }

        Ok(keys.map(|key| &map[key]))
    }
}

// Only resolve a source position on failure. Programmatically built trees have no source.
enum Site {
    Top(&'static str),
    Timeline(usize, &'static str),
    Label(usize, usize, usize),
    Placement(usize, usize, usize, &'static str),
}
impl Site {
    fn byte(self, doc: &Value) -> usize {
        fn field<'a>(doc: &'a Value, key: &str) -> &'a Value {
            let Kind::Object(map) = &doc.kind else {
                unreachable!()
            };
            &map[key]
        }
        fn item<'a>(doc: &'a Value, key: &str, i: usize) -> &'a Value {
            let Kind::Array(a) = &field(doc, key).kind else {
                unreachable!()
            };
            &a[i]
        }
        let timeline = |i| item(doc, "timelines", i);
        let frame = |i, j| item(timeline(i), "frames", j);
        match self {
            Self::Top(key) => field(doc, key),
            Self::Timeline(i, key) => field(timeline(i), key),
            Self::Label(i, j, k) => item(frame(i, j), "labels", k),
            Self::Placement(i, j, k, key) => field(item(frame(i, j), "placements", k), key),
        }
        .byte
    }
}
fn list<T>(v: &Value, f: fn(&Value) -> Checked<T>) -> Checked<Vec<T>> {
    array(v)?.iter().map(f).collect()
}
fn optional<T>(v: &Value, f: fn(&Value) -> Checked<T>) -> Checked<Option<T>> {
    if matches!(v.kind, Kind::Null) {
        Ok(None)
    } else {
        f(v).map(Some)
    }
}
fn id(v: &Value) -> Checked<u16> {
    let n = uint(v)?;
    if n == 0 {
        Err(v.issue("zero ID/depth/frame"))
    } else {
        Ok(n)
    }
}
fn rgba(v: &Value) -> Checked<[f64; 4]> {
    list(v, number)?
        .try_into()
        .map_err(|_| v.issue("expected four RGBA components"))
}
fn placement(v: &Value) -> Checked<Placement> {
    let [d, s, n, m, c, e, b, r, i] = v.object([
        "depth",
        "symbolId",
        "instanceName",
        "matrix",
        "colorTransform",
        "clipDepth",
        "visible",
        "ratio",
        "isImage",
    ])?;
    let [a, bm, cm, dm, x, y] = m.object(["a", "b", "c", "d", "tx", "ty"])?;
    let [mult, off] = c.object(["multipliers", "offsets"])?;
    Ok(Placement {
        depth: id(d)?,
        symbol_id: id(s)?,
        name: optional(n, text)?,
        matrix: Matrix {
            a: number(a)?,
            b: number(bm)?,
            c: number(cm)?,
            d: number(dm)?,
            tx: number(x)?,
            ty: number(y)?,
        },
        color: ColorTransform {
            multipliers: rgba(mult)?,
            offsets: rgba(off)?,
        },
        clip_depth: optional(e, id)?,
        visible: optional(b, bool_value)?,
        ratio: optional(r, uint)?,
        is_image: bool_value(i)?,
    })
}
fn timeline(v: &Value) -> Checked<Timeline> {
    let [s, c, f] = v.object(["symbolId", "className", "frames"])?;
    let symbol_id = id(s)?;
    let mut frames = Vec::new();
    for (index, v) in array(f)?.iter().enumerate() {
        let [n, l, p] = v.object(["number", "labels", "placements"])?;
        if usize::from(id(n)?) != index + 1 {
            return Err(n.issue(format!("symbol {symbol_id}: noncontiguous frame")));
        }
        frames.push(Frame {
            labels: list(l, text)?,
            placements: list(p, placement).map_err(|Issue(byte, msg)| {
                Issue(
                    byte,
                    format!("symbol {symbol_id}, frame {}: {msg}", index + 1),
                )
            })?,
        });
    }
    Ok(Timeline {
        symbol_id,
        class_name: optional(c, text)?,
        frames,
    })
}
impl LayerTree {
    pub fn read_bytes(input: &[u8]) -> Result<Self> {
        let text = std::str::from_utf8(input).map_err(|e| {
            let (line, col) = json::location(input, e.valid_up_to());
            Error(format!("{line}:{col}: {e}"))
        })?;
        Self::read(text)
    }
    pub fn read(input: &str) -> Result<Self> {
        let doc = json::parse(input)?;
        let decode = || {
            let [v, h, r, t] =
                doc.object(["schemaVersion", "swfSha256", "rootSymbolId", "timelines"])?;
            let version = uint(v)?;
            if version != 2 {
                return Err(v.issue(format!("unsupported schemaVersion {version}; expected 2")));
            }
            Self::build(text(h)?, id(r)?, list(t, timeline)?, |site| site.byte(&doc))
        };
        decode().map_err(|Issue(byte, msg)| {
            let (line, col) = json::location(input.as_bytes(), byte);
            Error(format!("{line}:{col}: {msg}"))
        })
    }
    pub fn root_symbol(&self) -> u16 {
        self.root
    }
    pub fn swf_sha256(&self) -> &str {
        &self.sha
    }
    pub fn timeline(&self, symbol: u16) -> Option<&Timeline> {
        self.timelines.get(&symbol)
    }
    pub fn timelines(&self) -> impl ExactSizeIterator<Item = &Timeline> {
        self.timelines.values()
    }
    pub fn new(sha: String, root: u16, definitions: Vec<Timeline>) -> Result<Self> {
        Self::build(sha, root, definitions, |_| 0).map_err(|Issue(_, msg)| Error(msg))
    }
    fn build(
        sha: String,
        root: u16,
        definitions: Vec<Timeline>,
        byte: impl Fn(Site) -> usize,
    ) -> Checked<Self> {
        if sha.len() != 64
            || !sha
                .bytes()
                .all(|b| b.is_ascii_digit() || matches!(b, b'a'..=b'f'))
        {
            return Err(Issue(
                byte(Site::Top("swfSha256")),
                "invalid swfSha256".into(),
            ));
        }
        let mut indices = BTreeMap::new();
        for (index, t) in definitions.iter().enumerate() {
            let s = t.symbol_id;
            let at = |key| byte(Site::Timeline(index, key));
            if indices.insert(s, index).is_some() {
                return Err(Issue(at("symbolId"), format!("duplicate timeline {s}")));
            }
            if s == 0
                || t.class_name.as_deref() == Some("")
                || t.frames.is_empty()
                || t.frames.len() > 65535
            {
                return Err(Issue(at("frames"), format!("invalid timeline {s}: expected a nonzero ID, valid class and 1..65535 frames")));
            }
            for (i, f) in t.frames.iter().enumerate() {
                let mut last = 0;
                let mut labels = BTreeSet::new();
                for (k, label) in f.labels.iter().enumerate() {
                    if label.is_empty() || !labels.insert(label) {
                        return Err(Issue(
                            byte(Site::Label(index, i, k)),
                            format!("empty or duplicate label at {s}:{}", i + 1),
                        ));
                    }
                }
                for (k, p) in f.placements.iter().enumerate() {
                    let m = p.matrix;
                    let issue = if p.depth <= last {
                        Some(("depth", "depths must increase"))
                    } else if p.symbol_id == 0 {
                        Some(("symbolId", "zero symbol ID"))
                    } else if p.name.as_deref() == Some("") {
                        Some(("instanceName", "empty instance name"))
                    } else if p.clip_depth.is_some_and(|e| e <= p.depth) {
                        Some(("clipDepth", "clipDepth must exceed depth"))
                    } else if ![m.a, m.b, m.c, m.d, m.tx, m.ty]
                        .into_iter()
                        .chain(p.color.multipliers)
                        .chain(p.color.offsets)
                        .all(f64::is_finite)
                    {
                        Some(("matrix", "non-finite matrix or color"))
                    } else {
                        None
                    };
                    if let Some((key, reason)) = issue {
                        return Err(Issue(
                            byte(Site::Placement(index, i, k, key)),
                            format!("symbol {s}, frame {}, depth {}: {reason}", i + 1, p.depth),
                        ));
                    }
                    last = p.depth;
                }
            }
        }
        if !indices.contains_key(&root) {
            return Err(Issue(
                byte(Site::Top("rootSymbolId")),
                "missing root timeline".into(),
            ));
        }
        // Iterative DFS reports the placement closing the cycle without recursion on external data.
        let edges = |i: usize| {
            definitions[i]
                .frames
                .iter()
                .enumerate()
                .flat_map(|(j, f)| f.placements.iter().enumerate().map(move |(k, p)| (j, k, p)))
        };
        let mut done = vec![false; definitions.len()];
        let mut active = vec![false; definitions.len()];
        for start in 0..definitions.len() {
            if done[start] {
                continue;
            }
            active[start] = true;
            let mut stack = vec![(start, edges(start))];
            while let Some((i, iter)) = stack.last_mut() {
                let Some((j, k, p)) = iter.next() else {
                    done[*i] = true;
                    active[*i] = false;
                    stack.pop();
                    continue;
                };
                let Some(&child) = indices.get(&p.symbol_id) else {
                    continue;
                };
                if p.is_image || active[child] {
                    let (key, reason) = if p.is_image {
                        ("isImage", "bitmap ID also has a timeline")
                    } else {
                        ("symbolId", "cycle in timeline definitions")
                    };
                    return Err(Issue(byte(Site::Placement(*i, j, k, key)), reason.into()));
                }
                if !done[child] {
                    active[child] = true;
                    stack.push((child, edges(child)));
                }
            }
        }
        Ok(Self {
            root,
            sha,
            timelines: definitions.into_iter().map(|t| (t.symbol_id, t)).collect(),
        })
    }
}
