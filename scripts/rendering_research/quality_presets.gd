class_name QualityPresets
extends RefCounted
## Standardized client-side graphics quality ladder (LOW, MEDIUM, HIGH) shared across
## OFF, RULE_BASED, and PID adaptive rendering experiments.

enum Tier { LOW, MEDIUM, HIGH }

const MIN_RENDER_SCALE: float = 0.60
const MAX_RENDER_SCALE: float = 1.00


## Returns the standardized graphics settings dictionary for the requested quality `Tier`.
static func get_preset(tier: Tier) -> Dictionary:
	if tier == Tier.LOW:
		return {
			"tier_name": "LOW",
			"render_scale": 0.65,
			"shadow_atlas_size": 1024,
			"msaa_3d": Viewport.MSAA_DISABLED,
			"particle_ratio": 0.5,
			"lod_bias": 1.5,
		}
	if tier == Tier.MEDIUM:
		return {
			"tier_name": "MEDIUM",
			"render_scale": 0.80,
			"shadow_atlas_size": 2048,
			"msaa_3d": Viewport.MSAA_2X,
			"particle_ratio": 0.75,
			"lod_bias": 1.0,
		}
	return {
		"tier_name": "HIGH",
		"render_scale": 1.00,
		"shadow_atlas_size": 4096,
		"msaa_3d": Viewport.MSAA_4X,
		"particle_ratio": 1.0,
		"lod_bias": 0.75,
	}


## Returns the uppercase label (`LOW`, `MEDIUM`, or `HIGH`) for a quality `Tier`.
static func get_tier_name(tier: Tier) -> String:
	if tier == Tier.LOW:
		return "LOW"
	if tier == Tier.MEDIUM:
		return "MEDIUM"
	return "HIGH"


## Parses a tier label (`LOW`, `MEDIUM`, `HIGH`) into its corresponding `Tier` enum value.
static func get_tier_from_name(tier_name: String) -> Tier:
	var normalized: String = tier_name.strip_edges().to_upper()
	if normalized == "LOW":
		return Tier.LOW
	if normalized == "HIGH":
		return Tier.HIGH
	return Tier.MEDIUM


## Clamps a 3D render resolution scale into the safe adaptive bounds (`0.60`..`1.00`).
static func clamp_render_scale(scale: float) -> float:
	return clampf(scale, MIN_RENDER_SCALE, MAX_RENDER_SCALE)
