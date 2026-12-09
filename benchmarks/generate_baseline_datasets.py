#!/usr/bin/env python3
"""Generates deterministic reference calibration CSV datasets in `benchmarks/raw_csv/`
matching the exact 19-column `ResearchTelemetry` schema for RTX 3050 1080p testing.
Running live benchmarks via F7 / Settings Menu in Godot overwrites these files with
live hardware measurements.
"""

from __future__ import annotations

import csv
import math
import random
from pathlib import Path

RAW_DIR = Path(__file__).resolve().parent / "raw_csv"
HEADER = [
    "timestamp_ms", "scenario_id", "mode", "map_id", "env_preset",
    "fps", "frame_ms", "gpu_ms", "cpu_ms", "bottleneck",
    "p95_ms", "p99_ms", "low_1pct_fps", "render_scale",
    "shadow_size", "msaa", "particle_ratio", "active_entities", "switch_count",
]

SCENARIOS = [
    ("CLASSIC_FOG_WAVES", "map_06_classic_arena", "FOG", 20.6, 5.2, 26),
    ("GRASSLAND_RAIN_10SLOT", "map_01_grassland", "RAIN", 19.2, 6.4, 10),
    ("FOREST_RAIN_SWEEP", "map_04_forest", "RAIN", 21.8, 6.8, 10),
]


def simulate_run(scenario_id: str, map_id: str, env_preset: str, base_gpu: float, base_cpu: float, entities: int, mode: str) -> None:
    rng = random.Random(hash((scenario_id, mode)) & 0xFFFFFFFF)
    scale = 1.0
    shadow = 4096
    msaa = 1
    p_ratio = 1.0
    switches = 0
    cooldown = 0.0
    integral = 0.0
    prev_err = 0.0
    target_ms = 16.67
    frame_history: list[float] = []

    out_path = RAW_DIR / f"telemetry_{scenario_id.lower()}_{mode.lower()}.csv"
    with out_path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(HEADER)
        for i in range(250):  # 25.0 s at 10 Hz
            t = i * 0.1
            burst = 2.6 * max(0.0, math.sin(t * 0.55)) + rng.gauss(0.0, 0.35)
            gpu_ms = (base_gpu + burst) * (0.35 + 0.65 * (scale ** 1.45))
            if shadow == 2048:
                gpu_ms *= 0.94
            elif shadow == 1024:
                gpu_ms *= 0.88
            if msaa == 0:
                gpu_ms *= 0.93
            cpu_ms = base_cpu + rng.gauss(0.0, 0.25)
            frame_ms = max(gpu_ms + 1.4, cpu_ms + 2.0)
            fps = 1000.0 / frame_ms
            frame_history.append(frame_ms)

            ordered = sorted(frame_history)
            p95 = ordered[min(len(ordered) - 1, math.ceil(0.95 * len(ordered)) - 1)]
            p99 = ordered[min(len(ordered) - 1, math.ceil(0.99 * len(ordered)) - 1)]
            low_1pct = 1000.0 / p99
            bneck = "GPU_BOUND" if gpu_ms >= cpu_ms * 1.25 else ("CPU_BOUND" if cpu_ms >= gpu_ms * 1.25 else "BALANCED")

            writer.writerow([
                int(t * 1000), scenario_id, mode, map_id, env_preset,
                f"{fps:.2f}", f"{frame_ms:.3f}", f"{gpu_ms:.3f}", f"{cpu_ms:.3f}", bneck,
                f"{p95:.3f}", f"{p99:.3f}", f"{low_1pct:.2f}", f"{scale:.3f}",
                shadow, msaa, f"{p_ratio:.2f}", entities, switches,
            ])

            # Controller step
            avg_recent = sum(frame_history[-15:]) / len(frame_history[-15:])
            if mode == "RULE_BASED":
                cooldown = max(0.0, cooldown - 0.1)
                if cooldown <= 0.0:
                    if avg_recent > 17.5 and scale > 0.66:
                        scale = 0.80 if scale > 0.90 else 0.65
                        shadow = 2048 if scale == 0.80 else 1024
                        msaa = 0
                        p_ratio = 0.75 if scale == 0.80 else 0.50
                        switches += 1
                        cooldown = 2.0
                    elif avg_recent < 13.5 and scale < 0.99:
                        scale = 1.00 if scale >= 0.80 else 0.80
                        shadow = 4096 if scale == 1.00 else 2048
                        msaa = 1 if scale == 1.00 else 0
                        p_ratio = 1.00 if scale == 1.00 else 0.75
                        switches += 1
                        cooldown = 2.0
            elif mode == "PID" and i % 3 == 0:
                err = target_ms - avg_recent
                integral = max(-35.0, min(35.0, integral + err * 0.25))
                deriv = (err - prev_err) / 0.25
                prev_err = err
                ctrl = 0.016 * err + 0.0045 * integral + 0.003 * deriv
                raw_next = max(0.60, min(1.00, scale + max(-0.08, min(0.05, ctrl))))
                quant = round(raw_next / 0.02) * 0.02
                if abs(quant - scale) >= 0.02:
                    scale = quant
                    shadow = 4096 if scale >= 0.90 else (2048 if scale >= 0.74 else 1024)
                    msaa = 1 if scale >= 0.92 else 0
                    p_ratio = 1.0 if scale >= 0.88 else (0.75 if scale >= 0.72 else 0.50)
                    switches += 1


def main() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    for sc, mid, env, gpu, cpu, ents in SCENARIOS:
        for mode in ("OFF", "RULE_BASED", "PID"):
            simulate_run(sc, mid, env, gpu, cpu, ents, mode)
    print(f"Generated 9 baseline calibration CSVs in {RAW_DIR}")


if __name__ == "__main__":
    main()
