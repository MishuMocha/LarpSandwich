Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class LarpTaskbarIcon {
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string AppID);
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern IntPtr LoadImage(IntPtr hInst, string lpszName, uint uType, int cxDesired, int cyDesired, uint fuLoad);
    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
}
"@ -ErrorAction SilentlyContinue
    [void][LarpTaskbarIcon]::SetCurrentProcessExplicitAppUserModelID("LarpSandwich.Launcher")
} catch {}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root = if ($env:LARPSANDWICH_ROOT -and (Test-Path $env:LARPSANDWICH_ROOT)) { $env:LARPSANDWICH_ROOT } elseif ((Split-Path -Leaf $ScriptDir) -ieq "launcher") { Split-Path -Parent $ScriptDir } else { $ScriptDir }
$Bin = Join-Path $Root "bin"
$SettingsPath = Join-Path $Root "launcher-settings.json"
$GameDirFile = Join-Path $Root "game-dir.txt"
$HdrPeakOptions  = @("Auto", "400", "600", "800", "1000", "1500", "2000", "4000")
$HdrPaperOptions = @("Auto", "80", "100", "150", "203", "250", "300", "400")

function Get-NativeResolution {
    try {
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $res = "$($b.Width)x$($b.Height)"
        if ($res -in @("1920x1080", "2560x1440", "3440x1440", "3840x2160")) { return $res }
        if ($b.Width -ge 3840 -or $b.Height -ge 2160) { return "3840x2160" }
        if ($b.Width -ge 3440) { return "3440x1440" }
        if ($b.Width -ge 2560 -or $b.Height -ge 1440) { return "2560x1440" }
        return "1920x1080"
    } catch {
        return "1920x1080"
    }
}

function Get-DetectedVramMb {
    try {
        $qw = (Get-ItemProperty "HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*" -Name "HardwareInformation.qwMemorySize" -ErrorAction SilentlyContinue |
            Where-Object { $_."HardwareInformation.qwMemorySize" -gt 0 } |
            Sort-Object "HardwareInformation.qwMemorySize" -Descending |
            Select-Object -First 1)."HardwareInformation.qwMemorySize"
        if ($qw -gt 0) { return [int]($qw / 1MB) }
    } catch {}
    return 0
}

function Get-RecommendedCardBudget {
    try {
        $qw = (Get-ItemProperty "HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*" -Name "HardwareInformation.qwMemorySize" -ErrorAction SilentlyContinue |
            Where-Object { $_."HardwareInformation.qwMemorySize" -gt 0 } |
            Sort-Object "HardwareInformation.qwMemorySize" -Descending |
            Select-Object -First 1)."HardwareInformation.qwMemorySize"
        if ($qw -gt 0) {
            $gb = [math]::Round($qw / 1GB)
            if ($gb -le 6)  { return 5200 }
            if ($gb -le 8)  { return 6800 }
            if ($gb -le 10) { return 8200 }
            if ($gb -le 12) { return 9600 }
            if ($gb -le 16) { return 12800 }
            if ($gb -le 20) { return 16000 }
            return 20000
        }
    } catch {}
    return 8000
}

function Get-RecommendedWorkers {
    try {
        return [Math]::Max(4, [Math]::Min(12, [int]([Environment]::ProcessorCount / 2)))
    } catch {
        return 6
    }
}

# VRAM Target slider range: up to the detected card's memory minus ~1 GB for Windows and other apps
# (at least 10700 so the old range still fits; at most 32000).
$script:VramMb = Get-DetectedVramMb
$CardBudgetMax = if ($script:VramMb -gt 0) { [int]([Math]::Min(32000, [Math]::Max(10700, [Math]::Floor(($script:VramMb - 1000) / 100) * 100))) } else { 24000 }

# The preset a new install starts on, by the card's memory: Optimized's ultra texture streaming
# overflows 8 GB cards indoors (a 3070 went from ~24 to ~7 fps entering an interior).
function Get-DefaultPreset {
    if ($script:VramMb -gt 0 -and $script:VramMb -le 6656) { return "6GB Survival" }
    if ($script:VramMb -gt 0 -and $script:VramMb -le 8704) { return "8GB Quality" }
    return "Optimized"
}

# 8 GB VRAM Guard: on cards of 8 GB or less, whatever the preset, keep texture streaming at medium
# or below and the mip bias at the game's own, the two settings that push such cards past their budget.
function Test-VramGuard {
    return ($script:Cfg.VramGuard -eq "On" -and $script:VramMb -gt 0 -and $script:VramMb -le 8704)
}

$Defaults = [ordered]@{
    Console           = "series-x"
    Resolution        = (Get-NativeResolution)
    DisplayMode       = "borderless"
    FrameRate         = "unlimited"
    Upscaler          = "dlss"
    UpscalerScale     = "quality"
    DlssPreset        = "L"
    RayReconstruction = "On"
    RrPreset          = "default"
    FgMode            = "off"
    FgGenerator       = "dlss"
    FgBackend         = "streamline"
    SlBuffers         = "2"
    Reflex            = "on"
    Dlss5Mode         = "Off"
    Dlss5Scale        = "75%"
    Dlss5Preset       = "Default"
    Dlss5Intensity    = 100
    Dlss5Structure    = 100
    Dlss5LocalTone    = 0
    Dlss5Skin         = 100
    CardBudget        = (Get-RecommendedCardBudget)
    CacheDir          = ""
    PlaceCapPct       = 40
    CardCopyMb        = 384
    AliasShare        = "On"
    Workers           = (Get-RecommendedWorkers)
    PreloadMode       = "smart"
    CpuOptFlags       = "On"
    SendAsPrepared    = "Off"
    BackgroundFps     = "Off"
    TlasFastTrace     = "On"
    SkipIntro         = "On"
    PadFirstPerson    = "off"
    MouseSmooth       = "auto"
    DsHaptics         = "On"
    DsSpeaker         = "Off"
    DsPoliceRadio     = "Off"
    WeatherFix        = "Off"
    ModLoader         = "On"
    VramGuard         = "On"
    TreeTessFix       = "pending"
    HeatHaze          = "On"
    Hdr               = "Off"
    HdrAutoSwitch     = "On"
    HdrPeakNits       = "Auto"
    HdrPaperWhite     = "Auto"
    EnableLog         = "On"
    # Graphics tab (synced bidirectionally with data\7952987A\settings.ini)
    GfxPreset         = (Get-DefaultPreset)
    GfxGi             = "default"
    GfxReflections    = "high"
    GfxLighting       = "default"
    GfxDirShadows     = "medium"
    GfxLocalShadows   = "low"
    GfxRtDirShadows   = "default"
    GfxRtLocalShadows = "default"
    GfxVolumetrics    = "medium"
    GfxTexStreaming   = "ultra"
    GfxPom            = "high"
    GfxSss            = "high"
    GfxDecals         = "high"
    GfxBvh            = "high"
    GfxWaterWaves     = "high"
    GfxTrees          = "default"
    GfxImposters      = "ultra"
    GfxDof            = "off"
    GfxVignette       = "off"
    GfxMotionBlur     = "off"
    GfxSharpening     = "off"
    GfxMipBias        = "-0.5"
    # Extra LOD/tessellation/shadow knobs (controlled by presets & synced to settings.ini)
    GfxLodScale       = "default"
    GfxGrassLod       = "default"
    GfxTessellation   = "default"
    GfxTreeTess       = "off"
    GfxWaterTess      = "default"
    GfxWaterQuality   = "default"
    GfxParticles      = "default"
    GfxMirrors        = "default"
    GfxGrassShadows   = "high"
    GfxPartShadows    = "default"
    GfxSoftShadows    = "low"
}

function Get-TitleSettingsIniPaths {
    $dataDir = Join-Path $Root "data"
    $paths = @()
    if (Test-Path $dataDir) {
        $paths = @(Get-ChildItem -Path $dataDir -Directory -ErrorAction SilentlyContinue |
            ForEach-Object { Join-Path $_.FullName "settings.ini" } |
            Where-Object { Test-Path $_ })
    }
    if ($paths.Count -eq 0) {
        $paths = @(Join-Path $dataDir "7952987A\settings.ini")
    }
    return $paths
}

function Convert-IniScaleToLauncher($val) {
    switch ($val.Trim().ToLowerInvariant()) {
        "native"            { return "dlaa" }
        "ultra quality"     { return "ultra_quality" }
        "quality"           { return "quality" }
        "balanced"          { return "balanced" }
        "performance"       { return "performance" }
        "ultra performance" { return "ultra_performance" }
        default             { return $null }
    }
}

function Convert-LauncherScaleToIni($val) {
    switch ($val.Trim().ToLowerInvariant()) {
        "dlaa"              { return "native" }
        "native"            { return "native" }
        "ultra_quality"     { return "ultra quality" }
        "ultra quality"     { return "ultra quality" }
        "quality"           { return "quality" }
        "balanced"          { return "balanced" }
        "performance"       { return "performance" }
        "ultra_performance" { return "ultra performance" }
        "ultra performance" { return "ultra performance" }
        default             { return "balanced" }
    }
}

function Read-TitleSettingsIniIntoCfg($cfg) {
    $ini = Get-TitleSettingsIniPaths | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $ini) { return }
    try {
        foreach ($line in (Get-Content -Path $ini -ErrorAction SilentlyContinue)) {
            $t = $line.Trim()
            if (-not $t -or $t.StartsWith(";") -or $t.StartsWith("#") -or $t.StartsWith("[")) { continue }
            $idx = $t.IndexOf("=")
            if ($idx -lt 1) { continue }
            $k = $t.Substring(0, $idx).Trim().ToLowerInvariant()
            $v = ($t.Substring($idx + 1) -split '[;#]', 2)[0].Trim()
            if (-not $v -or $v.Equals("default", [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            switch ($k) {
                "upscaler" {
                    $vl = $v.ToLowerInvariant()
                    if ($vl -eq "dlss-rr") { $cfg.Upscaler = "dlss"; $cfg.RayReconstruction = "On" }
                    elseif ($vl -in @("dlss", "fsr", "xess", "off")) { $cfg.Upscaler = $vl }
                }
                "upscaler_mode" {
                    $mapped = Convert-IniScaleToLauncher $v
                    if ($mapped) { $cfg.UpscalerScale = $mapped }
                }
                "frame_generation" {
                    if ($cfg.FgGenerator -ne "xess") {
                        $vl = $v.ToLowerInvariant()
                        if ($vl -in @("off", "2x", "3x", "4x", "5x", "6x")) { $cfg.FgMode = $vl }
                    }
                }
                "frame_generator" {
                    if ($cfg.FgGenerator -ne "xess") {
                        $vl = $v.ToLowerInvariant()
                        if ($vl -in @("dlss", "fsr", "mvfg", "skodar")) { $cfg.FgGenerator = $vl }
                    }
                }
                "frame_rate" {
                    # The launcher writes "unlimited" (the runtime paces fixed caps itself); a number
                    # here was picked in F10 and is taken over as the launcher's cap.
                    $vl = $v.ToLowerInvariant()
                    if ($vl -in @("30", "40", "60", "120", "240")) { $cfg.FrameRate = $vl }
                }
                "reflex" {
                    $vl = $v.ToLowerInvariant()
                    if ($vl -in @("on", "boost", "off")) { $cfg.Reflex = $vl }
                }
                "neural_rendering" {
                    $vl = $v.ToLowerInvariant()
                    if ($vl -eq "on") { $cfg.Dlss5Mode = "Native" }
                    elseif ($vl -eq "off") { $cfg.Dlss5Mode = "Off" }
                }
                "neural_rendering_scale" {
                    if ($v -in @("100%", "75%", "50%")) { $cfg.Dlss5Scale = $v }
                }
                "global_illumination_quality"    { $cfg.GfxGi = $v.ToLowerInvariant() }
                "reflection_quality"             { $cfg.GfxReflections = $v.ToLowerInvariant() }
                "lighting_quality"               { $cfg.GfxLighting = $v.ToLowerInvariant() }
                "directional_shadow_quality"     { $cfg.GfxDirShadows = $v.ToLowerInvariant() }
                "local_shadow_quality"           { $cfg.GfxLocalShadows = $v.ToLowerInvariant() }
                "rt_directional_shadows"         { $cfg.GfxRtDirShadows = $v.ToLowerInvariant() }
                "rt_local_shadows"               { $cfg.GfxRtLocalShadows = $v.ToLowerInvariant() }
                "volumetrics_quality"            { $cfg.GfxVolumetrics = $v.ToLowerInvariant() }
                "texture_streaming_quality"      { $cfg.GfxTexStreaming = $v.ToLowerInvariant() }
                "pom_quality"                    { $cfg.GfxPom = $v.ToLowerInvariant() }
                "subsurface_scatter_quality"     { $cfg.GfxSss = $v.ToLowerInvariant() }
                "decal_quality"                  { $cfg.GfxDecals = $v.ToLowerInvariant() }
                "bvh_quality"                    { $cfg.GfxBvh = $v.ToLowerInvariant() }
                "water_surface_wave_sim_quality" { $cfg.GfxWaterWaves = $v.ToLowerInvariant() }
                "tree_quality"                   { $cfg.GfxTrees = $v.ToLowerInvariant() }
                "imposter_quality"               { $cfg.GfxImposters = $v.ToLowerInvariant() }
                "depth_of_field"                 { $cfg.GfxDof = $v.ToLowerInvariant() }
                "vignette"                       { $cfg.GfxVignette = $v.ToLowerInvariant() }
                "motion_blur"                    { $cfg.GfxMotionBlur = $v.ToLowerInvariant() }
                "upscaler_sharpening"            { $cfg.GfxSharpening = $v.ToLowerInvariant() }
                "manual_mip_bias"                { $cfg.GfxMipBias = $v.ToLowerInvariant() }
                "lod_scale"                      { $cfg.GfxLodScale = $v.ToLowerInvariant() }
                "grass_lod"                      { $cfg.GfxGrassLod = $v.ToLowerInvariant() }
                "tessellation"                   { $cfg.GfxTessellation = $v.ToLowerInvariant() }
                "tree_tessellation_enabled"      { $cfg.GfxTreeTess = $v.ToLowerInvariant() }
                "water_tessellation_quality"     { $cfg.GfxWaterTess = $v.ToLowerInvariant() }
                "water_quality"                  { $cfg.GfxWaterQuality = $v.ToLowerInvariant() }
                "particle_quality"               { $cfg.GfxParticles = $v.ToLowerInvariant() }
                "mirror_quality"                 { $cfg.GfxMirrors = $v.ToLowerInvariant() }
                "shadow_grass_shadows"           { $cfg.GfxGrassShadows = $v.ToLowerInvariant() }
                "shadow_particle_shadows"        { $cfg.GfxPartShadows = $v.ToLowerInvariant() }
                "shadow_soft_shadows"            { $cfg.GfxSoftShadows = $v.ToLowerInvariant() }
            }
        }
    } catch {}
}

function Sync-TitleSettingsIni {
    $c = $script:Cfg
    $fr = $c.FrameRate
    if ($fr -notin @("unlimited", "30", "40", "60", "120", "240")) { $fr = "120" }
    $updates = [ordered]@{
        # Always uncapped in the title: a fixed cap is held by the runtime alone (LARP_FRAME_CAP with
        # phase-locked pacing). Two limiters at once (the title's timer and ours) made 30 fps judder.
        "frame_rate"                     = "unlimited"
        "upscaler"                       = $(if ($c.Upscaler -eq "dlss" -and $c.RayReconstruction -eq "On") { "dlss-rr" } else { $c.Upscaler })
        "upscaler_mode"                  = (Convert-LauncherScaleToIni $c.UpscalerScale)
        "frame_generation"               = $(if ($c.FgMode -eq "off" -or $c.FgGenerator -eq "xess") { "off" } elseif ($c.FgGenerator -eq "fsr") { "2x" } else { $c.FgMode })
        "frame_generator"                = $(if ($c.FgGenerator -in @("dlss", "fsr", "mvfg", "skodar")) { $c.FgGenerator } else { "dlss" })
        "overlay_style"                  = "classic"
        "upscaler_sharpening"            = $c.GfxSharpening
        "reflex"                         = $c.Reflex
        "neural_rendering"               = $(if ($c.Dlss5Mode -eq "Native") { "on" } else { "off" })
        "neural_rendering_scale"         = $c.Dlss5Scale
        "global_illumination_quality"    = $c.GfxGi
        "reflection_quality"             = $c.GfxReflections
        "lighting_quality"               = $c.GfxLighting
        "directional_shadow_quality"     = $c.GfxDirShadows
        "local_shadow_quality"           = $c.GfxLocalShadows
        "rt_directional_shadows"         = $c.GfxRtDirShadows
        "rt_local_shadows"               = $c.GfxRtLocalShadows
        "volumetrics_quality"            = $c.GfxVolumetrics
        "texture_streaming_quality"      = $c.GfxTexStreaming
        "pom_quality"                    = $c.GfxPom
        "subsurface_scatter_quality"     = $c.GfxSss
        "decal_quality"                  = $c.GfxDecals
        "bvh_quality"                    = $c.GfxBvh
        "water_surface_wave_sim_quality" = $c.GfxWaterWaves
        "tree_quality"                   = $c.GfxTrees
        "imposter_quality"               = $c.GfxImposters
        "depth_of_field"                 = $c.GfxDof
        "vignette"                       = $c.GfxVignette
        "motion_blur"                    = $c.GfxMotionBlur
        "manual_mip_bias"                = $c.GfxMipBias
        "lod_scale"                      = $c.GfxLodScale
        "grass_lod"                      = $c.GfxGrassLod
        "tessellation"                   = $c.GfxTessellation
        "tree_tessellation_enabled"      = $c.GfxTreeTess
        "water_tessellation_quality"     = $c.GfxWaterTess
        "water_quality"                  = $c.GfxWaterQuality
        "particle_quality"               = $c.GfxParticles
        "mirror_quality"                 = $c.GfxMirrors
        "shadow_grass_shadows"           = $c.GfxGrassShadows
        "shadow_particle_shadows"        = $c.GfxPartShadows
        "shadow_soft_shadows"            = $c.GfxSoftShadows
        "texture_detail"                 = $(if ($c.GfxPreset -eq "Potato") { "2 levels down" } elseif ($c.GfxPreset -in @("6GB Survival", "Low")) { "1 level down" } elseif ($c.GfxPreset -eq "Cinematic") { "full" } else { "default" })
        "tex_lod_scale_global"           = $(if ($c.GfxPreset -eq "Potato") { "0.25" } elseif ($c.GfxPreset -in @("6GB Survival", "Low")) { "0.5" } elseif ($c.GfxPreset -eq "Cinematic") { "2" } else { "default" })
        "ped_max_texture_quality"        = $(if ($c.GfxPreset -eq "Cinematic") { "ultra" } elseif ($c.GfxPreset -in @("PS5 Pro", "Ultra", "8GB Quality")) { "high" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival", "Low")) { "low" } else { "default" })
        "ped_prop_max_texture_quality"   = $(if ($c.GfxPreset -eq "Cinematic") { "ultra" } elseif ($c.GfxPreset -in @("PS5 Pro", "Ultra")) { "high" } elseif ($c.GfxPreset -eq "8GB Quality") { "medium" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival", "Low")) { "low" } else { "default" })
        "vehicle_max_texture_quality"    = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic")) { "ultra" } elseif ($c.GfxPreset -in @("Ultra", "8GB Quality")) { "high" } elseif ($c.GfxPreset -eq "Potato") { "low" } elseif ($c.GfxPreset -in @("6GB Survival", "Low")) { "medium" } else { "default" })
        "vehicle_hd_count"               = $(if ($c.GfxPreset -eq "Cinematic") { "4" } elseif ($c.GfxPreset -in @("PS5 Pro", "8GB Quality")) { "2" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "0" } else { "default" })
        "weapon_max_texture_quality"     = $(if ($c.GfxPreset -eq "Cinematic") { "ultra" } elseif ($c.GfxPreset -in @("PS5 Pro", "8GB Quality")) { "medium" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival", "Low")) { "low" } else { "default" })
        "volumetrics_lighting_quality"   = $(if ($c.GfxPreset -in @("PS5 Pro", "Optimized", "Smooth 30+", "8GB Quality")) { "medium" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "volumetrics_raymarch_resolution_unclamped" = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic")) { "on" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "off" } else { "default" })
        "water_lighting_quality"         = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic", "8GB Quality")) { "high" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "water_simulation_quality"       = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic", "8GB Quality")) { "high" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "water_reflection_ssr"           = $(if ($c.GfxPreset -in @("Potato", "6GB Survival")) { "off" } else { "default" })
        "shadow_alpha_shadow_quality"    = $(if ($c.GfxPreset -eq "Cinematic") { "ultra" } elseif ($c.GfxPreset -in @("PS5 Pro", "Optimized", "Smooth 30+", "Ultra", "8GB Quality")) { "high" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "shadow_alpha_tinted_shadows"    = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic", "8GB Quality")) { "on" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "off" } else { "default" })
        "ssro_sample_count"              = $(if ($c.GfxPreset -eq "Cinematic") { "8" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "1" } else { "default" })
        "water_reflection_res_x"         = $(if ($c.GfxPreset -eq "Cinematic") { "2048" } elseif ($c.GfxPreset -in @("Optimized", "Ultra")) { "1024" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "256" } else { "default" })
        "water_reflection_res_y"         = $(if ($c.GfxPreset -eq "Cinematic") { "1024" } elseif ($c.GfxPreset -in @("Optimized", "Ultra")) { "512" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "128" } else { "default" })
        "shadow_long_shadows"            = $(if ($c.GfxPreset -in @("PS5 Pro", "Optimized", "Smooth 30+", "8GB Quality")) { "on" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "off" } else { "default" })
        "directional_screen_space_shadow_quality" = $(if ($c.GfxPreset -in @("PS5 Pro", "Optimized", "Smooth 30+", "8GB Quality")) { "2" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "0" } else { "default" })
        "world_height_shadow_quality"    = $(if ($c.GfxPreset -in @("Potato", "6GB Survival")) { "0" } else { "default" })
        "fur_display_quality"            = $(if ($c.GfxPreset -in @("PS5 Pro", "Optimized", "Smooth 30+", "Ultra", "Cinematic", "8GB Quality")) { "high" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "hair_gpu_memory_budget"         = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic")) { "high" } elseif ($c.GfxPreset -eq "8GB Quality") { "medium" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "hair_simulation_quality"        = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic")) { "high" } elseif ($c.GfxPreset -eq "8GB Quality") { "medium" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "deepsurface_quality"            = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic", "8GB Quality")) { "high" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "alpha_transmission"             = $(if ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "vrs_enabled"                    = $(if ($c.GfxPreset -in @("PS5 Pro", "Potato", "6GB Survival", "8GB Quality")) { "on" } else { "default" })
        "map_msaa"                       = $(if ($c.GfxPreset -eq "PS5 Pro") { "on" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "off" } else { "default" })
        "timecycle_quality"              = $(if ($c.GfxPreset -eq "PS5 Pro") { "medium" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "rt_lod_light_shadows"           = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic")) { "on" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "off" } else { "default" })
        "rt_dynamic_shadows"             = $(if ($c.GfxPreset -in @("PS5 Pro", "Cinematic")) { "on" } else { "default" })
        "texture_quality"                = $(if ($c.GfxPreset -in @("PS5 Pro", "8GB Quality")) { "high" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "low" } else { "default" })
        "async_compute_enabled"          = $(if ($c.GfxPreset -in @("PS5 Pro", "Potato", "6GB Survival")) { "on" } else { "default" })
        "damage_models_enabled"          = $(if ($c.GfxPreset -eq "PS5 Pro") { "on" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "off" } else { "default" })
        "decoration_resolution_shift"    = $(if ($c.GfxPreset -eq "PS5 Pro") { "0" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "3" } else { "default" })
        "lens_flares_screen_res_div_exponent" = $(if ($c.GfxPreset -in @("Potato", "6GB Survival")) { "4" } else { "default" })
        "small_cull_threshold"           = $(if ($c.GfxPreset -in @("Potato", "6GB Survival")) { "4" } else { "default" })
        "max_tex_upgrades_per_frame"     = $(if ($c.GfxPreset -eq "Potato") { "2" } elseif ($c.GfxPreset -eq "6GB Survival") { "10" } else { "default" })
        "graphics_quality_preset"        = $(if ($c.GfxPreset -eq "PS5 Pro") { "3" } elseif ($c.GfxPreset -in @("Potato", "6GB Survival")) { "0" } else { "default" })
        "desired_fps"                    = $(if ($c.GfxPreset -in @("PS5 Pro", "Potato", "6GB Survival")) { "60" } else { "default" })
    }
    if (Test-VramGuard) {
        if ($updates["texture_streaming_quality"] -in @("high", "ultra")) { $updates["texture_streaming_quality"] = "medium" }
        if ($updates["manual_mip_bias"] -in @("-0.5", "-0.25")) { $updates["manual_mip_bias"] = "default" }
    }
    foreach ($iniPath in (Get-TitleSettingsIniPaths)) {
        $dir = Split-Path $iniPath -Parent
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        $lines = New-Object System.Collections.Generic.List[string]
        if (Test-Path $iniPath) {
            foreach ($l in (Get-Content -Path $iniPath -Encoding UTF8)) { $lines.Add($l) }
        } else {
            $lines.Add("[picture]")
        }
        foreach ($key in $updates.Keys) {
            $val = $updates[$key]
            $foundIdx = -1
            for ($i = $lines.Count - 1; $i -ge 0; $i--) {
                $t = $lines[$i].Trim()
                if (-not $t -or $t.StartsWith(";") -or $t.StartsWith("#") -or $t.StartsWith("[")) { continue }
                $eq = $t.IndexOf("=")
                if ($eq -gt 0 -and $t.Substring(0, $eq).Trim().Equals($key, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $foundIdx = $i
                    break
                }
            }
            if ($foundIdx -ge 0) {
                $orig = $lines[$foundIdx]
                $eq = $orig.IndexOf("=")
                $rhs = $orig.Substring($eq + 1)
                $commentMatch = [regex]::Match($rhs, '([;#].*)$')
                if ($commentMatch.Success) {
                    $lines[$foundIdx] = "$key = $val $($commentMatch.Groups[1].Value.TrimEnd())"
                } else {
                    $lines[$foundIdx] = "$key = $val"
                }
            } else {
                $picIdx = -1
                for ($i = 0; $i -lt $lines.Count; $i++) {
                    if ($lines[$i].Trim().Equals("[picture]", [System.StringComparison]::OrdinalIgnoreCase)) {
                        $picIdx = $i
                        break
                    }
                }
                if ($picIdx -lt 0) {
                    if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -ne "") { $lines.Add("") }
                    $lines.Add("[picture]")
                    $lines.Add("$key = $val")
                } else {
                    $insertAt = $picIdx + 1
                    for ($j = $picIdx + 1; $j -lt $lines.Count; $j++) {
                        if ($lines[$j].Trim().StartsWith("[")) { break }
                        $insertAt = $j + 1
                    }
                    $lines.Insert($insertAt, "$key = $val")
                }
            }
        }
        [System.IO.File]::WriteAllLines($iniPath, $lines, (New-Object System.Text.UTF8Encoding($false)))
    }
}

function Load-Settings {
    $cfg = [ordered]@{}
    foreach ($k in $Defaults.Keys) { $cfg[$k] = $Defaults[$k] }
    if (Test-Path $SettingsPath) {
        try {
            $json = Get-Content $SettingsPath -Raw | ConvertFrom-Json
            foreach ($k in $Defaults.Keys) {
                $v = $json.$k
                if ($null -ne $v) {
                    if ($v -is [bool]) { $cfg[$k] = $(if ($v) { "On" } else { "Off" }) }
                    elseif ($Defaults[$k] -is [int]) { $cfg[$k] = [int]$v }
                    else { $cfg[$k] = [string]$v }
                }
            }
            if ($null -eq $json.Dlss5Mode -and $null -ne $json.Dlss5Enabled) {
                $cfg.Dlss5Mode = if ($json.Dlss5Enabled -eq "Off" -or $json.Dlss5Enabled -eq $false) { "Off" } else { "Native" }
                if ($cfg.Dlss5Mode -eq "Native" -and $cfg.Dlss5LocalTone -eq 100) {
                    $cfg.Dlss5LocalTone = 0
                }
            }
            if ($cfg.Dlss5Mode -notin @("Native", "Off")) { $cfg.Dlss5Mode = "Off" }
            if ($cfg.FgBackend -notin @("streamline", "larp")) { $cfg.FgBackend = "streamline" }
            if ($cfg.PadFirstPerson -notin @("off", "stick_clicks", "steam_grip")) { $cfg.PadFirstPerson = "off" }
            if ($cfg.MouseSmooth -notin @("auto", "off")) { $cfg.MouseSmooth = "auto" }
            foreach ($k in @("DsHaptics", "DsSpeaker", "DsPoliceRadio", "WeatherFix", "ModLoader", "HeatHaze", "Hdr", "HdrAutoSwitch", "VramGuard")) {
                if ($cfg[$k] -notin @("On", "Off")) { $cfg[$k] = $Defaults[$k] }
            }
            if ($cfg.HdrPeakNits -notin $HdrPeakOptions) { $cfg.HdrPeakNits = "Auto" }
            if ($cfg.HdrPaperWhite -notin $HdrPaperOptions) { $cfg.HdrPaperWhite = "Auto" }
        } catch {}
    }
    Read-TitleSettingsIniIntoCfg $cfg
    # One-time migration (launcher v0.1.5): older PS5 Pro presets saved tree tessellation ON,
    # which makes palm trees flicker. Reset it once; users can re-enable it on the GRAPHICS tab.
    if ($cfg.TreeTessFix -ne "done") {
        $cfg.GfxTreeTess = "off"
        $cfg.TreeTessFix = "done"
    }
    return $cfg
}

function Get-EffectiveCacheDir {
    $d = if ($script:Cfg -and $script:Cfg.CacheDir) { $script:Cfg.CacheDir.Trim() } else { "" }
    if ($d) { return $d }
    if ($env:LOCALAPPDATA -match '[^\x00-\x7F]') { return (Join-Path $Root "cache-v06") }
    return (Join-Path $env:LOCALAPPDATA "larp\cache-v06")
}

function Load-GameDir {
    if (Test-Path $GameDirFile) {
        $d = (Get-Content $GameDirFile -Raw -Encoding UTF8).Trim()
        if ($d) { return $d }
    }
    foreach ($cand in @((Join-Path $Root "game"), (Join-Path (Split-Path $Root -Parent) "game"))) {
        if (Test-Path (Join-Path $cand "game_scarlett_master.exe")) { return $cand }
    }
    return ""
}

$script:Cfg = Load-Settings
$script:GameDir = Load-GameDir
$script:CurrentTab = "DISPLAY"
$script:SelectedIndex = 0
$script:RowControls = @()

# Tab and setting definitions
$TabOrder = @("DISPLAY", "GRAPHICS", "UPSCALING & RR", "DLSS 5", "PERFORMANCE", "MODS", "CREDITS")

$TabItems = @{
    "DISPLAY" = @(
        @{ Section = "DISPLAY & PROFILE" }
        @{ Key = "Console"; Label = "Console Profile"; Type = "Cycle"; Options = @("series-x", "series-s");
           Desc = "Selects the base graphics profile the game targets.`n`n• Series X — Full ray-traced lighting, longer draw distances, denser foliage, and higher-resolution shadows and reflections.`n• Series S — Lighter ray-tracing and memory footprint for higher frame rates and extra VRAM headroom." }
        @{ Key = "Resolution"; Label = "Output Resolution"; Type = "Cycle"; Options = @("1920x1080", "2560x1440", "3440x1440", "3840x2160");
           Desc = "Sets the display resolution the game renders to.`n`n• 1920x1080 — Highest frame rate and lowest VRAM usage.`n• 2560x1440 — Recommended balance of crispness and smooth performance.`n• 3440x1440 / 3840x2160 — Maximum sharpness at higher GPU and VRAM cost." }
        @{ Key = "DisplayMode"; Label = "Display Mode"; Type = "Cycle"; Options = @("borderless", "fullscreen", "windowed");
           Desc = "Controls how the game window is presented on your monitor.`n`n• Borderless — Recommended for instant Alt-Tab and smooth Frame Generation.`n• Fullscreen — Exclusive full-screen output.`n• Windowed — Resizable standard window." }
        @{ Key = "Hdr"; Label = "HDR"; Type = "Cycle"; Options = @("Off", "On");
           Desc = "Outputs HDR10 to an HDR-capable monitor.`n`n• Off — Standard SDR output (HDR can still be turned on from the in-game F10 menu).`n• On — HDR10 output with the game's HDR tone mapping. Peak brightness is read from your monitor automatically.`n`nIf your monitor or Windows does not support HDR, the game falls back to SDR." }
        @{ Key = "HdrAutoSwitch"; Label = "Windows HDR Auto-Switch"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Only applies when HDR is On.`n`n• On — Recommended. Turns Windows HDR on for the game's monitor while playing and back off when you quit (only if it was off before).`n• Off — Leaves Windows HDR exactly as you set it in Windows Display Settings." }
        @{ Key = "HdrPeakNits"; Label = "HDR Peak Brightness"; Type = "Cycle"; Options = $HdrPeakOptions;
           Desc = "Maximum brightness of highlights in HDR (in nits).`n`n• Auto — Recommended. Uses the peak your monitor reports to Windows.`n• 400 – 4000 — Set this to your monitor's real peak if highlights look clipped or dim (e.g. 400 for HDR400, 1000 for most OLED/mini-LED)." }
        @{ Key = "HdrPaperWhite"; Label = "HDR Paper White"; Type = "Cycle"; Options = $HdrPaperOptions;
           Desc = "Overall brightness of the scene and HUD in HDR (in nits).`n`n• Auto — The game's defaults.`n• Lower (80 – 150) — Darker room / OLED.`n• Higher (250 – 400) — Bright room. Raise this if HDR looks dimmer than SDR." }
        @{ Key = "FrameRate"; Label = "Frame Rate Cap"; Type = "Cycle"; Options = @("unlimited", "30", "40", "60", "120", "240");
           Desc = "Limits the maximum in-game frame rate.`n`n• Unlimited — Recommended with NVIDIA Reflex and Frame Generation for the smoothest pacing.`n• 30 – 240 — Held by LarpSandwich's own phase-locked frame pacer (the game itself runs uncapped), so a locked 30 or 60 stays evenly spaced instead of stuttering. With Frame Generation the cap counts real game frames." }
        @{ Key = "SkipIntro"; Label = "Skip Intro Movies"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Skips startup logo videos so you load straight into the title screen." }
        @{ Section = "CONTROLS" }
        @{ Key = "PadFirstPerson"; Label = "First-Person Shortcut"; Type = "Cycle"; Options = @("off", "stick_clicks", "steam_grip");
           Desc = "Controller shortcut to toggle First-Person view (keyboard F6 always toggles First-Person).`n`n• Off — Recommended. Keeps L3 + R3 free for the in-game Focus ability.`n• stick_clicks — Pressing L3 + R3 together toggles First-Person.`n• steam_grip — Uses Steam controller grip paddles to toggle First-Person." }
        @{ Key = "MouseSmooth"; Label = "Mouse Smoothing"; Type = "Cycle"; Options = @("auto", "off");
           Desc = "Adaptive anti-judder smoothing for mouse camera movement.`n`n• Auto — Recommended. Smooths small head-turn jitter without adding noticeable lag.`n• Off — Raw mouse input." }
        @{ Key = "DsHaptics"; Label = "DualSense Haptics"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Plays the game's haptic effects on a DualSense controller's actuators (only applies when a DualSense is connected)." }
        @{ Key = "DsSpeaker"; Label = "DualSense Speaker"; Type = "Cycle"; Options = @("Off", "On");
           Desc = "Sends the game's controller-speaker sounds to the DualSense's built-in speaker.`n`n• Off — Recommended. Those sounds play through your normal speakers / headset.`n• On — Those sounds play from the controller instead (and are not heard on your PC audio)." }
        @{ Key = "DsPoliceRadio"; Label = "Police Radio on Controller"; Type = "Cycle"; Options = @("Off", "On");
           Desc = "Plays police scanner chatter from the DualSense speaker (requires DualSense Speaker = On).`n`n• Off — Recommended. Police radio plays in-game through your normal audio.`n• On — Police radio plays only from the controller." }
        @{ Section = "WORLD" }
        @{ Key = "WeatherFix"; Label = "Dynamic Weather / Rain Fix"; Type = "Cycle"; Options = @("Off", "On");
           Desc = "Community fix for weather transitions and seasonal weather schedules (rain and storms progressing and clearing properly).`n`n• Off — The game's original weather behavior.`n• On — Enables the weather progression fix (experimental)." }
    )
    "GRAPHICS" = @(
        @{ Section = "PRESET" }
        @{ Key = "GfxPreset"; Label = "Graphics Preset"; Type = "Cycle"; Options = @("Custom", "Optimized", "Smooth 30+", "PS5 Pro", "Potato", "6GB Survival", "8GB Quality", "Low", "Medium", "High", "Ultra", "Cinematic");
           Desc = "" }
        @{ Section = "LIGHTING, RAY TRACING & SHADOWS" }
        @{ Key = "GfxGi"; Label = "Global Illumination"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls ray-traced indirect lighting and bounce light across the world. Higher tiers produce richer ambient light and deeper interior shading at additional GPU cost." }
        @{ Key = "GfxReflections"; Label = "Reflection Quality"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls the sharpness and detail of ray-traced and glossy reflections on windows, vehicles, and wet streets." }
        @{ Key = "GfxLighting"; Label = "Lighting Quality"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Adjusts direct sunlight, artificial lights, and deferred lighting precision across the scene." }
        @{ Key = "GfxBvh"; Label = "Ray-Tracing Detail"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls how much distant geometry is included in ray-traced reflections and lighting. Higher settings keep far buildings and props sharp in glass and car paint." }
        @{ Key = "GfxDirShadows"; Label = "Sun Shadows"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Sets the resolution and sharpness of shadows cast by the sun and moon." }
        @{ Key = "GfxLocalShadows"; Label = "Local Shadows"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls shadow quality for streetlights, headlights, neon signs, and interior light sources." }
        @{ Key = "GfxRtDirShadows"; Label = "Ray-Traced Sun Shadows"; Type = "Cycle"; Options = @("default", "off", "low", "medium", "high");
           Desc = "Controls ray-traced sun shadow precision. Keeping this on Default avoids sunlight artifacts on character hair." }
        @{ Key = "GfxRtLocalShadows"; Label = "Ray-Traced Local Shadows"; Type = "Cycle"; Options = @("default", "off", "low", "medium", "high");
           Desc = "Controls ray-traced shadows from nearby lights. Recommended on Default for clean, artifact-free local shadows." }
        @{ Key = "GfxVolumetrics"; Label = "Volumetrics & Fog"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Adjusts the density and smoothness of volumetric clouds, atmospheric haze, fog, and sunbeams." }
        @{ Section = "TEXTURES, WORLD & POST-PROCESSING" }
        @{ Key = "GfxTexStreaming"; Label = "Texture Quality"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Sets the streaming budget for world, vehicle, and character textures. Ultra keeps surfaces razor-sharp up close with minimal FPS impact." }
        @{ Key = "GfxPom"; Label = "Surface Relief"; Type = "Cycle"; Options = @("default", "off", "low", "medium", "high", "ultra");
           Desc = "Adds 3D parallax depth to brick walls, asphalt cracks, cobblestones, and sidewalks for negligible GPU cost." }
        @{ Key = "GfxSss"; Label = "Subsurface Scattering"; Type = "Cycle"; Options = @("default", "off", "low", "medium", "high", "ultra");
           Desc = "Simulates soft light passing through character skin and palm foliage for a more natural, lifelike look." }
        @{ Key = "GfxDecals"; Label = "Decal Quality"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls the detail and visibility distance of road markings, graffiti, tire tracks, and surface damage." }
        @{ Key = "GfxWaterWaves"; Label = "Water Waves"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls ocean, canal, and pool wave simulation detail." }
        @{ Key = "GfxTrees"; Label = "Tree Quality"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls tree mesh detail and transition distance. Default is recommended to keep palm tree transitions seamless." }
        @{ Key = "GfxTreeTess"; Label = "Tree Tessellation"; Type = "Cycle"; Options = @("off", "on");
           Desc = "Adds tessellated geometry detail to tree trunks and branches.`n`n• Off — Recommended. Avoids palm tree and foliage flickering.`n• On — Known to make palm trees and ferns flicker, and adds GPU load. Restart required." }
        @{ Key = "GfxImposters"; Label = "Distant Foliage"; Type = "Cycle"; Options = @("default", "low", "medium", "high", "ultra");
           Desc = "Controls the quality of distant tree and skyline stand-ins. Default is recommended for smooth distance transitions." }
        @{ Key = "GfxDof"; Label = "Depth of Field"; Type = "Cycle"; Options = @("on", "off", "default");
           Desc = "Toggles cinematic background blur.`n`n• On — Keeps the game's standard lens blur at long distances.`n• Off — Removes distance blur so the entire skyline stays crisp and in focus." }
        @{ Key = "GfxVignette"; Label = "Vignette"; Type = "Cycle"; Options = @("on", "off");
           Desc = "Toggles the darkened lens border around the edges of the screen.`n`n• On — Keeps the game's default edge darkening.`n• Off — Strips the vignette for a cleaner, evenly lit frame." }
        @{ Key = "HeatHaze"; Label = "Heat Haze"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Toggles the shimmering heat distortion above roads and hot surfaces.`n`n• On — The game's default heat shimmer.`n• Off — Removes the distortion for a steadier, clearer distant view.`n`nNote: Some players see more visible dithering on distant trees and hair with Heat Haze off. If that happens, turn it back On." }
        @{ Key = "GfxMotionBlur"; Label = "Motion Blur"; Type = "Cycle"; Options = @("off", "on", "default");
           Desc = "Controls camera and high-speed movement blur." }
        @{ Key = "GfxSharpening"; Label = "Image Sharpening"; Type = "Cycle"; Options = @("off", "0.1", "0.2", "0.3", "0.5", "0.7", "1");
           Desc = "Adds an extra post-upscale sharpening pass.`n`n• Off — Recommended with DLSS Ray Reconstruction to keep road lines and thin edges clean.`n• 0.1 – 0.2 — Subtle extra crispness if preferred." }
        @{ Key = "GfxMipBias"; Label = "Texture Sharpness Bias"; Type = "Cycle"; Options = @("default", "-0.5", "-0.25", "0.25", "0.5");
           Desc = "Shifts how aggressively high-resolution textures load at a distance.`n`n• Default — Uses automatic upscaler bias.`n• Negative values — Sharper distant roads and signs, with slightly more shimmer." }
    )
    "UPSCALING & RR" = @(
        @{ Section = "SUPER RESOLUTION & DENOISING" }
        @{ Key = "Upscaler"; Label = "Upscaler"; Type = "Cycle"; Options = @("dlss", "fsr", "xess", "off");
           Desc = "Selects the super-resolution upscaling engine.`n`n• DLSS — Best image clarity on NVIDIA RTX GPUs and required for Ray Reconstruction.`n• FSR / XeSS — Cross-vendor upscalers.`n• Off — Uses the game's built-in console upscaler." }
        @{ Key = "UpscalerScale"; Label = "Quality Mode"; Type = "Cycle"; Options = @("dlaa", "ultra_quality", "quality", "balanced", "performance", "ultra_performance");
           Desc = "Controls internal render resolution before upscaling.`n`n• DLAA — Native resolution anti-aliasing (sharpest, heaviest).`n• Ultra Quality — Near-native clarity (77% scale).`n• Quality — Best balance of sharpness and smooth frame rates (67% scale).`n• Balanced / Performance — Higher FPS and lower VRAM usage with slightly softer detail." }
        @{ Key = "DlssPreset"; Label = "DLSS Model Preset"; Type = "Cycle"; Options = @("L", "K", "J", "E", "default");
           Desc = "Selects the neural upscaling model used by DLSS Super Resolution.`n`n• L — Latest Transformer model with the sharpest fine detail.`n• K — Previous Transformer model with very clean motion stability.`n• J / E — Softer profiles with less shimmer on thin lines.`n• Default — Lets the driver choose automatically." }
        @{ Key = "RayReconstruction"; Label = "DLSS Ray Reconstruction"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Replaces the standard ray-tracing denoiser with NVIDIA's AI Ray Reconstruction.`n`n• On — Significantly cleaner reflections, indirect lighting, and fog.`n• Off — Uses standard DLSS Super Resolution and saves ~300–500 MB of VRAM." }
        @{ Key = "RrPreset"; Label = "Ray Reconstruction Model"; Type = "Cycle"; Options = @("default", "D", "E", "F");
           Desc = "Chooses the AI denoiser model for Ray Reconstruction.`n`n• Default — Automatically selects the recommended driver model.`n• D — Sharper reflections and surface detail.`n• E / F — Stronger temporal stability on noisy shadows and fog." }
        @{ Section = "FRAME GENERATION & LATENCY" }
        @{ Key = "FgMode"; Label = "Frame Generation"; Type = "Cycle"; Options = @("off", "2x", "3x", "4x", "5x", "6x");
           Desc = "Generates intermediate frames between game frames.`n`n• Off — Native frames only, lowest latency and VRAM usage.`n• 2x – 6x — Supported by DLSS FG and MVFG.`n• Note — XeSS FG supports 2x – 4x (5x/6x clamp to 4x); FSR FG runs at 2x." }
        @{ Key = "FgGenerator"; Label = "Frame Generator"; Type = "Cycle"; Options = @("dlss", "skodar", "xess", "fsr", "mvfg");
           Desc = "Selects the frame generation backend (compatible with DLSS, FSR, and XeSS upscaling).`n`n• DLSS — NVIDIA RTX AI frame generation (2x–6x).`n• Skodar — NVIDIA Streamline swap-chain frame generation (takes effect on restart).`n• XeSS — Intel XeSS Frame Generation (2x–4x across Intel, AMD, and NVIDIA GPUs).`n• FSR — AMD FidelityFX 2x frame generation.`n• MVFG — Built-in motion-vector frame generator (works on any GPU up to 6x)." }
        @{ Key = "FgBackend"; Label = "DLSS FG Pacing"; Type = "Cycle"; Options = @("streamline", "larp");
           Desc = "Chooses the frame pacing engine when Frame Generator is set to DLSS.`n`n• Streamline — NVIDIA Streamline pacer for steadier frame times.`n• Larp — Built-in engine frame pacer." }
        @{ Key = "SlBuffers"; Label = "Frame Gen Buffering"; Type = "Cycle"; Options = @("2", "3");
           Desc = "Controls how many swap-chain frames Frame Generation queues.`n`n• 2 — Recommended for lower latency and less VRAM usage.`n• 3 — Extra buffer to smooth uneven frame pacing at a slight latency cost." }
        @{ Key = "Reflex"; Label = "NVIDIA Reflex"; Type = "Cycle"; Options = @("on", "boost", "off");
           Desc = "Reduces system latency and paces Frame Generation cleanly.`n`n• On — Recommended default.`n• Boost — Keeps GPU clocks elevated during CPU-heavy scenes.`n• Off — Disables low-latency pacing." }
    )
    "DLSS 5" = @(
        @{ Section = "NEURAL RENDERING" }
        @{ Key = "Dlss5Mode"; Label = "DLSS 5 Mode"; Type = "Cycle"; Options = @("Native", "Off");
           Desc = "Enables AI neural relighting and surface detail synthesis over the rendered image.`n`n• Native — Recommended. Runs directly inside the engine using real depth and motion data with resolution scaling (also toggleable live in the F10 menu).`n• Off — Disables DLSS 5 completely." }
        @{ Key = "Dlss5Scale"; Label = "Working Resolution"; Type = "Cycle"; Options = @("100%", "75%", "50%");
           Desc = "Sets the internal working resolution for Native DLSS 5 before compositing back to full output.`n`n• 75% — Recommended balance of crispness, frame rate, and VRAM headroom.`n• 100% — Full native resolution (heaviest GPU and VRAM load).`n• 50% — Fastest performance." }
        @{ Key = "Dlss5Preset"; Label = "Neural Model Preset"; Type = "Cycle"; Options = @("Default", "Preset 1", "Preset 2", "Preset 3");
           Desc = "Selects between alternate DLSS 5 neural rendering models to compare temporal stability and fine detail." }
        @{ Section = "FINE TUNING" }
        @{ Key = "Dlss5Intensity"; Label = "Overall Intensity"; Type = "Slider"; Min = 0; Max = 200; Step = 5;
           Desc = "Master strength of the DLSS 5 neural rendering pass. 100% is standard strength; lower values blend more of the original image back in." }
        @{ Key = "Dlss5Structure"; Label = "Surface Detail"; Type = "Slider"; Min = 0; Max = 200; Step = 5;
           Desc = "Controls fine material micro-detail synthesis. Lower this if surfaces look overly sharp or grainy." }
        @{ Key = "Dlss5LocalTone"; Label = "Local Contrast"; Type = "Slider"; Min = 0; Max = 200; Step = 5;
           Desc = "Shapes local shadow and highlight contrast across objects and interiors." }
        @{ Key = "Dlss5Skin"; Label = "Skin Detail"; Type = "Slider"; Min = 0; Max = 200; Step = 5;
           Desc = "Controls neural detail specifically on character faces and skin. Lower to 50–80% for a softer, more natural look." }
    )
    "PERFORMANCE" = @(
        @{ Section = "MEMORY & CPU OPTIMIZATION" }
        @{ Key = "CardBudget"; Label = "VRAM Target"; Type = "Slider"; Min = 4000; Max = $CardBudgetMax; Step = 100;
           Desc = "Sets the target VRAM ceiling the engine aims to stay under. The range goes up to your card's memory minus about 1 GB.`n`nRecommended: 5200 MB (6 GB cards), 6800 (8 GB), 8200 (10 GB), 9600 (12 GB), 12800 (16 GB), 16000 (20 GB), 20000 (24 GB+).`n`n• Lower — Extra headroom when combining heavy presets with DLSS 5.`n• Higher — Keeps more textures resident at the risk of hitting Windows memory limits." }
        @{ Key = "VramGuard"; Label = "8 GB VRAM Guard"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Only applies to cards with 8 GB of VRAM or less.`n`n• On — Recommended. Keeps texture streaming at Medium or below and texture sharpness at the game's default, whatever preset you pick, so dense areas and interiors don't overflow video memory (which drops FPS to single digits).`n• Off — Uses the preset's values as-is." }
        @{ Key = "PlaceCapPct"; Label = "Copy Pool Limit"; Type = "Slider"; Min = 25; Max = 85; Step = 5;
           Desc = "Caps how much VRAM can be used by temporary memory copies before spilling safely to system RAM. Keeps textures and interiors from being crowded out." }
        @{ Key = "CardCopyMb"; Label = "Copy Pool Hard Cap"; Type = "Slider"; Min = 128; Max = 1024; Step = 64;
           Desc = "Sets a direct megabyte cap on VRAM memory copies with zero visual loss. 384 MB frees substantial VRAM for high-resolution textures and Ray Reconstruction." }
        @{ Key = "AliasShare"; Label = "Shared Render Pools"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Shares compatible render-target memory pools to reclaim up to ~1 GB of VRAM while keeping water and HDR targets isolated." }
        @{ Key = "Workers"; Label = "Render Worker Threads"; Type = "Slider"; Min = 4; Max = 16; Step = 1;
           Desc = "Sets how many CPU threads record graphics commands in parallel. 8 is the sweet spot for 10-core CPUs, leaving cores free for audio and the main game thread." }
        @{ Key = "PreloadMode"; Label = "Shader Preload"; Type = "Cycle"; Options = @("smart", "all", "demand");
           Desc = "Controls how shaders are compiled at startup.`n`n• Smart — Recommended. Precompiles essential and previously used shaders for fast boots and smooth gameplay.`n• All — Precompiles every shader upfront.`n• Demand — Skips startup compilation and compiles shaders during gameplay." }
        @{ Key = "CpuOptFlags"; Label = "CPU Frame-Pacing Boost"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Enables low-overhead CPU caching and spin-wait optimizations to smooth frame-time spikes on dense city streets with zero visual impact." }
        @{ Key = "SendAsPrepared"; Label = "Pipelined Submission"; Type = "Cycle"; Options = @("Off", "On");
           Desc = "Experimental command submission mode.`n`n• Off — Recommended for clean, artifact-free rendering.`n• On — Splits GPU submissions early; may cause tile striping on some frames." }
        @{ Key = "BackgroundFps"; Label = "Background FPS Cap"; Type = "Cycle"; Options = @("Off", "15 FPS", "30 FPS", "60 FPS");
           Desc = "Limits frame rate and reduces GPU/CPU power draw while the game is minimized or Alt-Tabbed." }
        @{ Key = "TlasFastTrace"; Label = "Fast Ray Traversal"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Prioritizes higher-quality ray-tracing structures for faster ray traversal on modern RTX GPUs." }
        @{ Key = "EnableLog"; Label = "Performance Logging"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Records periodic frame-rate, CPU timing, and VRAM diagnostics during gameplay for troubleshooting." }
        @{ Section = "MAINTENANCE" }
        @{ Key = "_PrecompileOffline"; Label = "Precompile Shader Cache"; Type = "Action"; ActionText = "PRECOMPILE";
           Desc = "Precompiles cached pipeline recipes ahead of time with a live progress bar (pipelines done, speed, and time left), so the game doesn't stutter compiling them while you play.`n`nYou can cancel anytime; everything compiled so far is kept. Output is saved to logs\precompile.log.`n`nNote: Run the game at least once first so the pipeline catalog exists in your cache folder." }
        @{ Key = "_BrowseCache"; Label = "Shader Cache Folder"; Type = "Action"; ActionText = "BROWSE";
           Desc = "Select a custom folder for compiled shaders (useful if your Windows username contains non-English/Cyrillic characters or you want the cache on another drive)." }
        @{ Key = "_BrowseGame"; Label = "Game Installation Folder"; Type = "Action"; ActionText = "BROWSE";
           Desc = "Select the folder where your game files are installed." }
    )
    "CREDITS" = @(
        @{ Section = "BUILD CREDITS" }
        @{ Key = "_CredLmb"; Label = "Larp More Better (LMB 0.7.0-experimental)"; Type = "Info"; Tag = "CORE BASE";
           Desc = "The core runtime base powering the game (`e6c0b959`).`n`n• Native SSE4a insertq SSE2 thunks reducing CPU exception overhead`n• Proactive background VRAM trimmer, emergency OOM reclaim/retry, and placed slabs/RTs`n• DLSS reactive/transparency mask combiner, pause-menu Settings & Exit, and achievements`n• Native ray-traced global illumination, reflections, shadows, and shader tuning table" }
        @{ Key = "_CredLarpception"; Label = "LarpCeption"; Type = "Info"; Tag = "DLSS 5 & HUD";
           Desc = "Visual features and interface carried forward onto the LMB base.`n`n• Native DLSS 5 Neural Rendering integration with live in-game controls`n• Custom Vice City performance HUD and settings menu`n• TrueKeys keyboard support and launcher foundation" }
        @{ Key = "_CredVodka"; Label = "VODKA (v0.7.6)"; Type = "Info"; Tag = "VRAM & PACING";
           Desc = "Memory and frame-pacing improvements.`n`n• Recycled GPU query pools to cut down mid-frame micro-stutters`n• Live VRAM cleanup when switching DLSS modes or recovering from memory spikes`n• Automatically frees unused fallback upscaler memory while Ray Reconstruction is active" }
        @{ Key = "_CredKelvaroq"; Label = "Kelvaroq (0.3.1)"; Type = "Info"; Tag = "SHADERS & SPEED";
           Desc = "Graphics shader and CPU submission speedups.`n`n• 14 hand-optimized shaders for volumetrics, clouds, lighting, and final composite`n• Faster mesh geometry output handling to reduce GPU overhead`n• Background GPU memory cleanup so releasing memory doesn't stall frames" }
        @{ Key = "_CredDarner"; Label = "Darner"; Type = "Info"; Tag = "CUTSCENES & RAM";
           Desc = "Presentation and memory-transfer quality-of-life improvements.`n`n• Keeps large GPU shader writes on the graphics card instead of copying them back to RAM`n• Automatically pauses Frame Generation during full-screen video cutscenes to prevent artifacts" }
        @{ Key = "_CredDelusion"; Label = "Delusion (2.0.0-rc.1)"; Type = "Info"; Tag = "RT CACHE & HEAPS";
           Desc = "Multi-threaded ray-tracing and VRAM packing optimizations.`n`n• 32-shard ray-tracing prebuild cache to cut CPU lock contention across threads`n• Best-fit VRAM heap gap placement to reduce memory fragmentation while driving" }
        @{ Key = "_CredBandaid"; Label = "bandaid (0.0.1)"; Type = "Info"; Tag = "AUDIO & CPU";
           Desc = "Audio decoding and CPU scheduling optimizations.`n`n• Native C libopus 1.5.2 compiled from source with SIMD fast paths for faster game audio decoding`n• High Windows process QoS and physical-core-first thread spreading to reduce background CPU contention" }
        @{ Key = "_CredVictorySuspect"; Label = "VIctory Suspect (v1.0)"; Type = "Info"; Tag = "HEAPS & STREAMING";
           Desc = "Multi-threaded memory, VRAM, and driving streaming improvements (with VODKA v0.7.7 fixes).`n`n• Separate memory pool locks by type so uploads, VRAM, and readbacks don't block each other`n• Automatic 128 MB asset-streaming headroom on 20 GB+ RAM PCs for smoother fast driving`n• Shared GPU constant buffer pool so idle command lists release VRAM instead of holding it" }
        @{ Key = "_CredDarlingLucia"; Label = "DarlingLucia (v2.4.20)"; Type = "Info"; Tag = "CAMERA & AUDIO";
           Desc = "Gameplay camera, live population, and audio optimizations.`n`n• Dry audio reverb option for Potato and Low presets to save CPU time without muting sounds`n• Custom Camera FOV sliders for third-person and first-person on foot and in vehicles`n• Live crowd and traffic density scaling in the F10 menu`n• Mouse-wheel sniper scope zoom without accidentally opening the phone" }
        @{ Key = "_CredFidelity"; Label = "Fidelity"; Type = "Info"; Tag = "RT SHADOWS & CLARITY";
           Desc = "Ray-traced shadow, reflection, and texture-sampling visual upgrades.`n`n• Sharper DLSS Ray Reconstruction reflections by bypassing redundant pre-denoising spatial blur`n• Mip detail fix around pixel-shader branches so road normals and specular highlights stay clean`n• Upgraded RT sun shadows with real leaf/fence alpha cutouts and 4-ray supersampling above Low`n• Cleaner RT local-light shadows by fixing skipped 8-pixel denoiser columns at night" }
        @{ Key = "_CredCustom"; Label = "LarpSandwich"; Type = "Info"; Tag = "CUSTOM TUNING";
           Desc = "Curated tuning, presets, and camera/HUD quality-of-life upgrades.`n`n• Profile-guided native build tuned for desktop gaming PCs`n• First-Person toggle remapped to F6 so F7 stays free for Menyoo`n• Vice City F9 performance HUD (rolling AVG FPS, 1% Low, MAX FPS) & matching F10 settings menu`n• Curated Optimized, Smooth 30+, 6GB Survival, and 8GB Quality presets" }
    )
}

function Get-PresetDescription($preset) {
    switch ($preset) {
        "Optimized" {
            return "OPTIMIZED — PS5 PRO+ SWEET SPOT`n`nCombines the PS5 Pro GPU speedups (VRS, Medium Volumetrics, Low Local/Soft Shadows) with sharper Medium Sun Shadows, High GI for richer foliage shading, and Ultra Textures.`n`n• Profile & Upscaling — Series X · DLSS 4.5 (Preset L) Quality · Ray Reconstruction On · DLSS 5 Off`n• Visuals — High GI, Reflections, Lighting, BVH, POM, SSS & Fur · Ultra Textures · Depth of Field Off · Tree Tessellation Off`n• Shadows & Speedups — VRS On · Medium Sun Shadows · Low Local/Soft Shadows masked by Contact & Long Shadows · 1024×512 Water Reflections"
        }
        "Smooth 30+" {
            return "SMOOTH 30+ — LOCKED 30+ BASE / 60+ FG TARGET`n`nIdentical to Optimized with the three heaviest skyline GPU costs trimmed for consistently smooth city driving.`n`n• Profile & Upscaling — Series X · DLSS 4.5 (Preset L) Balanced · Ray Reconstruction On · DLSS 5 Off`n• Horizon Speedups — Stock Series X GI (Medium) · Stock 512×256 Water Reflection Pass · VRS On`n• Visuals Kept — Ultra Textures · High Reflections, Lighting, BVH, POM, SSS & Fur · Medium Sun Shadows · Depth of Field Off · Tree Tessellation Off"
        }
        "PS5 Pro" {
            return "PS5 PRO — UPDATED COMMUNITY REFERENCE (FIXED SHADOWS)`n`nUpdated community PS5 Pro configuration with High Soft Shadows, High Volumetrics & Water, and DOF/Vignette Off.`n`n• Profile & Upscaling — Series X · DLSS Quality · Ray Reconstruction On`n• Visuals — Ultra BVH · High GI, Reflections, Lighting, Volumetrics, Mirrors, Water, Textures, POM, SSS, Hair, Fur & Tessellation · Tree Tessellation Off (prevents palm tree flicker)`n• Shadows & Streaming — High Soft Shadows + Low Sun/Local Shadows with High Grass, Long & Alpha Shadows · Medium Texture Streaming · VRS On · DOF & Vignette Off"
        }
        "Potato" {
            return "POTATO — MAXIMUM FPS & MINIMUM VRAM`n`nBuilt for maximum frame rate and the smallest possible memory footprint without lighting flicker.`n`n• Profile & Upscaling — Series S · DLSS Performance · Ray Reconstruction Off · DLSS 5 Off`n• Visuals — 2-level-down Textures · 0.25× Draw Distance · POM & SSS Off`n• Stability — Flicker-free Medium GI & Shadows · Tree Tessellation Off"
        }
        "6GB Survival" {
            return "6GB SURVIVAL — UNDER-6GB VRAM TARGET`n`nTuned for 6 GB cards without blurry textures, reflection speckles, or lighting flicker.`n`n• Resolution & Upscaling — 1080p Series S · DLSS Performance · Ray Reconstruction On · Frame Gen & DLSS 5 Off`n• VRAM Limits — 2560 MB Stream Budget · 5200 MB Card Budget · 1-level-down Textures · Medium Streaming`n• CPU & Audio — 25% Crowds & Traffic · Dry Audio Reverb · Flicker-free Medium GI & Lighting"
        }
        "8GB Quality" {
            return "8GB QUALITY — MAX FIDELITY FOR 8 GB CARDS`n`nPushes visual quality as high as possible while targeting ~6.5–7.0 GB VRAM so background apps (Windows, Discord, browser) stay safe on real 8 GB GPUs.`n`n• Resolution & Upscaling — 1080p Series S · DLSS Quality · Ray Reconstruction On · Frame Gen & DLSS 5 Off`n• Fidelity — Full-Res Textures · High GI, Reflections, Lighting, BVH, POM, SSS, Water & Mirrors · Tinted Alpha & Long Shadows`n• VRAM Guardrails — 3584 MB Stream Budget · 6800 MB Card Budget · Medium Volumetrics/Streaming · Stock 512×256 Water Reflections · 75% Crowds & Traffic"
        }
        "Low" {
            return "LOW — HIGH FPS & LOW VRAM`n`nSmooth performance with reduced texture and draw-distance load while keeping lighting clean.`n`n• Profile & Upscaling — Series S · DLSS Performance · Ray Reconstruction On · DLSS 5 Off`n• Visuals — 1-level-down Textures · 0.5× Draw Distance · Medium Texture Streaming`n• Stability — Flicker-free Medium GI & Shadows · Tree Tessellation Off"
        }
        "Medium" {
            return "MEDIUM — BALANCED SERIES S`n`nClean mid-tier visuals with lighter ray-tracing budgets for steady frame rates.`n`n• Profile & Upscaling — Series S · DLSS Balanced · Ray Reconstruction On · DLSS 5 Off`n• Visuals — High Texture Streaming · Medium GI, Reflections, Lighting, BVH, POM, SSS & Volumetrics`n• Stability — Retail Tree & Imposter transitions · Tree Tessellation Off"
        }
        "High" {
            return "HIGH — SERIES X STOCK-PLUS`n`nMatches the Series X console experience with sharper textures and cleaner reflections.`n`n• Profile & Upscaling — Series X · DLSS Quality · Ray Reconstruction On · DLSS 5 Off`n• Visuals — Ultra Texture Streaming · High Reflections, BVH, POM, SSS, Decals & Water Waves`n• Shadows — Clean stock Series X shadows · Tree Tessellation Off"
        }
        "Ultra" {
            return "ULTRA — TOP NATIVE SHOWCASE`n`nMaximum traditional visual fidelity without DLSS 5 neural rendering.`n`n• Profile & Upscaling — Series X · DLSS 4.5 (Preset L) Ultra Quality · Ray Reconstruction On · DLSS 5 Off`n• Visuals — High GI, Lighting, Reflections, Mirrors & Tessellation · 1.5× Object Draw Distance · High Ped & Vehicle Textures`n• Shadows & Water — High Sun, Local, Soft, Grass, Alpha & Particle Shadows · 1024×512 Water Reflections"
        }
        "Cinematic" {
            return "CINEMATIC — ULTIMATE VISUAL SHOWCASE`n`nPushes native image quality to the limit for high-VRAM GPUs (optional DLSS 5 can be enabled on the DLSS 5 tab if installed).`n`n• Profile & Upscaling — Series X · DLSS 4.5 (Preset L) Ultra Quality · Ray Reconstruction On · DLSS 5 Off`n• Visuals — Ultra BVH, POM, SSS, Decals, Particles & Tessellation · 1.5× Object/Grass LOD · 2× Texture LOD · High GI, Mirrors, Hair, Fur & DeepSurface`n• Shadows & Water — Ultra Sun, Soft, Grass & Tinted Alpha Shadows · 2048×1024 Water Reflections · 8× SSRO · Unclamped Volumetrics"
        }
        default {
            return "CUSTOM CONFIGURATION`n`nYou have manually adjusted one or more graphics settings.`n`nCycle this option left or right at any time to apply a curated preset, or keep tuning individual sliders below."
        }
    }
}

[xml]$Xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="LarpSandwich"
        Width="1120" Height="660" MinWidth="940" MinHeight="580"
        WindowStartupLocation="CenterScreen"
        Background="#0A0A0D" Foreground="#FFFFFF" FontFamily="Bahnschrift, Segoe UI">
    <Window.Resources>
        <LinearGradientBrush x:Key="ViceBg" StartPoint="0,1" EndPoint="1,0">
            <GradientStop Color="#2B143B" Offset="0.0"/>
            <GradientStop Color="#562666" Offset="0.48"/>
            <GradientStop Color="#92448C" Offset="0.85"/>
            <GradientStop Color="#B3589D" Offset="1.0"/>
        </LinearGradientBrush>
        <LinearGradientBrush x:Key="EditorialWash" StartPoint="0,1" EndPoint="1,0">
            <GradientStop Color="#DF241033" Offset="0.0"/>
            <GradientStop Color="#CC461E56" Offset="0.48"/>
            <GradientStop Color="#C4783576" Offset="0.85"/>
            <GradientStop Color="#CC964586" Offset="1.0"/>
        </LinearGradientBrush>
        <SolidColorBrush x:Key="ActiveRowBrush" Color="#F4FFFFFF"/>
        <Style x:Key="TabBtn" TargetType="Button">
            <Setter Property="Focusable" Value="False"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="Padding" Value="13,5"/>
            <Setter Property="Margin" Value="0,0,4,0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.88"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="BottomBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#D8FFFFFF"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Padding" Value="10,6"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#24FFFFFF"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="LaunchBtn" TargetType="Button">
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="Foreground" Value="#2A1438"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Padding" Value="28,10"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#F7B3DB"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="FlatScrollThumb" TargetType="Thumb">
            <Setter Property="OverridesDefaultStyle" Value="True"/>
            <Setter Property="IsTabStop" Value="False"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Thumb">
                        <Border x:Name="thumb" Background="#78F7B3DB" Margin="2,0"/>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="thumb" Property="Background" Value="#CCF7B3DB"/>
                            </Trigger>
                            <Trigger Property="IsDragging" Value="True">
                                <Setter TargetName="thumb" Property="Background" Value="#FFFFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style TargetType="ScrollBar">
            <Setter Property="OverridesDefaultStyle" Value="True"/>
            <Setter Property="Width" Value="8"/>
            <Setter Property="MinWidth" Value="8"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ScrollBar">
                        <Grid Background="Transparent" Margin="2,0,0,0">
                            <Border Background="#18FFFFFF" Width="4" HorizontalAlignment="Center"/>
                            <Track x:Name="PART_Track" IsDirectionReversed="True" Width="8">
                                <Track.DecreaseRepeatButton>
                                    <RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False"/>
                                </Track.DecreaseRepeatButton>
                                <Track.Thumb>
                                    <Thumb Style="{StaticResource FlatScrollThumb}"/>
                                </Track.Thumb>
                                <Track.IncreaseRepeatButton>
                                    <RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False"/>
                                </Track.IncreaseRepeatButton>
                            </Track>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid Background="{StaticResource ViceBg}">
        <!-- Crisp Official Artwork Backdrop with Vice City Color Wash -->
        <Image x:Name="ImgBackdrop" Stretch="UniformToFill" Opacity="0.24" IsHitTestVisible="False"/>
        <Rectangle Fill="{StaticResource EditorialWash}" IsHitTestVisible="False"/>

        <Viewbox Stretch="Uniform" StretchDirection="Both">
        <Grid Width="1140" Height="655" Margin="32,22,32,18">
            <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <!-- Masthead: Square Game Tile + Bold Title + Plain Hardware Spec Line -->
            <Border Grid.Row="0" BorderBrush="#2EFFFFFF" BorderThickness="0,0,0,1" Padding="0,0,0,12" Margin="0,0,0,14">
                <DockPanel LastChildFill="True">
                    <StackPanel DockPanel.Dock="Left" Orientation="Horizontal" VerticalAlignment="Center">
                        <Border BorderBrush="#55FFFFFF" BorderThickness="1" Width="38" Height="38" Margin="0,0,14,0" Background="#141418">
                            <Image x:Name="ImgBrandLogo" Stretch="UniformToFill"/>
                        </Border>
                        <TextBlock Text="LARPSANDWICH" FontSize="26" FontWeight="Bold" Foreground="#FFFFFF" VerticalAlignment="Center"/>
                    </StackPanel>
                    <TextBlock x:Name="TxtSysSpecs" Text="Detecting hardware..." FontSize="11.5" FontWeight="SemiBold" Foreground="#A8FFFFFF" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                </DockPanel>
            </Border>

            <!-- Flush Rockstar-Style Tab Bar -->
            <StackPanel Grid.Row="1" Orientation="Horizontal" Margin="0,0,0,16" VerticalAlignment="Center">
                <Border Background="#22FFFFFF" BorderBrush="#44FFFFFF" BorderThickness="1" Padding="7,4" Margin="0,0,8,0" VerticalAlignment="Center">
                    <TextBlock Text="Q" Foreground="#FFFFFF" FontWeight="Bold" FontSize="11"/>
                </Border>
                <StackPanel x:Name="TabStrip" Orientation="Horizontal"/>
                <Border Background="#22FFFFFF" BorderBrush="#44FFFFFF" BorderThickness="1" Padding="7,4" Margin="8,0,0,0" VerticalAlignment="Center">
                    <TextBlock Text="E" Foreground="#FFFFFF" FontWeight="Bold" FontSize="11"/>
                </Border>
            </StackPanel>

            <!-- Main Two-Column Sharp Editorial Layout -->
            <Grid Grid.Row="2">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="58*"/>
                    <ColumnDefinition Width="16"/>
                    <ColumnDefinition Width="42*"/>
                </Grid.ColumnDefinitions>

                <!-- Left Settings Column -->
                <Border Grid.Column="0" Background="#9012061E" BorderBrush="#28FFFFFF" BorderThickness="1" Padding="10,10,6,10">
                    <ScrollViewer VerticalScrollBarVisibility="Auto" Padding="0,0,8,0">
                        <StackPanel x:Name="RowsPanel"/>
                    </ScrollViewer>
                </Border>

                <!-- Right Context Description Column -->
                <Border Grid.Column="2" Background="#A8140822" BorderBrush="#34F7B3DB" BorderThickness="1">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="2"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>
                        <Rectangle Grid.Row="0" Fill="#F7B3DB"/>
                        <TextBlock x:Name="TxtDescTitle" Grid.Row="1" Text="CONSOLE PROFILE" FontSize="17" FontWeight="Bold" Foreground="#FFFFFF" Margin="20,16,20,10"/>
                        <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto" Margin="20,0,14,12">
                            <TextBlock x:Name="TxtDescBody" Text="" FontFamily="Segoe UI" FontSize="13.5" Foreground="#EEFFFFFF" TextWrapping="Wrap" LineHeight="21"/>
                        </ScrollViewer>
                        <Border x:Name="BoxExtraInfo" Grid.Row="3" Background="#4A10051A" BorderBrush="#30F7B3DB" BorderThickness="0,1,0,0" Padding="20,12">
                            <TextBlock x:Name="TxtExtraInfo" FontFamily="Segoe UI" FontSize="11.5" FontWeight="SemiBold" Foreground="#F7B3DB" TextWrapping="Wrap" LineHeight="19"/>
                        </Border>
                    </Grid>
                </Border>
            </Grid>

            <!-- Shader Precompile Progress Panel (shown over the settings while precompiling) -->
            <Border x:Name="PcOverlay" Grid.Row="2" Background="#FF100518" BorderBrush="#34F7B3DB" BorderThickness="1" Visibility="Collapsed">
                <Grid VerticalAlignment="Center" Margin="70,0">
                    <StackPanel>
                        <Rectangle Height="2" Fill="#F7B3DB" Margin="0,0,0,18"/>
                        <TextBlock Text="PRECOMPILING SHADER CACHE" FontSize="22" FontWeight="Bold" Foreground="#FFFFFF"/>
                        <TextBlock x:Name="PcStage" Text="Starting..." FontFamily="Segoe UI" FontSize="14" Foreground="#F7B3DB" Margin="0,8,0,18"/>
                        <Grid>
                            <ProgressBar x:Name="PcBar" Height="16" Minimum="0" Maximum="100" Value="0" Foreground="#F7B3DB" Background="#26FFFFFF" BorderThickness="0"/>
                        </Grid>
                        <DockPanel Margin="0,10,0,0" LastChildFill="True">
                            <TextBlock x:Name="PcPercent" DockPanel.Dock="Right" Text="" FontSize="18" FontWeight="Bold" Foreground="#FFFFFF"/>
                            <TextBlock x:Name="PcDetail" Text="" FontFamily="Segoe UI" FontSize="13" Foreground="#DDFFFFFF" VerticalAlignment="Center"/>
                        </DockPanel>
                        <TextBlock x:Name="PcLastLine" Text="" FontFamily="Segoe UI" FontSize="12" Foreground="#FFB3B3" Margin="0,16,0,0" TextWrapping="Wrap" Visibility="Collapsed"/>
                        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,22,0,0">
                            <Button x:Name="PcBtnLog" Style="{StaticResource BottomBtn}" Content="OPEN PRECOMPILE LOG" Margin="0,0,8,0"/>
                            <Button x:Name="PcBtnCancel" Style="{StaticResource BottomBtn}" Content="CANCEL"/>
                        </StackPanel>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Classic Bottom Prompt Bar -->
            <Border Grid.Row="3" Background="#9E12061E" BorderBrush="#2EFFFFFF" BorderThickness="0,1,0,0" Padding="16,9,10,9" Margin="0,14,0,0">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <TextBlock x:Name="TxtCounter" Grid.Column="0" Text="1 / 5" FontSize="12.5" FontWeight="Bold" Foreground="#CCFFFFFF" VerticalAlignment="Center"/>
                    <TextBlock x:Name="TxtStatus" Grid.Column="1" Text="" FontFamily="Segoe UI" FontSize="12" Foreground="#F7B3DB" Margin="18,0" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>

                    <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                        <Button x:Name="BtnLog" Style="{StaticResource BottomBtn}" Margin="0,0,6,0">
                            <StackPanel Orientation="Horizontal">
                                <TextBlock Text="OPEN LOG" Margin="0,0,6,0" VerticalAlignment="Center"/>
                                <Border BorderBrush="#88FFFFFF" BorderThickness="1" Width="18" Height="18">
                                    <TextBlock Text="L" FontSize="10" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                </Border>
                            </StackPanel>
                        </Button>
                        <Button x:Name="BtnReset" Style="{StaticResource BottomBtn}" Margin="0,0,6,0">
                            <StackPanel Orientation="Horizontal">
                                <TextBlock Text="RESTORE" Margin="0,0,6,0" VerticalAlignment="Center"/>
                                <Border BorderBrush="#88FFFFFF" BorderThickness="1" Width="18" Height="18">
                                    <TextBlock Text="R" FontSize="10" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                </Border>
                            </StackPanel>
                        </Button>
                        <Button x:Name="BtnSave" Style="{StaticResource BottomBtn}" Margin="0,0,12,0">
                            <StackPanel Orientation="Horizontal">
                                <TextBlock Text="SAVE" Margin="0,0,6,0" VerticalAlignment="Center"/>
                                <Border BorderBrush="#88FFFFFF" BorderThickness="1" Width="18" Height="18">
                                    <TextBlock Text="S" FontSize="10" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                </Border>
                            </StackPanel>
                        </Button>
                        <Button x:Name="BtnLaunch" Style="{StaticResource LaunchBtn}" Content="LAUNCH GAME"/>
                    </StackPanel>
                </Grid>
            </Border>
        </Grid>
        </Viewbox>
    </Grid>
</Window>
"@

$Reader = New-Object System.Xml.XmlNodeReader $Xaml
$Window = [Windows.Markup.XamlReader]::Load($Reader)
$iconFile = Join-Path $ScriptDir "LarpSandwich.ico"
if (-not (Test-Path $iconFile)) { $iconFile = Join-Path $Root "LarpSandwich.ico" }
if (Test-Path $iconFile) {
    try {
        $Window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([System.Uri]::new($iconFile))
        $Window.Add_SourceInitialized({
            try {
                $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper $Window).Handle
                $big = [LarpTaskbarIcon]::LoadImage([IntPtr]::Zero, $iconFile, 1, 256, 256, 0x0010)
                $small = [LarpTaskbarIcon]::LoadImage([IntPtr]::Zero, $iconFile, 1, 32, 32, 0x0010)
                if ($big -ne [IntPtr]::Zero) { [void][LarpTaskbarIcon]::SendMessage($hwnd, 0x0080, [IntPtr]1, $big) }
                if ($small -ne [IntPtr]::Zero) { [void][LarpTaskbarIcon]::SendMessage($hwnd, 0x0080, [IntPtr]0, $small) }
            } catch {}
        })
    } catch {}
}
$ImgBackdrop  = $Window.FindName("ImgBackdrop")
$ImgBrandLogo = $Window.FindName("ImgBrandLogo")
if ($script:GameDir) {
    $splashPath = Join-Path $script:GameDir "xbs_splash.png"
    if (Test-Path $splashPath) {
        try {
            $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmp.BeginInit()
            $bmp.UriSource = [System.Uri]::new($splashPath)
            $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $bmp.EndInit()
            $ImgBackdrop.Source = $bmp
        } catch {}
    }
    $logoPath = Join-Path $script:GameDir "xbs_logo_480.png"
    if (Test-Path $logoPath) {
        try {
            $bmp2 = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmp2.BeginInit()
            $bmp2.UriSource = [System.Uri]::new($logoPath)
            $bmp2.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $bmp2.EndInit()
            $ImgBrandLogo.Source = $bmp2
        } catch {}
    }
}

$TabStrip    = $Window.FindName("TabStrip")
$RowsPanel   = $Window.FindName("RowsPanel")
$TxtDescTitle= $Window.FindName("TxtDescTitle")
$TxtDescBody = $Window.FindName("TxtDescBody")
$TxtExtraInfo= $Window.FindName("TxtExtraInfo")
$TxtSysSpecs = $Window.FindName("TxtSysSpecs")

function Get-SystemSpecsText {
    try {
        $cpuRaw = (Get-ItemProperty "HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0" -ErrorAction SilentlyContinue).ProcessorNameString
        $cpu = if ($cpuRaw) { ($cpuRaw -replace '\(R\)|\(TM\)|CPU\s*@.*$|\s+Processor', '' -replace '\s+', ' ').Trim() } else { "Unknown CPU" }
        $gpuObj = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch 'Basic|Microsoft|Virtual|Parsec|Remote' } |
            Sort-Object { if ($_.Name -match 'NVIDIA|RTX|GTX|Radeon|Arc') { 0 } else { 1 } } |
            Select-Object -First 1
        $gpu = if ($gpuObj) { $gpuObj.Name.Trim() } else { "Unknown GPU" }
        $script:GpuName = $gpu
        $vramGb = 0
        try {
            $qw = (Get-ItemProperty "HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*" -Name "HardwareInformation.qwMemorySize" -ErrorAction SilentlyContinue |
                Where-Object { $_."HardwareInformation.qwMemorySize" -gt 0 } |
                Sort-Object "HardwareInformation.qwMemorySize" -Descending |
                Select-Object -First 1)."HardwareInformation.qwMemorySize"
            if ($qw -gt 0) { $vramGb = [math]::Round($qw / 1GB) }
        } catch {}
        if ($vramGb -gt 0) { $gpu = "$gpu ($vramGb GB)" }
        $ramBytes = (Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).TotalPhysicalMemory
        $ram = if ($ramBytes -gt 0) { "$([math]::Round($ramBytes / 1GB)) GB RAM" } else { "" }
        $parts = @($gpu, $cpu, $ram) | Where-Object { $_ }
        return ($parts -join "   •   ")
    } catch {
        return "Windows x64 PC"
    }
}
$TxtSysSpecs.Text = Get-SystemSpecsText
$TxtCounter  = $Window.FindName("TxtCounter")
$TxtStatus   = $Window.FindName("TxtStatus")
$BtnLog      = $Window.FindName("BtnLog")
$BtnReset    = $Window.FindName("BtnReset")
$BtnSave     = $Window.FindName("BtnSave")
$BtnLaunch   = $Window.FindName("BtnLaunch")
$PcOverlay   = $Window.FindName("PcOverlay")
$PcStage     = $Window.FindName("PcStage")
$PcBar       = $Window.FindName("PcBar")
$PcPercent   = $Window.FindName("PcPercent")
$PcDetail    = $Window.FindName("PcDetail")
$PcLastLine  = $Window.FindName("PcLastLine")
$PcBtnLog    = $Window.FindName("PcBtnLog")
$PcBtnCancel = $Window.FindName("PcBtnCancel")

$ActiveRowBrush = $Window.FindResource("ActiveRowBrush")
$PinkBrush      = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F58CC8")
$TrackBrush     = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#4CFFFFFF")
$DarkTextBrush  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#241133")
$WhiteBrush     = [System.Windows.Media.Brushes]::White
$DimWhiteBrush  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#B8FFFFFF")
$DivBrush       = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#30FFFFFF")
$TabIdleBg      = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#24FFFFFF")

function Save-Settings {
    $script:Cfg | ConvertTo-Json -Depth 3 | Set-Content -Path $SettingsPath -Encoding UTF8
    if ($script:GameDir) { Set-Content -Path $GameDirFile -Value $script:GameDir -NoNewline -Encoding UTF8 }
    Sync-TitleSettingsIni
    $TxtStatus.Text = "Settings saved."
}

function Update-ExtraInfo {
    $c = $script:Cfg
    $scaleSuffix = if ($c.Dlss5Mode -eq "Native") { " $($c.Dlss5Scale)" } else { "" }
    $dlss5Txt = if ($c.Dlss5Mode -eq "Off") { "DLSS 5 Off" } else { "DLSS 5 $($c.Dlss5Mode)$scaleSuffix" }
    $rrStatus = if ($c.RayReconstruction -eq "On") { "Ray Reconstruction On" } else { "Ray Reconstruction Off" }
    $upLabel = $c.UpscalerScale.Replace("_", " ")
    $upLabel = (Get-Culture).TextInfo.ToTitleCase($upLabel)
    $consoleLabel = if ($c.Console -eq "series-x") { "Series X" } else { "Series S" }
    $TxtExtraInfo.Text = "ACTIVE PROFILE: $($c.GfxPreset)  •  $consoleLabel  •  $($c.Resolution)`nUPSCALING: $($c.Upscaler.ToUpper()) $upLabel  •  $rrStatus`nNEURAL RENDERING: $dlss5Txt"
}

function Select-Row($idx) {
    if ($script:RowControls.Count -eq 0) { return }
    $idx = [Math]::Max(0, [Math]::Min($idx, $script:RowControls.Count - 1))
    $script:SelectedIndex = $idx
    for ($i = 0; $i -lt $script:RowControls.Count; $i++) {
        $rc = $script:RowControls[$i]
        $isSel = ($i -eq $idx)
        $rc.Border.Background = if ($isSel) { $ActiveRowBrush } else { [System.Windows.Media.Brushes]::Transparent }
        $rc.Label.Foreground = if ($isSel) { $DarkTextBrush } else { $WhiteBrush }
        $rc.Label.FontWeight = if ($isSel) { "SemiBold" } else { "Normal" }
        if ($rc.ValueText) { $rc.ValueText.Foreground = if ($isSel) { $DarkTextBrush } else { $WhiteBrush } }
        if ($rc.IndexText) { $rc.IndexText.Foreground = if ($isSel) { $DarkTextBrush } else { $DimWhiteBrush } }
        if ($rc.LeftBtn)   { $rc.LeftBtn.Foreground   = if ($isSel) { $DarkTextBrush } else { $WhiteBrush } }
        if ($rc.RightBtn)  { $rc.RightBtn.Foreground  = if ($isSel) { $DarkTextBrush } else { $WhiteBrush } }
        if ($rc.ActionBtn) {
            $rc.ActionBtn.Background = if ($isSel) { $DarkTextBrush } else { $TabIdleBg }
            $rc.ActionBtn.Foreground = $WhiteBrush
        }
    }
    $item = $script:RowControls[$idx].Item
    if ($item.Key -eq "GfxPreset") {
        $TxtDescTitle.Text = "PRESET  •  $($script:Cfg.GfxPreset.ToUpper())"
        $TxtDescBody.Text = (Get-PresetDescription $script:Cfg.GfxPreset)
    } else {
        $TxtDescTitle.Text = $item.Label.ToUpper()
        $TxtDescBody.Text = $item.Desc
    }
    $TxtCounter.Text = "$($idx + 1)  /  $($script:RowControls.Count)"
    Update-ExtraInfo
}

function Apply-GfxPreset($name) {
    $presets = @{
        "Optimized" = @{
            Console = "series-x"; UpscalerScale = "quality"; DlssPreset = "L"; RayReconstruction = "On"; Dlss5Mode = "Off"; GfxDof = "off"; GfxVignette = "off"; GfxMotionBlur = "off"
            GfxGi = "default"; GfxReflections = "high"; GfxLighting = "default"; GfxBvh = "high"
            GfxDirShadows = "medium"; GfxLocalShadows = "low"; GfxRtDirShadows = "default"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "medium"; GfxTexStreaming = "ultra"; GfxPom = "high"; GfxSss = "high"
            GfxDecals = "high"; GfxWaterWaves = "high"; GfxTrees = "default"; GfxImposters = "ultra"
            GfxLodScale = "default"; GfxGrassLod = "default"; GfxTessellation = "default"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "default"; GfxParticles = "default"; GfxMirrors = "default"
            GfxGrassShadows = "high"; GfxPartShadows = "default"; GfxSoftShadows = "low"
        }
        "Smooth 30+" = @{
            Console = "series-x"; UpscalerScale = "balanced"; DlssPreset = "L"; RayReconstruction = "On"; Dlss5Mode = "Off"; GfxDof = "off"; GfxVignette = "off"; GfxMotionBlur = "off"
            GfxGi = "default"; GfxReflections = "high"; GfxLighting = "default"; GfxBvh = "high"
            GfxDirShadows = "medium"; GfxLocalShadows = "low"; GfxRtDirShadows = "default"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "medium"; GfxTexStreaming = "ultra"; GfxPom = "high"; GfxSss = "high"
            GfxDecals = "high"; GfxWaterWaves = "high"; GfxTrees = "default"; GfxImposters = "ultra"
            GfxLodScale = "default"; GfxGrassLod = "default"; GfxTessellation = "default"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "default"; GfxParticles = "default"; GfxMirrors = "default"
            GfxGrassShadows = "high"; GfxPartShadows = "default"; GfxSoftShadows = "low"
        }
        "PS5 Pro" = @{
            Console = "series-x"; UpscalerScale = "quality"; RayReconstruction = "On"; GfxDof = "off"; GfxVignette = "off"; GfxMotionBlur = "off"
            GfxGi = "high"; GfxReflections = "high"; GfxLighting = "high"; GfxBvh = "ultra"
            GfxDirShadows = "low"; GfxLocalShadows = "low"; GfxRtDirShadows = "low"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "high"; GfxTexStreaming = "medium"; GfxPom = "high"; GfxSss = "high"
            GfxDecals = "high"; GfxWaterWaves = "high"; GfxTrees = "default"; GfxImposters = "default"
            GfxLodScale = "default"; GfxGrassLod = "default"; GfxTessellation = "high"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "high"; GfxParticles = "high"; GfxMirrors = "high"
            GfxGrassShadows = "high"; GfxPartShadows = "on"; GfxSoftShadows = "high"
        }
        "Potato" = @{
            Console = "series-s"; UpscalerScale = "performance"; DlssPreset = "L"; RayReconstruction = "Off"; Dlss5Mode = "Off"
            GfxGi = "medium"; GfxReflections = "low"; GfxLighting = "medium"; GfxBvh = "low"
            GfxDirShadows = "low"; GfxLocalShadows = "low"; GfxRtDirShadows = "low"; GfxRtLocalShadows = "low"
            GfxVolumetrics = "low"; GfxTexStreaming = "low"; GfxPom = "low"; GfxSss = "low"
            GfxDecals = "low"; GfxWaterWaves = "low"; GfxTrees = "low"; GfxImposters = "low"
            GfxLodScale = "0.25"; GfxGrassLod = "0.25"; GfxTessellation = "low"; GfxTreeTess = "off"
            GfxWaterTess = "low"; GfxWaterQuality = "low"; GfxParticles = "low"; GfxMirrors = "low"
            GfxGrassShadows = "low"; GfxPartShadows = "off"; GfxSoftShadows = "low"
            GfxDof = "off"; GfxVignette = "off"; GfxMotionBlur = "off"
        }
        "6GB Survival" = @{
            Console = "series-s"; Resolution = "1920x1080"; UpscalerScale = "performance"; DlssPreset = "L"
            RayReconstruction = "On"; FgMode = "off"; Dlss5Mode = "Off"; CardBudget = 5200
            GfxGi = "medium"; GfxReflections = "low"; GfxLighting = "medium"; GfxBvh = "low"
            GfxDirShadows = "low"; GfxLocalShadows = "low"; GfxRtDirShadows = "low"; GfxRtLocalShadows = "low"
            GfxVolumetrics = "low"; GfxTexStreaming = "medium"; GfxPom = "low"; GfxSss = "low"
            GfxDecals = "low"; GfxWaterWaves = "low"; GfxTrees = "low"; GfxImposters = "low"
            GfxLodScale = "0.25"; GfxGrassLod = "0.25"; GfxTessellation = "low"; GfxTreeTess = "off"
            GfxWaterTess = "low"; GfxWaterQuality = "low"; GfxParticles = "low"; GfxMirrors = "low"
            GfxGrassShadows = "low"; GfxPartShadows = "off"; GfxSoftShadows = "low"
            GfxDof = "off"; GfxVignette = "off"; GfxMotionBlur = "off"; GfxSharpening = "off"
        }
        "8GB Quality" = @{
            Console = "series-s"; Resolution = "1920x1080"; UpscalerScale = "quality"; DlssPreset = "L"
            RayReconstruction = "On"; FgMode = "off"; Dlss5Mode = "Off"; CardBudget = 6800
            GfxGi = "high"; GfxReflections = "high"; GfxLighting = "high"; GfxBvh = "high"
            GfxDirShadows = "medium"; GfxLocalShadows = "low"; GfxRtDirShadows = "low"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "medium"; GfxTexStreaming = "medium"; GfxPom = "high"; GfxSss = "high"
            GfxDecals = "high"; GfxWaterWaves = "high"; GfxTrees = "default"; GfxImposters = "default"
            GfxLodScale = "default"; GfxGrassLod = "default"; GfxTessellation = "high"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "high"; GfxParticles = "high"; GfxMirrors = "high"
            GfxGrassShadows = "high"; GfxPartShadows = "off"; GfxSoftShadows = "medium"
            GfxDof = "off"; GfxVignette = "off"; GfxMotionBlur = "off"; GfxSharpening = "off"
        }
        "Low" = @{
            Console = "series-s"; UpscalerScale = "performance"; DlssPreset = "L"; RayReconstruction = "On"; Dlss5Mode = "Off"
            GfxGi = "medium"; GfxReflections = "low"; GfxLighting = "medium"; GfxBvh = "low"
            GfxDirShadows = "medium"; GfxLocalShadows = "medium"; GfxRtDirShadows = "default"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "low"; GfxTexStreaming = "medium"; GfxPom = "off"; GfxSss = "off"
            GfxDecals = "low"; GfxWaterWaves = "low"; GfxTrees = "low"; GfxImposters = "low"
            GfxLodScale = "0.5"; GfxGrassLod = "0.5"; GfxTessellation = "low"; GfxTreeTess = "off"
            GfxWaterTess = "low"; GfxWaterQuality = "low"; GfxParticles = "low"; GfxMirrors = "low"
            GfxGrassShadows = "low"; GfxPartShadows = "off"; GfxSoftShadows = "low"
        }
        "Medium" = @{
            Console = "series-s"; UpscalerScale = "balanced"; DlssPreset = "L"; RayReconstruction = "On"; Dlss5Mode = "Off"
            GfxGi = "medium"; GfxReflections = "medium"; GfxLighting = "medium"; GfxBvh = "medium"
            GfxDirShadows = "medium"; GfxLocalShadows = "medium"; GfxRtDirShadows = "default"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "medium"; GfxTexStreaming = "high"; GfxPom = "medium"; GfxSss = "medium"
            GfxDecals = "medium"; GfxWaterWaves = "medium"; GfxTrees = "default"; GfxImposters = "default"
            GfxLodScale = "default"; GfxGrassLod = "default"; GfxTessellation = "default"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "default"; GfxParticles = "default"; GfxMirrors = "default"
            GfxGrassShadows = "default"; GfxPartShadows = "default"; GfxSoftShadows = "default"
        }
        "High" = @{
            Console = "series-x"; UpscalerScale = "quality"; DlssPreset = "L"; RayReconstruction = "On"; Dlss5Mode = "Off"
            GfxGi = "default"; GfxReflections = "high"; GfxLighting = "default"; GfxBvh = "high"
            GfxDirShadows = "default"; GfxLocalShadows = "default"; GfxRtDirShadows = "default"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "default"; GfxTexStreaming = "ultra"; GfxPom = "high"; GfxSss = "high"
            GfxDecals = "high"; GfxWaterWaves = "high"; GfxTrees = "default"; GfxImposters = "ultra"
            GfxLodScale = "default"; GfxGrassLod = "default"; GfxTessellation = "default"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "default"; GfxParticles = "default"; GfxMirrors = "default"
            GfxGrassShadows = "default"; GfxPartShadows = "default"; GfxSoftShadows = "default"
        }
        "Ultra" = @{
            Console = "series-x"; UpscalerScale = "ultra_quality"; DlssPreset = "L"; RayReconstruction = "On"; Dlss5Mode = "Off"
            GfxGi = "high"; GfxReflections = "high"; GfxLighting = "high"; GfxBvh = "high"
            GfxDirShadows = "high"; GfxLocalShadows = "high"; GfxRtDirShadows = "default"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "default"; GfxTexStreaming = "ultra"; GfxPom = "high"; GfxSss = "high"
            GfxDecals = "high"; GfxWaterWaves = "high"; GfxTrees = "default"; GfxImposters = "ultra"
            GfxLodScale = "1.5"; GfxGrassLod = "default"; GfxTessellation = "high"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "default"; GfxParticles = "high"; GfxMirrors = "high"
            GfxGrassShadows = "high"; GfxPartShadows = "on"; GfxSoftShadows = "high"
        }
        "Cinematic" = @{
            Console = "series-x"; UpscalerScale = "ultra_quality"; DlssPreset = "L"; RayReconstruction = "On"; Dlss5Mode = "Off"
            GfxGi = "high"; GfxReflections = "high"; GfxLighting = "high"; GfxBvh = "ultra"
            GfxDirShadows = "ultra"; GfxLocalShadows = "high"; GfxRtDirShadows = "default"; GfxRtLocalShadows = "default"
            GfxVolumetrics = "default"; GfxTexStreaming = "ultra"; GfxPom = "ultra"; GfxSss = "ultra"
            GfxDecals = "ultra"; GfxWaterWaves = "high"; GfxTrees = "default"; GfxImposters = "ultra"
            GfxLodScale = "1.5"; GfxGrassLod = "1.5"; GfxTessellation = "ultra"; GfxTreeTess = "off"
            GfxWaterTess = "default"; GfxWaterQuality = "default"; GfxParticles = "ultra"; GfxMirrors = "high"
            GfxGrassShadows = "ultra"; GfxPartShadows = "on"; GfxSoftShadows = "ultra"
        }
    }
    if ($presets.ContainsKey($name)) {
        $p = $presets[$name]
        foreach ($k in $p.Keys) { $script:Cfg[$k] = $p[$k] }
        if (-not $p.ContainsKey("Resolution")) { $script:Cfg.Resolution = $Defaults.Resolution }
        if (-not $p.ContainsKey("CardBudget")) { $script:Cfg.CardBudget = $Defaults.CardBudget }
        $script:Cfg.GfxPreset = $name
    }
}

# Sets a slider row's value (snapped to its step, clamped to its range) and redraws its bar.
function Set-SliderValue([int]$idx, [double]$val) {
    if ($idx -lt 0 -or $idx -ge $script:RowControls.Count) { return }
    $rc = $script:RowControls[$idx]
    $item = $rc.Item
    $step = [Math]::Max(1, [int]$item.Step)
    $v = [int]($item.Min + [Math]::Round(($val - $item.Min) / $step) * $step)
    $v = [Math]::Max($item.Min, [Math]::Min($item.Max, $v))
    if ($script:Cfg[$item.Key] -eq $v -and $rc.ValueText.Text -eq "$v") { return }
    $script:Cfg[$item.Key] = $v
    $rc.ValueText.Text = "$v"
    $pct = ($v - $item.Min) / [double]([Math]::Max(1, $item.Max - $item.Min))
    $rc.FillBar.Width = [Math]::Round($pct * 150)
}

# Slider bar mouse position (0..150 px) -> that row's value.
function Set-SliderFromMouse([int]$idx, $track, $e) {
    $item = $script:RowControls[$idx].Item
    $x = [Math]::Max(0.0, [Math]::Min(150.0, $e.GetPosition($track).X))
    Set-SliderValue $idx ($item.Min + ($x / 150.0) * ($item.Max - $item.Min))
}

function Step-Selected($delta) {
    if ($script:RowControls.Count -eq 0) { return }
    $rc = $script:RowControls[$script:SelectedIndex]
    $item = $rc.Item
    if ($item.Type -eq "Cycle") {
        $opts = $item.Options
        $cur = [Array]::IndexOf($opts, [string]$script:Cfg[$item.Key])
        if ($cur -lt 0) { $cur = 0 }
        $next = ($cur + $delta + $opts.Count) % $opts.Count
        $script:Cfg[$item.Key] = $opts[$next]
        $rc.ValueText.Text = $opts[$next]
        $rc.IndexText.Text = "$($next + 1) / $($opts.Count)"
        if ($item.Key -eq "Dlss5Mode") {
            $TxtStatus.Text = if ($opts[$next] -eq "Native") {
                "DLSS 5 set to Native ($($script:Cfg.Dlss5Scale))."
            } else {
                "DLSS 5 disabled."
            }
            Update-ExtraInfo
        } elseif ($item.Key -eq "GfxPreset") {
            $presetName = $opts[$next]
            if ($presetName -ne "Custom") {
                Apply-GfxPreset $presetName
                Render-Rows
                $TxtStatus.Text = "Applied $presetName preset."
            } else {
                $TxtDescTitle.Text = "PRESET  •  CUSTOM"
                $TxtDescBody.Text = (Get-PresetDescription "Custom")
                Update-ExtraInfo
            }
        } elseif ($item.Key -like "Gfx*" -and $item.Key -notin @("GfxMotionBlur", "GfxSharpening", "GfxMipBias")) {
            if ($script:Cfg.GfxPreset -ne "Custom") {
                $script:Cfg.GfxPreset = "Custom"
                if ($script:RowControls.Count -gt 0 -and $script:RowControls[0].Item.Key -eq "GfxPreset") {
                    $script:RowControls[0].ValueText.Text = "Custom"
                    $script:RowControls[0].IndexText.Text = "1 / $($script:RowControls[0].Item.Options.Count)"
                }
                Update-ExtraInfo
            }
        }
    } elseif ($item.Type -eq "Slider") {
        Set-SliderValue $script:SelectedIndex ([int]$script:Cfg[$item.Key] + ($delta * $item.Step))
    }
}

function Run-RowAction($item) {
    if ($item.Key -eq "_BrowseGame") {
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Select the folder containing game_scarlett_master.exe"
        if ($script:GameDir -and (Test-Path $script:GameDir)) { $dlg.SelectedPath = $script:GameDir }
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $script:GameDir = $dlg.SelectedPath
            Save-Settings
            Update-ExtraInfo
        }
    } elseif ($item.Key -eq "_BrowseCache") {
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Select Shader Cache Folder (ASCII/English path recommended)"
        $dlg.ShowNewFolderButton = $true
        $curCache = Get-EffectiveCacheDir
        if (Test-Path $curCache) { $dlg.SelectedPath = $curCache }
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $script:Cfg.CacheDir = $dlg.SelectedPath
            Save-Settings
            $TxtStatus.Text = "Shader cache folder set: $($script:Cfg.CacheDir)"
        }
    } elseif ($item.Key -eq "_PrecompileOffline") {
        & $LaunchOfflinePrecompile
    } elseif ($item.Key -eq "_OpenMods") {
        $modsDir = Join-Path $Root "mods"
        New-Item -ItemType Directory -Force -Path $modsDir | Out-Null
        Start-Process explorer.exe -ArgumentList "`"$modsDir`""
        $TxtStatus.Text = "Opened mods folder: $modsDir"
    } elseif ($item.Key -eq "_RefreshMods") {
        Render-Rows
        $TxtStatus.Text = "Mod list refreshed."
    } elseif ($item.ContainsKey("ModPath")) {
        Toggle-Mod $item.ModPath
    }
}

# --- Mods tab ------------------------------------------------------------------
# larp.exe loads every .dll / .asi from these folders (deduplicated by file name).
# Disabling renames a mod to "<name>.disabled" so the loader skips it.
function Get-ModFolders {
    $dirs = [ordered]@{ "LarpSandwich\mods" = (Join-Path $Root "mods"); "bin\mods" = (Join-Path $Bin "mods") }
    if ($env:LOCALAPPDATA) { $dirs["%LOCALAPPDATA%\larp\mods"] = (Join-Path $env:LOCALAPPDATA "larp\mods") }
    return $dirs
}

function Get-InstalledMods {
    $mods = @()
    $folders = Get-ModFolders
    foreach ($label in $folders.Keys) {
        $dir = $folders[$label]
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in (Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
            if ($f.Name.StartsWith("._")) { continue }
            if ($f.Name -notmatch '\.(dll|asi)(\.disabled)?$') { continue }
            $enabled = -not $f.Name.EndsWith(".disabled", [StringComparison]::OrdinalIgnoreCase)
            $mods += [pscustomobject]@{
                Name    = $(if ($enabled) { $f.Name } else { $f.Name.Substring(0, $f.Name.Length - ".disabled".Length) })
                Path    = $f.FullName
                Folder  = $label
                Enabled = $enabled
                SizeKb  = [Math]::Max(1, [Math]::Round($f.Length / 1KB))
                Date    = $f.LastWriteTime.ToString("yyyy-MM-dd")
            }
        }
    }
    return ,$mods
}

function Toggle-Mod($path) {
    if (Get-Process -Name "larp" -ErrorAction SilentlyContinue) {
        [System.Windows.MessageBox]::Show("larp.exe is running.`n`nClose the game before enabling or disabling mods.", "Game Running") | Out-Null
        return
    }
    try {
        $leaf = Split-Path -Leaf $path
        if ($leaf.EndsWith(".disabled", [StringComparison]::OrdinalIgnoreCase)) {
            $newLeaf = $leaf.Substring(0, $leaf.Length - ".disabled".Length)
            $verb = "Enabled"
        } else {
            $newLeaf = "$leaf.disabled"
            $verb = "Disabled"
        }
        $target = Join-Path (Split-Path -Parent $path) $newLeaf
        if (Test-Path -LiteralPath $target) {
            [System.Windows.MessageBox]::Show("Cannot rename: '$newLeaf' already exists in that folder.", "Mod Conflict") | Out-Null
            return
        }
        Rename-Item -LiteralPath $path -NewName $newLeaf -ErrorAction Stop
        $TxtStatus.Text = "$verb mod: $($newLeaf -replace '\.disabled$', '')"
    } catch {
        [System.Windows.MessageBox]::Show("Could not change mod:`n$($_.Exception.Message)", "Mod Error") | Out-Null
    }
    Render-Rows
}

function Get-ModsTabItems {
    $folders = Get-ModFolders
    $folderList = ($folders.Keys | ForEach-Object { "• $_ — $($folders[$_])" }) -join "`n"
    $items = @(
        @{ Section = "MOD LOADER" }
        @{ Key = "ModLoader"; Label = "Load Mods"; Type = "Cycle"; Options = @("On", "Off");
           Desc = "Loads native .dll / .asi mods when the game starts.`n`n• On — Loads every enabled mod from the mods folders.`n• Off — Starts the game with no mods (useful to check whether a mod is causing a crash).`n`nFolders scanned:`n$folderList" }
        @{ Key = "_OpenMods"; Label = "Open Mods Folder"; Type = "Action"; ActionText = "OPEN";
           Desc = "Opens the LarpSandwich\mods folder (it is created if missing).`n`nDrop .dll or .asi mod files here, then press REFRESH.`n`nAll folders scanned:`n$folderList" }
        @{ Key = "_RefreshMods"; Label = "Refresh Mod List"; Type = "Action"; ActionText = "REFRESH";
           Desc = "Rescans the mods folders after adding or removing files." }
    )
    $mods = Get-InstalledMods
    $on = @($mods | Where-Object { $_.Enabled }).Count
    $items += @{ Section = "INSTALLED MODS ($on enabled / $($mods.Count) total)" }
    if ($mods.Count -eq 0) {
        $items += @{ Key = "_NoMods"; Label = "No mods installed"; Type = "Info"; Tag = "EMPTY";
                     Desc = "No .dll or .asi files were found.`n`nUse OPEN MODS FOLDER, drop your mod files in, then press REFRESH." }
    }
    $seen = @{}
    foreach ($m in $mods) {
        $dup = $m.Enabled -and $seen.ContainsKey($m.Name.ToLowerInvariant())
        if ($m.Enabled -and -not $dup) { $seen[$m.Name.ToLowerInvariant()] = $m.Folder }
        $note = if ($dup) { "`n`nWarning: another enabled mod with this file name is in '$($seen[$m.Name.ToLowerInvariant()])'. Only that one will load." } else { "" }
        $items += @{
            Key = "_Mod:$($m.Path)"; ModPath = $m.Path; Label = $m.Name; Type = "Action"
            ActionText = $(if ($m.Enabled) { "ENABLED" } else { "DISABLED" })
            Desc = "Folder: $($m.Folder)`nSize: $($m.SizeKb) KB   •   Modified: $($m.Date)`n`nStatus: $(if ($m.Enabled) { 'Enabled — loads at game start.' } else { 'Disabled — skipped by the loader.' })`n`nClick the button to $(if ($m.Enabled) { 'disable' } else { 'enable' }) this mod (renames the file; close the game first).$note"
        }
    }
    # Mods that install into the game folder as a proxy of one of the game's own DLLs (TrueKeys
    # replaces amd_fidelityfx_loader_xbox.dll and keeps the original as *_original.dll).
    if ($script:GameDir -and (Test-Path -LiteralPath $script:GameDir)) {
        $gameMods = @()
        if (Test-Path -LiteralPath (Join-Path $script:GameDir "truekeys.ini")) {
            $gameMods += @{ Key = "_GmTrueKeys"; Label = "TrueKeys (keyboard prompts & controls)"; Type = "Info"; Tag = "GAME FOLDER";
                            Desc = "TrueKeys is installed in your game folder (it replaces amd_fidelityfx_loader_xbox.dll and keeps the original as amd_fidelityfx_loader_xbox_original.dll). LarpSandwich detects it at startup and hands keyboard input to it.`n`nSettings: truekeys.ini in the game folder. To remove it, follow TrueKeys' own uninstall steps (restore the _original DLL)." }
        }
        foreach ($orig in (Get-ChildItem -LiteralPath $script:GameDir -Filter "*_original.dll" -File -ErrorAction SilentlyContinue)) {
            $proxyName = $orig.Name -replace '_original\.dll$', '.dll'
            if ($proxyName -eq "amd_fidelityfx_loader_xbox.dll" -and (Test-Path -LiteralPath (Join-Path $script:GameDir "truekeys.ini"))) { continue }
            $gameMods += @{ Key = "_Gm$proxyName"; Label = "$proxyName (proxy mod)"; Type = "Info"; Tag = "GAME FOLDER";
                            Desc = "A mod replaces the game's $proxyName in your game folder (the original is kept as $($orig.Name)). It loads with the game; it is not managed by this list." }
        }
        if ($gameMods.Count -gt 0) {
            $items += @{ Section = "GAME FOLDER MODS" }
            $items += $gameMods
        }
    }
    $proxy = Join-Path $Bin "winmm.dll"
    if (Test-Path -LiteralPath $proxy) {
        $items += @{ Section = "PROXY DLLS" }
        $items += @{ Key = "_Winmm"; Label = "winmm.dll (bin)"; Type = "Info"; Tag = "PROXY";
                     Desc = "A winmm.dll proxy beside larp.exe is loaded first (for example MFG Unlocker).`n`nIt is not managed by this list; remove or rename it in the bin folder to stop it loading." }
    }
    return ,$items
}

function Render-Tabs {
    $TabStrip.Children.Clear()
    $tabStyle = $Window.FindResource("TabBtn")
    foreach ($t in $TabOrder) {
        $isAct = ($t -eq $script:CurrentTab)
        $btn = New-Object System.Windows.Controls.Button
        $btn.Style = $tabStyle
        $btn.Content = $t
        $btn.Tag = $t
        $btn.Background = if ($isAct) { $WhiteBrush } else { $TabIdleBg }
        $btn.Foreground = if ($isAct) { $DarkTextBrush } else { $WhiteBrush }
        $btn.Add_Click({
            param($s, $e)
            $script:CurrentTab = [string]$s.Tag
            $script:SelectedIndex = 0
            Render-Tabs
            Render-Rows
        })
        $TabStrip.Children.Add($btn) | Out-Null
    }
}

function Render-Rows {
    $RowsPanel.Children.Clear()
    $script:RowControls = @()
    $items = if ($script:CurrentTab -eq "MODS") { Get-ModsTabItems } else { $TabItems[$script:CurrentTab] }
    $rowIdx = 0

    foreach ($item in $items) {
        if ($item.ContainsKey("Section")) {
            $hdr = New-Object System.Windows.Controls.TextBlock
            $hdr.Text = $item.Section
            $hdr.FontSize = 15.5
            $hdr.FontWeight = "Bold"
            $hdr.Foreground = $WhiteBrush
            $hdr.Margin = New-Object System.Windows.Thickness(4, $(if ($rowIdx -eq 0) { 2 } else { 18 }), 0, 8)
            $RowsPanel.Children.Add($hdr) | Out-Null
            continue
        }

        $myIdx = $rowIdx
        $rowIdx++

        $border = New-Object System.Windows.Controls.Border
        $border.Padding = New-Object System.Windows.Thickness(12, 9, 12, 9)
        $border.BorderBrush = $DivBrush
        $border.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
        $border.Cursor = [System.Windows.Input.Cursors]::Hand

        $grid = New-Object System.Windows.Controls.Grid
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::Auto
        $grid.ColumnDefinitions.Add($c0); $grid.ColumnDefinitions.Add($c1)

        $lbl = New-Object System.Windows.Controls.TextBlock
        $lbl.Text = $item.Label
        $lbl.FontSize = 13.5
        $lbl.VerticalAlignment = "Center"
        [System.Windows.Controls.Grid]::SetColumn($lbl, 0)
        $grid.Children.Add($lbl) | Out-Null

        $rightPanel = New-Object System.Windows.Controls.StackPanel
        $rightPanel.Orientation = "Horizontal"
        $rightPanel.VerticalAlignment = "Center"
        [System.Windows.Controls.Grid]::SetColumn($rightPanel, 1)

        $valText = $null; $idxText = $null; $leftBtn = $null; $rightBtn = $null; $fillBar = $null; $actBtn = $null

        if ($item.Type -eq "Info") {
            $valText = New-Object System.Windows.Controls.TextBlock
            $valText.Text = $item.Tag
            $valText.FontSize = 11.5
            $valText.FontWeight = "Bold"
            $valText.VerticalAlignment = "Center"
            $rightPanel.Children.Add($valText) | Out-Null
        } elseif ($item.Type -eq "Cycle") {
            $opts = $item.Options
            $cur = [Array]::IndexOf($opts, [string]$script:Cfg[$item.Key])
            if ($cur -lt 0) { $cur = 0 }

            $valText = New-Object System.Windows.Controls.TextBlock
            $valText.Text = $opts[$cur]
            $valText.FontSize = 13.5
            $valText.FontWeight = "SemiBold"
            $valText.VerticalAlignment = "Center"
            $valText.Margin = New-Object System.Windows.Thickness(0, 0, 12, 0)

            $idxText = New-Object System.Windows.Controls.TextBlock
            $idxText.Text = "$($cur + 1) / $($opts.Count)"
            $idxText.FontSize = 12
            $idxText.VerticalAlignment = "Center"
            $idxText.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)

            $leftBtn = New-Object System.Windows.Controls.Button
            $leftBtn.Content = "<"
            $leftBtn.Tag = $myIdx
            $leftBtn.Width = 24; $leftBtn.Height = 24
            $leftBtn.Background = [System.Windows.Media.Brushes]::Transparent
            $leftBtn.BorderThickness = New-Object System.Windows.Thickness(0)
            $leftBtn.FontWeight = "Bold"; $leftBtn.FontSize = 14
            $leftBtn.Cursor = [System.Windows.Input.Cursors]::Hand
            $leftBtn.Add_Click({ param($s,$e); Select-Row ([int]$s.Tag); Step-Selected -1; $e.Handled = $true })

            $rightBtn = New-Object System.Windows.Controls.Button
            $rightBtn.Content = ">"
            $rightBtn.Tag = $myIdx
            $rightBtn.Width = 24; $rightBtn.Height = 24
            $rightBtn.Background = [System.Windows.Media.Brushes]::Transparent
            $rightBtn.BorderThickness = New-Object System.Windows.Thickness(0)
            $rightBtn.FontWeight = "Bold"; $rightBtn.FontSize = 14
            $rightBtn.Cursor = [System.Windows.Input.Cursors]::Hand
            $rightBtn.Add_Click({ param($s,$e); Select-Row ([int]$s.Tag); Step-Selected 1; $e.Handled = $true })

            $rightPanel.Children.Add($valText) | Out-Null
            $rightPanel.Children.Add($idxText) | Out-Null
            $rightPanel.Children.Add($leftBtn) | Out-Null
            $rightPanel.Children.Add($rightBtn) | Out-Null
        } elseif ($item.Type -eq "Slider") {
            $val = [int]$script:Cfg[$item.Key]
            $pct = ($val - $item.Min) / [double]([Math]::Max(1, $item.Max - $item.Min))

            $leftBtn = New-Object System.Windows.Controls.Button
            $leftBtn.Content = "-"; $leftBtn.Tag = $myIdx; $leftBtn.Width = 20; $leftBtn.Height = 22
            $leftBtn.Background = [System.Windows.Media.Brushes]::Transparent
            $leftBtn.BorderThickness = New-Object System.Windows.Thickness(0)
            $leftBtn.FontWeight = "Bold"; $leftBtn.FontSize = 14
            $leftBtn.Cursor = [System.Windows.Input.Cursors]::Hand
            $leftBtn.Add_Click({ param($s,$e); Select-Row ([int]$s.Tag); Step-Selected -1; $e.Handled = $true })

            $track = New-Object System.Windows.Controls.Grid
            $track.Width = 150; $track.Height = 8; $track.Margin = New-Object System.Windows.Thickness(6, 0, 6, 0)
            $track.VerticalAlignment = "Center"
            $trackBg = New-Object System.Windows.Controls.Border
            $trackBg.Background = $TrackBrush; $trackBg.CornerRadius = New-Object System.Windows.CornerRadius(2)
            $fillBar = New-Object System.Windows.Controls.Border
            $fillBar.Background = $PinkBrush; $fillBar.CornerRadius = New-Object System.Windows.CornerRadius(2)
            $fillBar.HorizontalAlignment = "Left"
            $fillBar.Width = [Math]::Round($pct * 150)
            $track.Children.Add($trackBg) | Out-Null
            $track.Children.Add($fillBar) | Out-Null
            # Click or drag anywhere on the bar to set the value; mouse wheel steps it.
            # (A transparent background and taller hit area make the thin bar easy to grab.)
            $track.Background = [System.Windows.Media.Brushes]::Transparent
            $track.Height = 22
            $trackBg.Height = 8; $trackBg.VerticalAlignment = "Center"
            $fillBar.Height = 8; $fillBar.VerticalAlignment = "Center"
            $track.Cursor = [System.Windows.Input.Cursors]::Hand
            $track.Tag = $myIdx
            $track.Add_MouseLeftButtonDown({
                param($s, $e)
                $ix = [int]$s.Tag
                Select-Row $ix
                [void]$s.CaptureMouse()
                Set-SliderFromMouse $ix $s $e
                $e.Handled = $true
            })
            $track.Add_MouseMove({
                param($s, $e)
                if ($s.IsMouseCaptured) { Set-SliderFromMouse ([int]$s.Tag) $s $e }
            })
            $track.Add_MouseLeftButtonUp({ param($s, $e); $s.ReleaseMouseCapture(); $e.Handled = $true })
            $track.Add_MouseWheel({
                param($s, $e)
                $ix = [int]$s.Tag
                Select-Row $ix
                Step-Selected $(if ($e.Delta -gt 0) { 1 } else { -1 })
                $e.Handled = $true
            })

            $rightBtn = New-Object System.Windows.Controls.Button
            $rightBtn.Content = "+"; $rightBtn.Tag = $myIdx; $rightBtn.Width = 20; $rightBtn.Height = 22
            $rightBtn.Background = [System.Windows.Media.Brushes]::Transparent
            $rightBtn.BorderThickness = New-Object System.Windows.Thickness(0)
            $rightBtn.FontWeight = "Bold"; $rightBtn.FontSize = 14
            $rightBtn.Cursor = [System.Windows.Input.Cursors]::Hand
            $rightBtn.Add_Click({ param($s,$e); Select-Row ([int]$s.Tag); Step-Selected 1; $e.Handled = $true })

            $valText = New-Object System.Windows.Controls.TextBlock
            $valText.Text = "$val"
            $valText.Width = 44; $valText.TextAlignment = "Right"
            $valText.FontSize = 13.5; $valText.FontWeight = "SemiBold"
            $valText.VerticalAlignment = "Center"

            $rightPanel.Children.Add($leftBtn) | Out-Null
            $rightPanel.Children.Add($track) | Out-Null
            $rightPanel.Children.Add($rightBtn) | Out-Null
            $rightPanel.Children.Add($valText) | Out-Null
        } elseif ($item.Type -eq "Action") {
            $actBtn = New-Object System.Windows.Controls.Button
            $actBtn.Content = $item.ActionText
            $actBtn.Tag = $myIdx
            $actBtn.Padding = New-Object System.Windows.Thickness(12, 4, 12, 4)
            $actBtn.FontWeight = "Bold"; $actBtn.FontSize = 11.5
            $actBtn.BorderThickness = New-Object System.Windows.Thickness(0)
            $actBtn.Cursor = [System.Windows.Input.Cursors]::Hand
            $actBtn.Add_Click({
                param($s,$e)
                $ix = [int]$s.Tag
                Select-Row $ix
                Run-RowAction $script:RowControls[$ix].Item
                $e.Handled = $true
            })
            $rightPanel.Children.Add($actBtn) | Out-Null
        }

        $grid.Children.Add($rightPanel) | Out-Null
        $border.Child = $grid
        $border.Tag = $myIdx
        $border.Add_MouseLeftButtonDown({ param($s,$e); Select-Row ([int]$s.Tag) })
        $border.Add_MouseEnter({ param($s,$e); Select-Row ([int]$s.Tag) })

        $RowsPanel.Children.Add($border) | Out-Null
        $script:RowControls += [pscustomobject]@{
            Item = $item; Border = $border; Label = $lbl;
            ValueText = $valText; IndexText = $idxText;
            LeftBtn = $leftBtn; RightBtn = $rightBtn; FillBar = $fillBar; ActionBtn = $actBtn
        }
    }
    Select-Row $script:SelectedIndex
}

$BtnSave.Add_Click({ Save-Settings })

$BtnReset.Add_Click({
    foreach ($k in $Defaults.Keys) { $script:Cfg[$k] = $Defaults[$k] }
    Render-Rows
    $TxtStatus.Text = "Restored default recommended settings."
})

$BtnLog.Add_Click({
    $logFile = Join-Path $Root "logs\play.log"
    if (Test-Path $logFile) { Start-Process notepad.exe -ArgumentList "`"$logFile`"" }
    else { $TxtStatus.Text = "No logs\play.log found yet." }
})

# DLSS / Skodar frame generation need an RTX 40- or 50-series card (NVIDIA's DLSS FG hardware).
# Returns $true when the detected GPU cannot run them.
function Test-NoDlssFg {
    $n = [string]$script:GpuName
    if (-not $n -or $n -eq "Unknown GPU") { return $false }
    if ($n -match 'RTX\s*(PRO\s*)?\d*\s*(40|50)\d\d|RTX\s*[456]000\s*Ada|RTX\s*PRO\s*\d{4}\s*Blackwell') { return $false }
    return $true
}

$LaunchAction = {
    if ($script:Cfg.FgMode -ne "off" -and $script:Cfg.FgGenerator -in @("dlss", "skodar") -and (Test-NoDlssFg)) {
        $r = [System.Windows.MessageBox]::Show("Frame Generation is set to '$($script:Cfg.FgGenerator)', but DLSS Frame Generation only runs on RTX 40- and 50-series cards.`n`nDetected GPU: $($script:GpuName)`n`nSwitch Frame Generator to XeSS (works on your card, 2x-4x)?`n`nYes = switch to XeSS and launch`nNo = launch without frame generation", "Frame Generation Not Supported", "YesNoCancel")
        if ($r -eq "Cancel") { return }
        if ($r -eq "Yes") { $script:Cfg.FgGenerator = "xess"; if ($script:Cfg.FgMode -in @("5x", "6x")) { $script:Cfg.FgMode = "4x" } }
        else { $script:Cfg.FgMode = "off" }
        Render-Rows
    }
    if (Test-PcRunning) {
        $PcOverlay.Visibility = "Visible"
        [System.Windows.MessageBox]::Show("The shader precompile is still running.`n`nWait for it to finish (or cancel it) before launching the game.", "Precompile Running") | Out-Null
        return
    }
    Save-Settings
    if (Get-Process -Name "larp" -ErrorAction SilentlyContinue) {
        [System.Windows.MessageBox]::Show("larp.exe is already running.`n`nClose the running game or end larp.exe in Task Manager before launching again.", "Already Running") | Out-Null
        return
    }
    $gameExe = Join-Path $script:GameDir "game_scarlett_master.exe"
    if (-not (Test-Path $gameExe)) {
        [System.Windows.MessageBox]::Show("Could not find game_scarlett_master.exe in:`n$($script:GameDir)`n`nGo to PERFORMANCE -> Game Installation Folder to select it.", "Game Not Found") | Out-Null
        return
    }
    $dataDir = Join-Path $Root "data"
    $logsDir = Join-Path $Root "logs"
    $cacheDir = Get-EffectiveCacheDir
    New-Item -ItemType Directory -Force -Path $dataDir, $logsDir, $cacheDir | Out-Null

    $c = $script:Cfg
    $logFile = Join-Path $logsDir "play.log"
    $binExe = Join-Path $Bin "larp.exe"
    $envMap = [ordered]@{
        "LARP_GAME_DIR"             = $script:GameDir
        "LARP_CACHE_DIR"            = $cacheDir
        "LARP_DATA_DIR"             = $dataDir
        "LARP_SDL_PATH"             = $Bin
        "LARP_DLSS_PATH"            = (Join-Path $Bin "dlss")
        "LARP_STREAMLINE_DIR"       = (Join-Path $Bin "streamline")
        "LARP_FSR_PATH"             = (Join-Path $Bin "fsr")
        "LARP_XESS_PATH"            = (Join-Path $Bin "xess")
        "LARP_RESOLUTION"           = $c.Resolution
        "LARP_DISPLAY_MODE"         = $c.DisplayMode
        "LARP_DLSS_PRESET"          = $c.DlssPreset
        "LARP_TEXTURE_BIAS"         = "auto"
        "LARP_UNFOCUSED_FPS"        = $(switch ($c.BackgroundFps) { "15 FPS" { "15" } "30 FPS" { "30" } "60 FPS" { "60" } default { "0" } })
        "LARP_RR"                   = $(if ($c.RayReconstruction -eq "On") { "1" } else { "0" })
        "LARP_DLSS_RR_PRESET"       = $c.RrPreset
        "LARP_DLSS_NR"              = $(if ($c.Dlss5Mode -eq "Native") { "1" } else { "" })
        "LARP_DLSS_NR_PRESET"       = $c.Dlss5Preset
        "LARP_DLSS_NR_INTENSITY"    = ([double]$c.Dlss5Intensity / 100.0).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
        "LARP_DLSS_NR_STRUCTURE"    = ([double]$c.Dlss5Structure / 100.0).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
        "LARP_DLSS_NR_TONE"         = ([double]$c.Dlss5LocalTone / 100.0).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
        "LARP_DLSS_NR_SKIN"         = ([double]$c.Dlss5Skin / 100.0).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
        "LARP_XESS_FG"              = $(if ($c.FgGenerator -eq "xess" -and $c.FgMode -ne "off") { switch ($c.FgMode) { "2x" { "2" } "3x" { "3" } default { "4" } } } else { "" })
        # Streamline only when FG is on at launch with Streamline pacing (it costs 1.6-4.3% FPS even with FG off).
        # Otherwise the native NGX path, which lets FG be turned on live from F10 with no restart.
        "LARP_FG_BACKEND"           = $(if ($c.FgGenerator -in @("dlss", "skodar") -and $c.FgMode -ne "off" -and ($c.FgGenerator -eq "skodar" -or $c.FgBackend -eq "streamline")) { "streamline" } else { "ngx" })
        "LARP_SKIP_INTRO"           = $(if ($c.SkipIntro -eq "On") { "1" } else { "0" })
        "LARP_DEPTH_OF_FIELD"       = $(if ($c.GfxDof -eq "off") { "0" } else { "1" })
        "LARP_DOF"                  = $(if ($c.GfxDof -eq "off") { "off" } else { "on" })
        "LARP_VIGNETTE"             = $(if ($c.GfxVignette -eq "off") { "0" } else { "1" })
        "LARP_NO_VIGNETTE"          = $(if ($c.GfxVignette -eq "off") { "1" } else { "0" })
        "LARP_OVERLAY_LEGACY"       = "1"
        "LARP_CARD_CLOCK"           = "1"   # GPU busy % for the F9 overlay (fence clock per queue submit)
        # Tree/distant-foliage quality stays at the title's own level: above it trees vanish and pop (runtime note).
        "LARP_TREES_ABOVE_RETAIL"   = "0"
        "LARP_DSP_CONVOLVE"         = $(if ($c.GfxPreset -in @("Potato", "6GB Survival", "Low")) { "dry" } else { "" })
        "LARP_CROWD_DENSITY"        = $(if ($c.GfxPreset -eq "6GB Survival") { "0.25" } elseif ($c.GfxPreset -eq "Potato") { "0.50" } elseif ($c.GfxPreset -eq "8GB Quality") { "0.75" } else { "" })
        "LARP_TRAFFIC_DENSITY"      = $(if ($c.GfxPreset -eq "6GB Survival") { "0.25" } elseif ($c.GfxPreset -eq "Potato") { "0.50" } elseif ($c.GfxPreset -eq "8GB Quality") { "0.75" } else { "" })
        "LARP_WEATHER_FIX"          = $(if ($c.WeatherFix -eq "On") { "1" } else { "0" })
        "LARP_DS_HAPTICS"           = $(if ($c.DsHaptics -eq "Off") { "0" } else { "" })
        "LARP_DS_SPEAKER"           = $(if ($c.DsSpeaker -eq "On") { "1" } else { "0" })
        "LARP_DS_POLICE_RADIO"      = $(if ($c.DsSpeaker -eq "On" -and $c.DsPoliceRadio -eq "On") { "1" } else { "0" })
        "LARP_LARGE_PAGES"          = "1"
        "LARP_MOVIE_GATE"           = "0"
        "LARP_MENU_FG_PAUSE"        = "0"
        "LARP_PAD_FIRST_PERSON"     = $c.PadFirstPerson
        "LARP_OPUS"                 = "lib"
        "LARP_QOS"                  = "high"
        "LARP_MOUSE_SMOOTH"         = $c.MouseSmooth
        "LARP_NO_MODS"              = $(if ($c.ModLoader -eq "Off") { "1" } else { "" })
        # Fixed frame cap: one owner (the runtime), phase-locked so a late frame never causes a catch-up burst.
        # LARP_FRAME_CAP counts shown frames, so with frame generation it is the cap x the multiplier (base = cap).
        "LARP_FRAME_CAP"            = $(if ($c.FrameRate -match '^\d+$') { $mult = if ($c.FgMode -match '^(\d)x$') { [int]$Matches[1] } else { 1 }; [string]([int]$c.FrameRate * $mult) } else { "" })
        "LARP_FRAME_PACING"         = $(if ($c.FrameRate -match '^\d+$') { "static" } else { "" })
        "LARP_HDR"                  = $(if ($c.Hdr -eq "On") { "1" } else { "" })
        "LARP_HDR_AUTO"             = $(if ($c.Hdr -eq "On" -and $c.HdrAutoSwitch -eq "Off") { "0" } else { "" })
        "LARP_HDR_PEAK_NITS"        = $(if ($c.Hdr -eq "On" -and $c.HdrPeakNits -ne "Auto") { $c.HdrPeakNits } else { "" })
        "LARP_HDR_MAX_NITS"         = $(if ($c.Hdr -eq "On" -and $c.HdrPeakNits -ne "Auto") { $c.HdrPeakNits } else { "" })
        "LARP_HDR_PAPER_WHITE"      = $(if ($c.Hdr -eq "On" -and $c.HdrPaperWhite -ne "Auto") { $c.HdrPaperWhite } else { "" })
        "LARP_HDR_GAME_NITS"        = $(if ($c.Hdr -eq "On" -and $c.HdrPaperWhite -ne "Auto") { [string][Math]::Min(500, [int]$c.HdrPaperWhite) } else { "" })
        # Same three heatwave pipelines LMB skips for [graphics] heatwave = false (lmb_config.rs HEATWAVE_SKIP_HASHES).
        "LARP_SKIP_PIPELINES"       = $(if ($c.HeatHaze -eq "Off") { "0ae87df57872cddb,a9f81cb27f8acf70,731a39171b568298" } else { "" })
        "LARP_LOG"                  = $(if ($c.EnableLog -eq "On") { "info" } else { "warn" })
        "LARP_BIN_EXE"              = $binExe
        "LARP_GAME_EXE"             = $gameExe
        "LARP_LOG_OUT"              = $logFile
    }

    $streamArg = if ($c.GfxPreset -eq "6GB Survival") { " --stream-budget 2560" } elseif ($c.GfxPreset -eq "8GB Quality") { " --stream-budget 3584" } else { "" }
    $TxtStatus.Text = "Launching LarpSandwich (cache: $cacheDir)..."
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "cmd.exe"
    $psi.Arguments = "/d /c `"`"%LARP_BIN_EXE%`" run `"%LARP_GAME_EXE%`" --execute --console $($c.Console) --card-budget $($c.CardBudget)$streamArg -- -skipToIIS 1>`"%LARP_LOG_OUT%`" 2>&1`""
    $psi.WorkingDirectory = $Bin
    $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $psi.CreateNoWindow = $true
    $psi.UseShellExecute = $false
    foreach ($k in $envMap.Keys) {
        $v = $envMap[$k]
        if ($v -ne "") { $psi.EnvironmentVariables[$k] = [string]$v }
    }
    [void][System.Diagnostics.Process]::Start($psi)
}
# --- Shader precompile with live progress -------------------------------------
# larp.exe precompile runs hidden with its output in logs\precompile.log; a timer reads the new
# lines twice a second and drives the progress panel. It prints, in order:
#   "precompile: N recipes listed, N chosen, N already compiled, N to compile, ..."
#   "precompile: translated N of N shaders (...)"              (step 1: shader translation)
#   "precompile: D/T compiled, N made, N faulty, R/s"           (step 2: every 2 s while compiling)
#   "precompile: compiled=N made=N ... wall_s=S rate_per_s=R"  (summary at the end)
$script:PcProc = $null
$script:Pc = @{}
$PcTimer = New-Object System.Windows.Threading.DispatcherTimer
$PcTimer.Interval = [TimeSpan]::FromMilliseconds(500)

function Test-PcRunning { return ($null -ne $script:PcProc -and -not $script:PcProc.HasExited) }

function Format-PcTime([double]$seconds) {
    if ($seconds -lt 0 -or [double]::IsNaN($seconds) -or [double]::IsInfinity($seconds)) { return "--:--" }
    $t = [TimeSpan]::FromSeconds([Math]::Round($seconds))
    if ($t.TotalHours -ge 1) { return "{0}h {1:00}m" -f [int][Math]::Floor($t.TotalHours), $t.Minutes }
    return "{0}:{1:00}" -f [int][Math]::Floor($t.TotalMinutes), $t.Seconds
}

function Update-PcFromLine([string]$line) {
    # Strip the log's color codes (ESC[...m) before matching.
    $line = ($line -replace "\x1b\[[0-9;]*m", "").Trim()
    if (-not $line) { return }
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    if ($line -match '^precompile: (\d+) recipes listed, (\d+) chosen, (\d+) already compiled, (\d+) to compile') {
        $script:Pc.Total = [int]$Matches[4]
        $script:Pc.Cached = [int]$Matches[3]
        if ($script:Pc.Total -eq 0) {
            $PcStage.Text = "Everything is already compiled ($($script:Pc.Cached) pipelines cached). Finishing up..."
        } else {
            $PcStage.Text = "Step 1 of 2: Translating shaders for $($script:Pc.Total) pipelines ($($script:Pc.Cached) already cached)..."
        }
    } elseif ($line -match '^precompile: translated (\d+) of (\d+) shaders') {
        $PcStage.Text = "Step 2 of 2: Compiling pipelines (translated $($Matches[1]) of $($Matches[2]) shaders)..."
    } elseif ($line -match '^precompile: (\d+) records in (\d+) shader groups across (\d+) workers x (\d+) threads') {
        $PcStage.Text = "Step 2 of 2: Starting $($Matches[3]) compile workers ($($Matches[3]) x $($Matches[4]) threads)..."
    } elseif ($line -match '^precompile: (\d+)/(\d+) compiled, (\d+) made, (\d+) faulty, ([\d.]+)/s') {
        $done = [int]$Matches[1]; $total = [int]$Matches[2]
        $rate = [double]::Parse($Matches[5], $inv)
        if ($total -gt 0) {
            $pct = [Math]::Min(100.0, 100.0 * $done / $total)
            $PcBar.IsIndeterminate = $false
            $PcBar.Value = $pct
            $PcPercent.Text = "{0:0}%" -f $pct
            $eta = if ($rate -gt 0) { ($total - $done) / $rate } else { -1 }
            $PcDetail.Text = "{0:N0} / {1:N0} pipelines   |   {2:0.0} per sec   |   {3} left   |   {4} elapsed" -f $done, $total, $rate, (Format-PcTime $eta), (Format-PcTime ((Get-Date) - $script:Pc.Started).TotalSeconds)
            if ($PcStage.Text -notlike "Step 2 of 2*") { $PcStage.Text = "Step 2 of 2: Compiling pipelines..." }
        }
    } elseif ($line -match '^precompile: compiled=(\d+) .*wall_s=([\d.]+)') {
        $script:Pc.Summary = "Compiled {0:N0} pipelines in {1}." -f [int]$Matches[1], (Format-PcTime ([double]::Parse($Matches[2], $inv)))
    } elseif ($line -match '(?i)\b(error|failed|panicked)\b') {
        $script:Pc.LastError = $line
    }
}

function Read-PcLog {
    if (-not $script:Pc.Log -or -not (Test-Path -LiteralPath $script:Pc.Log)) { return }
    try {
        $fs = New-Object System.IO.FileStream($script:Pc.Log, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
        try {
            if ($fs.Length -le $script:Pc.Offset) { return }
            [void]$fs.Seek($script:Pc.Offset, [System.IO.SeekOrigin]::Begin)
            $buf = New-Object byte[] ($fs.Length - $script:Pc.Offset)
            $n = $fs.Read($buf, 0, $buf.Length)
            $script:Pc.Offset += $n
            $text = $script:Pc.Partial + [System.Text.Encoding]::UTF8.GetString($buf, 0, $n)
            $parts = $text -split "`r?`n"
            $script:Pc.Partial = $parts[-1]
            for ($i = 0; $i -lt $parts.Count - 1; $i++) { Update-PcFromLine $parts[$i] }
        } finally { $fs.Dispose() }
    } catch {}
}

function Complete-Pc {
    $PcTimer.Stop()
    Read-PcLog
    if ($script:Pc.Partial) { Update-PcFromLine $script:Pc.Partial; $script:Pc.Partial = "" }
    $code = try { $script:PcProc.ExitCode } catch { -1 }
    $script:PcProc = $null
    $PcBar.IsIndeterminate = $false
    $PcBtnCancel.Content = "CLOSE"
    if ($script:Pc.Cancelled) {
        $PcStage.Text = "Precompile cancelled. Progress so far is kept; run it again to continue."
        $TxtStatus.Text = "Shader precompile cancelled."
    } elseif ($code -eq 0) {
        $PcBar.Value = 100; $PcPercent.Text = "100%"
        $msg = if ($script:Pc.Summary) { $script:Pc.Summary } else { "Shader cache is up to date." }
        $PcStage.Text = "Done! $msg You can launch the game now."
        $TxtStatus.Text = "Shader precompile finished. $msg"
    } else {
        $PcStage.Text = "Precompile stopped with an error (code $code). Open the precompile log for details."
        if ($script:Pc.LastError) { $PcLastLine.Text = $script:Pc.LastError; $PcLastLine.Visibility = "Visible" }
        $TxtStatus.Text = "Shader precompile failed (code $code). See logs\precompile.log."
    }
}

function Stop-Pc {
    if (Test-PcRunning) {
        $script:Pc.Cancelled = $true
        # Precompile runs worker processes of its own: end the whole tree.
        Start-Process -FilePath "taskkill.exe" -ArgumentList "/PID $($script:PcProc.Id) /T /F" -WindowStyle Hidden -Wait
    }
}

$PcTimer.Add_Tick({
    Read-PcLog
    if ($script:Pc.Started -and $PcBar.IsIndeterminate) {
        $PcPercent.Text = Format-PcTime ((Get-Date) - $script:Pc.Started).TotalSeconds
    }
    if ($null -ne $script:PcProc -and $script:PcProc.HasExited) { Complete-Pc }
})

$PcBtnCancel.Add_Click({
    if (Test-PcRunning) {
        $r = [System.Windows.MessageBox]::Show("Stop the shader precompile?`n`nPipelines compiled so far are kept.", "Cancel Precompile", "YesNo")
        if ($r -eq "Yes") { Stop-Pc }
    } else {
        $PcOverlay.Visibility = "Collapsed"
    }
})
$PcBtnLog.Add_Click({
    $f = Join-Path $Root "logs\precompile.log"
    if (Test-Path $f) { Start-Process notepad.exe -ArgumentList "`"$f`"" }
})

$LaunchOfflinePrecompile = {
    if (Test-PcRunning) { $PcOverlay.Visibility = "Visible"; return }
    Save-Settings
    if (Get-Process -Name "larp" -ErrorAction SilentlyContinue) {
        [System.Windows.MessageBox]::Show("larp.exe is already running.`n`nClose the running game before precompiling shaders.", "Already Running") | Out-Null
        return
    }
    $binExe = Join-Path $Bin "larp.exe"
    $cacheDir = Get-EffectiveCacheDir
    $logsDir = Join-Path $Root "logs"
    New-Item -ItemType Directory -Force -Path $cacheDir, $logsDir | Out-Null
    $logFile = Join-Path $logsDir "precompile.log"
    Remove-Item -LiteralPath $logFile -Force -ErrorAction SilentlyContinue
    $script:Pc = @{ Log = $logFile; Offset = 0; Partial = ""; Total = 0; Cached = 0; Started = (Get-Date); Summary = ""; LastError = ""; Cancelled = $false }

    $PcBar.IsIndeterminate = $true
    $PcBar.Value = 0
    $PcPercent.Text = ""
    $PcDetail.Text = ""
    $PcLastLine.Text = ""
    $PcLastLine.Visibility = "Collapsed"
    $PcStage.Text = "Reading the pipeline list from your cache..."
    $PcBtnCancel.Content = "CANCEL"
    $PcOverlay.Visibility = "Visible"
    $TxtStatus.Text = "Precompiling shader cache..."

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "cmd.exe"
    # Paths go through environment variables so non-English (Unicode) folder names work.
    $psi.Arguments = "/d /c `"`"%LARP_BIN_EXE%`" precompile --cache-dir `"%LARP_CACHE_DIR%`" 1>`"%LARP_PC_LOG%`" 2>&1`""
    $psi.WorkingDirectory = $Bin
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $psi.EnvironmentVariables["LARP_BIN_EXE"] = $binExe
    $psi.EnvironmentVariables["LARP_CACHE_DIR"] = $cacheDir
    $psi.EnvironmentVariables["LARP_PC_LOG"] = $logFile
    try {
        $script:PcProc = [System.Diagnostics.Process]::Start($psi)
        $PcTimer.Start()
    } catch {
        $PcStage.Text = "Could not start the precompiler: $($_.Exception.Message)"
        $PcBtnCancel.Content = "CLOSE"
    }
}

$Window.Add_Closing({
    param($s, $e)
    if (Test-PcRunning) {
        $r = [System.Windows.MessageBox]::Show("The shader precompile is still running.`n`nStop it and close the launcher? (Pipelines compiled so far are kept.)", "Precompile Running", "YesNo")
        if ($r -eq "Yes") { Stop-Pc } else { $e.Cancel = $true }
    }
})

$BtnLaunch.Add_Click($LaunchAction)

$Window.Add_PreviewKeyDown({
    param($s, $e)
    switch ($e.Key) {
        "Q" {
            $i = [Array]::IndexOf($TabOrder, $script:CurrentTab)
            $script:CurrentTab = $TabOrder[($i - 1 + $TabOrder.Count) % $TabOrder.Count]
            $script:SelectedIndex = 0; Render-Tabs; Render-Rows; $e.Handled = $true
        }
        "E" {
            $i = [Array]::IndexOf($TabOrder, $script:CurrentTab)
            $script:CurrentTab = $TabOrder[($i + 1) % $TabOrder.Count]
            $script:SelectedIndex = 0; Render-Tabs; Render-Rows; $e.Handled = $true
        }
        "Up"    { Select-Row ($script:SelectedIndex - 1); $e.Handled = $true }
        "Down"  { Select-Row ($script:SelectedIndex + 1); $e.Handled = $true }
        "Left"  { Step-Selected -1; $e.Handled = $true }
        "Right" { Step-Selected 1; $e.Handled = $true }
        "S"     { Save-Settings; $e.Handled = $true }
        "R"     { foreach ($k in $Defaults.Keys) { $script:Cfg[$k] = $Defaults[$k] }; Render-Rows; $TxtStatus.Text = "Restored recommended settings."; $e.Handled = $true }
    }
})

Render-Tabs
Render-Rows
$Window.ShowDialog() | Out-Null
