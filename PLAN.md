# Particle Lab — plan and runtime budget

Target: iPhone 17 Pro Max, iOS 27.0.1, 120 Hz ProMotion, Metal 4-capable GPU
(A19 Pro). Everything below assumes the app is installed as a Release build
(`-Ounchecked`, `MTL_FAST_MATH`), unsigned IPA from the Actions artifact.

## 1. Pipeline

```
SwiftUI store ──► Renderer.draw (main thread, display link)
                     │
                     ├── CB1 "sim"        compute: reset (optional) + N substeps
                     ├── CB2 "accumulate" render: fade quad + particles ──► rgba16Float target
                     └── CB3 "composite"  render: tonemap ──► bgra8Unorm_sRGB drawable
```

Three command buffers, not one, on purpose: a command buffer is the smallest
unit with GPU timestamps (`gpuStartTime`/`gpuEndTime`), so splitting gives real
per-stage numbers for the performance hub instead of guesses. The cost is two
extra `commit()` calls (~40-60 us) out of an 8.3 ms budget.

## 2. Data layout

`Particle` is 32 bytes: `position: float4` + `velocity: float4`, in two separate
buffers so the render pass reads only positions (no 50% waste on the vertex
stage). 1M particles = 32 MB. 8M = 256 MB. Buffer grows by doubling on demand.

Colour is derived in the vertex shader from speed, radius, heading or a fixed
palette stop, so no per-particle colour bytes and no uploads per frame.

## 3. Per-frame cost model at 120 Hz (8.33 ms)

| Stage | 1M particles | 4M particles |
|---|---|---|
| Sim (1 substep, no curl) | ~0.5 ms | ~2 ms |
| Sim (curl, 2 octaves) | ~1.6 ms | ~6 ms |
| Accumulate (points, 1 px) | ~0.35 ms | ~1.3 ms |
| Composite (fullscreen) | ~0.1 ms | ~0.1 ms |

Numbers are estimates from ALU/bandwidth counts, not measurements — the hub is
what tells you the truth on your unit. The knobs that move them: `substeps`,
`curlOctaves`, `curlStrength` (0 skips the noise entirely), point vs sprite
(sprite path is 6x the vertex work), and render scale.

## 4. Performance hub

- FPS from real inter-frame intervals, 45-frame rolling mean.
- 1% low from the worst frame in the last 90.
- CPU submit time measured around encoding.
- GPU stage times from command-buffer timestamps, so sim / accumulate /
  composite are separately attributable.
- Thermal state, resident GPU allocation, steps per second.
- Adaptive quality: shrinks live count 7% when FPS drops under 93% of target,
  grows back toward the requested count when there is headroom. Requested count
  stays user-controlled; only the live count moves.
- Benchmark: ramps 0.25M -> 8M in 250k steps, one second per step, and locks in
  the largest count that held 90% of the target frame rate.

## 5. What is deliberately not here

- No EDR/HDR drawable (SDR tonemap only). Add later with
  `wantsExtendedDynamicRangeContent` if you want specular highlights to blow
  past 1.0 in real nits.
- No offscreen MSAA. Points and soft sprites do not need it; the accumulation
  target is already supersampled when render scale is 1.0.
- No CPU fallback if Metal is missing. Every device that runs iOS 18 has Metal.

## 6. Tuning order for a new look

1. Pick a spawn volume and an attractor, or leave attractors off and use curl.
2. Set damping and drag, then max speed. Those three decide the texture.
3. Set the colour source last: radius for orbital systems, speed for anything
   explosive, heading for smoke and fire.
4. Persistence above 0.9 turns the frame into a long-exposure photo. Below 0.7
   it looks like clean vector particles.

## 7. Next steps worth doing

- EDR drawable plus a real bloom chain (two downsample passes and a separable
  blur) for dense cores.
- Per-particle `seed` buffer if you want per-particle lifetime or size classes.
- `.metal` shader hot reload in Debug via `MTLLibrary` from source.
- An MTLBinaryArchive to cut first-launch pipeline compilation.
