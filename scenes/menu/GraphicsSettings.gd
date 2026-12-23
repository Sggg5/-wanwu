extends VBoxContainer

signal resume
@onready var _vbox = self
@onready var _xr = Util.is_xr()
@onready var post_processing_options = ["none", "crt"]
var _loaded_settings = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
  GlobalMenuEvents._on_fullscreen_toggled.connect(_on_fullscreen_toggled)
  _add_arch_style_selector()
  _add_relief_depth_selector()
  _load_settings()
  if _xr:
    _vbox.get_node("FPSOptions").visible = false
    _vbox.get_node("ReflectionOptions").visible = false
    _vbox.get_node("DisplayOptions").visible = false
    _vbox.get_node("PostProcessingOptions").visible = false

  if _vbox.get_node("DisplayOptions/ScaleMode").selected == 0:
    get_tree().set_group("fsr_options", "visible", false)
  else:
    _vbox.get_node("DisplayOptions/RenderScale").hide()

func _add_arch_style_selector():
  if _vbox.has_node("ArchStyleOptions"):
    return
  var container = VBoxContainer.new()
  container.name = "ArchStyleOptions"
  var spacer = Label.new()
  spacer.text = "\n"
  container.add_child(spacer)

  var label = Label.new()
  label.text = "建筑风格（点击直接切换）"
  container.add_child(label)

  var style_buttons: Array[Button] = []
  var refresh_buttons = func():
    var active_idx = ThemeStyleManager.get_style_index()
    for j in range(style_buttons.size()):
      var prefix = "✓ " if j == active_idx else "   "
      style_buttons[j].text = prefix + ThemeStyleManager.STYLES[j].label

  for i in range(ThemeStyleManager.STYLES.size()):
    var btn = Button.new()
    btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
    var captured_idx = i
    btn.pressed.connect(func():
      ThemeStyleManager.apply_style_by_index(captured_idx)
      refresh_buttons.call()
    )
    style_buttons.append(btn)
    container.add_child(btn)

  refresh_buttons.call()
  _vbox.add_child(container)
  _vbox.move_child(container, 1)

var _relief_slider: HSlider = null
var _relief_val_label: Label = null
var _relief_preset_btns: Array[Button] = []
const RELIEF_PRESETS = [
  {"cm": 0,  "label": "关闭"},
  {"cm": 4,  "label": "柔和 4cm"},
  {"cm": 8,  "label": "适中 8cm"},
  {"cm": 15, "label": "立体 15cm"},
  {"cm": 24, "label": "强烈 24cm"},
]

func _update_relief_ui(cm_val: int) -> void:
  if _relief_val_label:
    _relief_val_label.text = "已关闭（平面）" if cm_val <= 0 else ("%d 厘米" % cm_val)
  for i in range(_relief_preset_btns.size()):
    var is_act: bool = (RELIEF_PRESETS[i]["cm"] == cm_val)
    _relief_preset_btns[i].text = ("✓ " if is_act else "") + RELIEF_PRESETS[i]["label"]

func _add_relief_depth_selector() -> void:
  if _vbox.has_node("ReliefDepthOptions"):
    return
  var container = VBoxContainer.new()
  container.name = "ReliefDepthOptions"

  var spacer = Label.new()
  spacer.text = "\n"
  container.add_child(spacer)

  var title = Label.new()
  title.text = "画作立体深度（实时生效）"
  container.add_child(title)

  _relief_slider = HSlider.new()
  _relief_slider.min_value = 0.0
  _relief_slider.max_value = 30.0
  _relief_slider.step = 1.0
  _relief_slider.value = round(GraphicsManager.relief_depth * 100.0)
  _relief_slider.value_changed.connect(func(v: float):
    GraphicsManager.set_relief_depth(v / 100.0)
    _update_relief_ui(int(round(v)))
  )
  container.add_child(_relief_slider)

  _relief_val_label = Label.new()
  _relief_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  container.add_child(_relief_val_label)

  var row = HBoxContainer.new()
  row.alignment = BoxContainer.ALIGNMENT_CENTER
  _relief_preset_btns.clear()
  for p in RELIEF_PRESETS:
    var btn = Button.new()
    btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var cm: int = p["cm"]
    btn.text = p["label"]
    btn.pressed.connect(func():
      if _relief_slider:
        _relief_slider.value = float(cm)
      GraphicsManager.set_relief_depth(float(cm) / 100.0)
      _update_relief_ui(cm)
    )
    _relief_preset_btns.append(btn)
    row.add_child(btn)
  container.add_child(row)

  _update_relief_ui(int(round(GraphicsManager.relief_depth * 100.0)))
  _vbox.add_child(container)
  _vbox.move_child(container, 2)

func ui_cancel_pressed():
  if visible:
    call_deferred("_on_resume_pressed")

func _on_visibility_changed():
  if visible and is_inside_tree():
    _load_settings()
  elif _loaded_settings and not visible:
    GraphicsManager.save_settings()

func _load_settings():
  var e = GraphicsManager.get_env()
  _loaded_settings = true

  _vbox.get_node("RenderDistanceOptions/RenderDistance").value = GraphicsManager.render_distance_multiplier
  _vbox.get_node("FPSOptions/MaxFPS").value = GraphicsManager.fps_limit
  _vbox.get_node("FPSOptions/LimitFPS").button_pressed = GraphicsManager.limit_fps
  _vbox.get_node("FPSOptions/VSync").button_pressed = GraphicsManager.vsync_enabled
  _vbox.get_node("DisplayOptions/Fullscreen").button_pressed = GraphicsManager.fullscreen
  _vbox.get_node("DisplayOptions/RenderScale").value = GraphicsManager.render_scale
  _vbox.get_node("DisplayOptions/ScaleMode").selected = GraphicsManager.scale_mode
  _vbox.get_node("DisplayOptions/FSRQuality").selected = GraphicsManager.fsr_quality
  _vbox.get_node("DisplayOptions/SharpnessScale").value = GraphicsManager.fsr_sharpness
  _vbox.get_node("ReflectionOptions/ReflectionQuality").value = e.ssr_max_steps
  _vbox.get_node("ReflectionOptions/EnableReflections").button_pressed = e.ssr_enabled
  _vbox.get_node("LightOptions/AmbientLight").value = e.ambient_light_energy
  _vbox.get_node("LightOptions/EnableSSIL").button_pressed = e.ssil_enabled
  _vbox.get_node("FogOptions/EnableFog").button_pressed = e.fog_enabled
  var post_processing = GraphicsManager.post_processing
  var idx = post_processing_options.find(post_processing)
  _vbox.get_node("PostProcessingOptions/PostProcessingEffect").select(idx if idx >= 0 else 0)

  if _relief_slider:
    var cm_val: int = int(round(GraphicsManager.relief_depth * 100.0))
    _relief_slider.set_value_no_signal(float(cm_val))
    _update_relief_ui(cm_val)

  _update_scaling()

func _on_restore_pressed():
  GraphicsManager.restore_default_settings()
  _load_settings()

func _on_resume_pressed():
  GraphicsManager.save_settings()
  emit_signal("resume")

func _on_reflection_quality_value_changed(value: float):
  GraphicsManager.get_env().ssr_max_steps = int(value)
  _vbox.get_node("ReflectionOptions/ReflectionQualityValue").text = str(int(value))

func _on_enable_reflections_toggled(toggled_on: bool):
  GraphicsManager.get_env().ssr_enabled = toggled_on

func _on_enable_ssil_toggled(toggled_on: bool):
  GraphicsManager.get_env().ssil_enabled = toggled_on

func _on_ambient_light_value_changed(value: float):
  GraphicsManager.get_env().ambient_light_energy = value
  _vbox.get_node("LightOptions/AmbientLightValue").text = "%3.2f" % value

func _on_max_fps_value_changed(value: float):
  GraphicsManager.set_fps_limit(value)
  _vbox.get_node("FPSOptions/MaxFPSValue").text = str(int(value))

func _on_limit_fps_toggled(toggled_on: bool):
  GraphicsManager.enable_fps_limit(toggled_on)

func _on_vsync_toggled(toggled_on: bool):
  GraphicsManager.set_vsync_enabled(toggled_on)

func _on_enable_fog_toggled(toggled_on: bool):
  GraphicsManager.get_env().fog_enabled = toggled_on

func _on_fullscreen_toggled(toggled_on: bool):
  GraphicsManager.set_fullscreen(toggled_on)
  _vbox.get_node("DisplayOptions/Fullscreen").set_pressed_no_signal(toggled_on)

func _update_scaling():
  var scale_mode = _vbox.get_node("DisplayOptions/ScaleMode").selected
  GraphicsManager.set_scale_mode(scale_mode)

  # Show render scale if bilinear, FSR options otherwise
  _vbox.get_node("DisplayOptions/RenderScale").visible = (scale_mode == 0)
  get_tree().set_group("fsr_options", "visible", (scale_mode != 0))

  if scale_mode == 0:  # Bilinear
    GraphicsManager.set_render_scale(_vbox.get_node("DisplayOptions/RenderScale").value)
    return

  # FSR
  var fsr_quality = _vbox.get_node("DisplayOptions/FSRQuality")
  if scale_mode == 1:  # FSR 1 has no "ultra performance"
    fsr_quality.set_item_disabled(0, false)
    fsr_quality.set_item_disabled(4, true)
  if scale_mode == 2:  # FSR 2 has no "ultra quality"
    fsr_quality.set_item_disabled(0, true)
    fsr_quality.set_item_disabled(4, false)

  GraphicsManager.set_fsr_quality(fsr_quality.selected)

  var scale = get_viewport().scaling_3d_scale
  _vbox.get_node("DisplayOptions/RenderScale").value = scale
  _vbox.get_node("DisplayOptions/RenderScaleValue").text = "%.0f %%\n" % (scale * 100)

func _on_render_scale_value_changed(value: float):
  _vbox.get_node("DisplayOptions/RenderScaleValue").text = "%d %%\n" % (value * 100)
  _update_scaling()

func _on_scale_mode_value_changed(value: int):
  match value:
    1:
      _vbox.get_node("DisplayOptions/FSRQuality").select(0)
    2:
      _vbox.get_node("DisplayOptions/FSRQuality").select(1)

  _update_scaling()

func _on_fsr_quality_item_selected(index: int) -> void:
  _update_scaling()

func _on_sharpness_scale_value_changed(value: float) -> void:
  GraphicsManager.set_fsr_sharpness(value)
  _vbox.get_node("DisplayOptions/SharpnessScaleValue").text = str(value)

func _on_pause_menu_settings() -> void:
  pass # Replace with function body.

func _on_post_processing_effect_item_selected(index: int):
  GraphicsManager.set_post_processing(post_processing_options[index])

func _on_render_distance_value_changed(value: float):
  $RenderDistanceOptions/RenderDistanceValue.text = "%dm" % int(value * 30)
  GraphicsManager.set_render_distance_multiplier(value)
