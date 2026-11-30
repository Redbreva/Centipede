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

    // Soil: dark loam with broad variation
    float broad = fbm(w * 0.004 + u.params.w);
    float3 col = mix(u.skyBottom.rgb, u.rockA.rgb, 0.45 + 0.55 * broad);

    // Leaf litter: cell edges make overlapping leaf outlines
    float2 c = cells(w / 34.0 + float2(3.1, 7.7));
    float leaf = smoothstep(0.0, 0.08, c.y - c.x);
    float leafTone = hash21(floor(w / 34.0 + float2(3.1, 7.7)));
    col *= 0.86 + 0.14 * leaf;
    col = mix(col, u.rockA.rgb * (0.6 + 0.7 * leafTone), 0.28 * leaf * step(0.5, fbm(w * 0.01)));

    // Moss patches in the palette's green
    float moss = smoothstep(0.55, 0.72, fbm(w * 0.009 + 5.0) + 0.12 * vnoise(w * 0.12));
    // Crisp, fine-grained moss (tiny fronds) rather than a soft blur
    float mossGrain = vnoise(w * 0.9) * 0.6 + vnoise(w * 2.1) * 0.4;
    float frond = smoothstep(0.38, 0.78, mossGrain);
    col = mix(col, u.rockB.rgb * (0.35 + 0.55 * frond), moss * 0.45);

    // Pebbles
    float2 pc = cells(w / 12.0 + 41.0);
    float pebble = smoothstep(0.22, 0.12, pc.x) * step(0.95, hash21(floor(w / 12.0 + 41.0)));
    col = mix(col, u.rockA.rgb * 1.6, pebble * 0.5);

    // Moonlight dappled through a canopy, drifting slowly
    float dapple = smoothstep(0.55, 0.85, fbm(w * 0.006 + float2(t * 0.01, t * 0.006)));
    col *= 1.0 + dapple * 0.12;

    // Bioluminescent spores drifting upwards
    float2 sp = float2(w.x, w.y - t * 14.0) / 22.0;
    float2 cell = floor(sp);
    float h = hash21(cell);
    if (h < 0.012) {
        float2 o = float2(hash21(cell + 4.0), hash21(cell + 9.0)) * 0.8 + 0.1;
        float d = length(fract(sp) - o);
        float tw = 0.5 + 0.5 * sin(t * (1.0 + h * 9.0) + h * 30.0);
        col += u.rockC.rgb * smoothstep(0.12, 0.0, d) * tw * 1.4;
    }

    // Lumen's patrol zone: a faint worn path with tick marks
    float zone = step(w.y, u.level.z) * step(0.0, w.y);
    col = mix(col, col * 1.06, zone);
    col += u.edge.rgb * 0.18 * exp(-abs(w.y - u.level.z) / 1.0) * (0.6 + 0.4 * sin(w.x * 0.08));

    // Dynamic lights: Lumen's lantern, thorns, bursts
    float3 lit = float3(0);
    for (int i = 0; i < 6; i++) {
        float4 lp = u.lightPos[i];
        if (lp.w <= 0.0) { continue; }
        float dist = length(lp.xy - w);
        if (dist > lp.z) { continue; }
        float att = 1.0 - dist / lp.z;
        lit += u.lightCol[i].rgb * lp.w * att * att;
    }
    col += col * lit * 2.2 + lit * 0.04;

    // Danger pulse when the wyrm reaches the patrol zone
    col += float3(0.6, 0.05, 0.08) * u.level.w * (0.5 + 0.5 * sin(t * 8.0)) * 0.12 * zone;

    // Side panels outside the arena, framed with a glowing rail
    float outside = max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y));
    if (outside > 0.0) {
        float3 panel = u.cave.rgb * (0.8 + 0.2 * fbm(w * 0.02));
        float2 g = fract(w / 36.0);
        panel += u.edge.rgb * 0.04 * (step(g.x, 0.03) + step(g.y, 0.03));
        col = mix(col * 0.2, panel, smoothstep(0.0, 6.0, outside));
    }
    // A thin, crisp rail: most of its light stays on the line itself.
    float rail = exp(-abs(outside) / 1.2) * 0.75 + exp(-abs(outside) / 6.0) * 0.04;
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
    float t = u.a.z;

    if (mode == 1) {
        // Arcade CRT: barrel curve
        float2 cc = uv * 2.0 - 1.0;
        cc *= 1.0 + dot(cc, cc) * float2(0.035, 0.05);
        uv = cc * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0, 0, 0, 1); }
    }

    float2 suv = uv;
    if (mode == 2) {
        // Micro mode: chunky wide pixels like an 8-colour home computer screen.
        float2 grid = float2(320.0, 256.0);
        suv = (floor(uv * grid) + 0.5) / grid;
    }

    float3 col;
    if (mode == 0) {
        float2 dir = (uv - 0.5);
        float ca = 0.0005 * dot(dir, dir) * 4.0;
        col.r = scene.sample(s, uv - dir * ca).r;
        col.g = scene.sample(s, uv).g;
        col.b = scene.sample(s, uv + dir * ca).b;
    } else {
        col = scene.sample(s, suv).rgb;
    }
    float3 bl = bloom.sample(s, suv).rgb;
    col += bl * u.a.y;
    col += u.flash.rgb;

    if (mode == 2) {
        col = aces(col * 1.2);
        // Ordered dither down to the eight primary colours.
        int2 pp = int2(floor(uv * float2(320.0, 256.0)));
        const float bayer[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };
        float th = (bayer[(pp.y & 3) * 4 + (pp.x & 3)] + 0.5) / 16.0;
        float3 sat = clamp(col + (col - dot(col, float3(0.333))) * 0.6, 0.0, 1.0);
        col = step(float3(0.5 + (th - 0.5) * 0.45), pow(sat, float3(0.8)));
        col *= u.a.w;
        return float4(col, 1.0);
    }

    col = aces(col * 1.05);
    // Vignette
    float2 v = uv - 0.5;
    col *= 1.0 - dot(v, v) * (mode == 1 ? 0.9 : 0.55);

    if (mode == 1) {
        float line = sin(uv.y * res.y * 3.14159 / 3.0) * 0.5 + 0.5;
        col *= 0.72 + 0.28 * line;
        int m = int(floor(in.position.x)) % 3;
        float3 mask = m == 0 ? float3(1.0, 0.82, 0.82) : (m == 1 ? float3(0.82, 1.0, 0.82) : float3(0.82, 0.82, 1.0));
        col *= mask * 1.12;
    } else {
        // Fine film grain
        float gr = hash21(in.position.xy + fract(t) * 91.0) - 0.5;
        col += gr * 0.018;
    }
    col *= u.a.w;
    return float4(col, 1.0);
}
"""#
