// Ported from the author's own panels for VIctory and Darner (their `hud.rs`): the palette.
//! What a painted panel is drawn from: the figures of the moment and the palette.

/// The figures the small F9 panel is drawn from, taken every half second.
#[derive(Clone)]
pub(super) struct Snapshot {
    /// The title's frame rate, its frame time and the 1 % low's rate.
    pub(super) fps: f64,
    pub(super) frame_ms: f64,
    pub(super) low1_fps: f64,
    /// Frame generation: frames shown for each of the title's (0: off), and whether it is AMD's.
    pub(super) generation: (u32, bool),
    /// The frames a second the screen shows (generated ones included).
    pub(super) screen_fps: f64,
    /// Whether any frame counts yet (until then the figures show "--").
    pub(super) counted: bool,
    pub(super) height: u32,
}

/// The figures the Vice City medium F9 card is drawn from.
#[derive(Clone)]
pub(super) struct MediumSnapshot {
    pub(super) gpu_name: String,
    pub(super) width: u32,
    pub(super) height: u32,
    pub(super) upscaler_line: String,
    pub(super) fps: f64,
    pub(super) screen_fps: f64,
    pub(super) frame_ms: f64,
    pub(super) generation: (u32, bool),
    /// Recent frame times (ms) for the histogram, oldest first.
    pub(super) times: Vec<f32>,
    /// Rolling 60s stats (each `Some(ms)` once >= 100 samples are collected).
    pub(super) avg_ms: Option<f32>,
    pub(super) low1_ms: Option<f32>,
    pub(super) max_ms: Option<f32>,
    /// GPU busy share (%) and host copy MB/frame (NaN when unavailable).
    pub(super) gpu_busy: f32,
    pub(super) gpu_copied_mb: f32,
    pub(super) cpu_ms: Option<f32>,
    pub(super) draws_per_frame: u32,
    pub(super) commit_bytes: u64,
    pub(super) vram_used: u64,
    pub(super) vram_target: u64,
    pub(super) vram_budget: u64,
    /// Segments for the multi-color VRAM bar: `(bytes, colour)`.
    pub(super) bar_segments: Vec<(u64, [u8; 3])>,
    /// Named VRAM pool rows (`>= 64 MB` plus `"the smaller ones"`): `(name, bytes, colour, highlight)`.
    pub(super) pool_rows: Vec<(String, u64, [u8; 3], bool)>,
    pub(super) shared_used: u64,
    pub(super) shared_budget: u64,
    pub(super) pipelines: u64,
    pub(super) compiling: Option<(u64, u64)>,
}

/// Which painted F9 panel the background painter thread should draw.
#[derive(Clone)]
pub(super) enum PaintJob {
    Small(Snapshot),
    Medium(MediumSnapshot),
}

// Palette (sRGB 0..255), the settings menu's.
pub(super) const O_WHITE: [u8; 3] = [250, 248, 254];
pub(super) const O_LABEL: [u8; 3] = [182, 162, 200];
pub(super) const O_CYAN: [u8; 3] = [253, 116, 175];
