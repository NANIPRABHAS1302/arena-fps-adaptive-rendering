# ARENA X — MASTER ENGINEERING SPECIFICATION

## Project Identity
ARENA X is a modular 3D tactical survival and battle royale game built with Godot 4 (4.7.2 stable, Forward+ renderer, Windows PC first) and GDScript.
Core capstone research contribution: a strictly client-side GPU-aware adaptive rendering system (`OFF` / `RULE_BASED` / `PID`) that maintains frame rate near 60 FPS (`16.67 ms` frame budget) by dynamically scaling 3D resolution and quality tiers without blurring the 2D HUD or altering gameplay/physics/multiplayer fairness.

## Target Hardware & Baseline
- Target Hardware: NVIDIA RTX 3050, 8 GB RAM, Windows 10/11
- Baseline Target: 60 FPS (`16.67 ms` frame budget) at 1080p, Medium-High preset
- Graphics Ladder Presets (proposed baseline, evaluated identically across all modes):
  - **Low:** Render scale `0.65`, Low shadows, Reduced particles, Aggressive LOD, Basic water
  - **Medium:** Render scale `0.80`, Medium shadows, Normal particles, Balanced LOD, Standard water
  - **High:** Render scale `1.00`, High shadows, Full particles, Detailed LOD, Advanced water

## Final Product Vision
Create a large modular open-world multiplayer survival game supporting:
1. Switchable first-person and third-person gameplay (`V` toggle, shared aiming/weapon logic).
2. Offline single-player mode (local authority + AI bots).
3. Local Wi-Fi / Ethernet LAN multiplayer (host authority via Godot ENet over UDP; no Bluetooth in v1).
4. Internet multiplayer (dedicated authoritative server + lobby backend).
5. Maximum 10 participants per match.
6. Solo (`10x1`), Duo (`5x2`), and Squad (`2x5`) game modes via configurable `MatchRules`.
7. Characters with composed movement states, posture, equipment weight, and customization.
8. Weapons, scopes, attachments, inventory, backpacks, ammunition, and loot.
9. 6 vehicle categories across 3 physics families: ground (`car`, `SUV`, `bus`), two-wheel (`bicycle`, `motorcycle`), and `aircraft`.
10. Modular streamed open world (`2x2 km` initial Grassland map in `256-512 m` cells, single-precision coordinates initially) with buildings, roads, terrain, lakes, ponds, rivers, and bridges.
11. Weather (`CLEAR`, `RAIN`, `FOG`), day/night, and environmental simulation.
12. Swimming, oxygen, stamina, energy, health, and survival mechanics.
13. Map, minimap, compass, coordinates, and per-region `NavigationRegion3D` navigation.
14. Mission, reward, and unlockable systems.
15. GPU-aware adaptive rendering (`OFF`, `RULE_BASED`, `PID`) with deterministic CSV telemetry.

## Core Architecture & Module Boundaries
Maintain independent modules communicating through documented signals (`EventBus`) and service interfaces rather than direct private state access:
- **Core & Session Management:** `scripts/core/` (`EventBus`, `MatchRules`, `SessionCoordinator`, `GameBootstrap`)
- **Player & Character Engine:** movement, composed state machine, posture, equipment weight, stats
- **Camera & Input:** single `CharacterBody3D` with FPS/TPS camera rig, unified input routing
- **Equipment & Inventory:** weapons, attachments, backpacks, ammunition, loot
- **Weapons & Combat:** shared aiming service, hitscan/ballistics, recoil, damage
- **Vehicle Simulation:** ground, two-wheel, and flight physics families
- **World & Environment:** `MapDefinition` resources, world cell streaming, weather, lighting
- **Navigation & Map:** per-region `NavigationRegion3D`, minimap, compass
- **Survival Mechanics:** health, stamina, oxygen, energy, safe zone, hazards
- **AI & Missions:** enemies, tactical bots, wave/match spawners
- **Multiplayer & Networking:** server-authoritative ENet replication, decoupled `RoomManager`
- **UI & HUD:** sharp 2D `CanvasLayer` HUD, menus, telemetry overlay (`F3`)
- **Adaptive Rendering & Research Telemetry:** `scripts/rendering_research/` (`FrameMonitor`, `BottleneckDiagnostics`, `QualityPresets`, `QualityController`, `ResearchTelemetry`)

## Critical Architectural Rules

### Camera
- One player character with two camera configurations (FPS and TPS).
- Use shared aiming and weapon logic; switching perspective must not duplicate inventory or combat state.

### Character
- Use a composed or hierarchical state machine separating locomotion, posture, action, and interaction states.
- Implement configurable equipment weight.

### World
- Use modular `MapDefinition` resources and streamed world cells (`256-512 m`).
- Do not load an entire high-detail open world into a single monolithic scene.
- Separate interiors, terrain, environment, and navigation; keep maps reusable across game modes.

### Multiplayer
- Keep offline, LAN, and online gameplay on one shared gameplay engine (three session configurations, not three games).
- Local authority for Offline, host authority for LAN, dedicated authoritative server for Online.
- Treat client input as untrusted: validate combat, ammo, health, inventory, loot, vehicles, and match results on the authority.
- Keep room/lobby services independent from match transport/simulation.
- Do not make Bluetooth a core networking dependency.

### Vehicles
- Separate ground vehicles, two-wheel vehicles, and aircraft physics; use configurable vehicle resources.
- Build one working car before expanding to the remaining categories.

### Adaptive Rendering (Protected Research Boundary)
- Preserve `OFF`, `RULE_BASED`, and `PID` modes in `scripts/rendering_research/`.
- Adaptive rendering changes remain strictly client-side and isolated from gameplay, physics, and network authority.
- Never alter weapon damage, movement speed, physics simulation, vehicle handling, loot, or match outcomes based on graphics settings.
- Report GPU time only when backed by a reliable GPU timing measurement; otherwise label metrics as total frame time or rendering diagnostics.
- Maintain deterministic CSV telemetry (`user://telemetry_<mode>_<benchmark_id>.csv`) and separate Graphics, Gameplay, and Network benchmarks.

## Engineering Rules (Strict)
1. Inspect existing project functionality before modifications; never destroy working scenes or scripts unnecessarily.
2. Use strictly typed GDScript (`var x: float`, typed parameters, typed return values).
3. Keep every GDScript file under 300 lines; split large responsibilities cleanly.
4. Add `##` docstrings on all public methods and classes.
5. Use Godot `Resource` classes for configurable game data.
6. Use signals (`EventBus` / typed local signals) for loosely coupled communication; avoid circular dependencies.
7. Keep total active scene geometry under 150,000 triangles and dynamic shadow-casting lights at `<= 2` total.
8. Keep gameplay, networking, and `scripts/rendering_research/` responsibilities strictly separated.
9. Maintain `docs/asset_licenses/asset_manifest.csv` for all third-party assets.
10. Do NOT modify `project.godot` renderer or physics settings without explicit approval.
11. Work strictly one milestone (or explicitly requested milestone gate) per commit; do NOT build future milestones before the current milestone passes verification.
12. After every milestone, list exact Godot 4 editor and runtime verification steps before committing.

## Development Sequence (M0–M12 Milestone Gates)
- **M0:** Existing project audit, asset/script inventory, and baseline preservation.
- **M1:** Core architecture (`EventBus`, `MatchRules`, `SessionCoordinator`, `GameBootstrap`) and `scripts/rendering_research/` skeleton.
- **M2:** Advanced character engine (FPS/TPS camera switching, composed movement/posture state machine).
- **M3:** Equipment and inventory (2 primaries, pistol, knife, backpack, weight, loot pickups).
- **M4:** Combat system (recoil, scopes, attachments, ADS, ammo, unified damage).
- **M5:** Open-world foundation (WorldStreamer, cells, Map 01 Grassland, buildings, roads, lake, minimap, compass).
- **M6:** Survival engine (health, stamina, energy, swimming, oxygen, diving, environmental hazards).
- **M7:** Vehicle framework (car first, then shared seat/fuel/damage framework).
- **M8:** AI bots and complete offline survival-battle match (up to 10 slots, safe zone, team rules, match results).
- **M9:** LAN multiplayer (host/join over Wi-Fi/Ethernet, ENet replication, authority validation).
- **M10:** Internet multiplayer (dedicated server, lobby room-code lookup, reconnection, match results).
- **M11:** Additional content (all 6 vehicle categories, remaining biomes, missions, unlockables).
- **M12:** Adaptive rendering evaluation (`OFF` vs. `RULE_BASED` vs. `PID`), profiling, stress tests, and final research report.
