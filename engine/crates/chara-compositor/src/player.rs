use crate::{
    character_plan::NodePlan, invalid, Changes, CharacterPlan, ColorTransform, Error, Event,
    Matrix, Movie, Placement, Result,
};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Debug)]
pub struct Instance {
    pub(crate) replacement: Option<Vec<crate::DrawCommand>>,
    id: u64,
    pub(crate) authored: Placement,
    frame: u16,
    pub(crate) playing: bool,
    pub matrix: Matrix,
    pub color: ColorTransform,
    pub visible: bool,
    children: BTreeMap<u16, Instance>,
    members: BTreeMap<String, Option<u16>>,
}
impl Instance {
    pub fn id(&self) -> u64 {
        self.id
    }
    pub fn symbol(&self) -> u16 {
        self.authored.symbol_id
    }
    pub fn depth(&self) -> u16 {
        self.authored.depth
    }
    pub fn ratio(&self) -> Option<u16> {
        self.authored.ratio
    }
    pub fn name(&self) -> Option<&str> {
        self.authored.name.as_deref()
    }
    pub fn frame(&self) -> u16 {
        self.frame
    }
    pub fn is_playing(&self) -> bool {
        self.playing
    }
    pub fn children(&self) -> impl ExactSizeIterator<Item = &Self> {
        self.children.values()
    }
    pub fn by_name(&self, name: &str) -> Option<&Self> {
        self.children().find(|c| c.name() == Some(name))
    }
    pub fn by_name_mut(&mut self, name: &str) -> Option<&mut Self> {
        self.children.values_mut().find(|c| c.name() == Some(name))
    }
    fn member_depth(&self, name: &str) -> Result<Option<u16>> {
        match self.members.get(name) {
            Some(None) => invalid(format!("unverified member {name} on instance {}", self.id)),
            other => Ok(other.copied().flatten()),
        }
    }
    pub fn member(&self, name: &str) -> Result<Option<&Self>> {
        Ok(self.member_depth(name)?.and_then(|d| self.children.get(&d)))
    }
    fn unbind(&mut self, depth: u16, name: Option<&str>) {
        if let Some(k) = name {
            if self.by_name(k).is_none() {
                self.members.remove(k);
            } else if self.members.get(k) == Some(&Some(depth)) {
                self.members.insert(k.into(), None);
            }
        }
    }
    fn remove(&mut self, d: u16) {
        if let Some(old) = self.children.remove(&d) {
            self.unbind(d, old.name());
        }
    }
    fn rebind_births(&mut self, depths: BTreeSet<u16>) {
        for d in depths {
            if let Some(k) = self.children.get(&d).and_then(Self::name) {
                self.members.insert(k.into(), Some(d));
            }
        }
    }
}

pub struct Player<'a> {
    pub(crate) movie: &'a Movie,
    root: Instance,
    next_id: u64,
    warnings: BTreeSet<String>,
}
impl<'a> Player<'a> {
    pub fn new(movie: &'a Movie) -> Result<Self> {
        let mut next_id = 1;
        let root = spawn(
            movie,
            &mut next_id,
            Placement {
                depth: 0,
                symbol_id: movie.tree.root,
                name: None,
                matrix: Matrix::IDENTITY,
                color: ColorTransform::IDENTITY,
                clip_depth: None,
                visible: None,
                ratio: None,
                is_image: false,
            },
            0,
        )?;
        Ok(Self {
            movie,
            root,
            next_id,
            warnings: BTreeSet::new(),
        })
    }
    pub fn root(&self) -> &Instance {
        &self.root
    }
    pub fn warnings(&self) -> impl Iterator<Item = &str> {
        self.warnings.iter().map(String::as_str)
    }
    /// Resolve direct members on the selected parent frame before descending. Drawing still
    /// follows authored depth, independently of this property-write traversal.
    pub fn apply_plan(&mut self, plan: &CharacterPlan) -> Result<()> {
        self.warnings.extend(plan.warnings.iter().cloned());
        Evaluation {
            movie: self.movie,
            next: &mut self.next_id,
            warnings: &mut self.warnings,
            head: None,
        }
        .visit(&mut self.root, &plan.root, "")
    }
}

struct Evaluation<'a> {
    movie: &'a Movie,
    next: &'a mut u64,
    warnings: &'a mut BTreeSet<String>,
    head: Option<(f64, f64)>,
}
impl Evaluation<'_> {
    fn visit(&mut self, node: &mut Instance, plan: &NodePlan, route: &str) -> Result<()> {
        let snapshot = self.movie.history.is_none();
        node.replacement.clone_from(&plan.replacement);
        for &k in &plan.frames {
            if node.frame == 0 && snapshot {
                self.warnings.insert(format!(
                    "frame requested on drawable: {route} (ID {})",
                    node.symbol()
                ));
                break;
            }
            navigate(self.movie, self.next, node, k, route, self.warnings)?;
            node.playing = false;
        }
        if let Some(color) = plan.color {
            node.color = color;
        }
        if let Some(on) = plan.visible {
            node.visible = on;
        }
        if let Some(reason) = plan.transform.apply(&mut node.matrix) {
            self.warnings
                .insert(format!("NO VERIFICADO N3: {route}: {reason}"));
        }
        if plan.record_head {
            self.head = Some((node.matrix.tx, node.matrix.ty));
        }
        if let (Some((dx, dy)), Some((hx, hy))) = (plan.head_offset, self.head) {
            node.matrix.tx = hx + dx;
            node.matrix.ty = hy + dy;
        }
        if node.replacement.is_some() {
            return Ok(());
        }
        // BTree order visits char.char.head before the dependent chatx and emote siblings.
        for (key, child_plan) in &plan.children {
            let path = if route.is_empty() {
                key.clone()
            } else {
                format!("{route}.{key}")
            };
            match node.members.get(key) {
                Some(Some(d)) => {
                    self.visit(node.children.get_mut(d).unwrap(), child_plan, &path)?
                }
                Some(None) => {
                    if snapshot {
                        self.warnings
                            .insert(format!("ambiguous snapshot member: {path}"));
                    }
                    self.warnings.insert(format!(
                        "NO VERIFICADO N1/V1: {path} on {} frame {}; neither sibling overridden",
                        node.symbol(),
                        node.frame
                    ));
                }
                None if snapshot => {
                    self.warnings.insert(format!("missing path: {path}"));
                }
                None => (),
            }
        }
        Ok(())
    }
}
impl Player<'_> {
    pub fn find(&self, path: &[&str]) -> Result<Option<&Instance>> {
        let mut node = &self.root;
        for &key in path {
            let Some(c) = node.member(key)? else {
                return Ok(None);
            };
            node = c;
        }
        Ok(Some(node))
    }
    pub fn at(&self, path: &[&str]) -> Result<&Instance> {
        self.find(path)?
            .ok_or_else(|| Error(format!("missing member path {path:?}")))
    }
    pub fn at_mut(&mut self, path: &[&str]) -> Result<&mut Instance> {
        resolve_mut(&mut self.root, path)
    }
    pub fn goto(&mut self, path: &[&str], requested: i64) -> Result<()> {
        let node = resolve_mut(&mut self.root, path)?;
        navigate(
            self.movie,
            &mut self.next_id,
            node,
            requested,
            &path.join("."),
            &mut self.warnings,
        )?;
        node.playing = false;
        Ok(())
    }
    pub fn play_label(&mut self, path: &[&str], label: &str) -> Result<()> {
        let node = resolve_mut(&mut self.root, path)?;
        let t = self
            .movie
            .tree
            .timeline(node.symbol())
            .ok_or_else(|| Error("label requested on drawable leaf".into()))?;
        let mut matches = t
            .frames
            .iter()
            .enumerate()
            .filter(|(_, f)| f.labels.iter().any(|s| s == label));
        let (i, _) = matches.next().ok_or_else(|| {
            Error(format!(
                "NO VERIFICADO N4: unknown label {label} on {}",
                node.symbol()
            ))
        })?;
        if matches.next().is_some() {
            return invalid(format!("ambiguous label {label}"));
        }
        navigate(
            self.movie,
            &mut self.next_id,
            node,
            (i + 1) as i64,
            &path.join("."),
            &mut self.warnings,
        )?;
        self.warnings.insert("NO VERIFICADO N4: label playback does not establish first-draw or concurrent tick timing".into());
        node.playing = true;
        Ok(())
    }
}
fn resolve_mut<'a>(root: &'a mut Instance, path: &[&str]) -> Result<&'a mut Instance> {
    let mut node = root;
    for &key in path {
        let d = node
            .member_depth(key)?
            .ok_or_else(|| Error(format!("missing member {key} in {path:?}")))?;
        node = node.children.get_mut(&d).unwrap();
    }
    Ok(node)
}

fn spawn(movie: &Movie, next: &mut u64, p: Placement, level: usize) -> Result<Instance> {
    if level > 128 {
        return invalid("mock instance nesting exceeds 128 levels");
    }
    let mut n = Instance {
        replacement: None,
        id: *next,
        frame: 0,
        playing: false,
        matrix: p.matrix,
        color: p.color,
        visible: p.visible.unwrap_or(true),
        authored: p,
        children: BTreeMap::new(),
        members: BTreeMap::new(),
    };
    *next += 1;
    if let Some(t) = movie.tree.timeline(n.symbol()) {
        n.frame = 1;
        populate(movie, next, &mut n, &t.frames[0].placements, level + 1)?;
    }
    Ok(n)
}
fn populate(
    movie: &Movie,
    next: &mut u64,
    n: &mut Instance,
    placements: &[Placement],
    level: usize,
) -> Result<()> {
    n.children.clear();
    n.members.clear();
    for p in placements {
        n.children
            .insert(p.depth, spawn(movie, next, p.clone(), level)?);
        if let Some(name) = &p.name {
            let member = if movie.history.is_none() && n.members.contains_key(name) {
                None
            } else {
                Some(p.depth)
            };
            n.members.insert(name.clone(), member);
        }
    }
    Ok(())
}
fn navigate(
    movie: &Movie,
    next: &mut u64,
    n: &mut Instance,
    request: i64,
    route: &str,
    warnings: &mut BTreeSet<String>,
) -> Result<()> {
    let s = n.symbol();
    let t = movie
        .tree
        .timeline(s)
        .ok_or_else(|| Error(format!("goto on drawable {s}")))?;
    let target = t.clamp_frame(request);
    let Some(history) = &movie.history else {
        let old = n.frame;
        if target != n.frame {
            populate(
                movie,
                next,
                n,
                &t.frames[usize::from(target) - 1].placements,
                1,
            )?;
            n.frame = target;
        }
        if request != i64::from(target) {
            warnings.insert(format!(
                "frame clamped: {route} (ID {s}): {request} -> {target}"
            ));
        }
        if target != old || request != i64::from(target) {
            warnings.insert(format!("NO VERIFICADO N2: {route} (ID {s}), requested {request} from {old}; snapshot cannot establish child identity"));
        }
        return Ok(());
    };
    if target < n.frame {
        let dest = &t.frames[usize::from(target) - 1];
        let mut retained = BTreeMap::new();
        let mut arrivals = BTreeSet::new();
        for p in &dest.placements {
            let d = p.depth;
            let child = match n.children.remove(&d) {
                Some(old) if old.ratio() == p.ratio => old,
                _ => {
                    arrivals.insert(d);
                    spawn(movie, next, p.clone(), 1)?
                }
            };
            retained.insert(d, child);
        }
        n.members.retain(|name, d| {
            d.is_some_and(|d| {
                !arrivals.contains(&d) && retained.get(&d).and_then(Instance::name) == Some(name)
            })
        });
        n.children = retained;
        // On an unmeasured rewind with duplicate names, never guess a new direct receiver.
        let mut counts = BTreeMap::new();
        for name in n.children.values().filter_map(Instance::name) {
            *counts.entry(name).or_insert(0usize) += 1;
        }
        for child in n.children.values() {
            if let Some(name) = child.name() {
                if !n.members.contains_key(name) || arrivals.contains(&child.depth()) {
                    let unique = counts[name] == 1;
                    n.members
                        .insert(name.into(), unique.then_some(child.depth()));
                }
            }
        }
        n.frame = target;
    } else {
        while n.frame < target {
            let f = n.frame + 1;
            if let Some(events) = history.get(&(s, f)) {
                advance(
                    movie,
                    next,
                    n,
                    events,
                    &t.frames[usize::from(f) - 1].placements,
                )?;
            }
            n.frame = f;
        }
    }
    Ok(())
}
fn advance(
    movie: &Movie,
    next: &mut u64,
    n: &mut Instance,
    events: &[Event],
    snapshot: &[Placement],
) -> Result<()> {
    let mut births = BTreeSet::new();
    let mut renamed = BTreeSet::new();
    for e in events {
        match e {
            Event::Place(p) | Event::Replace(p) => {
                n.remove(p.depth);
                births.insert(p.depth);
            }
            Event::Remove(d) => {
                n.remove(*d);
                births.remove(d);
                renamed.remove(d);
            }
            Event::Move(d, delta) => {
                if births.contains(d) {
                    continue;
                }
                let child = n
                    .children
                    .get_mut(d)
                    .ok_or_else(|| Error(format!("no live child at depth {d}")))?;
                if delta.ratio.is_some() && delta.ratio != child.ratio() {
                    n.remove(*d);
                    births.insert(*d);
                    continue;
                }
                let old = child.authored.name.clone();
                apply_move(child, delta);
                if child.authored.name != old {
                    n.unbind(*d, old.as_deref());
                    renamed.insert(*d);
                }
            }
        }
    }
    // Transient occupants removed before ShowFrame never enter the drawn display list.
    for &d in &births {
        let i = snapshot
            .binary_search_by_key(&d, |p| p.depth)
            .map_err(|_| Error(format!("birth missing at depth {d}")))?;
        n.children
            .insert(d, spawn(movie, next, snapshot[i].clone(), 1)?);
    }
    births.extend(renamed);
    n.rebind_births(births);
    Ok(())
}
fn apply_move(child: &mut Instance, d: &Changes) {
    d.apply(&mut child.authored);
    if let Some(v) = d.visible {
        child.visible = v;
    }
    if let Some(v) = d.matrix {
        child.matrix = v;
    }
    if let Some(v) = d.color {
        child.color = v;
    }
}
