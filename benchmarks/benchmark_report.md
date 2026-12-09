# ARENA X — M12 GPU-Aware Adaptive Rendering Evaluation Report

Compares fixed-resolution baseline (`OFF`), hysteresis preset ladder (`RULE_BASED`), and GPU-aware continuous FSR2 control (`PID`) against the 60 FPS (`16.67 ms`) target frame budget.

## Scenario: `CLASSIC_FOG_WAVES` (map_06_classic_arena · `FOG`)

| Mode | Avg FPS | 1% Low FPS | Avg ms | P95 ms | P99 ms | GPU ms | CPU ms | <=16.67ms | Avg Scale | Switches | Bottleneck |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| **OFF** | 43.8 | 40.0 | 22.88 | 24.63 | 25.02 | 21.48 | 5.22 | 0.0% | 1.00 | 0 | GPU_BOUND |
| **RULE_BASED** | 63.7 | 55.0 | 15.81 | 17.70 | 18.18 | 14.41 | 5.20 | 78.0% | 0.76 | 5 | GPU_BOUND |
| **PID** | 60.7 | 48.6 | 16.51 | 17.98 | 20.56 | 15.11 | 5.19 | 66.0% | 0.79 | 20 | GPU_BOUND |

- **RULE_BASED vs OFF:** `+45.5%` Avg FPS, `+37.6%` 1% Low FPS, `+27.3%` P99 latency reduction (avg scale `0.76`, switches `5`).
- **PID vs OFF:** `+38.7%` Avg FPS, `+21.7%` 1% Low FPS, `+17.8%` P99 latency reduction (avg scale `0.79`, switches `20`).

## Scenario: `FOREST_RAIN_SWEEP` (map_04_forest · `RAIN`)

| Mode | Avg FPS | 1% Low FPS | Avg ms | P95 ms | P99 ms | GPU ms | CPU ms | <=16.67ms | Avg Scale | Switches | Bottleneck |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| **OFF** | 41.6 | 37.9 | 24.06 | 25.83 | 26.38 | 22.66 | 6.81 | 0.0% | 1.00 | 0 | GPU_BOUND |
| **RULE_BASED** | 68.7 | 53.4 | 14.66 | 17.92 | 18.73 | 13.26 | 6.78 | 91.6% | 0.66 | 2 | GPU_BOUND |
| **PID** | 60.7 | 44.9 | 16.54 | 17.92 | 22.27 | 15.14 | 6.77 | 55.6% | 0.75 | 22 | GPU_BOUND |

- **RULE_BASED vs OFF:** `+64.9%` Avg FPS, `+40.9%` 1% Low FPS, `+29.0%` P99 latency reduction (avg scale `0.66`, switches `2`).
- **PID vs OFF:** `+45.9%` Avg FPS, `+18.5%` 1% Low FPS, `+15.6%` P99 latency reduction (avg scale `0.75`, switches `22`).

## Scenario: `GRASSLAND_RAIN_10SLOT` (map_01_grassland · `RAIN`)

| Mode | Avg FPS | 1% Low FPS | Avg ms | P95 ms | P99 ms | GPU ms | CPU ms | <=16.67ms | Avg Scale | Switches | Bottleneck |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| **OFF** | 46.6 | 42.1 | 21.50 | 23.31 | 23.77 | 20.10 | 6.41 | 0.0% | 1.00 | 0 | GPU_BOUND |
| **RULE_BASED** | 63.4 | 57.3 | 15.81 | 17.13 | 17.46 | 14.41 | 6.41 | 80.8% | 0.80 | 1 | GPU_BOUND |
| **PID** | 60.5 | 50.8 | 16.62 | 18.20 | 19.69 | 15.22 | 6.40 | 52.0% | 0.84 | 27 | GPU_BOUND |

- **RULE_BASED vs OFF:** `+36.0%` Avg FPS, `+36.1%` 1% Low FPS, `+26.5%` P99 latency reduction (avg scale `0.80`, switches `1`).
- **PID vs OFF:** `+29.7%` Avg FPS, `+20.7%` 1% Low FPS, `+17.2%` P99 latency reduction (avg scale `0.84`, switches `27`).

## Generated Comparison Plots
- `benchmarks/plots/classic_fog_waves_comparison.png`
- `benchmarks/plots/forest_rain_sweep_comparison.png`
- `benchmarks/plots/grassland_rain_10slot_comparison.png`

## Starter Armoury Balance Comparison (100 HP Reference)

| Weapon | Category | Damage | Fire Int (s) | Mag | Theoretical DPS | Shots to KO | Est. TTK (s) | Weight (kg) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Assault Rifle | RIFLE | 24 | 0.10 | 30 | 240.0 | 5 | 0.40 | 3.40 |
| Battle Rifle | BATTLE_RIFLE | 32 | 0.18 | 20 | 177.8 | 4 | 0.54 | 4.10 |
| Compact SMG | SMG | 14 | 0.07 | 32 | 200.0 | 8 | 0.49 | 2.30 |
| Pump Shotgun | SHOTGUN | 42 | 0.83 | 8 | 50.6 | 3 | 1.66 | 3.80 |
| Marksman Rifle | MARKSMAN | 38 | 0.28 | 15 | 135.7 | 3 | 0.56 | 4.30 |
| Precision Sniper | SNIPER | 75 | 1.25 | 5 | 60.0 | 2 | 1.25 | 5.40 |
| Tactical Pistol | PISTOL | 20 | 0.22 | 12 | 90.9 | 5 | 0.88 | 1.10 |
| Classic Revolver | REVOLVER | 30 | 0.42 | 6 | 71.4 | 4 | 1.26 | 1.35 |
| Arc Launcher | LAUNCHER | 65 | 1.85 | 2 | 35.1 | 2 | 1.85 | 6.20 |
| Plasma Carbine | ENERGY | 28 | 0.14 | 24 | 200.0 | 4 | 0.42 | 3.20 |
| Combat Knife | MELEE_KNIFE | 24 | 0.36 | 0 | 66.7 | 5 | 1.44 | 0.40 |
| Field Machete | MELEE_MACHETE | 28 | 0.48 | 0 | 58.3 | 4 | 1.44 | 0.90 |
| Baseball Bat | MELEE_BAT | 18 | 0.52 | 0 | 34.6 | 6 | 2.60 | 1.20 |
| Cast Iron Pan | MELEE_PAN | 16 | 0.55 | 0 | 29.1 | 7 | 3.30 | 1.50 |
| Survival Axe | MELEE_AXE | 30 | 0.62 | 0 | 48.4 | 4 | 1.86 | 1.80 |
| Tactical Katana | MELEE_SWORD | 35 | 0.56 | 0 | 62.5 | 3 | 1.12 | 1.40 |
