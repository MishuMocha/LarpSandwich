// ViceCityEvolved.fx v7 — Photorealistic Cinema Pipeline for GTA VI
// 100% Depth-Buffer Free (Zero Jitter, Zero Flicker, Full DLSS-RR + Frame Gen + DLSS 5 Speed)
// Pipeline:
//   1. AMD FidelityFX CAS (Contrast Adaptive Sharpening — removes DLSS-RR/TAA milky softness, zero grass crunch)
//   2. Inverse Tonemapping (Pseudo-HDR Linear Expansion — separates blazing sun/lights from white walls & clouds)
//   3. 4-Level Dual-Kawase Multi-Scale Linear-HDR Bloom Pyramid + Warm Kodak Halation (Solaris-style light wrap)
//   4. True Troy Sobotka AgX Filmic Display Transform (organic cinema highlight roll-off & velvety shadow density)
//   5. Tactile Midtone Local Contrast + Cloud-Safe Miami Colorist Balance (Biscayne turquoise, golden sun, lush palms)
//   6. Day/Night Adaptive Grading + Toggleable Storm Raindrops

#include "ReShade.fxh"

uniform float uAgXStrength <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "AgX Cinema Filmic Transform";
    ui_tooltip = "Blender/Hollywood AgX filmic color science: creamy highlight roll-off, rich physical shadow density, zero digital clipping.";
> = 0.82;

uniform float uHdrExpansion <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "Inverse-HDR Dynamic Range";
    ui_tooltip = "Expands compressed SDR back into linear HDR so the sun, chrome, and headlights carry true physical light energy.";
> = 0.78;

uniform float uSolarisBloom <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "4-Level Multi-Scale HDR Bloom";
    ui_tooltip = "Physically-layered tight-to-wide linear HDR bloom (runs before AgX so clouds stay sculpted and never wash out).";
> = 0.36;

uniform float uHalation <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "35mm Kodak Film Halation";
    ui_tooltip = "Warm amber-peach optical light scatter around sun-backlit palms, chrome glints, and night neon.";
> = 0.34;

uniform float uCAS <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "AMD CAS Micro-Texture Clarity";
    ui_tooltip = "Contrast Adaptive Sharpening: restores crisp asphalt, stucco, bark, rock, and skin detail without haloing or crunchy grass.";
> = 0.48;

uniform float uLocalContrast <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.80; ui_step = 0.02;
    ui_label = "Tactile 3D Midtone Contrast";
    ui_tooltip = "Multi-scale local contrast that makes surfaces feel sculpted and three-dimensional.";
> = 0.28;

uniform float uMiamiWarmth <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "Miami Golden-Sun / Cool-Sky Balance";
    ui_tooltip = "Warm South Florida golden sunlight paired with crisp cool sky-bounce in shadows.";
> = 0.45;

uniform float uMiamiPalette <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.02;
    ui_label = "Biscayne Water, Sky & Palm Richness";
    ui_tooltip = "Cloud-safe selective Miami palette (turquoise bay water, cerulean sky, emerald palms, coral/neon pop).";
> = 0.55;

uniform float uExposure <
    ui_type = "slider";
    ui_min = 0.80; ui_max = 1.30; ui_step = 0.01;
    ui_label = "Master Exposure";
    ui_tooltip = "Overall camera exposure.";
> = 1.04;

uniform float uShadowLift <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.40; ui_step = 0.02;
    ui_label = "Shadow Detail Protection";
    ui_tooltip = "Keeps dark trees, shaded buildings, and night scenes cleanly detailed.";
> = 0.12;

uniform float uVignette <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 0.50; ui_step = 0.02;
    ui_label = "Subtle Optical Lens Vignette";
    ui_tooltip = "Natural 35mm lens corner falloff.";
> = 0.14;

uniform float uRainDrops <
    ui_type = "slider";
    ui_min = 0.00; ui_max = 1.00; ui_step = 0.05;
    ui_label = "Storm Camera-Lens Raindrops (Toggle)";
    ui_tooltip = "Slide up during rainstorms for animated droplets on the camera lens.";
> = 0.00;

uniform float Timer < source = "timer"; >;
uniform float FrameTime < source = "frametime"; >;

// 1x1 temporal day/night meter
texture2D tVceMeter { Width = 1; Height = 1; Format = RG16F; };
sampler2D sVceMeter { Texture = tVceMeter; };
texture2D tVceMeterPrev { Width = 1; Height = 1; Format = RG16F; };
sampler2D sVceMeterPrev { Texture = tVceMeterPrev; };

// 4-Level Multi-Scale Dual-Kawase HDR Bloom Pyramid
texture2D tVceMip1 { Width = BUFFER_WIDTH / 2;  Height = BUFFER_HEIGHT / 2;  Format = RGBA16F; };
sampler2D sVceMip1 { Texture = tVceMip1; };
texture2D tVceMip2 { Width = BUFFER_WIDTH / 4;  Height = BUFFER_HEIGHT / 4;  Format = RGBA16F; };
sampler2D sVceMip2 { Texture = tVceMip2; };
texture2D tVceMip3 { Width = BUFFER_WIDTH / 8;  Height = BUFFER_HEIGHT / 8;  Format = RGBA16F; };
sampler2D sVceMip3 { Texture = tVceMip3; };
texture2D tVceMip4 { Width = BUFFER_WIDTH / 16; Height = BUFFER_HEIGHT / 16; Format = RGBA16F; };
sampler2D sVceMip4 { Texture = tVceMip4; };

// Smooth Quarter-Res Local Luminance for Tactile 3D Midtone Contrast
texture2D tVceLocalA { Width = BUFFER_WIDTH / 4; Height = BUFFER_HEIGHT / 4; Format = R16F; };
sampler2D sVceLocalA { Texture = tVceLocalA; };
texture2D tVceLocalB { Width = BUFFER_WIDTH / 4; Height = BUFFER_HEIGHT / 4; Format = R16F; };
sampler2D sVceLocalB { Texture = tVceLocalB; };

float3 SRGBToLinear(float3 c)
{
    return pow(max(c, 0.0), 2.2);
}

float3 LinearToSRGB(float3 c)
{
    return pow(max(c, 0.0), 1.0 / 2.2);
}

// Inverse Tonemap: expands compressed 0..1 SDR back into open-domain linear HDR light energy
float3 InverseTonemap(float3 lin, float strength)
{
    float luma = dot(lin, float3(0.2126, 0.7152, 0.0722));
    float k = 0.88 * strength;
    float invScale = 1.0 / max(1.0 - luma * k, 0.08);
    // Smooth peak energy boost only for true emitters (sun, headlights, chrome glints)
    float emitterBoost = 1.0 + smoothstep(0.78, 0.99, luma) * (1.8 * strength);
    return lin * invScale * emitterBoost;
}

// Authentic Troy Sobotka / Blender 4.0 AgX Display Transform (Linear HDR -> sRGB 0..1)
float3 AgXDefaultContrastApprox(float3 x)
{
    float3 x2 = x * x;
    float3 x4 = x2 * x2;
    return + 15.5     * x4 * x2
           - 40.14    * x4 * x
           + 31.96    * x4
           - 6.868    * x2 * x
           + 0.4298   * x2
           + 0.1191   * x
           - 0.00232;
}

float3 ApplyAgX(float3 hdrLinear)
{
    // AgX Inset Matrix (rotates & softens bright primaries for organic film highlight roll-off)
    static const float3x3 agx_mat = float3x3(
        0.842479062253094, 0.0784335999999992, 0.0792237451477643,
        0.0423282422610123, 0.878468636469772, 0.0791661274605434,
        0.0423756549057051, 0.0784336, 0.879142973793104
    );

    // AgX Outset Matrix (restores crisp cinema color primaries cleanly)
    static const float3x3 agx_mat_inv = float3x3(
         1.19687900512017,   -0.0980208811401368, -0.0990297440797205,
        -0.0528968517574562,  1.15190312990417,   -0.0989611768448433,
        -0.0529716355144438, -0.0980434501171241,  1.15107367264116
    );

    const float min_ev = -12.47393;
    const float max_ev = 4.026069;

    // Slight exposure calibration so AgX mid-grey matches vanilla brightness cleanly
    float3 val = max(hdrLinear * 0.72, 1e-6);
    val = mul(agx_mat, val);

    // Log2 space encoding
    val = clamp(log2(max(val, 1e-6)), min_ev, max_ev);
    val = (val - min_ev) / (max_ev - min_ev);

    // Sigmoidal AgX filmic curve
    val = AgXDefaultContrastApprox(val);

    // Subtle AgX "Punchy" cinema look (velvety shadows + rich color density)
    float luma = dot(val, float3(0.2126, 0.7152, 0.0722));
    val = pow(max(val, 0.0), 1.12);
    val = luma + 1.14 * (val - luma);

    // Outset back to display sRGB
    val = mul(agx_mat_inv, max(val, 0.0));
    return saturate(val);
}

float3 RGBtoHSV(float3 c)
{
    float4 K = float4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    float4 p = lerp(float4(c.bg, K.wz), float4(c.gb, K.xy), step(c.b, c.g));
    float4 q = lerp(float4(p.xyw, c.r), float4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    float e = 1.0e-6;
    return float3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

float3 HSVtoRGB(float3 c)
{
    float4 K = float4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    float3 p = abs(frac(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * lerp(K.xxx, saturate(p - K.xxx), c.y);
}

float HueWeight(float h, float centerHue, float width)
{
    float d = abs(h - centerHue);
    d = min(d, 1.0 - d);
    return smoothstep(width, 0.0, d);
}

// Temporal 1x1 Day/Night Meter
float2 PS_VceMeterUpdate(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    float2 prev = tex2Dfetch(sVceMeterPrev, int2(0, 0), 0).rg;
    float prevLuma = (prev.r > 0.001) ? prev.r : 0.42;
    float dt = clamp(FrameTime * 0.001, 0.001, 0.1);

    float sumLuma = 0.0;
    float sumW = 0.0;
    for (int y = 0; y < 4; y++)
    {
        for (int x = 0; x < 4; x++)
        {
            float2 suv = float2((x + 0.5) * 0.25, (y + 0.5) * 0.25);
            float3 sc = tex2Dlod(ReShade::BackBuffer, float4(suv, 0.0, 0.0)).rgb;
            float sl = dot(sc, float3(0.2126, 0.7152, 0.0722));
            float w = 1.0 - length(suv - 0.5) * 0.65;
            sumLuma += sl * w;
            sumW += w;
        }
    }
    float sceneLuma = clamp(sumLuma / max(sumW, 0.001), 0.03, 0.95);
    float adapted = lerp(prevLuma, sceneLuma, saturate(dt * 1.4));
    return float2(adapted, 0.0);
}

float2 PS_VceMeterCopy(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    return tex2Dfetch(sVceMeter, int2(0, 0), 0).rg;
}

// Dual-Kawase 5-tap Downsample helper
float3 KawaseDown(sampler2D src, float2 uv, float2 halfPixel)
{
    float3 sum = tex2D(src, uv).rgb * 4.0;
    sum += tex2D(src, saturate(uv - halfPixel)).rgb;
    sum += tex2D(src, saturate(uv + halfPixel)).rgb;
    sum += tex2D(src, saturate(uv + float2(halfPixel.x, -halfPixel.y))).rgb;
    sum += tex2D(src, saturate(uv - float2(halfPixel.x, -halfPixel.y))).rgb;
    return sum * 0.125;
}

// Mip 1 (Half-Res): Extract TRUE Linear-HDR light emitters (sun, headlights, chrome, neon — NOT clouds!)
float4 PS_VceMip1(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    float2 px = ReShade::PixelSize;
    float3 c = KawaseDown(ReShade::BackBuffer, texcoord, px);
    float3 lin = SRGBToLinear(c);
    float3 hdr = InverseTonemap(lin, uHdrExpansion);
    float hdrLuma = dot(hdr, float3(0.2126, 0.7152, 0.0722));
    // Soft physical knee above 1.35 linear HDR energy so true emitters bloom cleanly while clouds stay sculpted
    float mask = smoothstep(1.35, 3.80, hdrLuma);
    return float4(min(hdr * mask, 10.0), 1.0);
}

float4 PS_VceMip2(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    return float4(KawaseDown(sVceMip1, texcoord, ReShade::PixelSize * 2.5), 1.0);
}

float4 PS_VceMip3(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    return float4(KawaseDown(sVceMip2, texcoord, ReShade::PixelSize * 5.0), 1.0);
}

float4 PS_VceMip4(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    return float4(KawaseDown(sVceMip3, texcoord, ReShade::PixelSize * 10.0), 1.0);
}

// Smooth Quarter-Res Local Luminance for Tactile 3D Midtone Contrast
float PS_VceLocalH(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    static const float w[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
    float2 stepX = float2(ReShade::PixelSize.x * 5.0, 0.0);
    float sum = dot(tex2D(ReShade::BackBuffer, texcoord).rgb, float3(0.2126, 0.7152, 0.0722)) * w[0];
    for (int i = 1; i < 5; i++)
    {
        float l1 = dot(tex2D(ReShade::BackBuffer, saturate(texcoord + stepX * i)).rgb, float3(0.2126, 0.7152, 0.0722));
        float l2 = dot(tex2D(ReShade::BackBuffer, saturate(texcoord - stepX * i)).rgb, float3(0.2126, 0.7152, 0.0722));
        sum += (l1 + l2) * w[i];
    }
    return sum;
}

float PS_VceLocalV(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    static const float w[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
    float2 stepY = float2(0.0, ReShade::PixelSize.y * 5.0);
    float sum = tex2D(sVceLocalA, texcoord).r * w[0];
    for (int i = 1; i < 5; i++)
    {
        sum += (tex2D(sVceLocalA, saturate(texcoord + stepY * i)).r + tex2D(sVceLocalA, saturate(texcoord - stepY * i)).r) * w[i];
    }
    return sum;
}

// Authentic AMD FidelityFX CAS (Contrast Adaptive Sharpening)
float3 ApplyAMD_CAS(float2 uv, float sharpness)
{
    float2 px = ReShade::PixelSize;
    float3 b = tex2D(ReShade::BackBuffer, saturate(uv + float2( 0.0, -px.y))).rgb;
    float3 d = tex2D(ReShade::BackBuffer, saturate(uv + float2(-px.x,  0.0))).rgb;
    float3 e = tex2D(ReShade::BackBuffer, uv).rgb;
    float3 f = tex2D(ReShade::BackBuffer, saturate(uv + float2( px.x,  0.0))).rgb;
    float3 h = tex2D(ReShade::BackBuffer, saturate(uv + float2( 0.0,  px.y))).rgb;

    float3 mn = min(min(min(d, e), min(f, b)), h);
    float3 mx = max(max(max(d, e), max(f, b)), h);

    // Adaptive weight: sharpens low-contrast textures (asphalt, stucco, bark, skin) while protecting high-contrast edges (grass/wires)!
    float3 rcpMx = rcp(max(mx, 1e-4));
    float3 amp = saturate(min(mn, 1.0 - mx) * rcpMx);
    amp = sqrt(amp);

    float peak = -rcp(lerp(8.0, 5.0, saturate(sharpness)));
    float3 w = amp * peak;
    float3 rcpW = rcp(1.0 + 4.0 * w);

    return saturate(((b + d + f + h) * w + e) * rcpW);
}

float Hash21(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

float2 RainDropOffset(float2 uv, float t, float strength)
{
    float aspect = BUFFER_WIDTH * BUFFER_RCP_HEIGHT;
    float2 p = float2(uv.x * aspect, uv.y) * 9.0;
    float2 id = floor(p);
    float2 gv = frac(p) - 0.5;
    float n = Hash21(id);
    float yDrop = sin(t * (0.45 + n * 0.55) + n * 6.2831) * 0.32;
    float xDrop = (n - 0.5) * 0.45 + sin(p.y * 2.0 + n * 10.0) * 0.04;
    float2 d = gv - float2(xDrop, yDrop);
    d.y *= 0.78;
    float r = length(d);
    float mask = smoothstep(0.18, 0.05, r) * step(0.55, n);
    return d * (mask * strength * 0.035);
}

float3 PS_ViceCityEvolved(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    float2 uv = texcoord;
    float t = Timer * 0.001;

    if (uRainDrops > 0.001)
    {
        uv = saturate(uv + RainDropOffset(uv, t, uRainDrops));
    }

    float2 fromCenter = uv - 0.5;
    float dist2 = dot(fromCenter, fromCenter);

    float avgLuma = tex2Dfetch(sVceMeter, int2(0, 0), 0).r;
    if (avgLuma <= 0.001) avgLuma = 0.42;
    float dayFactor = smoothstep(0.14, 0.36, avgLuma);
    float nightFactor = 1.0 - dayFactor;

    // 1. AMD FidelityFX CAS (restores crisp material texture through DLSS-RR/TAA with ZERO edge crunch!)
    float3 col = (uCAS > 0.001) ? ApplyAMD_CAS(uv, uCAS) : tex2D(ReShade::BackBuffer, uv).rgb;

    // 2. Tactile 3D Midtone Local Contrast (gentle physical sculpting without touching blacks or bright clouds)
    if (uLocalContrast > 0.001)
    {
        float localAvg = tex2D(sVceLocalB, uv).r;
        float pixLuma = dot(col, float3(0.2126, 0.7152, 0.0722));
        float midMask = smoothstep(0.06, 0.28, pixLuma) * (1.0 - smoothstep(0.66, 0.90, pixLuma));
        float detail = clamp(pixLuma - localAvg, -0.18, 0.18);
        col *= 1.0 + detail * (uLocalContrast * 1.45 * midMask);
        col = saturate(col);
    }

    // 3. Shadow detail protection (keeps shaded foliage & night bounce clean before AgX)
    if (uShadowLift > 0.001)
    {
        float luma0 = dot(col, float3(0.2126, 0.7152, 0.0722));
        float deepShadow = pow(saturate(1.0 - luma0), 2.6);
        float boost = uShadowLift * lerp(1.6, 1.0, dayFactor);
        col += (col * 0.9 + 0.045) * (boost * deepShadow);
        col = saturate(col);
    }

    // 4. Convert to Linear Light & Inverse-Tonemap to Pseudo-HDR
    float3 lin = SRGBToLinear(col);
    float3 hdr = InverseTonemap(lin, uHdrExpansion);

    // 5. True 4-Level Multi-Scale Solaris Linear-HDR Bloom + 35mm Film Halation (BEFORE AgX!)
    if (uSolarisBloom > 0.001 || uHalation > 0.001)
    {
        float3 m1 = tex2D(sVceMip1, uv).rgb;
        float3 m2 = tex2D(sVceMip2, uv).rgb;
        float3 m3 = tex2D(sVceMip3, uv).rgb;
        float3 m4 = tex2D(sVceMip4, uv).rgb;

        // Energy-conserving multi-scale pyramid (tight core -> medium -> wide -> ultra-wide veil)
        float3 pyramid = m1 * 0.40 + m2 * 0.30 + m3 * 0.19 + m4 * 0.11;
        float bloomEnergy = lerp(0.18, 0.09, dayFactor);
        hdr += pyramid * (uSolarisBloom * bloomEnergy);

        // 35mm Kodak amber-peach optical halation on medium/wide glow
        float3 halation = (m2 * 0.55 + m3 * 0.45) * float3(1.25, 0.82, 0.58);
        hdr += halation * (uHalation * lerp(0.11, 0.06, dayFactor));
    }

    // 6. Linear-Space Miami Golden-Sun / Cool-Sky Lighting Balance (physical light tint before film curve!)
    if (uMiamiWarmth > 0.001)
    {
        float hdrLuma = dot(hdr, float3(0.2126, 0.7152, 0.0722));
        float hiW = smoothstep(0.22, 1.40, hdrLuma);
        float shW = smoothstep(0.35, 0.02, hdrLuma);
        float3 warmSun = lerp(float3(1.09, 0.99, 0.90), float3(1.11, 1.02, 0.89), dayFactor);
        float3 coolSky = lerp(float3(0.92, 0.97, 1.09), float3(0.94, 0.99, 1.07), dayFactor);
        hdr *= lerp(float3(1.0, 1.0, 1.0), warmSun, hiW * uMiamiWarmth * 0.65);
        hdr *= lerp(float3(1.0, 1.0, 1.0), coolSky, shW * uMiamiWarmth * 0.45);
    }

    // Master Camera Exposure in linear HDR space
    hdr *= uExposure;

    // 7. True Troy Sobotka AgX Filmic Display Transform (organic highlight roll-off & cinema color density!)
    float3 sdrFallback = LinearToSRGB(hdr / (1.0 + hdr * 0.35));
    float3 agxCol = ApplyAgX(hdr);
    col = lerp(sdrFallback, agxCol, uAgXStrength);

    // 8. Cloud-Safe Selective Miami Palette (Biscayne turquoise water, cerulean sky, lush palms, coral/neon)
    if (uMiamiPalette > 0.001)
    {
        float3 hsv = RGBtoHSV(saturate(col));
        float satGate = smoothstep(0.08, 0.22, hsv.y);
        float skySatGate = smoothstep(0.28, 0.50, hsv.y); // strictly excludes shaded cloud bellies!

        // Biscayne Bay Turquoise Water
        float wAqua = HueWeight(hsv.x, 0.49, 0.11) * satGate;
        hsv.x = lerp(hsv.x, 0.505, wAqua * uMiamiPalette * 0.32);
        hsv.y = saturate(hsv.y + wAqua * uMiamiPalette * 0.22 * (1.0 - hsv.y * 0.65));

        // Deep Florida Cerulean Sky (clear blue sky only — clouds stay 100% soft & pure!)
        float wSky = HueWeight(hsv.x, 0.61, 0.10) * skySatGate;
        hsv.x = lerp(hsv.x, 0.585, wSky * uMiamiPalette * 0.26);
        hsv.y = saturate(hsv.y + wSky * uMiamiPalette * 0.18 * (1.0 - hsv.y * 0.55));

        // Lush Tropical Palms & Foliage
        float wLeaf = HueWeight(hsv.x, 0.27, 0.11) * satGate;
        hsv.x = lerp(hsv.x, 0.31, wLeaf * uMiamiPalette * 0.22);
        hsv.y = saturate(hsv.y + wLeaf * uMiamiPalette * 0.18 * (1.0 - hsv.y * 0.60));

        // Vice City Corals, Reds & Neons
        float wNeon = max(HueWeight(hsv.x, 0.96, 0.11), HueWeight(hsv.x, 0.04, 0.06)) * smoothstep(0.14, 0.34, hsv.y);
        hsv.y = saturate(hsv.y + wNeon * uMiamiPalette * 0.16 * (1.0 - hsv.y * 0.65));

        col = HSVtoRGB(hsv);
    }

    // 9. Subtle optical 35mm lens framing vignette
    if (uVignette > 0.001)
    {
        float vig = 1.0 - smoothstep(0.30, 1.18, dist2 * 2.1) * uVignette;
        col *= vig;
    }

    return saturate(col);
}

technique ViceCityEvolved
{
    pass MeterUpdate
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceMeterUpdate;
        RenderTarget = tVceMeter;
    }
    pass MeterCopy
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceMeterCopy;
        RenderTarget = tVceMeterPrev;
    }
    pass Mip1
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceMip1;
        RenderTarget = tVceMip1;
    }
    pass Mip2
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceMip2;
        RenderTarget = tVceMip2;
    }
    pass Mip3
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceMip3;
        RenderTarget = tVceMip3;
    }
    pass Mip4
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceMip4;
        RenderTarget = tVceMip4;
    }
    pass LocalH
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceLocalH;
        RenderTarget = tVceLocalA;
    }
    pass LocalV
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_VceLocalV;
        RenderTarget = tVceLocalB;
    }
    pass Main
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_ViceCityEvolved;
    }
}
