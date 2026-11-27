//
//  ShaderTypes.h
//  ParticleLab
//
//  Single source of truth for the CPU <-> GPU data layout.
//  Every member is a 16-byte block so Swift and Metal agree exactly.
//

#ifndef ShaderTypes_h
#define ShaderTypes_h

#include <simd/simd.h>

#define MAX_ATTRACTORS 8

// Boundary handling (stored in SimUniforms.modes.x)
#define BOUNDARY_WRAP    0
#define BOUNDARY_BOUNCE  1
#define BOUNDARY_CLAMP   2
#define BOUNDARY_KILL    3

// Spawn volumes (stored in SimUniforms.modes.y)
#define SPAWN_POINT   0
#define SPAWN_SPHERE  1
#define SPAWN_BOX     2
#define SPAWN_DISC    3
#define SPAWN_RING    4
#define SPAWN_LINE    5

// Colour sources (stored in RenderUniforms.modes.x)
#define COLOR_SPEED     0
#define COLOR_RADIUS    1
#define COLOR_DIRECTION 2
#define COLOR_FIXED     3

typedef struct {
    vector_float4 position; // xyz: world position, w: mass
    vector_float4 params;   // x: influence radius, y: swirl, z: enabled, w: polarity
} Attractor;

typedef struct {
    vector_float4 timing;   // x: dt, y: time, z: damping, w: max speed
    vector_float4 gravity;  // xyz: gravity, w: drag
    vector_float4 wind;     // xyz: wind, w: turbulence
    vector_float4 curl;     // x: scale, y: strength, z: speed, w: octaves
    vector_float4 world;    // xyz: world centre, w: world radius
    vector_float4 spawn;    // xyz: spawn origin, w: spawn radius
    vector_float4 spawnVel; // x: speed, y: jitter, z: thickness, w: respawn rate
    vector_float4 spawnExtra; // x: orbital blend, y/z/w unused
    vector_float4 misc;     // x: swirl, y: attractor strength, z: softening, w: bounce loss
    vector_float4 touch;    // xyz: touch point, w: touch strength
    vector_int4   modes;    // x: boundary, y: spawn shape, z: attractor count, w: substep
} SimUniforms;

typedef struct {
    matrix_float4x4 viewProjection;
    vector_float4 cameraPos;    // xyz: eye, w: world radius
    vector_float4 cameraRight;  // xyz: right, w: point size
    vector_float4 cameraUp;     // xyz: up, w: softness
    vector_float4 worldCenter;  // xyz: world centre, w: max speed
    vector_float4 colorA;
    vector_float4 colorB;
    vector_float4 colorC;
    vector_float4 colorD;
    vector_float4 renderParams; // x: brightness, y: size attenuation, z: saturation, w: time
    vector_float4 quad;         // x: quad size, y: jitter, z/w unused
    vector_int4   modes;        // x: colour mode, y: quad mode, z/w unused
} RenderUniforms;

typedef struct {
    vector_float4 params;     // x: fade alpha, y: exposure, z/w unused
    vector_float4 background; // rgb: linear background, a unused
} PostUniforms;

#endif /* ShaderTypes_h */
