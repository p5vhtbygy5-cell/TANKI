# TANKI 0.4.1 performance check

## Method

Manual fixed-view benchmark using `tools/perf_benchmark.gd` (300 measured frames after 120 warm-up frames) with Godot 4.7.2, `DISPLAY=:1`, `--rendering-driver opengl3`, 1280×720. The display used Mesa llvmpipe software rendering, so absolute FPS is specific to this software renderer. Both runs instantiate the same `scenes/main.tscn` arena, which establishes the same third-person camera and full map view. The baseline was run on the unchanged 0.4.0 working tree before any project edits; the after run used 0.4.1.

Frame times are process-frame wall time sampled between `process_frame` yields. P95 is the nearest-rank 95th percentile. Draws, primitives, objects, and memory are sampled after warm-up. Godot reports primitives as triangles. Memory fields are Godot's static memory usage and peak; they are not total GPU memory.

## Results

| Metric | 0.4.0 baseline | 0.4.1 | Change |
| --- | ---: | ---: | ---: |
| Average frame time | 361.151 ms | 85.636 ms | 4.2× lower |
| P95 frame time | 394.950 ms | 97.391 ms | 4.1× lower |
| Average FPS | 2.77 | 11.68 | 4.2× higher |
| Draw calls / frame | 150 | 150 | unchanged |
| Visible primitives / frame | 653,726 triangles | 87,266 triangles | 86.7% fewer |
| Scene objects / frame | 162 | 162 | unchanged |
| Static memory | 119,243,615 B | 83,505,569 B | 30.0% lower |
| Peak static memory | 138,660,035 B | 84,890,809 B | 38.8% lower |

## Profile and cause

The baseline renderer submitted about 654k triangles for only 150 draw calls. Inspection of the baseline mesher showed that it emitted internal faces between touching solid tiles and rebuilt every registered material pass even when that material was absent from a chunk. This is the primary measured rendering cost: 0.4.1 lowers visible triangles by 86.7% while leaving draw calls constant, and average frame time falls by about 75% on the same renderer.

The 0.4.1 startup profile recorded 147 chunk rebuilds and 193,996 generated mesh vertices. Initial arena setup took 9,390.2 ms; volume sampling plus mesh construction across those rebuilds accounted for 9,064.5 ms, while all collision cooking accounted for 52.9 ms. This points to mesh generation and visible geometry as the expensive path, not per-voxel scene nodes, draw-call count, or collision cooking. Per-voxel nodes/draws are not used by the static arena; only the capped flying debris uses temporary body nodes.

The static mesh now skips absent material passes, and full neighboring solids share no rendered face. Chunk rebuilds remain local. Settled rubble adds actual cube faces but keeps them in the chunk mesh/collider. The manual benchmark's software-rendered result is still below a 60 FPS target; test on the owner's Web/iPhone and Windows hardware before setting a platform-specific target.
