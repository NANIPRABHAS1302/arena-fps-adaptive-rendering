# Project: Arena FPS with GPU-Aware Adaptive Rendering

## Goal
Single-arena 3D FPS in Godot 4 (GDScript, Forward+ renderer).
Final-year capstone project. Core contribution: a runtime controller that keeps frame rate near 60 FPS by dynamically adjusting 3D render resolution and quality tiers without blurring the 2D HUD.

## Target Hardware & Baseline
- Target GPU/System: NVIDIA RTX 3050, 8 GB RAM, Windows 10/11
- Baseline Target: 60 FPS (16.67 ms frame budget) at 1080p, Medium-High preset

## Gameplay Scope
- Arena: Single enclosed arena map, low/mid-poly assets, baked LightmapGI + max 2 dynamic shadow-casting lights
- Player: WASD + mouse look, jump, sprint, 2 hitscan weapons (rifle, shotgun)
- Enemies: 2-3 types (melee rusher, ranged drone), wave spawner, cap at 30 active enemies
- HUD: Health, ammo, crosshair, wave/score, live telemetry overlay (toggle F3)

## Input Architecture (unified via `input_manager.gd`)
- Keyboard + Mouse: Standard FPS bindings
- Gamepad/Joystick: Godot InputMap actions with configurable radial deadzone
- Gesture: `gesture/hand_tracker.py` (MediaPipe Tasks Vision) streams index-tip aim + pinch fire over UDP (`127.0.0.1:5055`) to `gesture_receiver.gd`

## Settings Menu (persisted to `user://settings.cfg`)
- Display Resolution: 720p / 900p / 1080p
- FPS Cap: 30 / 60 / 120 / Unlimited
- VSync: Off / Enabled / Adaptive
- Base Quality Preset: Low / Medium / High
- Adaptive Mode: `OFF` (Fixed) / `RULE_BASED` / `PID`

## Adaptive Rendering System (Core Contribution)
- `frame_monitor.gd`: Computes rolling average frame time (ms), variance, and 1% low FPS over a sliding window
- `quality_controller.gd`: Adjusts `Viewport.scaling_3d_scale` (`0.60`-`1.00`) with FSR2 upscaling, directional shadow atlas size, 3D MSAA, and particle emission scale
- Anti-flicker stabilization: Asymmetric hysteresis deadband + cooldown timer
- `telemetry.gd`: Logs timestamp, mode, FPS, frame_ms, 1%_low_fps, render_scale, shadow_size, msaa, enemy_count, and switch_count to `user://telemetry_<mode>.csv`

## Rules for the Agent
- Work strictly one milestone per commit; do not skip ahead
- Keep every GDScript file under 300 lines, strictly typed (`var x: float`), with `##` docstrings on all public methods
- Keep total scene triangle count under 150,000 triangles
- After completing each milestone, list exact editor/runtime verification steps
- Do not modify `project.godot` renderer or physics settings without explicit approval
