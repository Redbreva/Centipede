// Metal shader source, compiled at launch.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FSOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// ---------------------------------------------------------------- noise

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.7);
        a *= 0.5;
    }
    return v;
}

float ridge(float2 p) {
    float n = vnoise(p) * 0.6 + vnoise(p * 2.1 + 3.7) * 0.4;
    return 1.0 - abs(n * 2.0 - 1.0);
}

// ---------------------------------------------------------------- night-garden floor (top-down)

struct TerrainU {
    float4 cam;        // xy centre, zw view size in world units
    float4 params;     // x time, y unused, z world units per pixel, w seed
    float4 level;      // xy arena size, z top of the player zone, w danger pulse (0...1)
    float4 rockA;      // soil tint
    float4 rockB;      // moss tint (palette)
    float4 rockC;      // spore glow tint (palette)
    float4 edge;       // arena rail colour (palette)
    float4 skyTop;     // moonlight colour
    float4 skyBottom;  // deep shade
    float4 cave;       // side panel colour
    float4 planet;
    float4 lightPos[6];
    float4 lightCol[6];
};

// Cellular noise: distance to the nearest scattered point (leaf litter, pebbles).
float2 cells(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float d1 = 8.0, d2 = 8.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float2 g = float2(x, y);
            float2 o = float2(hash21(i + g), hash21(i + g + 19.3));
            float d = length(g + o - f);
            if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
        }
    }
    return float2(d1, d2);
}

fragment float4 terrainFragment(FSOut in [[stage_in]],
                                constant TerrainU& u [[buffer(0)]],
                                texture2d<float> sdfTex [[texture(0)]],
                                sampler s [[sampler(0)]]) {
    float2 w = float2(u.cam.x + (in.uv.x - 0.5) * u.cam.z, u.cam.y + (0.5 - in.uv.y) * u.cam.w);
    float t = u.params.x;
    float2 arena = u.level.xy;

    // Clean, high-contrast dark obsidian slate floor aligned to 24-unit gameplay cells
    float2 cellIdx = floor(w / 24.0);
    float2 f = fract(w / 24.0);
    float edgeDist = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
    float tileBevel = smoothstep(0.0, 0.065, edgeDist);
    float cellVar = (hash21(cellIdx + u.params.w * 7.0) - 0.5) * 0.045;
    float checker = fmod(cellIdx.x + cellIdx.y, 2.0) * 0.014;
    float3 baseFloor = mix(float3(0.022, 0.028, 0.036), u.rockB.rgb * 0.22, 0.32);
    float3 col = baseFloor * (0.94 + cellVar + checker);
    col = mix(col * 0.62, col * 1.03, tileBevel);

    // Subtle crisp boundary dashes for the player patrol zone
    float zone = step(w.y, u.level.z) * step(0.0, w.y);
    float zoneDash = step(0.35, fract(w.x / 18.0));
    col += u.edge.rgb * (0.28 * zoneDash * exp(-abs(w.y - u.level.z) / 0.85));

    // Focused dynamic highlights under player, shots & bursts (no muddy wash)
    float3 lit = float3(0);
    for (int i = 0; i < 6; i++) {
        float4 lp = u.lightPos[i];
        if (lp.w <= 0.0) { continue; }
        float dist = length(lp.xy - w);
        if (dist > lp.z) { continue; }
        float att = 1.0 - dist / lp.z;
        lit += u.lightCol[i].rgb * lp.w * att * att * att;
    }
    col += col * lit * 0.65 + lit * 0.022;

    // Danger pulse along patrol border when the centipede enters the bottom zone
    col += float3(0.55, 0.06, 0.08) * u.level.w * (0.5 + 0.5 * sin(t * 8.0)) * 0.08 * zone;

    // Crisp slate HUD side panels outside the arena, framed with a sharp thin neon rail
    float outside = max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y));
    if (outside > 0.0) {
        float2 g = fract(w / 48.0);
        float3 panel = u.cave.rgb * 0.68 + u.edge.rgb * 0.025 * (step(g.x, 0.02) + step(g.y, 0.02));
        col = mix(col * 0.3, panel, smoothstep(0.0, 2.0, outside));
    }
    float rail = exp(-abs(outside) / 0.85) * 0.85;
    col += u.edge.rgb * rail;
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- sprites

struct SpriteInst {
    float4 posSize;   // centre xy, size zw
    float4 uv;        // u0 vTop u1 vBottom
    float4 color;     // premultiplied; alpha 0 = additive
    float4 extra;     // x rotation
};

struct SpriteU {
    float4 xform;     // xy camera, zw scale to NDC
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
};

vertex SVOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device SpriteInst* inst [[buffer(0)]],
                          constant SpriteU& u [[buffer(1)]]) {
    SpriteInst s = inst[iid];
    float2 corner = float2(vid & 1, vid >> 1);
    float2 local = (corner - 0.5) * s.posSize.zw;
    float c = cos(s.extra.x), sn = sin(s.extra.x);
    float2 p = float2(local.x * c - local.y * sn, local.x * sn + local.y * c) + s.posSize.xy;
    SVOut o;
    o.position = float4((p.x - u.xform.x) * u.xform.z, (p.y - u.xform.y) * u.xform.w, 0.0, 1.0);
    o.uv = float2(mix(s.uv.x, s.uv.z, corner.x), mix(s.uv.w, s.uv.y, corner.y));
    o.color = s.color;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]]) {
    return tex.sample(s, in.uv) * in.color;
}

// ---------------------------------------------------------------- bloom

fragment float4 bloomPrefilter(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                               sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 c = src.sample(s, in.uv + t * float2(-0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(-0.5, 0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, 0.5)).rgb;
    c *= 0.25;
    float br = max(c.r, max(c.g, c.b));
    float knee = p.y;
    float soft = clamp(br - p.x + knee, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee + 1e-4);
    float contrib = max(soft, br - p.x) / max(br, 1e-4);
    return float4(min(c * contrib, float3(60.0)), 1.0);
}

fragment float4 bloomDown(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                          sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 a = src.sample(s, in.uv + t * float2(-1, -1)).rgb;
    float3 b = src.sample(s, in.uv + t * float2(1, -1)).rgb;
    float3 c = src.sample(s, in.uv + t * float2(-1, 1)).rgb;
    float3 d = src.sample(s, in.uv + t * float2(1, 1)).rgb;
    float3 e = src.sample(s, in.uv).rgb;
    return float4((a + b + c + d) * 0.125 + e * 0.5, 1.0);
}

fragment float4 bloomUp(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                        sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw * p.x;
    float3 c = src.sample(s, in.uv).rgb * 4.0;
    c += (src.sample(s, in.uv + t * float2(-1, 0)).rgb + src.sample(s, in.uv + t * float2(1, 0)).rgb
        + src.sample(s, in.uv + t * float2(0, -1)).rgb + src.sample(s, in.uv + t * float2(0, 1)).rgb) * 2.0;
    c += src.sample(s, in.uv + t * float2(-1, -1)).rgb + src.sample(s, in.uv + t * float2(1, -1)).rgb
       + src.sample(s, in.uv + t * float2(-1, 1)).rgb + src.sample(s, in.uv + t * float2(1, 1)).rgb;
    return float4(c / 16.0 * p.y, 1.0);
}

// ---------------------------------------------------------------- composite

struct CompU {
    float4 a;      // x mode, y bloom strength, z time, w fade (0 = black)
    float4 res;    // xy output pixels, zw unused
    float4 flash;  // rgb flash colour * amount
    float4 shake;  // xy uv offset
};

float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 compositeFragment(FSOut in [[stage_in]],
                                  texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]],
                                  sampler s [[sampler(0)]],
                                  constant CompU& u [[buffer(0)]]) {
    int mode = int(u.a.x + 0.5);
    float2 uv = in.uv;
    float2 res = u.res.xy;

    if (mode == 2) {
        // Pure razor-sharp 8-bit arcade image on jet black (no dither, no grain, no bloom)
        float3 col = clamp(scene.sample(s, uv).rgb + u.flash.rgb, 0.0, 1.0);
        return float4(col * u.a.w, 1.0);
    }

    if (mode == 1) {
        // Arcade CRT: 8-bit graphics + subtle barrel curvature, phosphor bloom, scanlines & triad mask
        float2 cc = uv * 2.0 - 1.0;
        cc *= 1.0 + dot(cc, cc) * float2(0.018, 0.028);
        uv = cc * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0, 0, 0, 1); }

        float3 col = scene.sample(s, uv).rgb + bloom.sample(s, uv).rgb * u.a.y + u.flash.rgb;
        col = aces(col * 1.12);
        float2 v = uv - 0.5;
        col *= 1.0 - dot(v, v) * 0.36;
        float scanCount = min(res.y, 1200.0);
        float line = sin(uv.y * scanCount * 3.14159 / 2.2) * 0.5 + 0.5;
        col *= 0.68 + 0.32 * line;
        int m = int(floor(in.position.x)) % 3;
        float3 mask = m == 0 ? float3(1.0, 0.88, 0.88) : (m == 1 ? float3(0.88, 1.0, 0.88) : float3(0.88, 0.88, 1.0));
        col *= mask * 1.09;
        return float4(col * u.a.w, 1.0);
    }

    // Modern HD: crystal-clean hi-res presentation with zero film grain or CA haze
    float3 col = scene.sample(s, uv).rgb + bloom.sample(s, uv).rgb * u.a.y + u.flash.rgb;
    col = aces(col * 1.04);
    float2 v = uv - 0.5;
    col *= 1.0 - dot(v, v) * 0.16;
    return float4(col * u.a.w, 1.0);
}
"""#
