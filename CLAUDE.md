# Watchball — CLAUDE.md

Physics-driven 1v1 mobile duel (iOS + Android), built in Godot 4. Full design/rules: `DESIGN.md`.
Build plan/phases: `ROADMAP.md`. Keep this file itself lean — it's loaded every session; details belong
in those two docs instead.

## Non-negotiable architecture rule

**The simulation is custom and deterministic. Do NOT use Godot's built-in physics engine
(RigidBody/CharacterBody/CollisionShape physics) for the ball or bars.** Ball and bar motion,
wall bounces, and bar collision live in `src/sim/` as plain GDScript classes with no `Node`
dependency — pure `(state, inputs) -> next_state`. This is required for two things: reliable
swept collision (no ball tunneling through a fast-swinging bar) and rollback netcode later
(Phase 3 of ROADMAP.md). Breaking determinism here breaks online play down the line.

Godot's job is rendering (interpolating between sim states), input capture, audio, and export —
not simulating the ball/bars.

## Folder structure

```
res://
├── src/
│   ├── sim/            # deterministic sim core — ball, bar/pivot, collision, walls, goals. No Node deps.
│   ├── input/           # input sources feeding the sim: touch, ai, network (phase 3) — same shape
│   ├── match/            # match flow: scoring, serve/reset, win condition
│   ├── ai/               # AI opponent controller (obeys same angular-speed rules as touch input)
│   ├── render/          # sim-state -> scene interpolation/presentation glue
│   └── autoload/        # singletons (GameManager, EventBus)
├── scenes/
│   ├── main/
│   ├── match/            # arena scene: ball, bars, goals, walls
│   ├── menu/
│   └── ui/
├── assets/
│   ├── sprites/
│   ├── audio/
│   └── fonts/
└── addons/              # third-party plugins (e.g. netfox for rollback, phase 3)
```

Organize by feature, not by asset type — a feature's scripts/scenes/assets stay grouped, not
scattered into type-based buckets. Shared resources used by multiple features get their own
sibling folder by data type.

## Conventions

- File/folder names: `snake_case`. Class name `Weapon` → file `weapon.gd`.
- Private functions/variables: leading underscore (`_do_thing`).
- Fixed timestep for the sim; render layer interpolates — never mutate sim state from render code.
- Follow the official GDScript style guide for anything not covered here.

## Running / testing

- Installed via winget (`GodotEngine.GodotEngine`, standard/GDScript build, v4.7.2). The `godot`
  command-line alias was registered by the installer — open a **new** shell for it to be on PATH.
- Open project in editor: `godot --path .` (or open `project.godot` directly).
- Run from CLI: `godot --path . <scene_path>`.
- Headless validate/import only (no window): `godot --headless --editor --quit --path .`.
- If `godot` isn't found yet, the exe is at:
  `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe`
