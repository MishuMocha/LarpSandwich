//! The Vice City medium F9 performance card: frosted dark-plum rounded panel with sunset gradient
//! header bar, hero FPS + FG pill, frame-time bar chart, rolling AVG/1% low/MAX rows, segmented
//! VRAM breakdown, and pipeline counters.

use super::super::panels;
use super::canvas::{Align, Canvas};
use super::paint::MediumSnapshot;
use super::small;

// Vice City theme palette (matched to the classic F9 card)
const BG_TOP: [u8; 3] = [26, 15, 42];
const BG_BOT: [u8; 3] = [42, 22, 58];
const CARD_BORDER: [u8; 3] = [138, 102, 182];

const SUNSET_PINK: [u8; 3] = [255, 56, 152];
const SUNSET_CORAL: [u8; 3] = [255, 118, 102];
const SUNSET_GOLD: [u8; 3] = [255, 196, 104];

const TEXT_WHITE: [u8; 3] = [246, 244, 252];
const TEXT_MUTED: [u8; 3] = [164, 150, 184];
const TEXT_DIM: [u8; 3] = [126, 116, 146];
const ACCENT_MINT: [u8; 3] = [66, 224, 184];
const ACCENT_CYAN: [u8; 3] = [74, 214, 255];
const ACCENT_ALERT: [u8; 3] = [255, 96, 128];

const FG_PILL_BG: [u8; 3] = [16, 56, 62];
const FG_PILL_BORDER: [u8; 3] = [56, 212, 182];

const GRAPH_BG: [u8; 3] = [14, 9, 24];
const GRAPH_BORDER: [u8; 3] = [96, 76, 130];
const BAR_TOP: [u8; 3] = [66, 218, 255];
const BAR_BOT: [u8; 3] = [148, 92, 246];
const BAR_HITCH_TOP: [u8; 3] = [255, 86, 160];
const BAR_HITCH_BOT: [u8; 3] = [192, 54, 128];

const DIVIDER: [u8; 3] = [150, 128, 182];

fn gb(bytes: u64) -> f64 {
    bytes as f64 / f64::from(1u32 << 30)
}

fn fmt_size(bytes: u64) -> String {
    if bytes >= 1 << 30 {
        format!("{:.1} GB", gb(bytes))
    } else {
        format!("{} MB", bytes >> 20)
    }
}

fn fmt_draws(draws: u32) -> String {
    if draws >= 1000 {
        format!("{:.1}k draws", f64::from(draws) / 1000.0)
    } else {
        format!("{draws} draws")
    }
}

fn fmt_ms(ms: f32) -> String {
    if ms < 99.95 {
        format!("{ms:.1} ms")
    } else {
        format!("{ms:.0} ms")
    }
}

pub(super) fn paint(s: &MediumSnapshot) -> Canvas {
    let k = small::scale(s.height) * panels::scale();
    let card_w = 248.0;
    let pad = 10.0;
    let inner_w = card_w - pad * 2.0;

    // Precompute dynamic row heights so canvas height fits exact content cleanly.
    let has_upscaler = !s.upscaler_line.is_empty();
    let has_gpu = !s.gpu_copied_mb.is_nan();
    let has_shared = s.shared_used >= (1 << 29);
    let has_compiling = s.compiling.is_some();

    let row_h = 14.0;
    let pool_row_h = 15.0;
    let graph_h = 28.0;
    let mut card_h = 8.0; // top inset below accent bar
    card_h += 14.0; // GPU + Res
    card_h += if has_upscaler { 13.5 } else { 2.0 };
    card_h += 1.0 + 28.0; // Hero FPS row
    card_h += graph_h + 7.0; // Frame-time bar graph
    card_h += 6.0 + row_h * 3.0; // Divider + AVG fps / 1% low / MAX fps
    card_h += 3.0 + 6.0; // Divider before hardware
    if has_gpu {
        card_h += row_h;
    }
    card_h += row_h * 3.0; // CPU, Commit, VRAM
    card_h += 5.0 + 6.0; // Segmented VRAM bar + spacing
    card_h += s.pool_rows.len() as f32 * pool_row_h;
    card_h += 2.0 + 6.0; // Divider before footer
    if has_shared {
        card_h += row_h;
    }
    card_h += row_h; // pipelines
    if has_compiling {
        card_h += row_h;
    }
    card_h += 6.0; // bottom padding

    let cw = (card_w * k).ceil() as u32;
    let ch = (card_h * k).ceil() as u32;
    let mut c = Canvas::new(cw, ch);
    c.k = k;

    let bg_alpha = (0.72 + 0.24 * panels::opacity()).clamp(0.65, 0.96);
    c.rounded_vgrad(0.0, 0.0, card_w * k, card_h * k, 8.5 * k, BG_TOP, BG_BOT, bg_alpha);
    c.rounded_stroke(0.0, 0.0, card_w * k, card_h * k, 8.5 * k, CARD_BORDER, 0.28);
    c.top_accent_bar(
        0.0,
        0.0,
        card_w * k,
        card_h * k,
        8.5 * k,
        2.5 * k,
        SUNSET_PINK,
        SUNSET_CORAL,
        SUNSET_GOLD,
        0.96,
    );

    let lx = pad * k;
    let rx = (card_w - pad) * k;
    let mut y = 8.0;

    // 1. Header: GPU name + Output resolution
    c.text_clean(lx, y * k, 10.0 * k, 600, TEXT_WHITE, 0.96, Align::Left, &s.gpu_name);
    let res_text = format!("{}x{}", s.width, s.height);
    c.text_clean(rx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.86, Align::Right, &res_text);
    y += 14.0;

    if has_upscaler {
        c.text_clean(lx, y * k, 9.5 * k, 600, ACCENT_MINT, 0.98, Align::Left, &s.upscaler_line);
        y += 13.5;
    } else {
        y += 2.0;
    }

    // 2. Hero FPS Row
    y += 1.0;
    let hero_y = (y - 1.0) * k;
    let hero_size = 24.0 * k;
    let fps_str = if s.fps > 0.0 { format!("{:.0}", s.fps) } else { "-".into() };
    let (fps_ink_w, fps_ink_left, hero_top, hero_h) = c.measure_text_ink(hero_size, 700, &fps_str);
    c.text_clean(lx, hero_y, hero_size, 700, TEXT_WHITE, 1.0, Align::Left, &fps_str);
    let hero_mid_y = hero_y + hero_top + hero_h * 0.5;
    let mut hx = lx + fps_ink_left + fps_ink_w + 6.5 * k;
    if s.generation.0 > 1 {
        let fg_text = format!("FG {:.0}", s.screen_fps);
        let fg_size = 10.5 * k;
        let (fg_w, fg_left, fg_top, fg_h) = c.measure_text_ink(fg_size, 600, &fg_text);
        let pad_x = 6.5 * k;
        let pad_y = 3.5 * k;
        let pill_w = fg_w + pad_x * 2.0;
        let pill_h = fg_h + pad_y * 2.0;
        let pill_y = hero_mid_y - pill_h * 0.5;
        c.rounded_rect(hx, pill_y, pill_w, pill_h, pill_h * 0.5, FG_PILL_BG, 0.9);
        c.rounded_stroke(hx, pill_y, pill_w, pill_h, pill_h * 0.5, FG_PILL_BORDER, 0.85);
        c.text_clean(
            hx + pad_x - fg_left,
            pill_y + pad_y - fg_top,
            fg_size,
            600,
            ACCENT_MINT,
            1.0,
            Align::Left,
            &fg_text,
        );
        hx += pill_w + 5.5 * k;
    }
    let (_, _, fps_lbl_top, fps_lbl_h) = c.measure_text_ink(9.5 * k, 400, "FPS");
    c.text_clean(
        hx,
        hero_mid_y - (fps_lbl_top + fps_lbl_h * 0.5),
        9.5 * k,
        400,
        TEXT_MUTED,
        0.9,
        Align::Left,
        "FPS",
    );

    if s.frame_ms > 0.0 {
        let (_, _, ms_u_top, ms_u_h) = c.measure_text_ink(9.5 * k, 400, "ms");
        let ms_unit_w = c.text_clean(
            rx,
            hero_mid_y - (ms_u_top + ms_u_h * 0.5),
            9.5 * k,
            400,
            TEXT_MUTED,
            0.9,
            Align::Right,
            "ms",
        );
        let ms_val = format!("{:.1}", s.frame_ms);
        let (_, _, mv_top, mv_h) = c.measure_text_ink(13.5 * k, 600, &ms_val);
        c.text_clean(
            rx - ms_unit_w - 3.5 * k,
            hero_mid_y - (mv_top + mv_h * 0.5),
            13.5 * k,
            600,
            ACCENT_CYAN,
            1.0,
            Align::Right,
            &ms_val,
        );
    }
    y += 28.0;

    // 3. Frame-Time Bar Graph
    let gx = lx;
    let gy = y * k;
    let gw = inner_w * k;
    let gh = graph_h * k;
    c.rounded_rect(gx, gy, gw, gh, 4.0 * k, GRAPH_BG, 0.82);
    c.rounded_stroke(gx, gy, gw, gh, 4.0 * k, GRAPH_BORDER, 0.35);
    if !s.times.is_empty() {
        let mut sorted = s.times.clone();
        sorted.sort_by(f32::total_cmp);
        let median = sorted.get(sorted.len() / 2).copied().unwrap_or(0.0);
        let longest = sorted.last().copied().unwrap_or(0.0);
        let top = longest.max(1000.0 / 30.0);

        let inset = 3.0 * k;
        let plot_w = (gw - inset * 2.0).max(1.0);
        let plot_h = (gh - inset * 2.0).max(1.0);
        let max_bars = ((plot_w / (2.5 * k)).floor() as usize).clamp(16, 120);
        let start = s.times.len().saturating_sub(max_bars);
        let slice = &s.times[start..];
        let step = plot_w / max_bars as f32;
        let bar_w = (step * 0.68).max(1.0);
        let x_offset = (max_bars - slice.len()) as f32 * step;

        for (i, &ms) in slice.iter().enumerate() {
            let frac = (ms / top).clamp(0.08, 1.0);
            let bh = (plot_h * frac).max(1.5);
            let bx = gx + inset + x_offset + i as f32 * step;
            let by = gy + gh - inset - bh;
            let hitch = median > 0.0 && ms > 1.5 * median;
            let (bt, bb) = if hitch { (BAR_HITCH_TOP, BAR_HITCH_BOT) } else { (BAR_TOP, BAR_BOT) };
            c.vgrad_rect(bx, by, bar_w, bh, bt, bb, 0.96);
        }
    }
    y += graph_h + 7.0;

    // 4. Rolling 60s AVG fps / 1% low / MAX fps
    c.hline(lx, y * k, inner_w * k, DIVIDER, 0.16);
    y += 6.0;

    let fps_col_x = rx - 48.0 * k;
    let mut draw_stat_row = |label: &str, ms_opt: Option<f32>| {
        c.text_clean(lx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.92, Align::Left, label);
        match ms_opt {
            Some(ms) if ms > 0.0 => {
                let rate = format!("{:.0} fps", 1000.0 / ms);
                c.text_clean(fps_col_x, y * k, 9.5 * k, 600, TEXT_WHITE, 0.96, Align::Right, &rate);
                c.text_clean(rx, y * k, 9.5 * k, 600, ACCENT_CYAN, 0.96, Align::Right, &fmt_ms(ms));
            }
            _ => {
                c.text_clean(fps_col_x, y * k, 9.5 * k, 400, TEXT_DIM, 0.8, Align::Right, "--");
                c.text_clean(rx, y * k, 9.5 * k, 400, TEXT_DIM, 0.8, Align::Right, "--");
            }
        }
        y += row_h;
    };
    draw_stat_row("AVG fps", s.avg_ms);
    draw_stat_row("1% low", s.low1_ms);
    draw_stat_row("MAX fps", s.max_ms);

    // 5. Hardware & Memory Section
    y += 3.0;
    c.hline(lx, y * k, inner_w * k, DIVIDER, 0.16);
    y += 6.0;

    if has_gpu {
        c.text_clean(lx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.92, Align::Left, "GPU");
        let copy_str = format!("{:.0} MB/f", s.gpu_copied_mb);
        let cw_copy = c.text_clean(rx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.88, Align::Right, &copy_str);
        let busy_str = if s.gpu_busy.is_finite() {
            format!("{:.0}%", s.gpu_busy)
        } else {
            "-".into()
        };
        c.text_clean(rx - cw_copy - 6.0 * k, y * k, 9.5 * k, 600, ACCENT_CYAN, 0.96, Align::Right, &busy_str);
        y += row_h;
    }

    c.text_clean(lx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.92, Align::Left, "CPU");
    let draws_str = if s.draws_per_frame > 0 {
        fmt_draws(s.draws_per_frame)
    } else {
        "-".into()
    };
    let dw = c.text_clean(rx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.88, Align::Right, &draws_str);
    let cpu_str = s
        .cpu_ms
        .map_or_else(|| "-".into(), |ms| format!("{ms:.1} ms"));
    c.text_clean(rx - dw - 6.0 * k, y * k, 9.5 * k, 600, ACCENT_MINT, 0.98, Align::Right, &cpu_str);
    y += row_h;

    c.text_clean(lx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.92, Align::Left, "Commit");
    c.text_clean(
        rx,
        y * k,
        9.5 * k,
        600,
        TEXT_WHITE,
        0.96,
        Align::Right,
        &format!("{:.1} GB", gb(s.commit_bytes)),
    );
    y += row_h;

    c.text_clean(lx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.92, Align::Left, "VRAM");
    let vram_col = if s.vram_used > s.vram_budget && s.vram_budget > 0 {
        ACCENT_ALERT
    } else {
        ACCENT_CYAN
    };
    let vram_str = format!(
        "{:.1} / {:.1} / {:.1} GB",
        gb(s.vram_used),
        gb(s.vram_target),
        gb(s.vram_budget),
    );
    c.text_clean(rx, y * k, 9.5 * k, 600, vram_col, 0.98, Align::Right, &vram_str);
    y += row_h;

    // Multi-color segmented VRAM bar + budget tick
    let bar_h = 5.0;
    let total_named: u64 = s.bar_segments.iter().map(|p| p.0).sum();
    let scale_bytes = s.vram_budget.max(s.vram_used).max(total_named).max(1) as f32;
    let segs: Vec<(f32, [u8; 3])> = s
        .bar_segments
        .iter()
        .map(|&(bytes, col)| (bytes as f32 / scale_bytes, col))
        .collect();
    let mark = (s.vram_budget > 0).then(|| (s.vram_budget as f32 / scale_bytes).clamp(0.0, 1.0));
    c.segmented_pill(lx, y * k, inner_w * k, bar_h * k, &segs, [22, 16, 36], 0.85, mark);
    y += bar_h + 6.0;

    // VRAM pool breakdown rows
    for (name, bytes, col, bright) in &s.pool_rows {
        let dot_r = 2.1 * k;
        c.circle(lx + dot_r, (y + 5.5) * k, dot_r, *col, 0.96);
        let name_col = if *bright { *col } else { TEXT_MUTED };
        let name_alpha = if *bright { 0.96 } else { 0.84 };
        c.text_clean(lx + 7.5 * k, y * k, 9.0 * k, 400, name_col, name_alpha, Align::Left, name);
        c.text_clean(rx, y * k, 9.0 * k, 600, TEXT_WHITE, 0.94, Align::Right, &fmt_size(*bytes));
        let frac = (*bytes as f32 / scale_bytes).clamp(0.015, 1.0);
        c.fill_rect(lx, (y + 12.0) * k, (inner_w * frac).max(2.5) * k, (1.2 * k).max(1.0), *col, if *bright { 0.75 } else { 0.35 });
        y += pool_row_h;
    }

    // 6. Footer: shared VRAM + pipelines
    y += 2.0;
    c.hline(lx, y * k, inner_w * k, DIVIDER, 0.16);
    y += 6.0;

    if has_shared {
        c.text_clean(lx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.92, Align::Left, "shared");
        let sh_col = if s.shared_used > s.shared_budget { ACCENT_ALERT } else { ACCENT_CYAN };
        c.text_clean(
            rx,
            y * k,
            9.5 * k,
            600,
            sh_col,
            0.96,
            Align::Right,
            &format!("{:.1} / {:.1} GB", gb(s.shared_used), gb(s.shared_budget)),
        );
        y += row_h;
    }

    c.text_clean(lx, y * k, 9.5 * k, 400, TEXT_MUTED, 0.92, Align::Left, "pipelines");
    c.text_clean(rx, y * k, 9.5 * k, 600, ACCENT_CYAN, 0.96, Align::Right, &format!("{}", s.pipelines));
    y += row_h;

    if let Some((making, queued)) = s.compiling {
        c.text_clean(lx, y * k, 9.0 * k, 400, ACCENT_CORAL_WARN, 0.95, Align::Left, "compiling");
        c.text_clean(
            rx,
            y * k,
            9.0 * k,
            600,
            ACCENT_CORAL_WARN,
            0.95,
            Align::Right,
            &format!("{making} active, {queued} queued"),
        );
    }

    c
}

/// Paints the Vice City rounded progress card for pipeline loading or shader compilation.
pub(super) fn paint_progress(title: &str, made: u64, of: u64, loading_cache: bool, height: u32) -> Canvas {
    let k = small::scale(height) * panels::scale();
    let card_w = 276.0;
    let pad = 10.0;
    let inner_w = card_w - pad * 2.0;
    let card_h = 44.0;
    let top_gap = 10.0;

    let cw = (card_w * k).ceil() as u32;
    let ch = ((card_h + top_gap) * k).ceil() as u32;
    let mut c = Canvas::new(cw, ch);
    c.k = k;

    let y0 = top_gap * k;
    let bg_alpha = (0.72 + 0.24 * panels::opacity()).clamp(0.65, 0.96);
    c.rounded_vgrad(0.0, y0, card_w * k, card_h * k, 8.5 * k, BG_TOP, BG_BOT, bg_alpha);
    c.rounded_stroke(0.0, y0, card_w * k, card_h * k, 8.5 * k, CARD_BORDER, 0.28);
    c.top_accent_bar(
        0.0,
        y0,
        card_w * k,
        card_h * k,
        8.5 * k,
        2.5 * k,
        SUNSET_PINK,
        SUNSET_CORAL,
        SUNSET_GOLD,
        0.96,
    );

    let lx = pad * k;
    let rx = (card_w - pad) * k;
    let pct = if of == 0 { 100 } else { ((made.min(of) * 100) / of) as u32 };
    let count = format!("{made} / {of}  ({pct}%)");
    c.text_clean(lx, (top_gap + 9.0) * k, 10.0 * k, 600, TEXT_WHITE, 0.96, Align::Left, title);
    c.text_clean(rx, (top_gap + 9.0) * k, 9.5 * k, 600, ACCENT_CYAN, 0.98, Align::Right, &count);

    let frac = if of == 0 { 1.0 } else { (made as f32 / of as f32).clamp(0.0, 1.0) };
    let fill_col = if loading_cache { ACCENT_MINT } else { ACCENT_CYAN };
    c.segmented_pill(lx, (top_gap + 27.0) * k, inner_w * k, 6.0 * k, &[(frac, fill_col)], [22, 16, 36], 0.85, None);

    c
}

const ACCENT_CORAL_WARN: [u8; 3] = [255, 148, 92];

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn vice_city_medium_card_paints_rounded_canvas_without_panic() {
        let snap = MediumSnapshot {
            gpu_name: "RTX 5070".into(),
            width: 2560,
            height: 1440,
            upscaler_line: "DLSS RR / FG 2x".into(),
            fps: 35.0,
            screen_fps: 70.0,
            frame_ms: 28.4,
            generation: (2, false),
            times: vec![27.0, 28.5, 31.0, 49.0, 28.1, 27.6],
            avg_ms: Some(28.4),
            low1_ms: Some(36.5),
            max_ms: Some(21.2),
            gpu_busy: f32::NAN,
            gpu_copied_mb: 0.2,
            cpu_ms: Some(3.1),
            draws_per_frame: 7116,
            commit_bytes: 22 * (1u64 << 30),
            vram_used: 7_680 << 20,
            vram_target: 9_600 << 20,
            vram_budget: 11_175 << 20,
            bar_segments: vec![
                (1_600 << 20, [66, 212, 255]),
                (1_100 << 20, [180, 128, 255]),
                (1_000 << 20, [255, 134, 88]),
            ],
            pool_rows: vec![
                ("streamed textures".into(), 1_600 << 20, [66, 212, 255], true),
                ("geometry pieces".into(), 1_100 << 20, [180, 128, 255], true),
                ("the smaller ones".into(), 800 << 20, [165, 162, 178], false),
            ],
            shared_used: 1 << 30,
            shared_budget: 15 * (1u64 << 30),
            pipelines: 8424,
            compiling: None,
        };
        let canvas = paint(&snap);
        assert!(canvas.w > 300 && canvas.w < 420 && canvas.h > 350 && canvas.h < 650);
        // Top-left corner outside rounded edge should stay transparent; center should be opaque dark plum.
        assert_eq!(canvas.px[3], 0);
        let center_idx = ((canvas.h / 2) * canvas.w + (canvas.w / 2)) as usize * 4;
        assert!(canvas.px[center_idx + 3] > 150);
    }

    #[test]
    fn vice_city_progress_card_paints_rounded_canvas() {
        let canvas = paint_progress("Compiling pipelines", 312, 640, false, 1440);
        assert!(canvas.w > 350 && canvas.h > 70);
        assert_eq!(canvas.px[3], 0);
        let center_idx = ((canvas.h * 2 / 3) * canvas.w + (canvas.w / 2)) as usize * 4;
        assert!(canvas.px[center_idx + 3] > 150);
    }
}
