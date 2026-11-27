//
//  ParticleSim.metal
//  ParticleLab
//
//  One thread per particle per substep. Everything is branch-light so the
//  kernel stays ALU bound instead of divergence bound.
//

#include <metal_stdlib>
#include "ShaderTypes.h"

using namespace metal;

// ---------------------------------------------------------------- hashing

static inline uint hashUInt(uint x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    x ^= x >> 16;
    return x;
}

static inline float rand01(uint seed) {
    return float(hashUInt(seed) & 0x00FFFFFFu) * (1.0 / 16777216.0);
}

static inline float3 randDir(uint seed) {
    float z = rand01(seed) * 2.0 - 1.0;
    float a = rand01(seed ^ 0x9e3779b9u) * 6.28318530718;
    float r = sqrt(max(0.0, 1.0 - z * z));
    return float3(r * cos(a), z, r * sin(a));
}

// ---------------------------------------------------------------- perlin

static inline float fadeCurve(float t) {
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

static inline uint hashCell(int3 c) {
    return hashUInt(uint(c.x) * 73856093u ^ uint(c.y) * 19349663u ^ uint(c.z) * 83492791u);
}

static inline float3 gradDir(uint h) {
    float3 g[12] = {
        float3( 1.0,  1.0,  0.0), float3(-1.0,  1.0,  0.0),
        float3( 1.0, -1.0,  0.0), float3(-1.0, -1.0,  0.0),
        float3( 1.0,  0.0,  1.0), float3(-1.0,  0.0,  1.0),
        float3( 1.0,  0.0, -1.0), float3(-1.0,  0.0, -1.0),
        float3( 0.0,  1.0,  1.0), float3( 0.0, -1.0,  1.0),
        float3( 0.0,  1.0, -1.0), float3( 0.0, -1.0, -1.0)
    };
    return g[h % 12u];
}

static inline float perlin3(float3 p) {
    float3 cell = floor(p);
    float3 f = p - cell;
    int3 ii = int3(cell);

    float u = fadeCurve(f.x);
    float v = fadeCurve(f.y);
    float w = fadeCurve(f.z);

    float n000 = dot(gradDir(hashCell(ii + int3(0, 0, 0))), f - float3(0.0, 0.0, 0.0));
    float n100 = dot(gradDir(hashCell(ii + int3(1, 0, 0))), f - float3(1.0, 0.0, 0.0));
    float n010 = dot(gradDir(hashCell(ii + int3(0, 1, 0))), f - float3(0.0, 1.0, 0.0));
    float n110 = dot(gradDir(hashCell(ii + int3(1, 1, 0))), f - float3(1.0, 1.0, 0.0));
    float n001 = dot(gradDir(hashCell(ii + int3(0, 0, 1))), f - float3(0.0, 0.0, 1.0));
    float n101 = dot(gradDir(hashCell(ii + int3(1, 0, 1))), f - float3(1.0, 0.0, 1.0));
    float n011 = dot(gradDir(hashCell(ii + int3(0, 1, 1))), f - float3(0.0, 1.0, 1.0));
    float n111 = dot(gradDir(hashCell(ii + int3(1, 1, 1))), f - float3(1.0, 1.0, 1.0));

    float nx00 = mix(n000, n100, u);
    float nx10 = mix(n010, n110, u);
    float nx01 = mix(n001, n101, u);
    float nx11 = mix(n011, n111, u);
    float nxy0 = mix(nx00, nx10, v);
    float nxy1 = mix(nx01, nx11, v);
    return mix(nxy0, nxy1, w);
}

static inline float3 noiseVec(float3 p) {
    return float3(perlin3(p),
                  perlin3(p + float3(31.416, 17.713, 51.241)),
                  perlin3(p + float3(-23.117, 77.331, 12.973)));
}

static inline float3 curlNoise(float3 p, float eps) {
    float3 dx = float3(eps, 0.0, 0.0);
    float3 dy = float3(0.0, eps, 0.0);
    float3 dz = float3(0.0, 0.0, eps);

    float3 px0 = noiseVec(p - dx);
    float3 px1 = noiseVec(p + dx);
    float3 py0 = noiseVec(p - dy);
    float3 py1 = noiseVec(p + dy);
    float3 pz0 = noiseVec(p - dz);
    float3 pz1 = noiseVec(p + dz);

    float3 c;
    c.x = (py1.z - py0.z) - (pz1.y - pz0.y);
    c.y = (pz1.x - pz0.x) - (px1.z - px0.z);
    c.z = (px1.y - px0.y) - (py1.x - py0.x);
    return c / (2.0 * eps);
}

// ---------------------------------------------------------------- spawning

static inline void spawnParticle(constant SimUniforms &u, uint seed,
                                 thread float3 &outPos, thread float3 &outVel) {
    float3 origin = u.spawn.xyz;
    float radius = max(u.spawn.w, 0.001);
    float thickness = clamp(u.spawnVel.z, 0.001, 1.0);
    float3 dir = randDir(seed);
    float3 p = origin;

    int shape = u.modes.y;
    if (shape == SPAWN_SPHERE) {
        p = origin + dir * radius * (1.0 - thickness * rand01(seed + 11u));
    } else if (shape == SPAWN_BOX) {
        float3 rnd = float3(rand01(seed + 21u), rand01(seed + 22u), rand01(seed + 23u));
        p = origin + (rnd * 2.0 - 1.0) * radius;
    } else if (shape == SPAWN_DISC) {
        float a = rand01(seed + 31u) * 6.28318530718;
        float r = sqrt(rand01(seed + 32u)) * radius;
        float h = (rand01(seed + 33u) - 0.5) * radius * thickness;
        p = origin + float3(cos(a) * r, h, sin(a) * r);
    } else if (shape == SPAWN_RING) {
        float a = rand01(seed + 41u) * 6.28318530718;
        float r = mix(radius * (1.0 - thickness), radius, rand01(seed + 42u));
        float h = (rand01(seed + 43u) - 0.5) * radius * thickness;
        p = origin + float3(cos(a) * r, h, sin(a) * r);
    } else if (shape == SPAWN_LINE) {
        float t = rand01(seed + 51u) * 2.0 - 1.0;
        float h1 = (rand01(seed + 52u) - 0.5) * radius * thickness;
        float h2 = (rand01(seed + 53u) - 0.5) * radius * thickness;
        p = origin + float3(t * radius, h1, h2);
    }

    float3 delta = p - origin;
    float len = length(delta);
    float3 outward = len > 1e-5 ? delta / len : dir;

    // Orbital component: spin around the world Y axis instead of flying outward.
    float3 tangential = cross(float3(0.0, 1.0, 0.0), outward);
    float tl = length(tangential);
    tangential = tl > 1e-5 ? tangential / tl : randDir(seed + 71u);

    float orbital = clamp(u.spawnExtra.x, 0.0, 1.0);
    float3 n = normalize(mix(outward, tangential, orbital));

    float speed = u.spawnVel.x;
    float jitter = clamp(u.spawnVel.y, 0.0, 1.0);
    float3 v = n * speed * (1.0 - 0.75 * jitter)
             + randDir(seed + 61u) * (speed * jitter * 0.75);

    outPos = p;
    outVel = v;
}

// ---------------------------------------------------------------- kernels

kernel void simulateParticles(device float4 *positions [[buffer(0)]],
                              device float4 *velocities [[buffer(1)]],
                              constant SimUniforms &u [[buffer(2)]],
                              constant Attractor *attractors [[buffer(3)]],
                              uint gid [[thread_position_in_grid]])
{
    float dt = u.timing.x;
    if (dt <= 0.0) {
        return;
    }

    float3 pos = positions[gid].xyz;
    float3 vel = velocities[gid].xyz;
    float3 center = u.world.xyz;
    float radius = max(u.world.w, 0.001);

    float3 acc = u.gravity.xyz + u.wind.xyz;

    float turbulence = u.wind.w;
    if (turbulence > 0.0001) {
        float t = u.timing.y * 1.7;
        acc += float3(sin(pos.y * 1.7 + t),
                      sin(pos.z * 1.9 + t * 1.3),
                      sin(pos.x * 1.5 + t * 0.7)) * turbulence;
    }

    float curlStrength = u.curl.y;
    if (curlStrength > 0.0001) {
        float3 np = pos * max(u.curl.x, 0.0001) + float3(u.timing.y * u.curl.z);
        float3 c = curlNoise(np, 0.35);
        float octaves = u.curl.w;
        if (octaves > 1.5) {
            c += curlNoise(np * 2.11 + float3(11.0, 3.0, 7.0), 0.35) * 0.5;
        }
        if (octaves > 2.5) {
            c += curlNoise(np * 4.13 + float3(23.0, 5.0, 17.0), 0.35) * 0.25;
        }
        acc += c * curlStrength;
    }

    float swirl = u.misc.x;
    if (fabs(swirl) > 0.0001) {
        float3 r = pos - center;
        float3 tangent = float3(-r.z, 0.0, r.x);
        float tl = length(tangent);
        if (tl > 1e-4) {
            acc += (tangent / tl) * swirl;
        }
    }

    int count = u.modes.z;
    float softening = max(u.misc.z, 0.0001);
    float softSq = softening * softening;

    for (int a = 0; a < count; ++a) {
        Attractor at = attractors[a];
        if (at.params.z < 0.5) {
            continue;
        }

        float3 d = at.position.xyz - pos;
        float dist2 = dot(d, d) + softSq;
        float dist = sqrt(dist2);

        float falloff = 1.0;
        float influence = at.params.x;
        if (influence > 0.0001) {
            float q = dist / influence;
            falloff = 1.0 / (1.0 + q * q);
        }

        float force = at.position.w * u.misc.y * falloff / dist2;
        float3 dir = d / max(dist, 0.0001);
        acc += dir * (force * at.params.w);

        float aSwirl = at.params.y;
        if (fabs(aSwirl) > 0.0001) {
            float3 tangent = cross(dir, float3(0.0, 1.0, 0.0));
            float tl = length(tangent);
            if (tl > 0.0001) {
                acc += (tangent / tl) * (aSwirl * falloff);
            }
        }
    }

    float touchStrength = u.touch.w;
    if (fabs(touchStrength) > 0.0001) {
        float3 d = u.touch.xyz - pos;
        float dist2 = dot(d, d) + 1.0;
        float dist = sqrt(dist2);
        acc += (d / dist) * (touchStrength / dist2);
    }

    vel += acc * dt;
    vel *= exp(-max(u.gravity.w, 0.0) * dt);
    vel *= pow(clamp(u.timing.z, 0.0, 1.0), dt * 60.0);

    float maxSpeed = u.timing.w;
    float speed = length(vel);
    if (maxSpeed > 0.0 && speed > maxSpeed) {
        vel *= maxSpeed / speed;
    }

    pos += vel * dt;

    float3 rel = pos - center;
    float dist = length(rel);
    float3 normal = dist > 1e-5 ? rel / dist : float3(0.0, 1.0, 0.0);

    if (dist > radius) {
        int boundary = u.modes.x;
        if (boundary == BOUNDARY_WRAP) {
            pos = center - rel * 0.98;
        } else if (boundary == BOUNDARY_BOUNCE) {
            pos = center + normal * (radius * 0.999);
            float vn = dot(vel, normal);
            if (vn > 0.0) {
                vel -= (1.0 + clamp(u.misc.w, 0.0, 0.99)) * vn * normal;
            }
        } else if (boundary == BOUNDARY_CLAMP) {
            pos = center + normal * radius;
            float vn = dot(vel, normal);
            if (vn > 0.0) {
                vel -= vn * normal;
            }
        } else {
            uint seed = gid * 2654435761u + uint(max(u.timing.y, 0.0) * 1000.0);
            spawnParticle(u, seed, pos, vel);
            positions[gid] = float4(pos, 1.0);
            velocities[gid] = float4(vel, 0.0);
            return;
        }
    }

    float respawn = u.spawnVel.w;
    if (respawn > 0.0001) {
        float chance = 1.0 - exp(-respawn * dt);
        uint seed = hashUInt(gid ^ hashUInt(uint(max(u.timing.y, 0.0) * 997.0)));
        if (rand01(seed) < chance) {
            spawnParticle(u, seed, pos, vel);
        }
    }

    positions[gid] = float4(pos, 1.0);
    velocities[gid] = float4(vel, 0.0);
}

kernel void resetParticles(device float4 *positions [[buffer(0)]],
                           device float4 *velocities [[buffer(1)]],
                           constant SimUniforms &u [[buffer(2)]],
                           constant uint &baseIndex [[buffer(3)]],
                           uint gid [[thread_position_in_grid]])
{
    uint seed = (gid + baseIndex) * 1664525u + 1013904223u;
    float3 pos;
    float3 vel;
    spawnParticle(u, seed, pos, vel);
    uint index = gid + baseIndex;
    positions[index] = float4(pos, 1.0);
    velocities[index] = float4(vel, 0.0);
}
