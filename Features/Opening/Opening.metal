#include <metal_stdlib>
using namespace metal;

/// Mirrors `OpeningUniforms` in OpeningRenderer.swift byte for byte.
struct OpeningUniforms {
    float2 resolution;
    float time;
    float sky;
    float approach;
    float lantern;
    float bloom;
    float embers;
};

struct BackgroundVarying {
    float4 position [[position]];
    float2 uv;
};

struct SpriteVarying {
    float4 position [[position]];
    float2 local;
    float4 color;
};

constant float3 nightTop = float3(0.047, 0.039, 0.067);
constant float3 nightHorizon = float3(0.118, 0.078, 0.165);
constant float3 waterDeep = float3(0.020, 0.016, 0.035);
constant float3 gold = float3(0.898, 0.729, 0.361);
constant float3 ember = float3(1.000, 0.620, 0.270);

static float hash11(float n) {
    return fract(sin(n * 12.9898) * 43758.5453);
}

static float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

/// The horizon's height as a share of the screen from the top: the view tips up as the boat comes on.
static float horizonY(constant OpeningUniforms &u) {
    return mix(0.66, 0.58, u.approach);
}

/// Where Charon's lantern is, in the screen's 0...1 square: far on the horizon at first, nearer and lower as it comes.
static float2 lanternPoint(constant OpeningUniforms &u) {
    float h = horizonY(u);
    return float2(0.5, mix(h - 0.004, h + 0.085, u.approach * u.approach));
}

vertex BackgroundVarying openingBackgroundVertex(uint vid [[vertex_id]]) {
    float2 corners[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    BackgroundVarying out;
    out.position = float4(corners[vid], 0, 1);
    out.uv = float2((corners[vid].x + 1) * 0.5, 1 - (corners[vid].y + 1) * 0.5);
    return out;
}

/// How dark Charon's boat is at `uv`: a low hull under the lantern and the pole it hangs from, 0 outside, 1 inside.
static float boatShape(float2 uv, float2 lamp, float radius, float aspect) {
    float2 p = float2((uv.x - lamp.x) * aspect, uv.y - lamp.y);
    float width = radius * 10.0;
    float height = radius * 1.7;
    float2 hullCenter = float2(-radius * 1.2, radius * 4.2);
    float2 q = (p - hullCenter) / float2(width, height);
    float hull = (1.0 - smoothstep(0.92, 1.0, length(q))) * step(-0.05, q.y);
    float bow = (1.0 - smoothstep(0.0, radius * 0.5, abs(p.x - (hullCenter.x + width * 0.8) + (p.y - hullCenter.y) * 0.9))) * step(hullCenter.y - height * 1.4, p.y) * step(p.y, hullCenter.y);
    float pole = (1.0 - smoothstep(radius * 0.18, radius * 0.32, abs(p.x))) * step(radius * 0.9, p.y) * step(p.y, hullCenter.y);
    return saturate(max(max(hull, bow), pole));
}

fragment float4 openingBackgroundFragment(BackgroundVarying in [[stage_in]], constant OpeningUniforms &u [[buffer(0)]]) {
    float2 uv = in.uv;
    float aspect = u.resolution.x / max(u.resolution.y, 1.0);
    float h = horizonY(u);
    float2 lamp = lanternPoint(u);
    float radius = mix(0.0035, 0.014, u.approach);
    float2 toLamp = float2((uv.x - lamp.x) * aspect, uv.y - lamp.y);
    float d = length(toLamp);

    float3 color;
    if (uv.y < h) {
        float t = smoothstep(0.0, h, uv.y);
        color = mix(nightTop, nightHorizon, t * t);
        float haze = exp(-(h - uv.y) * 10.0) * exp(-abs(toLamp.x) * 2.6);
        color += gold * haze * 0.20 * u.lantern;
        color += gold * exp(-d / 0.20) * 0.10 * u.bloom;
    } else {
        float depth = uv.y - h;
        color = mix(nightHorizon * 0.5, waterDeep, smoothstep(0.0, 0.3, depth));
        float phase = depth * 240.0 + log(depth + 0.008) * 34.0;
        float bend = sin(uv.x * aspect * 7.0 + u.time * 0.9) * 0.7 + sin(uv.x * aspect * 17.0 - u.time * 1.3) * 0.3;
        float wave = 0.5 + 0.5 * sin(phase - u.time * 1.8 + bend);
        float breakup = smoothstep(0.1, 0.85, 0.5 + 0.5 * sin(uv.x * aspect * 55.0 + phase * 0.31 - u.time * 1.1));
        float streak = pow(wave, 8.0) * (0.35 + 0.65 * breakup);
        float width = 0.010 + depth * 0.16;
        float column = exp(-pow(toLamp.x / width, 2.0));
        float fade = exp(-depth * 4.5);
        color += gold * column * fade * (0.03 + 1.2 * streak) * u.lantern;
        float starlight = pow(0.5 + 0.5 * sin(phase * 1.7 + bend * 1.6 + u.time * 0.7), 14.0);
        color += float3(0.55, 0.52, 0.75) * starlight * exp(-depth * 7.0) * 0.07 * u.sky;
        float mist = (0.5 + 0.5 * sin(uv.x * aspect * 5.0 + u.time * 0.25)) * (0.5 + 0.5 * sin(uv.x * aspect * 11.0 - u.time * 0.18));
        color += nightHorizon * mist * exp(-depth * 9.0) * 0.55;
        color += gold * exp(-d / 0.16) * 0.05 * u.bloom * exp(-depth * 4.0);
    }

    color += nightHorizon * 1.3 * exp(-abs(uv.y - h) * 260.0) * 0.4;
    float boat = boatShape(uv, lamp, radius, aspect) * smoothstep(0.15, 0.6, u.approach);
    color = mix(color, waterDeep * 0.6 + gold * 0.04 * u.lantern, boat * 0.92);
    color += gold * exp(-pow(d / radius, 2.0)) * 1.6 * u.lantern;
    color += gold * exp(-d / (radius * 6.0)) * 0.32 * u.lantern;

    float2 centered = uv - 0.5;
    color *= 1.0 - dot(centered, centered) * 0.6;
    color *= u.sky;
    color += (hash21(in.position.xy) - 0.5) / 255.0;
    return float4(saturate(color), 1.0);
}

static float2 quadCorner(uint vid) {
    float2 corners[6] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(-1, 1), float2(1, -1), float2(1, 1) };
    return corners[vid % 6];
}

/// Places a square sprite of `size` pixels centred on `point` (the screen's 0...1 square, y down).
static float4 spritePosition(float2 point, float size, float2 corner, constant OpeningUniforms &u) {
    float2 pixel = point * u.resolution + corner * size * 0.5;
    float2 clip = pixel / u.resolution * 2.0 - 1.0;
    return float4(clip.x, -clip.y, 0, 1);
}

vertex SpriteVarying openingStarVertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant OpeningUniforms &u [[buffer(0)]]) {
    float seed = float(iid) + 1.0;
    float layer = hash11(seed * 3.1);
    float h = horizonY(u);
    float x = fract(hash11(seed) + u.time * (0.0015 + layer * 0.004));
    float y = hash11(seed * 7.7) * 0.72;
    float scale = u.resolution.y / 1000.0;
    float size = mix(2.2, 6.0, layer * layer) * scale;
    float twinkle = 0.62 + 0.38 * sin(u.time * mix(0.8, 2.6, hash11(seed * 5.3)) + seed * 17.0);
    float above = smoothstep(h, h - 0.025, y);
    float brightness = mix(0.25, 1.0, layer) * twinkle * above * u.sky * (1.0 - 0.45 * u.bloom * exp(-abs(x - 0.5) * 3.0));
    float3 tint = mix(float3(0.80, 0.84, 1.0), float3(1.0, 0.93, 0.78), hash11(seed * 9.1));
    SpriteVarying out;
    float2 corner = quadCorner(vid);
    out.position = spritePosition(float2(x, y), size, corner, u);
    out.local = corner;
    out.color = float4(tint * brightness, 1);
    return out;
}

vertex SpriteVarying openingEmberVertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant OpeningUniforms &u [[buffer(0)]]) {
    float seed = float(iid) + 101.0;
    float2 lamp = lanternPoint(u);
    float rate = mix(0.16, 0.34, hash11(seed * 2.3));
    float age = fract(u.time * rate + hash11(seed));
    float spread = mix(0.05, 0.26, hash11(seed * 4.7)) * (0.4 + 0.6 * u.approach);
    float side = hash11(seed * 6.1) * 2.0 - 1.0;
    float sway = sin(u.time * mix(0.6, 1.4, hash11(seed * 8.3)) + seed) * 0.012;
    float x = lamp.x + side * spread * (0.35 + age) + sway;
    float y = lamp.y - age * mix(0.28, 0.55, hash11(seed * 3.9));
    float scale = u.resolution.y / 1000.0;
    float size = mix(4.0, 11.0, hash11(seed * 5.5)) * scale * (1.0 - age * 0.5);
    float alpha = smoothstep(0.0, 0.12, age) * (1.0 - age) * u.embers * u.sky;
    SpriteVarying out;
    float2 corner = quadCorner(vid);
    out.position = spritePosition(float2(x, y), size, corner, u);
    out.local = corner;
    out.color = float4(mix(gold, ember, hash11(seed * 7.1)) * alpha, 1);
    return out;
}

fragment float4 openingSpriteFragment(SpriteVarying in [[stage_in]]) {
    float falloff = exp(-dot(in.local, in.local) * 4.0);
    return float4(in.color.rgb * falloff, 0);
}
