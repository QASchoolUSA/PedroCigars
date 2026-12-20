#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex VertexOut smoke_vertex(uint vid [[vertex_id]]) {
    float2 positions[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    float2 uvs[3] = { float2(0.0, 1.0), float2(2.0, 1.0), float2(0.0, -1.0) };
    VertexOut out;
    out.position = float4(positions[vid], 0.0, 1.0);
    out.uv = uvs[vid];
    return out;
}

static float hash21(float2 p) {
    p = fract(p * float2(0.1031, 0.1030));
    p += dot(p, p + 33.33);
    return fract(p.x * p.y);
}

static float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    // 3 octaves — enough swirl, much cheaper on GPU.
    for (int i = 0; i < 3; i++) {
        v += a * vnoise(p);
        p = float2(p.x * 1.85 + p.y * 0.55, -p.x * 0.55 + p.y * 1.85) + 11.0;
        a *= 0.5;
    }
    return v;
}

/// Smooth divergence-free flow field.
static float2 curl(float2 p) {
    const float e = 0.2;
    float n1 = fbm(p + float2(0.0, e));
    float n2 = fbm(p - float2(0.0, e));
    float n3 = fbm(p + float2(e, 0.0));
    float n4 = fbm(p - float2(e, 0.0));
    return float2(n1 - n2, n4 - n3);
}

/// One-step advection — silky without 4× curl cost.
static float2 advect(float2 p, float time, float strength) {
    float2 v = curl(float2(p.x * 2.1, p.y * 1.6 - time * 0.18));
    return p + v * strength;
}

static float luminance(float3 c) {
    return dot(c, float3(0.299, 0.587, 0.114));
}

/// Single bilinear sample — plates are already soft; multi-tap was the frame killer.
static float softSmoke(texture2d<float> tex, sampler s, float2 uv) {
    return luminance(tex.sample(s, uv).rgb);
}

/// Soft rolling veil (sculptural shells, not harsh rings).
static float softVortex(float2 p, float2 center, float time, float scale) {
    float2 d = (p - center) * scale;
    float r = length(d);
    float ang = atan2(d.y, d.x);
    // Low-frequency spiral — silky, not striped.
    float spiral = 0.5 + 0.5 * sin(ang * 2.0 + r * 7.5 - time * 0.9);
    float shell = 0.5 + 0.5 * sin(r * 9.0 - time * 0.55 + ang * 0.35);
    float fall = exp(-r * 2.4);
    return mix(spiral, shell, 0.45) * fall;
}

fragment float4 smoke_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> plateA [[texture(0)]],
    texture2d<float> plateB [[texture(1)]],
    constant float &time [[buffer(0)]],
    constant float &intensity [[buffer(1)]]
) {
    constexpr sampler s(address::clamp_to_edge, filter::linear, mip_filter::linear);

    float2 uv = in.uv;
    float aspect = 1.0; // uv already screen-space; keep vertical feel
    float2 p = float2((uv.x - 0.5) * aspect, 1.0 - uv.y);

    // Gentle emergence — smoke pours out, doesn’t pop.
    float grow = smoothstep(0.0, 2.4, time);
    float settle = smoothstep(0.0, 1.0, time);

    float y = saturate(p.y);

    // Slow S-curve meander (real smoke drifts, doesn’t vibrate).
    float sway = sin(y * 3.4 - time * 0.42) * 0.055 * y * grow
               + sin(y * 6.8 + time * 0.28) * 0.022 * y * y
               + (fbm(float2(y * 1.2, time * 0.08)) - 0.5) * 0.04 * y;
    float2 q = float2(p.x - sway, p.y);

    // Fluid advection — streamlines instead of noisy displacement.
    float2 flow = advect(float2(q.x * 1.4, q.y * 1.1), time, 0.012 * y * grow);
    float2 warped = mix(q, float2(flow.x, q.y + (flow.y - q.y) * 0.35), settle);

    // Extra large-scale curl only in the upper plume (turbulent head).
    float2 headCurl = curl(float2(warped.x * 1.6, warped.y * 1.3 - time * 0.12));
    warped.x += headCurl.x * 0.04 * pow(y, 1.6) * grow;
    warped.y += headCurl.y * 0.015 * pow(y, 1.8) * grow;

    // Soft plume envelope — hairline tip → billowing silk head.
    // Tip is intentionally dim: no bright “ember dot” at the origin.
    float width = mix(0.012, 0.40, pow(y, 0.9)) * mix(0.22, 1.0, grow);
    width *= mix(0.92, 1.1, fbm(float2(y * 1.4 - time * 0.05, 0.3)));
    float edge = mix(2.2, 1.2, y);
    float mask = exp(-pow(abs(warped.x) / max(width, 1e-4), edge));
    float outer = exp(-pow(abs(warped.x) / max(width * 1.9, 1e-4), 1.05)) * 0.32;
    mask = saturate(mask + outer * y);
    mask *= smoothstep(0.0, 0.055, y);
    mask *= mix(0.35, 1.0, smoothstep(0.0, 0.14, y)); // kill hotspot at tip
    mask *= 1.0 - smoothstep(0.86, 1.06, y);

    // Rising front: column fills from the tip upward.
    float front = mix(0.12, 1.08, grow);
    mask *= 1.0 - smoothstep(front, front + 0.18, y);

    // --- Plate sampling: slow scroll + layered structure ---
    float scrollA = time * 0.038;          // main body — slow, liquid
    float scrollB = time * 0.024 + 0.12;   // deeper veil
    float scrollC = time * 0.052 + 0.28;   // finer wisps

    float2 uvA = float2(
        0.5 + warped.x * mix(1.35, 0.62, y),
        saturate(0.98 - warped.y * 0.88 + scrollA)
    );
    float2 uvB = float2(
        0.5 + warped.x * mix(1.55, 0.78, y) + 0.03,
        saturate(0.98 - warped.y * 0.72 + scrollB)
    );
    float2 uvC = float2(
        0.5 + warped.x * mix(1.7, 0.9, y) - 0.025,
        saturate(0.98 - warped.y * 0.95 + scrollC)
    );

    // Soft sculptural swirls in the head — modulate UVs gently.
    float2 vCenter = float2(sway * 0.3, mix(0.48, 0.68, 0.5 + 0.5 * sin(time * 0.22)));
    float veil = softVortex(warped, vCenter, time, 3.2);
    float veil2 = softVortex(warped, vCenter + float2(0.05, 0.07), time * 0.85 + 2.1, 4.4);
    float2 swirl = float2(veil - 0.5, veil2 - 0.5) * 0.055 * pow(y, 1.3);
    uvA += swirl;
    uvB += swirl * 0.8;
    uvC += swirl * 1.1;

    float densA = softSmoke(plateA, s, uvA);
    float densB = softSmoke(plateB, s, uvB);
    float densC = softSmoke(plateA, s, uvC);

    // Same silhouette — a bit more fill in the filaments/volume.
    float filaments = pow(saturate(densA * 1.08), 1.08);
    float volume = pow(saturate(densB * 1.0), 0.88) * 0.78;
    float wisps = pow(saturate(densC), 1.2) * 0.5 * y;

    float density = filaments * 0.82 + volume * 0.65 + wisps;
    density += veil * filaments * 0.18;
    density += veil2 * volume * 0.14;
    density *= mask;
    density *= intensity * 0.88;
    density = saturate(density);

    float core = pow(density, 0.82);
    float haze = pow(density, 1.7) * 0.26;
    float alpha = saturate(core * 0.6 + haze);

    // Cool silk white with a hint of blue in thinner veils.
    float3 cool = float3(0.90, 0.94, 0.98);
    float3 warm = float3(1.0, 0.99, 0.97);
    float3 smokeColor = mix(cool, warm, saturate(filaments));
    float3 rgb = smokeColor * alpha;

    return float4(rgb, alpha);
}
