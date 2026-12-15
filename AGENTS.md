# Agent rules for TANKI

TANKI is Piotr Michałowski's original 3D tank game, a homage to the NES/Pegasus game Tank 1990 (Battle City). It is not a port or a copy.

Read `docs/PLAN.md` and `docs/DESIGN.md` before changing the project. The plan is the scope boundary.

## Stage discipline

Work happens in approved stages only. Stage 0, stage 1 (the playable test arena) and stage 2 (the block catalog) are on `main`. Do not start stage 3 or later until the owner explicitly approves that stage. Do not restore the stage-0 placeholder label.

Stage 0 and stage 1 were committed on `main` so GitHub Pages and the rolling Windows prerelease update in the same delivery. Do not open the next stage on your own.

If a task mixes the current stage with a later one, do the current stage only and say what you left out.

Do not add gameplay while fixing tooling: no driving, shooting, blocks, enemies, netcode, menus, or audio before the stage that owns them.

## Original assets only

Never copy Namco, Tank 1990, or Battle City sprites, level layouts, names, or sounds. Do not trace the NES eagle, the NES tank, or the original map set.

The images in `docs/reference/` are the owner's look references for original voxel art. They are not runtime assets. Do not drop them into `assets/` and do not import them as textures of the game.

Player-facing proper names invented for TANKI stay original. "Battle City" and "Tank 1990" may appear only in the homage disclaimer.

## Quality bar

- Godot 4.7.x, GDScript. The engine pin is `.godot-version` (currently `4.7.2-stable`). Do not bump it without updating CI, export templates, and this file's expectations.
- Desktop and mobile renderer: `forward_plus`. Web renderer: `gl_compatibility`. Godot 4.7 cannot run Forward+ on the web.
- 3D physics engine: `Jolt Physics` explicitly. Do not leave `DEFAULT`.
- Handheld orientation stays sensor landscape (`4`).
- Web export preset keeps `variant/thread_support=false`. A threaded build needs COOP/COEP headers. GitHub Pages cannot send them, and iOS Safari is a target for the web build.
- Match the existing project style. Small, focused changes. No unused scaffolding "for later" beyond the folders already reserved in the plan.
- Player-facing text is Polish. Code, commit messages, and this file are English.
- Commit `*.uid` files Godot generates. Never commit `.godot/`, `build/` output, or export credentials.

## Headless build and test

`godot` must be the editor binary that matches `.godot-version`, not an export template. Install export templates into `4.7.2.stable` before exporting.

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/smoke.gd
godot --headless --path . --script res://tests/stage1.gd
godot --headless --path . --script res://tests/bush_drive.gd
godot --headless --path . --script res://tests/voxel_walls.gd
godot --headless --path . --script res://tests/voxel_rendering.gd
mkdir -p build/windows build/web
godot --headless --path . --export-release "Windows Desktop" build/windows/TANKI.exe
godot --headless --path . --export-release "Web" build/web/index.html
```

`tests/smoke.gd` prints `SMOKE_OK` and exits 0, or writes `SMOKE FAIL` lines and exits 1. `tests/stage1.gd` prints `STAGE1_OK`. Run both after import. A change that breaks import, the arena, Jolt, Forward+, the landscape lock, the single-threaded web preset, or the deterministic rubble rules is not done.
`tests/voxel_walls.gd` prints `VOXEL_WALLS_OK` and checks chipped shell craters and local chunk rebuilds.
`tests/voxel_rendering.gd` prints `VOXEL_RENDERING_OK` and checks shared-face culling plus chunky settled-rubble geometry. CI runs both voxel suites.

For fixed-view performance comparisons, `tools/perf_benchmark.gd` warms the arena and reports average/p95 frame time, FPS, draw calls, primitives, objects, and memory. Run it with the pinned editor and the same renderer/display before comparing results; it is a manual benchmark, not a CI test.

CI (`.github/workflows/ci.yml`) runs that sequence on every push and pull request, uploads the Windows zip and the web folder, and on `main` publishes Pages plus the rolling `latest` prerelease. Do not enable web threads to "fix" a browser check.

## Glossary

- **kafelek** — one tile of the base grid. A basic block is 3×3×3 kafelki.
- **blok** — a map piece made of one or more kafelki (the 3×3×3 brick and the other shapes in the catalog).
- **gruz** — tiles that have broken off a block, flown, and then stayed in the map.
- **etap** — an approved stage in `docs/PLAN.md`.
