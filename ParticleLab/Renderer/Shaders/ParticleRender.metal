//
//  ParticleRender.metal
//  ParticleLab
//
//  Two particle raster paths (1 vertex per particle for throughput, 1 quad per
//  particle for quality), then a fade + tonemap composite over an HDR
//  accumulation target.
//

#include <metal_stdlib>
#include "ShaderTypes.h"

using namespace metal;

struct PointVarying {
    float4 position [[position]];
    float3 color;
    float  pointSize [[point_size]];
};

struct QuadVarying {
    float4 position [[position]];
    float3 color;
    float2 uv;
};

struct FullscreenVarying {
    float4 position [[position]];
    float2 uv;
};

struct FSOut {
    float4 color [[color(0)]];
};

constexpr sampler postSampler(filter::linear, address::clamp_to_edge);

static inline float hashFloat(uint x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    x ^= x >> 16;
    return float(x & 0x00FFFFFFu) * (1.0 / 16777216.0);
}

static inline float3 gradient4(float t, float4 a, float4 b, float4 c, float4 d) {
    t = clamp(t, 0.0, 1.0) * 3.0;
    if (t < 1.0) {
        return mix(a.rgb, b.rgb, t);
    }
    if (t < 2.0) {
        return mix(b.rgb, c.rgb, t - 1.0);
    }
    return mix(c.rgb, d.rgb, t - 2.0);
}

static inline float3 srgbToLinear(float3 c) {
    return pow(max(c, float3(0.0, 0.0, 0.0)), float3(2.2, 2.2, 2.2));
}

static inline float3 particleColor(float3 pos, float3 vel, uint seed, constant RenderUniforms &u) {
    float t = 0.45;
    int mode = u.modes.x;

    if (mode == COLOR_SPEED) {
        t = length(vel) / max(u.worldCenter.w, 0.001);
    } else if (mode == COLOR_RADIUS) {
        t = length(pos - u.worldCenter.xyz) / max(u.cameraPos.w, 0.001);
    } else if (mode == COLOR_DIRECTION) {
        float3 n = vel / max(length(vel), 0.0001);
        t = n.y * 0.5 + 0.5;
    }

    float3 c = gradient4(t, u.colorA, u.colorB, u.colorC, u.colorD);
    c *= 0.72 + 0.56 * hashFloat(seed);
    c = srgbToLinear(c);

    float lum = dot(c, float3(0.2126, 0.7152, 0.0722));
    c = mix(float3(lum, lum, lum), c, clamp(u.renderParams.z, 0.0, 2.0));
    return max(c, float3(0.0, 0.0, 0.0));
}

static inline float perspectiveScale(float3 p, constant RenderUniforms &u) {
    float refDist = length(u.cameraPos.xyz);
    float dist = length(p - u.cameraPos.xyz);
    return mix(1.0, clamp(refDist / max(dist, 0.001), 0.3, 3.0), clamp(u.renderParams.y, 0.0, 1.0));
}

static inline float discAlpha(float2 coord, constant RenderUniforms &u) {
    float2 q = coord * 2.0 - 1.0;
    float r = length(q);
    float soft = clamp(u.cameraUp.w, 0.02, 1.0);
    return 1.0 - smoothstep(1.0 - soft, 1.0, r);
}

// ---------------------------------------------------------------- points

vertex PointVarying particlePointVertex(uint vid [[vertex_id]],
                                       const device float4 *positions [[buffer(0)]],
                                       const device float4 *velocities [[buffer(1)]],
                                       constant RenderUniforms &u [[buffer(2)]])
{
    PointVarying out;
    float3 p = positions[vid].xyz;
    float3 v = velocities[vid].xyz;

    out.position = u.viewProjection * float4(p, 1.0);
    out.color = particleColor(p, v, vid, u);

    float jitter = 0.7 + 0.6 * hashFloat(vid);
    out.pointSize = clamp(u.cameraRight.w * perspectiveScale(p, u) * jitter, 1.0, 64.0);
    return out;
}

fragment FSOut particlePointFragment(PointVarying in [[stage_in]],
                                     float2 pointCoord [[point_coord]],
                                     constant RenderUniforms &u [[buffer(2)]])
{
    float a = discAlpha(pointCoord, u);
    float3 c = in.color * u.renderParams.x;
    return FSOut{ float4(c * a, a) };
}

// ---------------------------------------------------------------- quads

vertex QuadVarying particleQuadVertex(uint vid [[vertex_id]],
                                     uint iid [[instance_id]],
                                     const device float4 *positions [[buffer(0)]],
                                     const device float4 *velocities [[buffer(1)]],
                                     constant RenderUniforms &u [[buffer(2)]])
{
    float2 corners[6] = {
        float2(-1.0, -1.0), float2(1.0, -1.0), float2(-1.0, 1.0),
        float2(-1.0, 1.0), float2(1.0, -1.0), float2(1.0, 1.0)
    };
    float2 corner = corners[vid];

    float3 p = positions[iid].xyz;
    float3 v = velocities[iid].xyz;

    float jitter = 0.7 + 0.6 * hashFloat(iid);
    float size = max(u.quad.x, 0.0005) * perspectiveScale(p, u) * jitter;
    float3 world = p + (u.cameraRight.xyz * corner.x + u.cameraUp.xyz * corner.y) * size;

    QuadVarying out;
    out.position = u.viewProjection * float4(world, 1.0);
    out.color = particleColor(p, v, iid, u);
    out.uv = corner * 0.5 + 0.5;
    return out;
}

fragment FSOut particleQuadFragment(QuadVarying in [[stage_in]],
                                    constant RenderUniforms &u [[buffer(2)]])
{
    float a = discAlpha(in.uv, u);
    float3 c = in.color * u.renderParams.x;
    return FSOut{ float4(c * a, a) };
}

// ---------------------------------------------------------------- composite

vertex FullscreenVarying fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2(vid == 1u ? 3.0 : -1.0, vid == 2u ? 3.0 : -1.0);

    FullscreenVarying out;
    out.position = float4(p, 0.0, 1.0);
    out.uv = float2(p.x * 0.5 + 0.5, 1.0 - (p.y * 0.5 + 0.5));
    return out;
}

fragment FSOut fadeFragment(FullscreenVarying in [[stage_in]],
                            constant PostUniforms &u [[buffer(0)]])
{
    float a = clamp(u.params.x, 0.0, 1.0);
    return FSOut{ float4(u.background.rgb * a, a) };
}

fragment FSOut postFragment(FullscreenVarying in [[stage_in]],
                            texture2d<float> source [[texture(0)]],
                            constant PostUniforms &u [[buffer(0)]])
{
    float3 c = source.sample(postSampler, in.uv).rgb;
    c *= max(u.params.y, 0.0001);
    c = float3(1.0, 1.0, 1.0) - exp(-c);
    return FSOut{ float4(c, 1.0) };
}
