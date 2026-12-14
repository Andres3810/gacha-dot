use crate::{ColorTransform, Matrix, Placement, Player};

#[derive(Clone, Debug, PartialEq)]
pub struct DrawCommand {
    /// A logical mod/channel key, never a path or an SWF CharacterID.
    pub mod_resource: Option<String>,
    pub symbol_id: u16,
    pub is_image: bool,
    pub world: Matrix,
    pub color: ColorTransform,
    /// Indices into DrawList::masks. All of these geometry groups clip this command.
    pub masks: Vec<usize>,
}
#[derive(Debug, PartialEq)]
pub struct DrawList<T = DrawCommand> {
    pub commands: Vec<T>,
    pub masks: Vec<Vec<T>>,
}
impl<T> Default for DrawList<T> {
    fn default() -> Self {
        Self {
            commands: Vec::new(),
            masks: Vec::new(),
        }
    }
}
impl Player<'_> {
    pub fn draw_list(&self) -> DrawList {
        self.draw_with(|n| n.visible, |_, cmd| cmd)
    }
    pub(crate) fn draw_with<T>(
        &self,
        visible: impl Fn(&crate::Instance) -> bool,
        emit: impl FnMut(&crate::Instance, DrawCommand) -> T,
    ) -> DrawList<T> {
        let root = self.root();
        if !visible(root) {
            return DrawList::default();
        }
        draw_layers(
            root.children(),
            Matrix::IDENTITY.compose(root.matrix),
            ColorTransform::IDENTITY.compose(root.color),
            |n, _| (&n.authored, visible(n), n.matrix, n.color),
            |n, _| (n.frame() != 0).then(|| n.children()),
            |n, _| n.replacement.as_deref(),
            emit,
        )
    }
}

struct Layers<I> {
    children: I,
    world: Matrix,
    color: ColorTransform,
    inherited: Vec<usize>,
    active: Vec<(u16, usize)>,
    pending_mask: Option<(u16, usize)>,
}

impl<I> Layers<I> {
    fn new(children: I, world: Matrix, color: ColorTransform, inherited: Vec<usize>) -> Self {
        Self {
            children,
            world,
            color,
            inherited,
            active: vec![],
            pending_mask: None,
        }
    }
}

/// Both sources supply siblings in depth order. `None` from `children` denotes a leaf;
/// an empty iterator denotes a sprite with no geometry in its selected frame.
pub(crate) fn draw_layers<'a, N: Copy, I: Iterator<Item = N>, T>(
    roots: I,
    world: Matrix,
    color: ColorTransform,
    local: impl Fn(N, &[u16]) -> (&'a Placement, bool, Matrix, ColorTransform),
    mut children: impl FnMut(N, &[u16]) -> Option<I>,
    replacement: impl Fn(N, &[u16]) -> Option<&'a [DrawCommand]>,
    mut emit: impl FnMut(N, DrawCommand) -> T,
) -> DrawList<T> {
    let mut list = DrawList::default();
    let mut stack = vec![Layers::new(roots, world, color, vec![])];
    let mut path = Vec::new();
    while let Some(layer) = stack.last_mut() {
        // Finalize the geometry before visiting the next sibling. Nested groups thus
        // keep their original (inner first) indices and never appear as ordinary art.
        if let Some((end, start)) = layer.pending_mask.take() {
            layer.active.push((end, list.masks.len()));
            list.masks.push(list.commands.split_off(start));
        }
        let Some(node) = layer.children.next() else {
            stack.pop();
            path.pop();
            continue;
        };
        let (p, visible, matrix, tint) = local(node, &path);
        layer.active.retain(|(end, _)| *end >= p.depth);
        let masks = if let Some(end) = p.clip_depth {
            layer.pending_mask = Some((end, list.commands.len()));
            vec![]
        } else {
            let mut indices = layer.inherited.clone();
            indices.extend(layer.active.iter().map(|&(_, index)| index));
            indices
        };
        if !visible {
            continue;
        }
        let world = layer.world.compose(matrix);
        let color = layer.color.compose(tint);
        path.push(p.depth);
        if let Some(commands) = replacement(node, &path) {
            for item in commands {
                list.commands
                    .push(emit(node, placed_item(item, world, color, &masks)));
            }
            path.pop();
        } else if let Some(iter) = children(node, &path) {
            stack.push(Layers::new(iter, world, color, masks));
        } else {
            list.commands.push(emit(
                node,
                DrawCommand {
                    mod_resource: None,
                    symbol_id: p.symbol_id,
                    is_image: p.is_image,
                    world,
                    color,
                    masks,
                },
            ));
            path.pop();
        }
    }
    list
}

fn placed_item(
    item: &DrawCommand,
    world: Matrix,
    color: ColorTransform,
    masks: &[usize],
) -> DrawCommand {
    let mut cmd = item.clone();
    cmd.world = world.compose(cmd.world);
    // Painted pixels bypass palette/body tint, but must still fade with their parent.
    if cmd
        .mod_resource
        .as_deref()
        .is_some_and(|r| r.ends_with("/image"))
    {
        cmd.color.multipliers[3] = color.multipliers[3];
        cmd.color.offsets[3] = color.offsets[3];
    } else {
        cmd.color = color.compose(cmd.color);
    }
    cmd.masks = masks.to_vec();
    cmd
}
