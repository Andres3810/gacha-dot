use crate::{BlinkSeed, NumberField, RawCharacter};
use NumberField::*;

/// Same order as the six ANIMATED receivers. The two front branches share one selector.
pub const ANIMATION_FIELDS: [NumberField; 6] = [
    BackHairAnimation,
    CapeAnimation,
    FrontHairAnimation,
    FrontHairAnimation,
    TailAnimation,
    WingAnimation,
];

/// Label destination and frame whose script immediately returns there (§2, character-mapping).
pub const ANIMATION_LOOPS: [(u16, u16); 11] = [
    (2, 50),
    (51, 89),
    (90, 119),
    (120, 139),
    (140, 152),
    (153, 201),
    (202, 240),
    (241, 270),
    (271, 290),
    (291, 303),
    (304, 308),
];

pub fn animation_loop(selection: i32) -> Option<(u16, u16)> {
    let index = usize::try_from(selection).ok()?.checked_sub(1)?;
    ANIMATION_LOOPS.get(index).copied()
}

/// Bindings for the current pose/appearance. Zero length means no usable label/receiver.
#[derive(Default)]
pub struct AnimationReceivers {
    pub lengths: [u16; 6],
    pub visible: [bool; 6],
    pub eyes_visible: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct AnimationPhase {
    pub frames: [u16; 6],
    pub eyes_closed: bool,
}

impl Default for AnimationPhase {
    fn default() -> Self {
        Self {
            frames: [1; 6],
            eyes_closed: false,
        }
    }
}

pub(crate) struct AnimationClock {
    pub seed: BlinkSeed,
    pub paused: bool,
    pub phase: AnimationPhase,
    random: u32,
}

impl AnimationClock {
    pub fn new(seed: BlinkSeed) -> Self {
        Self {
            seed,
            paused: false,
            phase: AnimationPhase::default(),
            random: seed.get() as u32,
        }
    }

    pub fn advance(
        &mut self,
        c: &RawCharacter,
        countdown: &mut i32,
        ticks: u16,
        targets: &AnimationReceivers,
    ) -> bool {
        if self.paused || ticks == 0 {
            return false;
        }
        let before = self.phase;
        for (i, field) in ANIMATION_FIELDS.into_iter().enumerate() {
            let Some((start, end)) = animation_loop(c[field]) else {
                continue;
            };
            let limit = targets.lengths[i];
            if limit < start {
                continue;
            }
            let current = self.phase.frames[i];
            let offset = if current < start {
                u32::from(ticks - 1)
            } else {
                u32::from(current - start) + u32::from(ticks)
            };
            self.phase.frames[i] = start
                + if limit < end {
                    // A truncated snapshot cannot execute the absent return script.
                    offset.min(u32::from(limit - start)) as u16
                } else {
                    (offset % u32::from(end - start)) as u16
                };
        }
        let speed = c[BlinkSpeedStep];
        if speed >= 1 {
            for _ in 0..ticks {
                *countdown = countdown.saturating_sub(1);
                match *countdown {
                    2 => self.phase.eyes_closed = true,
                    0 => {
                        self.phase.eyes_closed = false;
                        if let Some(&min) = [50, 40, 30, 20, 10, 5].get((speed - 1) as usize) {
                            // Local replay policy, not a claim about the original RNG.
                            self.random = self
                                .random
                                .wrapping_mul(1_664_525)
                                .wrapping_add(1_013_904_223);
                            *countdown =
                                min + ((u64::from(self.random) * (5 * min) as u64) >> 32) as i32;
                        }
                    }
                    _ => (),
                }
            }
        }
        (targets.eyes_visible && before.eyes_closed != self.phase.eyes_closed)
            || (0..6).any(|i| targets.visible[i] && before.frames[i] != self.phase.frames[i])
    }
}
