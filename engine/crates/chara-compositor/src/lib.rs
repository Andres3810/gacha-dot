//! Renderer-independent composition of an authored layer tree and explicit placement history.
mod anim_rig;
pub use chara_anim as animation;
mod bindings;
mod character_plan;
mod clip;
mod draw;
mod draw_json;
mod editor;
mod history;
use chara_anim::json;
mod math;
mod mod_items;
mod player;
mod tree;
pub use anim_rig::{AnimGeometry, AnimRect, Joint, PartAnchor, Registrations};
pub use character_plan::{adjust_percent, CharacterPlan, PetAppearance};
pub use clip::{compose_clip, ClipError, ClipSnapshot};
pub use draw::*;
pub use draw_json::{encode_draw_list_v1, DrawListV1Parameters};
pub use editor::{compose_slot_bar, EditorTimelines, TimelineRole};
pub use history::*;
pub use math::*;
pub use mod_items::compose_mod_item;
pub use player::*;
pub use tree::*;

pub use chara_anim::{Error, Result};
fn invalid<T>(message: impl Into<String>) -> Result<T> {
    Err(Error(message.into()))
}
