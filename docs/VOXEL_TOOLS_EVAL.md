# Voxel Tools evaluation for TANKI

**Verdict: do not migrate TANKI 0.4.1 to Zylann's Voxel Tools GDExtension.** The current release is compatible with Godot 4.7.2 and has native Windows and Android binaries, but its published GDExtension archive has no Web/WASM binary. Web is a required target: this project uses the single-threaded Godot Web template on GitHub Pages and Safari without cross-origin isolation headers. A native-only extension would make that build unavailable.

## Checks performed

- Inspected the current `v1.7x` GDExtension release archive and its `voxel.gdextension` platform table. The table includes Windows x86_64 and Android arm64/x86_64 release libraries, and has no `web` entry or WebAssembly library. It includes a Linux x86_64 library too. The repository release page describes the 4.7.2 module build separately; that is a custom engine build, not a drop-in GDExtension for this project's pinned official editor/templates.
- Unpacked the GDExtension into `/tmp/voxel-extension-check` and ran the Godot 4.7.2 editor headless against a scratch project. Extension scanning/import completed without an error. This validates loading on the Linux host, not game behavior or the unavailable Web target.
- The extension archive is MIT licensed (copyright Marc Gilleron, 2016–2024); preserve its license if adopted in a future compatible project.
- Considered the official Godot Voxel Tools module/custom engine build. The release page supplies a custom 4.7.2 editor and Windows/Linux/macOS templates, but the project's official, pinned export templates would need replacement and the release list does not provide Android and Web templates together. This does not solve Web deployment.

## Fit to TANKI

Voxel Tools is aimed at editable volumetric terrain and provides chunked polygon meshes, collision integration, and voxel storage. It could take over chunk meshing and collision generation in principle. `WorldMap` would still need to own the game's deterministic block/material rules, shot crater planning, rubble reservations, and persisted settled-map state, likely through a custom generator/tool adapter. `arena.gd` would still own hit handling and the capped Jolt debris flight. That is a substantial integration, not a replacement of the game rules. The GDExtension release also labels itself as lightly tested in the upstream release notes.

Other ready-made routes (Godot's own GridMap/MeshLibrary, MultiMesh, or the voxel modules built into custom Godot binaries) do not remove the platform gap while preserving editable damage and chunk collision. GridMap is useful for placed blocks but does not solve this runtime terrain/destruction workflow. The focused fix is therefore to keep the portable GDScript data model and repair its meshing and rubble representation.

## Sources

- [Voxel Tools repository and feature overview](https://github.com/Zylann/godot_voxel)
- [Voxel Tools releases and GDExtension platform/reliability notes](https://github.com/Zylann/godot_voxel/releases)
- [Voxel Tools MIT license](https://github.com/Zylann/godot_voxel/blob/master/LICENSE.md)
- [Godot documentation: GDExtension](https://docs.godotengine.org/en/stable/tutorials/scripting/gdextension/what_is_gdextension.html)
