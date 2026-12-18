//! The title's own reflection denoising while Ray Reconstruction takes the frames.
//!
//! While Ray Reconstruction takes the frames, the two spatial reflection filters (`SpatialFilter_Std`
//! and `SpatialFilter`) are told via user-data dword 6 (`DWORD` = 31) so pixels that traced a ray of
//! their own this frame keep their raw ray colour and hit distance instead of blurring neighbours' rays
//! before Ray Reconstruction runs. Pixels without a ray of their own keep neighbour fill. The temporal
//! resolve (`CS_TemporalResolve2_Opaque_FrameStatistics`) receives 0 so puddles/ripples keep temporal blend.

use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};

use larp_shader::emit::UserData;

/// The programs, sorted: `SpatialFilter_Std`, `CS_TemporalResolve2_Opaque_FrameStatistics`, `SpatialFilter`.
pub(crate) const PROGRAMS: [&str; 3] = ["63381c3250b287fa", "71883e40620a567a", "ff6fdf23ce0b9048"];
const NAMES: [&str; 3] = ["SpatialFilter_Std", "TemporalResolve2_Opaque_FrameStatistics", "SpatialFilter"];
const RUNS_RAW: [bool; 3] = [true, false, true];

/// The user-data dword the word is written at (`s6` on entry).
pub(crate) const DWORD: u32 = 6;

/// Shift count while Ray Reconstruction takes the frames (31 clears positive counts/weights; 0 keeps).
pub(crate) const ON: u32 = 31;

static TAKES: AtomicBool = AtomicBool::new(false);
pub(crate) static RAW: AtomicU64 = AtomicU64::new(0);
pub(crate) static FILTERED: AtomicU64 = AtomicU64::new(0);
pub(crate) static UNREAD: AtomicU64 = AtomicU64::new(0);

/// Returns true if `hash` is one of the reflection filter/resolve programs whose dword 6 we own.
pub(crate) fn is_program(hash: &str) -> bool {
    PROGRAMS.binary_search(&hash).is_ok()
}

/// Record whether the last upscaler dispatch was Ray Reconstruction (`true`) or Super Resolution (`false`).
pub(crate) fn upscaled(by_ray_reconstruction: bool) {
    TAKES.store(by_ray_reconstruction, Relaxed);
}

fn value(watching: bool, takes: bool) -> u32 {
    if watching && takes { ON } else { 0 }
}

fn given(program: usize, watching: bool, takes: bool) -> u32 {
    if RUNS_RAW[program] { value(watching, takes) } else { 0 }
}

fn reads(user_data: &[UserData]) -> bool {
    user_data.iter().any(|u| u.index == DWORD)
}

fn word_at(program: usize, reads: bool, watching: bool, takes: bool) -> Option<u32> {
    reads.then(|| given(program, watching, takes))
}

/// Compute the `DWORD` override for `hash` if its translated shader reads dword 6.
pub(crate) fn word(hash: &str, user_data: &[UserData]) -> Option<u32> {
    let program = PROGRAMS.binary_search(&hash).ok()?;
    let watching = crate::dlss::rr_active();
    let takes = TAKES.load(Relaxed);
    let Some(word) = word_at(program, reads(user_data), watching, takes) else {
        if watching && RUNS_RAW[program] {
            UNREAD.fetch_add(1, Relaxed);
            static SAID: [AtomicBool; 3] = [const { AtomicBool::new(false) }; 3];
            if !SAID[program].swap(true, Relaxed) {
                tracing::warn!(
                    "Ray Reconstruction: raw reflections: {} ({hash}) is translated without its rule, so its \
                     part of the title's denoising stays",
                    NAMES[program]
                );
            }
        }
        return None;
    };
    if word == ON {
        RAW.fetch_add(1, Relaxed);
        static SAID: [AtomicBool; 3] = [const { AtomicBool::new(false) }; 3];
        if !SAID[program].swap(true, Relaxed) {
            tracing::info!(
                "Ray Reconstruction: raw reflections: {} ({hash}) runs without the title's denoising while Ray \
                 Reconstruction takes the frames",
                NAMES[program]
            );
        }
    } else if watching {
        FILTERED.fetch_add(1, Relaxed);
        if takes && !RUNS_RAW[program] {
            static SAID: [AtomicBool; 3] = [const { AtomicBool::new(false) }; 3];
            if !SAID[program].swap(true, Relaxed) {
                tracing::info!(
                    "Ray Reconstruction: raw reflections: {} ({hash}) keeps the title's blend with the earlier \
                     frames while Ray Reconstruction takes the frames",
                    NAMES[program]
                );
            }
        }
    }
    Some(word)
}

#[cfg(test)]
mod tests {
    use super::*;
    use larp_shader::RootType;

    fn with_the_rules() -> Vec<UserData> {
        vec![
            UserData { index: 4, slot: 0, root: RootType::Table, dword: 0, sparse: 4 },
            UserData { index: 5, slot: 1, root: RootType::Table, dword: 0, sparse: 5 },
            UserData { index: DWORD, slot: 2, root: RootType::Constants, dword: 0, sparse: DWORD },
            UserData { index: 10, slot: 0, root: RootType::Other(larp_shader::emit::USER_GROUP_BASE), dword: 0, sparse: 10 },
        ]
    }

    #[test]
    fn the_programs_are_sorted_and_each_is_there_once() {
        assert!(PROGRAMS.windows(2).all(|w| w[0] < w[1]));
        assert!(
            PROGRAMS
                .iter()
                .all(|p| p.len() == 16 && p.bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b)))
        );
        assert_eq!(PROGRAMS[1], crate::rrhit::RESOLVE);
        assert_eq!(NAMES.len(), PROGRAMS.len());
    }

    #[test]
    fn only_the_three_programs_are_given_a_word() {
        let user_data = with_the_rules();
        for p in PROGRAMS {
            assert!(word(p, &user_data).is_some(), "{p}");
        }
        for other in ["34992f2b65a789a5", "63381c3250b287fb", "0000000000000000", "ffffffffffffffff", ""] {
            assert_eq!(word(other, &user_data), None, "{other}");
        }
    }

    #[test]
    fn the_word_is_always_given_and_is_0_while_ray_reconstruction_is_not_watched_for() {
        assert!(!crate::dlss::rr_active());
        let user_data = with_the_rules();
        for takes in [false, true] {
            upscaled(takes);
            for p in PROGRAMS {
                assert_eq!(word(p, &user_data), Some(0), "{p}");
            }
        }
        upscaled(false);
        assert_eq!(RAW.load(Relaxed), 0);
        assert_eq!(FILTERED.load(Relaxed), 0);
        assert_eq!(UNREAD.load(Relaxed), 0);
    }

    #[test]
    fn a_translation_without_the_rules_is_given_none() {
        let mut user_data = with_the_rules();
        user_data.retain(|u| u.index != DWORD);
        assert!(!reads(&user_data));
        assert!(reads(&with_the_rules()));
        for p in PROGRAMS {
            assert_eq!(word(p, &user_data), None, "{p}");
        }
        assert_eq!(word(PROGRAMS[0], &[]), None);
    }

    #[test]
    fn the_rules_read_the_dword_the_word_is_written_at() {
        let rules = include_str!("../../larp-shader/src/emit/by_hash/code.rs");
        let read = format!("0xBEE1_03{DWORD:02X}, //");
        assert_eq!(rules.matches(&read).count(), PROGRAMS.len());
        assert_eq!(rules.matches("0xBEE1_03").count(), PROGRAMS.len());
    }

    #[test]
    fn the_word_is_on_only_where_ray_reconstruction_is_watched_for_and_took_the_last_frame() {
        assert_eq!(value(true, true), ON);
        assert_eq!(value(true, false), 0);
        assert_eq!(value(false, true), 0);
        assert_eq!(value(false, false), 0);
    }

    #[test]
    fn the_filters_run_raw_and_the_resolve_keeps_the_titles_blend_whoever_takes_the_frames() {
        assert_eq!(RUNS_RAW.len(), PROGRAMS.len());
        for (program, hash) in PROGRAMS.iter().enumerate() {
            let resolve = *hash == crate::rrhit::RESOLVE;
            assert_eq!(RUNS_RAW[program], !resolve, "{hash}");
            for (watching, takes) in [(false, false), (false, true), (true, false), (true, true)] {
                let want = if resolve { 0 } else { value(watching, takes) };
                assert_eq!(given(program, watching, takes), want, "{hash} {watching} {takes}");
            }
        }
        assert_eq!(PROGRAMS.map(|p| given(PROGRAMS.binary_search(&p).unwrap(), true, true)), [ON, 0, ON]);
    }

    #[test]
    fn a_translation_that_reads_the_word_is_given_what_its_program_is_given() {
        for program in 0..PROGRAMS.len() {
            for (watching, takes) in [(false, false), (false, true), (true, false), (true, true)] {
                assert_eq!(word_at(program, true, watching, takes), Some(given(program, watching, takes)));
                assert_eq!(word_at(program, false, watching, takes), None);
            }
        }
        assert_eq!([0, 1, 2].map(|program| word_at(program, true, true, true)), [Some(ON), Some(0), Some(ON)]);
    }

    #[test]
    fn the_resolves_weight_shifted_by_what_it_is_given_is_the_titles() {
        let resolve = PROGRAMS.binary_search(&crate::rrhit::RESOLVE).unwrap();
        for (watching, takes) in [(false, false), (false, true), (true, false), (true, true)] {
            let word = given(resolve, watching, takes);
            for weight in [0.25f32, 0.5, 0.75, 0.9375, 0.98] {
                assert_eq!(f32::from_bits(weight.to_bits() >> (word & 31)), weight, "{watching} {takes}");
            }
        }
        for filter in [0, 2] {
            assert_eq!(16u32 >> (given(filter, true, true) & 31), 0);
            assert_eq!(16u32 >> (given(filter, true, false) & 31), 16);
        }
    }

    #[test]
    fn a_shift_by_the_word_empties_a_count_and_a_weight() {
        let shifted = |v: u32, word: u32| v >> (word & 31);
        for count in [0u32, 1, 2, 16, 64, 4096] {
            assert_eq!(shifted(count, ON), 0);
            assert_eq!(shifted(count, 0), count);
        }
        for weight in [0.25f32, 0.5, 0.9375, 0.98, 1.0] {
            assert_eq!(f32::from_bits(shifted(weight.to_bits(), ON)), 0.0);
            assert_eq!(f32::from_bits(shifted(weight.to_bits(), 0)), weight);
        }
    }
}
