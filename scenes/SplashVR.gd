extends Node3D

const MAIN_SCENE_PATH = "res://scenes/Main.tscn"
const BAR_WIDTH := 2.6

var loading_started := false
var _display_progress := 0.0
var _progress_arr: Array = []

@onready var bar_fill: MeshInstance3D = $BarFill
@onready var status_label: Label3D = $StatusLabel

func _ready() -> void:
	# Do minimal XR setup. More complete setup will be done in XRRoot.
	var xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.initialize():
		get_viewport().use_xr = true
	_update_bar(0.02)

func _on_start_timer_timeout() -> void:
	ResourceLoader.load_threaded_request(MAIN_SCENE_PATH, "PackedScene")
	loading_started = true

func _update_bar(val: float) -> void:
	var clamped = clampf(val, 0.01, 1.0)
	bar_fill.scale.x = clamped
	bar_fill.position.x = -BAR_WIDTH * 0.5 + (BAR_WIDTH * clamped) * 0.5
	status_label.text = "正在开启展馆…  %d%%" % int(roundf(clamped * 100.0))

func _process(delta: float) -> void:
	if not loading_started:
		return

	_progress_arr.clear()
	var status = ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH, _progress_arr)
	var target := 0.0
	if _progress_arr.size() > 0:
		target = float(_progress_arr[0])

	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_display_progress = lerpf(_display_progress, maxf(target, 0.08), clampf(delta * 6.0, 0.0, 1.0))
		_update_bar(_display_progress)
		return

	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_update_bar(1.0)
		var scene = ResourceLoader.load_threaded_get(MAIN_SCENE_PATH)
		get_tree().change_scene_to_packed(scene)
		return

	OS.alert("Unable to load main scene")
	loading_started = false
