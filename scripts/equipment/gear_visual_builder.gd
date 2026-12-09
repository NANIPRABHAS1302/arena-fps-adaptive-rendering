class_name GearVisualBuilder
extends RefCounted
## Builds clean low-poly (<300 tris each) multi-part 3D PBR Node3D assemblies
## for tiered Vests, Helmets, Throwables, and Recovery Consumables, with optional
## `.glb` override support under `res://assets/gear/<item_id>.glb`.

const GLB_DIR: String = "res://assets/gear/"


## Returns true if `item_id` has a dedicated 3D mesh assembly or `.glb` override.
static func has_custom_visual(item_id: String) -> bool:
	if ResourceLoader.exists("%s%s.glb" % [GLB_DIR, item_id]):
		return true
	return item_id in [
		"vest_lv1", "vest_lv2", "vest_lv3", "vest_tactical",
		"helmet_lv1", "helmet_lv2", "helmet_lv3",
		"grenade_frag", "grenade_smoke", "grenade_flash", "grenade_molotov",
		"first_aid", "medkit", "energy_drink", "cool_drink",
	]


## Builds a 3D visual `Node3D` for `item_id` (loads `.glb` override if present).
static func build_visual(item_id: String) -> Node3D:
	var glb_path: String = "%s%s.glb" % [GLB_DIR, item_id]
	if ResourceLoader.exists(glb_path):
		var packed: PackedScene = ResourceLoader.load(glb_path) as PackedScene
		if packed != null:
			var inst: Node3D = packed.instantiate() as Node3D
			if inst != null:
				return inst
	match item_id:
		"vest_lv1":
			return build_vest(1)
		"vest_lv2", "vest_tactical":
			return build_vest(2)
		"vest_lv3":
			return build_vest(3)
		"helmet_lv1":
			return build_helmet(1)
		"helmet_lv2":
			return build_helmet(2)
		"helmet_lv3":
			return build_helmet(3)
		"grenade_frag":
			return _build_frag()
		"grenade_smoke":
			return _build_smoke()
		"grenade_flash":
			return _build_flashbang()
		"grenade_molotov":
			return _build_molotov()
		"first_aid":
			return _build_first_aid()
		"medkit":
			return _build_medikit()
		"energy_drink":
			return _build_energy_drink()
		"cool_drink":
			return _build_cool_drink()
		_:
			return null


## Builds a custom 3D Ballistic Vest assembly for tier `level` (`1`, `2`, or `3`).
static func build_vest(level: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "VestMeshLv%d" % level
	if level == 1:
		var slate: StandardMaterial3D = _mat(Color(0.36, 0.39, 0.44), 0.55, 0.25)
		var strap: StandardMaterial3D = _mat(Color(0.16, 0.17, 0.2), 0.72, 0.1)
		_box(root, Vector3(0.56, 0.46, 0.36), Vector3(0.0, 0.02, 0.0), slate)
		_box(root, Vector3(0.1, 0.22, 0.38), Vector3(-0.18, 0.24, 0.0), strap)
		_box(root, Vector3(0.1, 0.22, 0.38), Vector3(0.18, 0.24, 0.0), strap)
	elif level == 2:
		var olive: StandardMaterial3D = _mat(Color(0.24, 0.31, 0.22), 0.6, 0.2)
		var gunmetal: StandardMaterial3D = _mat(Color(0.17, 0.19, 0.23), 0.42, 0.65)
		_box(root, Vector3(0.6, 0.54, 0.38), Vector3(0.0, 0.02, 0.0), olive)
		_box(root, Vector3(0.46, 0.32, 0.42), Vector3(0.0, 0.06, 0.0), gunmetal)
		_box(root, Vector3(0.16, 0.18, 0.3), Vector3(-0.36, 0.24, 0.0), gunmetal)
		_box(root, Vector3(0.16, 0.18, 0.3), Vector3(0.36, 0.24, 0.0), gunmetal)
	else:
		var titan: StandardMaterial3D = _mat(Color(0.16, 0.17, 0.21), 0.36, 0.78)
		var crimson: StandardMaterial3D = _mat(Color(0.72, 0.14, 0.16), 0.42, 0.45)
		var gold: StandardMaterial3D = _mat(Color(0.88, 0.68, 0.22), 0.3, 0.85)
		_box(root, Vector3(0.64, 0.58, 0.42), Vector3(0.0, 0.02, 0.0), titan)
		_box(root, Vector3(0.52, 0.36, 0.46), Vector3(0.0, 0.06, 0.0), crimson)
		_box(root, Vector3(0.46, 0.08, 0.48), Vector3(0.0, 0.16, 0.0), gold)
		_box(root, Vector3(0.38, 0.14, 0.34), Vector3(0.0, 0.34, 0.04), titan)
		_box(root, Vector3(0.2, 0.24, 0.36), Vector3(-0.39, 0.24, 0.0), titan)
		_box(root, Vector3(0.2, 0.24, 0.36), Vector3(0.39, 0.24, 0.0), titan)
	return root


## Builds a custom 3D Tactical Helmet assembly for tier `level` (`1`, `2`, or `3`).
static func build_helmet(level: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "HelmetMeshLv%d" % level
	if level == 1:
		var matte: StandardMaterial3D = _mat(Color(0.32, 0.36, 0.34), 0.72, 0.15)
		_sphere(root, 0.21, 0.24, Vector3(0.0, 0.08, 0.0), matte)
		_box(root, Vector3(0.34, 0.05, 0.36), Vector3(0.0, 0.04, -0.02), matte)
	elif level == 2:
		var shell: StandardMaterial3D = _mat(Color(0.2, 0.23, 0.28), 0.45, 0.55)
		var visor: StandardMaterial3D = _mat(Color(0.18, 0.82, 0.96), 0.18, 0.7, Color(0.12, 0.65, 0.85), 0.9)
		_sphere(root, 0.22, 0.26, Vector3(0.0, 0.09, 0.0), shell)
		_box(root, Vector3(0.08, 0.18, 0.18), Vector3(-0.19, 0.01, 0.02), shell)
		_box(root, Vector3(0.08, 0.18, 0.18), Vector3(0.19, 0.01, 0.02), shell)
		_box(root, Vector3(0.32, 0.12, 0.08), Vector3(0.0, 0.02, -0.18), visor)
	else:
		var heavy: StandardMaterial3D = _mat(Color(0.15, 0.16, 0.2), 0.35, 0.8)
		var gold: StandardMaterial3D = _mat(Color(0.9, 0.7, 0.24), 0.28, 0.88)
		var crest: StandardMaterial3D = _mat(Color(0.78, 0.15, 0.16), 0.38, 0.5)
		_sphere(root, 0.24, 0.28, Vector3(0.0, 0.09, 0.0), heavy)
		_box(root, Vector3(0.36, 0.22, 0.12), Vector3(0.0, -0.01, -0.17), heavy)
		_box(root, Vector3(0.26, 0.05, 0.14), Vector3(0.0, 0.03, -0.18), gold)
		_box(root, Vector3(0.08, 0.12, 0.34), Vector3(0.0, 0.24, 0.0), crest)
	return root


static func _build_frag() -> Node3D:
	var root: Node3D = Node3D.new()
	var olive: StandardMaterial3D = _mat(Color(0.24, 0.34, 0.19), 0.58, 0.35)
	var steel: StandardMaterial3D = _mat(Color(0.42, 0.45, 0.48), 0.35, 0.78)
	_sphere(root, 0.11, 0.26, Vector3.ZERO, olive)
	_cyl(root, 0.116, 0.116, 0.05, Vector3.ZERO, steel)
	_cyl(root, 0.04, 0.045, 0.09, Vector3(0.0, 0.15, 0.0), steel)
	_box(root, Vector3(0.025, 0.16, 0.04), Vector3(0.08, 0.08, 0.0), steel)
	return root


static func _build_smoke() -> Node3D:
	var root: Node3D = Node3D.new()
	var steel: StandardMaterial3D = _mat(Color(0.46, 0.5, 0.54), 0.42, 0.7)
	var stripe: StandardMaterial3D = _mat(Color(0.22, 0.62, 0.96), 0.45, 0.2)
	var white: StandardMaterial3D = _mat(Color(0.92, 0.95, 0.98), 0.5, 0.1)
	_cyl(root, 0.085, 0.085, 0.28, Vector3.ZERO, steel)
	_cyl(root, 0.088, 0.088, 0.06, Vector3(0.0, 0.04, 0.0), stripe)
	_cyl(root, 0.088, 0.088, 0.035, Vector3(0.0, -0.04, 0.0), white)
	_cyl(root, 0.045, 0.045, 0.06, Vector3(0.0, 0.16, 0.0), steel)
	return root


static func _build_flashbang() -> Node3D:
	var root: Node3D = Node3D.new()
	var silver: StandardMaterial3D = _mat(Color(0.74, 0.78, 0.82), 0.26, 0.85)
	var cyan: StandardMaterial3D = _mat(Color(0.32, 0.94, 1.0), 0.2, 0.2, Color(0.25, 0.92, 1.0), 2.2)
	_cyl(root, 0.075, 0.075, 0.27, Vector3.ZERO, silver)
	_cyl(root, 0.082, 0.082, 0.045, Vector3(0.0, 0.03, 0.0), cyan)
	_cyl(root, 0.082, 0.082, 0.035, Vector3(0.0, -0.05, 0.0), cyan)
	_cyl(root, 0.04, 0.04, 0.05, Vector3(0.0, 0.15, 0.0), silver)
	return root


static func _build_molotov() -> Node3D:
	var root: Node3D = Node3D.new()
	var amber: StandardMaterial3D = _mat(Color(0.76, 0.36, 0.08), 0.18, 0.15)
	var wick: StandardMaterial3D = _mat(Color(1.0, 0.56, 0.12), 0.3, 0.0, Color(1.0, 0.45, 0.08), 2.8)
	_cyl(root, 0.08, 0.085, 0.22, Vector3(0.0, -0.04, 0.0), amber)
	_cyl(root, 0.034, 0.06, 0.14, Vector3(0.0, 0.12, 0.0), amber)
	_box(root, Vector3(0.04, 0.1, 0.04), Vector3(0.02, 0.22, 0.0), wick)
	return root


static func _build_first_aid() -> Node3D:
	var root: Node3D = Node3D.new()
	var white: StandardMaterial3D = _mat(Color(0.93, 0.95, 0.97), 0.65, 0.05)
	var red: StandardMaterial3D = _mat(Color(0.86, 0.16, 0.18), 0.48, 0.1)
	_box(root, Vector3(0.28, 0.12, 0.22), Vector3.ZERO, white)
	_box(root, Vector3(0.12, 0.02, 0.04), Vector3(0.0, 0.065, 0.0), red)
	_box(root, Vector3(0.04, 0.02, 0.12), Vector3(0.0, 0.065, 0.0), red)
	return root


static func _build_medikit() -> Node3D:
	var root: Node3D = Node3D.new()
	var red: StandardMaterial3D = _mat(Color(0.78, 0.12, 0.15), 0.4, 0.2)
	var white: StandardMaterial3D = _mat(Color(0.95, 0.97, 0.99), 0.45, 0.1)
	var handle: StandardMaterial3D = _mat(Color(0.18, 0.2, 0.24), 0.5, 0.6)
	_box(root, Vector3(0.38, 0.22, 0.28), Vector3.ZERO, red)
	_box(root, Vector3(0.14, 0.02, 0.05), Vector3(0.0, 0.115, 0.0), white)
	_box(root, Vector3(0.05, 0.02, 0.14), Vector3(0.0, 0.115, 0.0), white)
	_box(root, Vector3(0.16, 0.04, 0.04), Vector3(0.0, 0.13, -0.14), handle)
	return root


static func _build_energy_drink() -> Node3D:
	var root: Node3D = Node3D.new()
	var gold: StandardMaterial3D = _mat(Color(0.94, 0.72, 0.14), 0.25, 0.72, Color(0.85, 0.58, 0.06), 0.45)
	var cap: StandardMaterial3D = _mat(Color(0.8, 0.84, 0.88), 0.25, 0.88)
	_cyl(root, 0.06, 0.06, 0.24, Vector3.ZERO, gold)
	_cyl(root, 0.052, 0.058, 0.025, Vector3(0.0, 0.125, 0.0), cap)
	return root


static func _build_cool_drink() -> Node3D:
	var root: Node3D = Node3D.new()
	var frost: StandardMaterial3D = _mat(Color(0.28, 0.82, 0.96), 0.22, 0.25, Color(0.18, 0.72, 0.94), 0.55)
	var cap: StandardMaterial3D = _mat(Color(0.92, 0.96, 1.0), 0.35, 0.15)
	_cyl(root, 0.068, 0.07, 0.22, Vector3(0.0, -0.02, 0.0), frost)
	_cyl(root, 0.035, 0.055, 0.09, Vector3(0.0, 0.11, 0.0), frost)
	_cyl(root, 0.038, 0.038, 0.03, Vector3(0.0, 0.165, 0.0), cap)
	return root


static func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var m: BoxMesh = BoxMesh.new()
	m.size = sz
	m.material = mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	parent.add_child(mi)


static func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: StandardMaterial3D) -> void:
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = rt
	m.bottom_radius = rb
	m.height = h
	m.radial_segments = 8
	m.rings = 1
	m.material = mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	parent.add_child(mi)


static func _sphere(parent: Node3D, rad: float, h: float, pos: Vector3, mat: StandardMaterial3D) -> void:
	var m: SphereMesh = SphereMesh.new()
	m.radius = rad
	m.height = h
	m.radial_segments = 8
	m.rings = 4
	m.material = mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	parent.add_child(mi)


static func _mat(
	col: Color, rough: float, metal: float, emissive: Color = Color.BLACK, emit_e: float = 0.0
) -> StandardMaterial3D:
	var sm: StandardMaterial3D = StandardMaterial3D.new()
	sm.albedo_color = col
	sm.roughness = rough
	sm.metallic = metal
	if emit_e > 0.0:
		sm.emission_enabled = true
		sm.emission = emissive
		sm.emission_energy_multiplier = emit_e
	return sm
