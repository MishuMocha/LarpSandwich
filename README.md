# LarpSandwich

> **Early Beta:** Only tested on one Windows x64 NVIDIA RTX machine so far. Feedback and issue reports from other hardware setups are very welcome!

General-purpose Windows x64 compatibility and translation runtime for Xbox Series (GDK) titles, built on [Larp More Better (`0.7.0-experimental`)](https://github.com/larp-more-better/larp-more-better/releases) with community ray-tracing, shader, memory, audio, camera, and HUD upgrades.

[Download for Windows x64](https://github.com/MishuMocha/LarpSandwich/releases/latest) | [Release notes](https://github.com/MishuMocha/LarpSandwich/releases) | [GPL-3.0 Source](https://github.com/MishuMocha/LarpSandwich) | [Credits and build lineage](https://github.com/MishuMocha/LarpSandwich/blob/main/CREDITS.md)

> **No proprietary title files, copyrighted game assets, or third-party vendor DLLs are included.** You must supply your own legally owned Xbox Series (GDK) title directory (and optionally your own NVIDIA DLSS / Streamline, AMD FSR, Intel XeSS, or ReShade DLLs).

---

## Who This Build Is For & Current Limitations

- **Who this is for:** Windows x64 players (primarily **NVIDIA RTX** users across 6 GB–16 GB+ GPUs) looking for an [`LMB 0.7.0-experimental`](https://github.com/larp-more-better/larp-more-better/releases) (`e6c0b959`) build with integrated community RT/shader/memory/camera patches, the restored Vice City F9/F10 HUDs, native DLSS 5 controls, and 12 curated presets out of the box.
- **Testing caveat:** This build has **only been tested on a single Windows x64 NVIDIA RTX machine** so far. While `larp.exe` is compiled with a portable `-C target-cpu=x86-64-v3` target (no CPU-specific PGO) and the launcher auto-detects each user's monitor resolution, VRAM card budget, and CPU worker count, other hardware combinations are untested.
- **What it lacks / known limitations:**
  - **No AMD or Intel GPU testing:** FSR, Intel XeSS (SR + FG), and built-in MVFG options are wired in the launcher and runtime, but have **not** been tested on AMD or Intel GPUs.
  - **Windows x64 only (`x86-64-v3` CPU with AVX2/FMA required):** No Linux or Proton build or packaging is provided.
  - **Single portable binary:** No separate Zen 5 (`larp-znver5.exe`) binary and no built-in auto-updater.
  - **No game assets or third-party vendor DLLs included:** You must provide your own legally owned Xbox Series (GDK) title directory and optional vendor DLLs (`bin\dlss\`, `bin\streamline\`, `bin\fsr\`, `bin\xess\`).
  - **Experimental toggles off by default:** DLSS 5 Neural Rendering, Reflex 2 Frame Warp, and Experimental RT are off by default and may cause visual artifacts or instability depending on drivers and hardware.

---

## First install

1. Extract the release (or clone this repository and build [`source/`](source/) per [CREDITS.md](CREDITS.md)) into a fresh folder.
2. Place required third-party runtime DLLs (`SDL3.dll`, MSVC runtime, and optional NVIDIA DLSS / Streamline, AMD FSR, or Intel XeSS libraries) in `bin\` (`bin\dlss\`, `bin\streamline\`, `bin\fsr\`, `bin\xess\`).
   - **Intel XeSS & XeSS Frame Generation (2x–4x)** works out of the box cross-vendor when `libxess.dll`, `libxess_fg.dll`, and `libxell.dll` (Intel XeSS SDK 3.0) are placed in `bin\xess\`.
3. Open `LarpSandwich.exe` (which launches [`launcher/LarpSandwich-Launcher.ps1`](launcher/LarpSandwich-Launcher.ps1)) and go to **PERFORMANCE → Game Installation Folder → BROWSE** to select your legally owned Xbox Series (GDK) title directory (containing `MicrosoftGame.config` or `game_scarlett_master.exe`).
4. Pick a graphics preset on the **GRAPHICS** tab (for example **Optimized**, **Smooth 30+**, **8GB Quality**, or **6GB Survival** depending on your GPU) and click **PLAY**.

### In-game controls

- **F9**: Cycle the restored **Vice City** performance HUD (Small → Detailed Card → Off). The Detailed Card shows GPU/resolution, upscaler/FG status, **FG pill**, 96-sample frame-time bar graph, rolling **AVG FPS / 1% Low / MAX FPS**, CPU time + draw calls, commit, segmented VRAM bar + pool breakdown, shared VRAM, and pipeline count.
- **F10**: Open the compact floating **Vice City** quick-settings panel (styled to match the F9 card, including live **DLSS 5 Neural Rendering** controls).
- **F6**: Toggle First-Person view (leaves **F7** free for Menyoo).
- **Ctrl+F12**: Write a local privacy-scrubbed bug repro bundle (screenshot, location, latest committed save, configs, and logs).

---

## Upgrading from an older install or LMB v0.6.x / v0.7.0

- Extract into a fresh folder and copy over your `data\` saves and `game-dir.txt`.
- First launch compiles shaders into `%LOCALAPPDATA%\larp\cache-v06\` (LMB `0.7.0`'s internal cache format will rebuild automatically on first run). You can also run **PERFORMANCE → Precompile Shader Cache** in the launcher before playing.
- Keep the **25 Fidelity RT shadow & branch-fix `.dxil` files** in `bin\shader-replace\` (used automatically with `shader_replace = auto`). All other shaders use native translation.

---

## What's new in LarpSandwich

### HUD, Controls & Launcher
- **Restored Vice City F9 & F10 HUDs**: Matching frosted dark-plum floating cards with sunset top bars — compact **F9** performance card (with **AVG FPS**, **1% low**, **MAX FPS**, draw calls, and VRAM pool breakdown) plus matching floating **F10** quick-settings box.
- **WPF Desktop Launcher ([`LarpSandwich-Launcher.ps1`](launcher/LarpSandwich-Launcher.ps1) via `LarpSandwich.exe`)**: Auto-detects monitor resolution, recommended VRAM card budget, and CPU worker count; syncs bidirectionally with `settings.ini`; and includes per-setting descriptions, offline shader precompile, camera FOV / crowd / traffic controls, and curated presets.
- **Sniper zoom & camera QoL** *(DarlingLucia v2.4.20)*: Mouse-wheel sniper scope zoom without accidentally opening the phone, separate 1P/3P on-foot and vehicle FOV sliders, mouse head-turn smoothing (`LARP_MOUSE_SMOOTH=auto`), and live crowd/traffic scaling.

### Ray Tracing, Shaders & Visuals
- **RT reflections, shadows & branch-mip fixes** *(Fidelity)*:
  - Raw Reflections bypass for DLSS Ray Reconstruction (skips redundant pre-denoising spatial blur when `ray_reconstruction = on` so RR reconstructs directly from sharp RT hits, with pooled/aliased guide safety in `dlss.rs`).
  - Pixel-shader branch mip detail preservation (`LARP_QUAD_BRANCHES`) keeping road normals and specular highlights crisp.
  - Upgraded RT sun shadows with real leaf/fence alpha cutouts and 4-ray supersampling above Low, plus night-time RT local-light shadow denoiser fix via `bin\shader-replace\`.
- **14 hand-optimized shaders** *(Kelvaroq 0.3.1)*: Optimized HLSL translations for volumetrics, clouds, lighting, and composite passes, plus leaner mesh geometry output handling and background GPU memory cleanup.
- **Native DLSS 5 Neural Rendering & TrueKeys**: Native NGX DLSS 5 support (`Off` / `Native`, working resolution, model preset, intensity, surface detail, local contrast, and skin detail) in both the launcher and F10 menu, plus F6 First-Person and TrueKeys input improvements.

### Memory, CPU & Frame Pacing
- **Streaming headroom, recycled queries & RT cache** *(VIctory Suspect, VODKA v0.7.6/v0.7.7, Delusion 2.0)*: Scales DirectStorage staging headroom to 128 MiB on 20+ GiB RAM systems (64 MiB on 14+ GiB), recycles GPU timestamp query pools, shards the RT acceleration-structure prebuild memo across 32 buckets, and isolates memory pool locks by type.
- **GPU-side UAV writes & cutscene FG gating** *(Darner)*: Keeps large GPU shader writes on-card rather than reading back to RAM (`wcnoback`) and automatically pauses Frame Generation during full-screen Bink cutscenes (`LARP_MOVIE_GATE`).
- **Built on LMB `0.7.0-experimental` (`e6c0b959`)**: Inherits native `insertq` SSE2 thunks, proactive background VRAM trimmer (`LARP_VRAM_TRIM`), `E_OUTOFMEMORY` emergency reclaim & retry (`LARP_COMMIT_GIVE_BACK`), shared `ownedslab` / `placedrt`, DLSS reactive/transparency mask combiner, pause-menu Settings & Exit, offline achievements, native C `libopus` (`LARP_OPUS=lib` with pure-Rust fallback), and per-shader tuning (`bin\shader_tune_table.json`).

---

## Graphics Presets

| Preset | Profile & Res | Upscaling & RR | Key Settings & Target |
|---|---|---|---|
| **Optimized** | Series X · Native Res | DLSS (L) Quality · RR On · DLSS 5 Off | Default GI/Lighting, High Refl/BVH/POM/SSS/Decals/WaterWaves/GrassShadows, Medium DirShadows/Volumetrics, Low Local/SoftShadows, Ultra Textures/Imposters, TreeTess Off, DoF/Vignette/MB Off |
| **Smooth 30+** | Series X · Native Res | DLSS (L) Balanced · RR On · DLSS 5 Off | Same tuned balance as **Optimized** with **Balanced** upscaling for higher baseline FPS |
| **PS5 Pro** | Series X · Native Res | DLSS Quality · RR On | Ultra BVH, High GI/Refl/Lighting/Volumetrics/Tess/Water/Particles/Mirrors/POM/SSS/Grass & Soft Shadows, Low Dir/Local/RTDir Shadows, Medium TexStreaming, TreeTess & PartShadows On, DoF/Vignette/MB Off |
| **8GB Quality** | Series S · 1920×1080 | DLSS (L) Quality · RR On · FG Off | Real 8 GB GPU target (`6800` MB card budget, `3584` MB stream budget, 75% crowds/traffic); High GI/Refl/Lighting/BVH/POM/SSS/Water/Mirrors, Medium DirShadows/Volumetrics/TexStreaming |
| **6GB Survival** | Series S · 1920×1080 | DLSS (L) Performance · RR On · FG Off | Sub-6 GB VRAM target (`5200` MB card budget, `2560` MB stream budget, 25% crowds/traffic, dry DSP reverb); Medium GI/Lighting/TexStreaming, Low RT/Shadows/Volumetrics, 0.25× Object/Grass LOD |
| **Potato** | Series S · Native Res | DLSS (L) Performance · RR Off · DLSS 5 Off | Max FPS & minimal footprint; Medium GI/Lighting, Low RT/Shadows/TexStreaming/POM/SSS/Volumetrics, 0.25× Object/Grass LOD, 50% crowds/traffic, dry DSP reverb |
| **Low** | Series S · Native Res | DLSS (L) Performance · RR On · DLSS 5 Off | Medium GI/Lighting/DirShadows/LocalShadows/TexStreaming, Low Refl/BVH/Volumetrics, POM/SSS Off, 0.5× Object/Grass LOD, dry DSP reverb |
| **Medium** | Series S · Native Res | DLSS (L) Balanced · RR On · DLSS 5 Off | Balanced Series S baseline; Medium across GI/Refl/Lighting/BVH/Shadows/Volumetrics/POM/SSS, High TexStreaming, TreeTess Off |
| **High** | Series X · Native Res | DLSS (L) Quality · RR On · DLSS 5 Off | Series X stock-plus; Default GI/Lighting/Shadows/Volumetrics, High Refl/BVH/POM/SSS/Decals/WaterWaves, Ultra Textures/Imposters, TreeTess Off |
| **Ultra** | Series X · Native Res | DLSS (L) Ultra Quality · RR On · DLSS 5 Off | High GI/Refl/Lighting/BVH/Dir & Local Shadows/POM/SSS/Tess/Particles/Mirrors, Ultra Textures/Imposters, 1.5× Object LOD, `LARP_TREES_ABOVE_RETAIL=1`, TreeTess Off |
| **Cinematic** | Series X · Native Res | DLSS (L) Ultra Quality · RR On · DLSS 5 Off | Max native fidelity; Ultra BVH/DirShadows/Textures/POM/SSS/Decals/Imposters/Tess/Particles/Grass & Soft Shadows, High GI/Refl/Lighting/LocalShadows/Mirrors, 1.5× Object/Grass LOD, `LARP_TREES_ABOVE_RETAIL=1` |
| **Custom** | User-defined | User-defined | Automatically selected whenever you tweak individual options on the **GRAPHICS** tab |

---

## Graphics and launcher notes

- **NVIDIA drivers**: Use a current driver; older drivers can cause crashes or DLSS / Frame Generation artifacts.
- **Frame Generation & Reflex 2 Frame Warp**: On the **UPSCALING & RR** tab, choose between **DLSS** (2x–6x, NVIDIA RTX with `streamline` or `larp` pacing), **Intel XeSS FG** (2x–4x cross-vendor with `bin\xess\libxess_fg.dll` + `libxell.dll`), **AMD FSR FG** (2x cross-vendor with `bin\fsr\`), or **MVFG** (built-in motion-vector FG up to 6x on any GPU with no extra DLLs). Reflex 2 Frame Warp is experimental and off by default.
- **DLSS 5 Neural Rendering**: Experimental native NGX implementation (`Off` or `Native`), controlled on the **DLSS 5** launcher tab and live in the **F10** menu (no external DLSS 5 Manager or ReShade hook needed; requires `nvngx_dlssnr.dll` when enabled). Leave on **Off** for vanilla rendering.
- **Experimental RT**: Opt-in and off by default (`LARP_RT_EXPERIMENTAL`, `LARP_RT_GI_ULTRA`), because forcing unfinished title Ultra tiers can over-brighten interiors or cause artifacts.
- **Replacement shaders (`bin\shader-replace\`)**: `shader_replace = auto` loads `.dxil` replacements from `bin\shader-replace\` when present and translates all other shaders natively.

---

## Integrity and credits

- Licensed under **GPL-3.0-or-later** — see [`LICENSE.txt`](LICENSE.txt).
- Upstream lineage: [`larp-frontier`](https://git.gtahub.st/cuddlyblanket/larp-frontier) by CuddlyBlanket → [`larp-more-better`](https://github.com/larp-more-better/larp-more-better) (`0.7.0-experimental`, commit `e6c0b959`).
- Full contributor credits and exact source build instructions are in [`CREDITS.md`](CREDITS.md).
- Engine Rust workspace is in [`source/`](source/) (`Cargo.toml`, `crates/`, `apps/`) and the Windows PowerShell launcher is [`launcher/LarpSandwich-Launcher.ps1`](launcher/LarpSandwich-Launcher.ps1) (launched via [`launcher/stub/`](launcher/stub/) → `LarpSandwich.exe`).
