// RealCam_Bodycam.fx — NaturalVision Enhanced (NVE) + RealCam optical shader
// Single-pass lightweight shader with live sliders in ReShade (Home key)

#include "ReShade.fxh"

uniform float uZoom <
    ui_type = "slider";
    ui_min = 1.00; ui_max = 1.25; ui_step = 0.01;
    ui_label = "Optical Lens Zoom (Narrow FOV Feel)";
    ui_tooltip = "Subtly zooms the frame to compress distance like a 35mm/50mm real-world lens.";
> = 1.05;

uniform float uLensCurve <
    ui_type = "slider";
    ui_min = -0.15; ui_max = 0.25; ui_step = 0.005;
    ui_label = "Barrel Lens Distortion";
    ui_tooltip = "Subtle GoPro / bodycam / phone lens curvature (auto-normalized, zero edge stretch).";
> = 0.045;

uniform float uHandheldSway <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 2.00; ui_step = 0.05;
    ui_label = "Idle Breathing / Handheld Sway";
    ui_tooltip = "Organic handheld micro-sway and breathing drift even while standing still.";
> = 0.75;

uniform float uWalkBob <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 2.50; ui_step = 0.05;
    ui_label = "Walking / Running Head-Bob";
    ui_tooltip = "Grounded rhythmic footstep bounce & shoulder sway when moving (W/A/S/D, stronger with Shift).";
> = 0.85;

uniform float uHeadRoll <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 2.00; ui_step = 0.05;
    ui_label = "Footstep & Strafe Head Tilt (Roll)";
    ui_tooltip = "Subtle human head/bodycam roll tilt on each footstep and when strafing left/right.";
> = 0.60;

uniform float uStepRate <
    ui_type = "slider";
    ui_min = 0.60; ui_max = 2.00; ui_step = 0.05;
    ui_label = "Footstep Cadence (Hz)";
    ui_tooltip = "Slow, natural walking step pace (smoothly speeds up when holding Shift).";
> = 1.05;

uniform float uVibrance <
    ui_type = "slider";
    ui_min = -0.50; ui_max = 0.80; ui_step = 0.02;
    ui_label = "NVE Smart Vibrance";
    ui_tooltip = "Boosts muted greens, skies, and asphalt reflections while protecting skin tones and bright neon.";
> = 0.26;

uniform float uSaturation <
    ui_type = "slider";
    ui_min = 0.50; ui_max = 1.30; ui_step = 0.02;
    ui_label = "Base Saturation";
    ui_tooltip = "Overall color intensity (0.94 + Vibrance 0.26 gives a clean NaturalVision Enhanced balance).";
> = 0.94;

uniform float uClarity <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.80; ui_step = 0.02;
    ui_label = "NVE Local Micro-Contrast (Clarity)";
    ui_tooltip = "Makes asphalt, concrete, foliage, and car paint pop with realistic 3D depth without harsh sharpening.";
> = 0.28;

uniform float uContrast <
    ui_type = "slider";
    ui_min = 0.85; ui_max = 1.30; ui_step = 0.01;
    ui_label = "Filmic Contrast";
    ui_tooltip = "Adds natural daylight depth between shadows and sunlit surfaces.";
> = 1.02;

uniform float uExposure <
    ui_type = "slider";
    ui_min = 0.70; ui_max = 1.50; ui_step = 0.01;
    ui_label = "Camera Exposure";
    ui_tooltip = "Controls overall brightness and sky lift.";
> = 1.09;

uniform float uAutoExposure <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.05;
    ui_label = "Dynamic Auto-Exposure (Iris Lag)";
    ui_tooltip = "Real camera iris adaptation: briefly overexposes stepping into bright sun, lifts smoothly in shade.";
> = 0.55;

uniform float uHalation <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "Optical Halation / Sky-Edge Glow";
    ui_tooltip = "Soft glass-lens bloom around bright sky edges (palm leaves), chrome glints, headlights, and neon.";
> = 0.38;

uniform float uVeilingGlare <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.80; ui_step = 0.02;
    ui_label = "Veiling Lens Glare (Sunlight Haze)";
    ui_tooltip = "Subtle atmospheric lens-glass haze when looking toward bright sky, sun, or headlights.";
> = 0.22;

uniform float uSkyShadowTint <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.60; ui_step = 0.02;
    ui_label = "Cool Blue-Sky Shadow Ambient";
    ui_tooltip = "Adds a whisper of natural cool sky-blue fill to deep outdoor shadows.";
> = 0.20;

uniform float uHighlightClip <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "Soft Highlight Blowout";
    ui_tooltip = "Lets bright skies, chrome, and headlights clip softly into white.";
> = 0.30;

uniform float uShadowLift <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.40; ui_step = 0.01;
    ui_label = "Shadow Detail Lift (Tree/Canopy Recovery)";
    ui_tooltip = "Gently lifts deep shadows (trees, wheel wells, interiors) so dark foliage keeps visible detail.";
> = 0.14;

uniform float uShadowCrush <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.12; ui_step = 0.005;
    ui_label = "Shadow Black Level";
    ui_tooltip = "Grounds dark shadows (0.000 keeps shadows uncrushed).";
> = 0.000;

uniform float uWarmth <
    ui_type = "slider";
    ui_min = -0.15; ui_max = 0.15; ui_step = 0.005;
    ui_label = "White Balance (Cool <-> Warm)";
    ui_tooltip = "Subtle cool/warm shift (-0.015 gives crisp realistic daylight).";
> = -0.015;

uniform float uChromaAb <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 2.00; ui_step = 0.05;
    ui_label = "Edge Chromatic Aberration";
    ui_tooltip = "Optical R/B color fringe near the corners only (keeps center sharp).";
> = 0.40;

uniform float uEdgeSoftness <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.05;
    ui_label = "Optical Edge Softness";
    ui_tooltip = "Subtle lens softness toward the frame edges.";
> = 0.18;

uniform float uVignette <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.80; ui_step = 0.02;
    ui_label = "Lens Vignette";
    ui_tooltip = "Natural lens falloff around frame edges.";
> = 0.24;

uniform float uGrainAmount <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.10; ui_step = 0.002;
    ui_label = "CMOS Sensor ISO Grain";
    ui_tooltip = "Fine animated camera sensor noise (naturally stronger in dark shadows & night scenes).";
> = 0.022;

uniform float uChromaNoise <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.05;
    ui_label = "Shadow ISO Color Noise";
    ui_tooltip = "Authentic real-camera RGB chroma speckles in dark shadows and low-light areas (zero in bright sun).";
> = 0.40;

uniform float uRollingShutter <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.05;
    ui_label = "CMOS Rolling Shutter Shear";
    ui_tooltip = "Subtle top-to-bottom CMOS line-scan skew during fast strafing and footstep jolts (Unrecord/GoPro feel).";
> = 0.45;

uniform float uDynamicVignette <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.05;
    ui_label = "Dynamic Lens Housing Vignette";
    ui_tooltip = "Shifts and breathes the outer lens-mount vignette slightly with footsteps & strafing.";
> = 0.45;

uniform int FrameCount < source = "framecount"; >;
uniform float Timer < source = "timer"; >;
uniform float FrameTime < source = "frametime"; >;
uniform bool KeyW < source = "key"; keycode = 0x57; mode = ""; >;
uniform bool KeyA < source = "key"; keycode = 0x41; mode = ""; >;
uniform bool KeyS < source = "key"; keycode = 0x53; mode = ""; >;
uniform bool KeyD < source = "key"; keycode = 0x44; mode = ""; >;
uniform bool KeyShift < source = "key"; keycode = 0x10; mode = ""; >;

texture2D tRealCamState { Width = 1; Height = 1; Format = RGBA16F; };
sampler2D sRealCamState { Texture = tRealCamState; };
texture2D tRealCamPrev { Width = 1; Height = 1; Format = RGBA16F; };
sampler2D sRealCamPrev { Texture = tRealCamPrev; };

texture2D tAutoExp { Width = 1; Height = 1; Format = RG16F; };
sampler2D sAutoExp { Texture = tAutoExp; };
texture2D tAutoExpPrev { Width = 1; Height = 1; Format = RG16F; };
sampler2D sAutoExpPrev { Texture = tAutoExpPrev; };

float2 PS_AutoExpUpdate(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    float2 prev = tex2Dfetch(sAutoExpPrev, int2(0, 0), 0).rg;
    float prevAdapted = (prev.r > 0.001) ? prev.r : 0.42;
    float dt = clamp(FrameTime * 0.001, 0.001, 0.1);

    // 4x4 center-weighted scene luminance metering (16 taps in a 1x1 pass = ~0.001 ms)
    float sumLuma = 0.0;
    float sumBright = 0.0;
    float sumW = 0.0;
    for (int y = 0; y < 4; y++)
    {
        for (int x = 0; x < 4; x++)
        {
            float2 suv = float2((x + 0.5) * 0.25, (y + 0.5) * 0.25);
            float3 sc = tex2Dlod(ReShade::BackBuffer, float4(suv, 0.0, 0.0)).rgb;
            float sl = dot(sc, float3(0.2126, 0.7152, 0.0722));
            float w = 1.0 - length(suv - 0.5) * 0.75;
            sumLuma += sl * w;
            sumBright += smoothstep(0.62, 1.0, sl);
            sumW += w;
        }
    }
    float sceneLuma = clamp(sumLuma / max(sumW, 0.001), 0.06, 0.95);
    float brightFrac = sumBright / 16.0;

    // Realistic camera iris lag: stops down slightly faster (~0.55s) than opening up (~0.85s)
    float speed = (sceneLuma > prevAdapted) ? 1.85 : 1.15;
    float adapted = lerp(prevAdapted, sceneLuma, saturate(dt * speed));
    float glare = lerp(prev.g, brightFrac, saturate(dt * 3.0));
    return float2(adapted, glare);
}

float2 PS_AutoExpCopy(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    return tex2Dfetch(sAutoExp, int2(0, 0), 0).rg;
}

float4 PS_RealCamStateUpdate(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    float4 prev = tex2Dfetch(sRealCamPrev, int2(0, 0), 0);
    float dt = clamp(FrameTime * 0.001, 0.001, 0.1);
    float moving = (KeyW || KeyA || KeyS || KeyD) ? 1.0 : 0.0;
    float sprinting = (moving > 0.5 && KeyShift) ? 1.0 : 0.0;
    float strafe = (KeyD ? 1.0 : 0.0) - (KeyA ? 1.0 : 0.0);

    // Smooth acceleration into walk/sprint and gentle settle when stopping
    float walkRate = (moving > prev.x) ? 3.0 : 2.2;
    float walkBlend = lerp(prev.x, moving, saturate(dt * walkRate));
    float sprintBlend = lerp(prev.y, sprinting, saturate(dt * 2.5));

    // Continuous footstep phase (radians) so speed changes never pop
    float freq = uStepRate * lerp(1.0, 1.35, sprintBlend);
    float phase = prev.z + dt * freq * 3.14159265 * walkBlend;
    phase = frac(phase / 6.2831853) * 6.2831853;

    float strafeRoll = lerp(prev.w, strafe, saturate(dt * 3.5));
    return float4(walkBlend, sprintBlend, phase, strafeRoll);
}

float4 PS_RealCamStateCopy(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    return tex2Dfetch(sRealCamState, int2(0, 0), 0);
}

float2 BarrelDistort(float2 uv, float k, float zoom, float2 swayOffset, float rollRad)
{
    float2 p = (uv - 0.5) * 2.0;
    float aspect = BUFFER_WIDTH * BUFFER_RCP_HEIGHT;

    // Subtle camera roll around screen center (aspect-corrected)
    if (abs(rollRad) > 0.0001)
    {
        float sr = sin(rollRad);
        float cr = cos(rollRad);
        float2 paR = float2(p.x * aspect, p.y);
        float2 rot = float2(paR.x * cr - paR.y * sr, paR.x * sr + paR.y * cr);
        p = float2(rot.x / aspect, rot.y);
    }

    float2 pa = float2(p.x * aspect, p.y);
    float r2 = dot(pa, pa);
    // Fixed static safety margin so zoom NEVER pulses in/out during sway or head-bob
    float maxR2 = (k >= 0.0) ? (aspect * aspect + 1.0) : 0.0;
    float norm = 1.0 + k * maxR2;
    float staticMargin = 1.018;
    float scale = (1.0 + k * r2) / max(norm * zoom * staticMargin, 0.01);
    float2 d = p * scale;
    return d * 0.5 + 0.5 + swayOffset;
}

float Hash12(float2 p)
{
    float3 p3 = frac(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return frac((p3.x + p3.y) * p3.z);
}

float3 PS_RealCamBodycam(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    // 0. Organic idle breathing + heavy W/A/S/D + Shift walking head-bob & roll
    float t = Timer * 0.001;
    float4 st = tex2Dfetch(sRealCamState, int2(0, 0), 0);
    float walkBlend = st.x;
    float sprintBlend = st.y;
    float stepPhase = st.z;
    float strafeRoll = st.w;

    float2 sway = float2(0.0, 0.0);
    float rollRad = 0.0;

    if (uHandheldSway > 0.001)
    {
        // Calm, slow human breathing (~0.25 Hz) — zero high-frequency jitter
        float sx = sin(t * 0.65) * 0.65 + sin(t * 1.15 + 1.4) * 0.35;
        float sy = sin(t * 0.95 + 0.7) * 0.70 + cos(t * 1.45 + 2.1) * 0.30;
        sway += float2(sx, sy) * (uHandheldSway * 0.0038);
        rollRad += sin(t * 0.55 + 0.5) * (uHandheldSway * 0.0022);
    }

    if (uWalkBob > 0.001 && walkBlend > 0.001)
    {
        float amp = uWalkBob * walkBlend * lerp(1.0, 1.30, sprintBlend);
        // Smooth, weighted human stride: gentle side weight-shift + slow vertical dip
        float stepX = sin(stepPhase) * 0.0034;
        float stepY = -cos(stepPhase * 2.0) * 0.0044;
        sway += float2(stepX, stepY) * amp;
        // Subtle weighted head roll on each stride
        rollRad += cos(stepPhase) * (0.0042 * uHeadRoll * walkBlend * lerp(1.0, 1.25, sprintBlend));
    }

    if (uHeadRoll > 0.001)
    {
        rollRad += strafeRoll * (0.0055 * uHeadRoll);
    }

    // 1. Optical zoom + subtle barrel distortion + handheld sway, head-bob roll & CMOS rolling shutter shear
    float2 rsSway = sway;
    if (uRollingShutter > 0.001)
    {
        float scanY = texcoord.y - 0.5;
        float shearX = (strafeRoll * 0.0065 + cos(stepPhase) * 0.0028 * walkBlend * lerp(1.0, 1.45, sprintBlend)) * uRollingShutter;
        rsSway.x += scanY * shearX;
    }
    float2 uv = BarrelDistort(texcoord, uLensCurve, uZoom, rsSway, rollRad);
    float2 fromCenter = uv - 0.5;
    float dist2 = dot(fromCenter, fromCenter);
    float edgeMask = saturate(dist2 * 3.2);

    // 2. Edge-only chromatic aberration
    float2 caShift = fromCenter * (uChromaAb * 0.0032 * edgeMask);
    float r = tex2D(ReShade::BackBuffer, saturate(uv + caShift)).r;
    float g = tex2D(ReShade::BackBuffer, saturate(uv)).g;
    float b = tex2D(ReShade::BackBuffer, saturate(uv - caShift)).b;
    float3 col = float3(r, g, b);

    // 3. NVE Local Micro-Contrast (Clarity) + subtle optical edge softness
    if (uClarity > 0.001 || uEdgeSoftness > 0.001)
    {
        float2 px = ReShade::PixelSize * 2.2;
        float3 localAvg = (
            tex2D(ReShade::BackBuffer, saturate(uv + float2( px.x,  px.y))).rgb +
            tex2D(ReShade::BackBuffer, saturate(uv + float2(-px.x,  px.y))).rgb +
            tex2D(ReShade::BackBuffer, saturate(uv + float2( px.x, -px.y))).rgb +
            tex2D(ReShade::BackBuffer, saturate(uv + float2(-px.x, -px.y))).rgb
        ) * 0.25;

        // Clarity boosts midtone texture detail without blowing edges or highlights
        if (uClarity > 0.001)
        {
            float lumaC = dot(col, float3(0.2126, 0.7152, 0.0722));
            float midMask = 1.0 - abs(lumaC * 2.0 - 1.0);
            float3 detail = clamp(col - localAvg, -0.15, 0.15);
            col += detail * (uClarity * (0.55 + 0.45 * midMask) * (1.0 - edgeMask * 0.5));
        }

        // Subtle optical softness only near outer corners
        if (uEdgeSoftness > 0.001)
        {
            col = lerp(col, localAvg, uEdgeSoftness * edgeMask * 0.85);
        }
    }

    // 3b. Optical Halation / Sky-Edge Glow (melts sharp palm/chrome/headlight edges against bright sky)
    if (uHalation > 0.001)
    {
        float2 hp1 = ReShade::PixelSize * 5.5;
        float2 hp2 = ReShade::PixelSize * 11.0;
        float3 halo = float3(0.0, 0.0, 0.0);

        float3 s0 = tex2D(ReShade::BackBuffer, saturate(uv + float2( hp1.x,  0.0))).rgb;
        float3 s1 = tex2D(ReShade::BackBuffer, saturate(uv + float2(-hp1.x,  0.0))).rgb;
        float3 s2 = tex2D(ReShade::BackBuffer, saturate(uv + float2( 0.0,  hp1.y))).rgb;
        float3 s3 = tex2D(ReShade::BackBuffer, saturate(uv + float2( 0.0, -hp1.y))).rgb;
        float3 s4 = tex2D(ReShade::BackBuffer, saturate(uv + float2( hp2.x,  hp2.y))).rgb;
        float3 s5 = tex2D(ReShade::BackBuffer, saturate(uv + float2(-hp2.x,  hp2.y))).rgb;
        float3 s6 = tex2D(ReShade::BackBuffer, saturate(uv + float2( hp2.x, -hp2.y))).rgb;
        float3 s7 = tex2D(ReShade::BackBuffer, saturate(uv + float2(-hp2.x, -hp2.y))).rgb;

        halo += s0 * smoothstep(0.66, 1.02, dot(s0, float3(0.2126, 0.7152, 0.0722)));
        halo += s1 * smoothstep(0.66, 1.02, dot(s1, float3(0.2126, 0.7152, 0.0722)));
        halo += s2 * smoothstep(0.66, 1.02, dot(s2, float3(0.2126, 0.7152, 0.0722)));
        halo += s3 * smoothstep(0.66, 1.02, dot(s3, float3(0.2126, 0.7152, 0.0722)));
        halo += s4 * smoothstep(0.66, 1.02, dot(s4, float3(0.2126, 0.7152, 0.0722))) * 0.75;
        halo += s5 * smoothstep(0.66, 1.02, dot(s5, float3(0.2126, 0.7152, 0.0722))) * 0.75;
        halo += s6 * smoothstep(0.66, 1.02, dot(s6, float3(0.2126, 0.7152, 0.0722))) * 0.75;
        halo += s7 * smoothstep(0.66, 1.02, dot(s7, float3(0.2126, 0.7152, 0.0722))) * 0.75;
        halo *= (1.0 / 7.0);

        // Warm optical scatter tint (glass halation)
        col += halo * float3(1.04, 0.99, 0.94) * (uHalation * 0.42);
    }

    // 4. Dynamic Auto-Exposure (iris lag) + exposure + shadow detail lift + gentle contrast + AgX highlight roll-off
    float2 ae = tex2Dfetch(sAutoExp, int2(0, 0), 0).rg;
    float adaptedLuma = (ae.r > 0.001) ? ae.r : 0.42;
    float glareLevel = ae.g;
    float aeGain = clamp(0.40 / max(adaptedLuma, 0.12), 0.76, 1.38);
    float totalExp = uExposure * lerp(1.0, aeGain, uAutoExposure);

    if (uShadowCrush > 0.0001)
    {
        col = max(col - uShadowCrush, 0.0) / max(1.0 - uShadowCrush, 0.001);
    }
    col *= totalExp;

    // Veiling lens glare (subtle sunlight/headlight glass haze)
    if (uVeilingGlare > 0.001 && glareLevel > 0.01)
    {
        float glareMask = (0.55 + 0.45 * (1.0 - saturate(dist2 * 1.4)));
        col += float3(0.055, 0.058, 0.064) * (uVeilingGlare * glareLevel * glareMask);
    }

    if (uShadowLift > 0.001 || uSkyShadowTint > 0.001)
    {
        float lumaS = dot(col, float3(0.2126, 0.7152, 0.0722));
        float shadowMask = pow(saturate(1.0 - lumaS), 2.8);
        if (uShadowLift > 0.001)
        {
            col += col * (uShadowLift * 1.6 * shadowMask) + (uShadowLift * 0.12 * shadowMask);
        }
        // Natural cool blue-sky ambient fill in deep outdoor shadows
        if (uSkyShadowTint > 0.001)
        {
            float3 coolTint = lerp(float3(1.0, 1.0, 1.0), float3(0.93, 0.97, 1.08), uSkyShadowTint * shadowMask);
            col *= coolTint;
        }
    }
    col = saturate((col - 0.5) * uContrast + 0.5);

    // AgX-style creamy highlight roll-off (skipped when uHighlightClip = 0 so ViceCityEvolved AgX passes cleanly)
    if (uHighlightClip > 0.001)
    {
        float luma = dot(col, float3(0.2126, 0.7152, 0.0722));
        float hi = smoothstep(0.65, 1.12, luma);
        col = lerp(col, col + hi * uHighlightClip * float3(0.36, 0.36, 0.34), uHighlightClip);
        float hiDesat = saturate(hi * (0.45 + uHighlightClip * 0.95));
        float lumaHi = dot(col, float3(0.2126, 0.7152, 0.0722));
        col = lerp(col, float3(lumaHi, lumaHi, lumaHi), hiDesat * 0.62);
        col = col / (1.0 + max(col - 0.84, 0.0) * 0.35);
    }

    // 5. NVE Smart Vibrance (boosts muted greens/blues/reflections, protects already-saturated colors)
    float lumaV = dot(col, float3(0.2126, 0.7152, 0.0722));
    if (abs(uVibrance) > 0.001 || abs(uSaturation - 1.0) > 0.001)
    {
        float maxC = max(col.r, max(col.g, col.b));
        float minC = min(col.r, min(col.g, col.b));
        float curSat = maxC - minC;
        float vibScale = 1.0 + uVibrance * (1.0 - saturate(curSat * 1.35));
        col = lerp(float3(lumaV, lumaV, lumaV), col, uSaturation * vibScale);
    }

    // Subtle white balance
    if (abs(uWarmth) > 0.0005)
    {
        col.r *= (1.0 + uWarmth);
        col.b *= (1.0 - uWarmth);
    }

    // 6. Dynamic lens-housing optical vignette (shifts slightly with breathing, footsteps & strafe)
    if (uVignette > 0.001)
    {
        float2 vigOffset = (uDynamicVignette > 0.001) ? (sway * (3.2 * uDynamicVignette) + float2(strafeRoll * 0.014 * uDynamicVignette, 0.0)) : float2(0.0, 0.0);
        float2 vigCoord = (texcoord - 0.5) - vigOffset;
        float vigDist2 = dot(vigCoord, vigCoord);
        float vigPulse = 1.0 + walkBlend * sin(stepPhase * 2.0) * 0.045 * uDynamicVignette;
        float vig = 1.0 - smoothstep(0.22, 1.16, vigDist2 * 2.25 * vigPulse) * uVignette;
        col *= vig;
    }

    // 7. Animated CMOS Sensor ISO Grain + Low-Light RGB Shadow Chroma Noise
    if (uGrainAmount > 0.0005)
    {
        float seed = frac(FrameCount * 0.137) * 512.0;
        float nL = Hash12(vpos.xy + seed) - 0.5;
        float lowLight = pow(saturate(1.0 - lumaV), 1.8);
        float isoBoost = lerp(1.65, 0.85, saturate(adaptedLuma * 2.2));
        float grainWeight = lerp(0.18, 1.35, lowLight) * isoBoost;
        col += nL * uGrainAmount * grainWeight;

        if (uChromaNoise > 0.001 && lowLight > 0.15)
        {
            float nR = Hash12(vpos.xy + seed + 17.3) - 0.5;
            float nB = Hash12(vpos.xy + seed + 53.7) - 0.5;
            float3 chromaN = float3(nR, -0.5 * (nR + nB), nB);
            col += chromaN * (uGrainAmount * uChromaNoise * 1.45 * lowLight * isoBoost);
        }
    }

    return saturate(col);
}

technique RealCam_Bodycam
{
    pass StateUpdate
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_RealCamStateUpdate;
        RenderTarget = tRealCamState;
    }
    pass StateCopy
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_RealCamStateCopy;
        RenderTarget = tRealCamPrev;
    }
    pass AutoExpUpdate
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_AutoExpUpdate;
        RenderTarget = tAutoExp;
    }
    pass AutoExpCopy
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_AutoExpCopy;
        RenderTarget = tAutoExpPrev;
    }
    pass Main
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_RealCamBodycam;
    }
}
