class_name SettingsMenu
extends Control
## Client Settings & Adaptive Rendering Benchmark menu (`PROCESS_MODE_ALWAYS`),
## toggled cleanly via `Esc` when no other modal overlay is open, persisting to `user://settings.cfg`.

const CONFIG_PATH: String = "user://settings.cfg"
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
const TARGET_FPS_VALUES: Array[float] = [60.0, 90.0, 120.0]
const FPS_CAPS: Array[int] = [0, 60, 120]

@onready var res_option: OptionButton = $Panel/Margin/VBox/Grid/ResOption
@onready var target_fps_option: OptionButton = $Panel/Margin/VBox/Grid/TargetFpsOption
@onready var fps_cap_option: OptionButton = $Panel/Margin/VBox/Grid/FpsCapOption
@onready var vsync_option: OptionButton = $Panel/Margin/VBox/Grid/VsyncOption
@onready var mode_option: OptionButton = $Panel/Margin/VBox/Grid/ModeOption
@onready var scenario_option: OptionButton = $Panel/Margin/VBox/Grid/ScenarioOption
@onready var status_label: Label = $Panel/Margin/VBox/StatusLabel
@onready var apply_btn: Button = $Panel/Margin/VBox/BtnRow/ApplyBtn
@onready var single_bench_btn: Button = $Panel/Margin/VBox/BenchRow/SingleBenchBtn
@onready var suite_bench_btn: Button = $Panel/Margin/VBox/BenchRow/SuiteBenchBtn
@onready var resume_btn: Button = $Panel/Margin/VBox/BtnRow/ResumeBtn

var _quality_ctrl: QualityController = null
var _bench_runner: BenchmarkRunner = null


## Populates option controls, loads saved `user://settings.cfg`, and wires buttons.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_populate_options()
	if apply_btn != null:
		apply_btn.pressed.connect(_apply_and_save)
	if single_bench_btn != null:
		single_bench_btn.pressed.connect(_on_single_bench)
	if suite_bench_btn != null:
		suite_bench_btn.pressed.connect(_on_full_suite)
	if resume_btn != null:
		resume_btn.pressed.connect(func() -> void: set_menu_open(false))
	call_deferred(&"_resolve_services_and_load")


## Toggles Settings menu on `Esc` when Inventory, Shop, Match, and LAN overlays are all closed.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	if visible:
		set_menu_open(false)
		get_viewport().set_input_as_handled()
		return
	if _any_other_overlay_open():
		return
	set_menu_open(true)
	get_viewport().set_input_as_handled()


## Opens or closes the Settings menu, pausing gameplay cleanly when offline.
func set_menu_open(open: bool) -> void:
	visible = open
	if NetworkManager.is_offline():
		get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open and _quality_ctrl != null and mode_option != null:
		mode_option.select(int(_quality_ctrl.adaptive_mode))


func _resolve_services_and_load() -> void:
	var root_scene: Node = get_tree().current_scene
	if root_scene != null:
		_quality_ctrl = root_scene.get_node_or_null("QualityController") as QualityController
		_bench_runner = root_scene.get_node_or_null("BenchmarkRunner") as BenchmarkRunner
		if _bench_runner != null and not _bench_runner.benchmark_status_changed.is_connected(_on_bench_status):
			_bench_runner.benchmark_status_changed.connect(_on_bench_status)
	_load_settings()


func _populate_options() -> void:
	if res_option != null and res_option.item_count == 0:
		res_option.add_item("1280 x 720")
		res_option.add_item("1600 x 900")
		res_option.add_item("1920 x 1080")
		res_option.select(2)
	if target_fps_option != null and target_fps_option.item_count == 0:
		target_fps_option.add_item("60 FPS")
		target_fps_option.add_item("90 FPS")
		target_fps_option.add_item("120 FPS")
		target_fps_option.select(0)
	if fps_cap_option != null and fps_cap_option.item_count == 0:
		fps_cap_option.add_item("Unlimited")
		fps_cap_option.add_item("60 FPS")
		fps_cap_option.add_item("120 FPS")
		fps_cap_option.select(0)
	if vsync_option != null and vsync_option.item_count == 0:
		vsync_option.add_item("Disabled")
		vsync_option.add_item("Enabled")
		vsync_option.add_item("Adaptive")
		vsync_option.select(0)
	if mode_option != null and mode_option.item_count == 0:
		mode_option.add_item("OFF (Fixed)")
		mode_option.add_item("RULE_BASED")
		mode_option.add_item("PID (GPU-Aware)")
		mode_option.select(0)
	if scenario_option != null and scenario_option.item_count == 0:
		for sc: String in BenchmarkRunner.SCENARIOS:
			scenario_option.add_item(sc)
		scenario_option.select(0)


func _apply_and_save() -> void:
	var res_idx: int = clampi(res_option.selected, 0, RESOLUTIONS.size() - 1) if res_option != null else 2
	var tfps_idx: int = clampi(target_fps_option.selected, 0, TARGET_FPS_VALUES.size() - 1) if target_fps_option != null else 0
	var cap_idx: int = clampi(fps_cap_option.selected, 0, FPS_CAPS.size() - 1) if fps_cap_option != null else 0
	var vsync_idx: int = clampi(vsync_option.selected, 0, 2) if vsync_option != null else 0
	var mode_idx: int = clampi(mode_option.selected, 0, 2) if mode_option != null else 0

	DisplayServer.window_set_size(RESOLUTIONS[res_idx])
	Engine.max_fps = FPS_CAPS[cap_idx]
	var vs_mode: DisplayServer.VSyncMode = (
		DisplayServer.VSYNC_ENABLED if vsync_idx == 1
		else (DisplayServer.VSYNC_ADAPTIVE if vsync_idx == 2 else DisplayServer.VSYNC_DISABLED)
	)
	DisplayServer.window_set_vsync_mode(vs_mode)
	if _quality_ctrl != null:
		_quality_ctrl.set_target_fps(TARGET_FPS_VALUES[tfps_idx])
		_quality_ctrl.set_mode(mode_idx as QualityController.AdaptiveMode)
	if _bench_runner != null and scenario_option != null:
		_bench_runner.set_selected_scenario(BenchmarkRunner.SCENARIOS[clampi(scenario_option.selected, 0, 2)])

	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("display", "res_idx", res_idx)
	cfg.set_value("display", "target_fps_idx", tfps_idx)
	cfg.set_value("display", "fps_cap_idx", cap_idx)
	cfg.set_value("display", "vsync_idx", vsync_idx)
	cfg.set_value("adaptive", "mode_idx", mode_idx)
	cfg.save(CONFIG_PATH)
	if status_label != null:
		status_label.text = "Settings applied & saved to user://settings.cfg."


func _load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	if res_option != null:
		res_option.select(clampi(int(cfg.get_value("display", "res_idx", 2)), 0, 2))
	if target_fps_option != null:
		target_fps_option.select(clampi(int(cfg.get_value("display", "target_fps_idx", 0)), 0, 2))
	if fps_cap_option != null:
		fps_cap_option.select(clampi(int(cfg.get_value("display", "fps_cap_idx", 0)), 0, 2))
	if vsync_option != null:
		vsync_option.select(clampi(int(cfg.get_value("display", "vsync_idx", 0)), 0, 2))
	if mode_option != null:
		mode_option.select(clampi(int(cfg.get_value("adaptive", "mode_idx", 0)), 0, 2))
	_apply_and_save()


func _on_single_bench() -> void:
	var sc: String = BenchmarkRunner.SCENARIOS[clampi(scenario_option.selected, 0, 2)] if scenario_option != null else BenchmarkRunner.SCENARIOS[0]
	set_menu_open(false)
	if _bench_runner != null:
		_bench_runner.run_single_capture(sc)


func _on_full_suite() -> void:
	var sc: String = BenchmarkRunner.SCENARIOS[clampi(scenario_option.selected, 0, 2)] if scenario_option != null else BenchmarkRunner.SCENARIOS[0]
	set_menu_open(false)
	if _bench_runner != null:
		_bench_runner.run_full_suite(sc)


func _on_bench_status(_running: bool, text: String) -> void:
	if status_label != null:
		status_label.text = text


func _any_other_overlay_open() -> bool:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	for name_str: String in ["InventoryOverlay", "TacticalShopOverlay", "MatchOverlay", "LANLobbyOverlay"]:
		var node: CanvasItem = parent_node.get_node_or_null(name_str) as CanvasItem
		if node != null and node.visible:
			return true
	return false
