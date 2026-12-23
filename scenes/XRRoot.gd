extends Node3D

const XRVirtualThumbstickScene = preload("res://scenes/XRVirtualThumbstick.tscn")

@onready var xr_origin = $XROrigin3D
@onready var player_body = $XROrigin3D/XRToolsPlayerBody
@onready var left_controller = $XROrigin3D/XRController3D_left
@onready var left_controller_hand = $XROrigin3D/XRController3D_left/LeftHand
@onready var right_controller = $XROrigin3D/XRController3D_right
@onready var right_controller_hand = $XROrigin3D/XRController3D_right/RightHand
@onready var left_hand_tracking = $XROrigin3D/HandTrackingLeft
@onready var right_hand_tracking = $XROrigin3D/HandTrackingRight
@onready var menu_pivot = $XROrigin3D/MenuPivot
@onready var menu_pivot_timer: Timer = $MenuPivotTimer
@onready var menu_icon = $XROrigin3D/HandTrackingLeft/MenuIcon
@onready var camera = $XROrigin3D/XRCamera3D
@onready var xr_menu = $XROrigin3D/MenuPivot/XrMenu

"""
signal set_xr_movement_style
signal set_movement_speed
signal set_xr_rotation_increment
signal set_xr_smooth_rotation
"""

const TRIGGER_TELEPORT_ACTION = "trigger_click"
const THUMBSTICK_TELEPORT_ACTION = "thumbstick_up"
const REAL_ROTATION_ACTION = "primary"
const VIRTUAL_ROTATION_ACTION = "virtual_rotation"
const TRIGGER_POINTER_ACTION = "trigger_click"
const PINCH_POINTER_ACTION = "pinch"

const PRESSED_THRESHOLD := 0.8
const RELEASED_THRESHOLD := 0.6

var _thumbstick_teleport_pressed := false
var _is_menu_gesture_ready := false
var _is_system_gesture_ready := false

var _left_hand_pinching := false
var _right_hand_pinching := false
var _both_pinch_timer := 0.0
var _both_pinch_fired := false
const BOTH_PINCH_HOLD_SEC := 0.6

var _left_virtual_thumbstick
var _right_virtual_thumbstick

func _ready():
  if Util.is_openxr():
    var interface = XRServer.find_interface("OpenXR")
    print("initializing XR interface OpenXR...")
    if interface:
      # Must be set BEFORE initialize() so OpenXR creates the high-DPI swapchain
      interface.render_target_size_multiplier = 1.15
    if interface and interface.initialize():
      print("initialized")
      # turn the main viewport into an ARVR viewport:
      get_viewport().use_xr = true

      # turn off v-sync
      DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

      # put our physics in sync with our expected frame rate:
      Engine.physics_ticks_per_second = 90

      # Update hand tracking for initial state.
      _on_hand_tracking_left_tracking_changed(left_hand_tracking.get_has_tracking_data())
      _on_hand_tracking_right_tracking_changed(right_hand_tracking.get_has_tracking_data())
    else:
      OS.alert("Failed to initialize OpenXR!\n\nMake sure you have a VR headset plugged in and an OpenXR provider configured.\n\nIf you didn't mean to use VR, download a non-OpenXR version of the Museum of All Things.")
      get_tree().quit()
      return

  if Util.is_webxr():
    var interface = XRServer.find_interface("WebXR")

    # WebXR is less powerful than when running natively in OpenXR, so target 72 FPS.
    interface.set_display_refresh_rate(72)
    Engine.physics_ticks_per_second = 72

    XRToolsUserSettings.webxr_primary_changed.connect(_on_webxr_primary_changed)
    _on_webxr_primary_changed(XRToolsUserSettings.get_real_webxr_primary())

  # Things we need for both OpenXR and WebXR.
  GlobalMenuEvents.hide_menu.connect(_hide_menu)
  GlobalMenuEvents.set_xr_movement_style.connect(_set_xr_movement_style)
  GlobalMenuEvents.set_movement_speed.connect(_set_xr_movement_speed)
  GlobalMenuEvents.set_xr_rotation_increment.connect(_set_xr_rotation_increment)
  GlobalMenuEvents.set_xr_smooth_rotation.connect(_set_xr_smooth_rotation)
  GlobalMenuEvents.emit_load_xr_settings()
  left_controller.get_node("FunctionPointer/Laser").visibility_changed.connect(_laser_visible_changed)
  _attach_openxr_hand_visuals()

const KH_FONT: FontFile = preload("res://assets/fonts/KingHwaOldSong/KingHwa_OldSong.ttf")
var _wrist_btn: Node3D
var _wrist_mat: StandardMaterial3D
var _wrist_cooldown := 0.0

func _attach_openxr_hand_visuals() -> void:
  var HandVisualScript = load("res://scenes/items/OpenXRHandSkeletonVisual.gd")
  if HandVisualScript:
    if not xr_origin.has_node("PICOHandLeft"):
      var lv := Node3D.new()
      lv.name = "PICOHandLeft"
      lv.set_script(HandVisualScript)
      lv.tracker_name = &"/user/hand_tracker/left"
      lv.is_right = false
      xr_origin.add_child(lv)
    if not xr_origin.has_node("PICOHandRight"):
      var rv := Node3D.new()
      rv.name = "PICOHandRight"
      rv.set_script(HandVisualScript)
      rv.tracker_name = &"/user/hand_tracker/right"
      rv.is_right = true
      xr_origin.add_child(rv)
  _setup_wrist_menu_button()

func _setup_wrist_menu_button() -> void:
  if left_controller.has_node("WristMenuWatch"):
    return
  _wrist_btn = Node3D.new()
  _wrist_btn.name = "WristMenuWatch"
  _wrist_btn.visible = false

  _wrist_mat = StandardMaterial3D.new()
  _wrist_mat.albedo_texture = load("res://assets/textures/wrist_menu_pill.png")
  _wrist_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.96)
  _wrist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
  _wrist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
  _wrist_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
  _wrist_mat.no_depth_test = true
  _wrist_mat.render_priority = 10

  var pill := MeshInstance3D.new()
  var qm := QuadMesh.new()
  qm.size = Vector2(0.068, 0.032)
  qm.material = _wrist_mat
  pill.mesh = qm
  pill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  _wrist_btn.add_child(pill)

  left_controller.add_child(_wrist_btn)

func _failed_vr_accept_confirmed():
  get_tree().quit()

func _is_openxr_hand_tracking_aim_enabled() -> bool:
  if Util.is_openxr():
    var hand_tracking_aim_extension = Engine.get_singleton("OpenXRFbHandTrackingAimExtension")
    return hand_tracking_aim_extension and hand_tracking_aim_extension.is_enabled()
  return false

func _on_webxr_primary_changed(webxr_primary: int):
  # Default to thumbstick.
  if webxr_primary == 0:
    webxr_primary = XRToolsUserSettings.WebXRPrimary.THUMBSTICK

  var action_name = XRToolsUserSettings.get_webxr_primary_action(webxr_primary)
  %XRToolsMovementDirect.input_action = action_name
  %XRToolsMovementTurn.input_action = action_name

var menu_active = false
var movement_style = "teleportation"

func _set_xr_movement_style(style):
  movement_style = style
  if style == "teleportation":
    left_controller.get_node("FunctionTeleport").enabled = not menu_active
    left_controller.get_node("XRToolsMovementDirect").enabled = false
  elif style == "direct":
    left_controller.get_node("FunctionTeleport").enabled = false
    left_controller.get_node("XRToolsMovementDirect").enabled = true

func _set_xr_movement_speed(speed):
  left_controller.get_node("XRToolsMovementDirect").max_speed = speed

func _set_xr_rotation_increment(increment):
  right_controller.get_node("XRToolsMovementTurn").step_turn_angle = increment

func _set_xr_smooth_rotation(enabled):
  right_controller.get_node("XRToolsMovementTurn").turn_mode = XRToolsMovementTurn.TurnMode.SMOOTH if enabled else XRToolsMovementTurn.TurnMode.SNAP

func _laser_visible_changed():
  if movement_style == "teleportation":
    left_controller.get_node("FunctionTeleport").enabled = not left_controller.get_node("FunctionPointer/Laser").visible

func _hide_menu():
  menu_active = false
  xr_menu.disable_collision()
  xr_menu.visible = false

func _show_menu():
  menu_active = true
  xr_menu.enable_collision()
  xr_menu.visible = true
  menu_pivot.position = camera.position * Vector3(1.0, 0.0, 1.0)
  menu_pivot.basis = _get_menu_pivot_basis()

func _get_menu_pivot_basis() -> Basis:
  var z: Vector3 = (camera.basis.z * Vector3(1.0, 0.0, 1.0)).normalized()
  var y: Vector3 = Vector3.UP
  var x: Vector3 = y.cross(z)
  return Basis(x, y, z)

func _process(delta: float) -> void:
  menu_icon.visible = false
  _is_menu_gesture_ready = false

  # Left-wrist smartwatch menu button (zero conflict with PICO OS & walk/turn)
  if _wrist_cooldown > 0.0:
    _wrist_cooldown -= delta
  if _wrist_btn:
    var lt := XRServer.get_tracker(&"/user/hand_tracker/left") as XRHandTracker
    var anchor_pos: Vector3 = left_controller.global_position
    var has_real_wrist := false
    var look_at_watch := false
    if lt and lt.has_tracking_data and (lt.get_hand_joint_flags(1) & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID) != 0:
      var wrist_xf: Transform3D = xr_origin.global_transform * lt.get_hand_joint_transform(1)
      # On PICO OpenXR left wrist, -Y faces OUT the back of the wrist (手背外侧)
      anchor_pos = wrist_xf.origin + wrist_xf.basis.z * 0.052 - wrist_xf.basis.y * 0.034
      var to_cam: Vector3 = (camera.global_position - wrist_xf.origin).normalized()
      var cam_fwd: Vector3 = (-camera.global_transform.basis.z).normalized()
      # Deliberate watch-glance: tight gaze cone + BACK of left wrist facing eyes + close distance
      var looking_at_wrist: bool = cam_fwd.dot(-to_cam) > 0.80
      var wrist_flipped: bool = (-wrist_xf.basis.y).dot(to_cam) > 0.45
      look_at_watch = looking_at_wrist and wrist_flipped
      has_real_wrist = true
    var dist_to_cam: float = anchor_pos.distance_to(camera.global_position)
    var show_watch: bool = has_real_wrist and dist_to_cam < 0.70 and look_at_watch
    _wrist_btn.visible = show_watch
    if show_watch:
      _wrist_btn.global_position = anchor_pos
      _wrist_btn.look_at(camera.global_position, Vector3.UP)
      _wrist_btn.rotate_object_local(Vector3.UP, PI)
      var tap_pos: Vector3 = right_controller.global_position
      var rt := XRServer.get_tracker(&"/user/hand_tracker/right") as XRHandTracker
      if rt and rt.has_tracking_data and (rt.get_hand_joint_flags(10) & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID) != 0:
        tap_pos = xr_origin.global_transform * rt.get_hand_joint_transform(10).origin
      var tap_dist: float = tap_pos.distance_to(_wrist_btn.global_position)
      if tap_dist < 0.14:
        _wrist_mat.albedo_color = Color(0.76, 0.90, 1.0, 1.0)
        if tap_dist < 0.098 and _wrist_cooldown <= 0.0:
          _wrist_cooldown = 0.85
          _toggle_menu()
      else:
        _wrist_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.96)

  if not _is_openxr_hand_tracking_aim_enabled():
    var vector_to_camera_right: Vector3 = (camera.position - right_hand_tracking.position).normalized()
    if vector_to_camera_right.dot(right_hand_tracking.basis.z) > 0.7:
      _is_system_gesture_ready = true
    else:
      _is_system_gesture_ready = false

  if menu_active:
    var desired_basis := _get_menu_pivot_basis()
    if menu_pivot.basis.z.dot(desired_basis.z) < 0.9:
      if menu_pivot_timer.is_stopped():
        menu_pivot_timer.start()
    else:
      menu_pivot_timer.stop()

func _on_menu_pivot_timer_timeout() -> void:
  var pivot_tween = get_tree().create_tween()
  var desired_basis := _get_menu_pivot_basis()
  pivot_tween.tween_method(self._tween_menu_pivot_basis, menu_pivot.basis.get_rotation_quaternion(), desired_basis.get_rotation_quaternion(), 0.9) \
    .set_trans(Tween.TRANS_EXPO) \
    .set_ease(Tween.EASE_OUT)

func _tween_menu_pivot_basis(quat: Quaternion) -> void:
  menu_pivot.basis = Basis(quat)

func _physics_process(delta: float) -> void:
  $XROrigin3D/XRToolsPlayerBody/FootstepPlayer.set_on_floor($XROrigin3D/XRToolsPlayerBody.is_on_floor())

func _toggle_menu() -> void:
  if not menu_active:
    _show_menu()
  else:
    _hide_menu()

func _on_xr_controller_3d_left_input_vector2_changed(name: String, value: Vector2) -> void:
  var xr_tracker: XRPositionalTracker = XRServer.get_tracker(left_controller.tracker)

  if _thumbstick_teleport_pressed:
    if value.length() < RELEASED_THRESHOLD:
      _thumbstick_teleport_pressed = false
      xr_tracker.set_input(THUMBSTICK_TELEPORT_ACTION, false)

  else:
    if value.y > PRESSED_THRESHOLD and not left_controller.is_button_pressed(TRIGGER_TELEPORT_ACTION):
      _thumbstick_teleport_pressed = true
      xr_tracker.set_input(THUMBSTICK_TELEPORT_ACTION, true)

func _on_xr_controller_3d_left_button_pressed(name: String) -> void:
  if not _thumbstick_teleport_pressed and name == TRIGGER_TELEPORT_ACTION:
    var xr_tracker: XRPositionalTracker = XRServer.get_tracker(left_controller.tracker)
    xr_tracker.set_input(THUMBSTICK_TELEPORT_ACTION, true)
  elif name in ["menu_button", "by_button"]:
    _toggle_menu()

func _on_xr_controller_3d_left_button_released(name: String) -> void:
  if not _thumbstick_teleport_pressed and name == TRIGGER_TELEPORT_ACTION:
    var xr_tracker: XRPositionalTracker = XRServer.get_tracker(left_controller.tracker)
    xr_tracker.set_input(THUMBSTICK_TELEPORT_ACTION, false)

func _on_xr_controller_3d_right_button_pressed(name: String) -> void:
  if name == "by_button":
    _toggle_menu()

func _on_xr_controller_3d_right_button_released(name: String) -> void:
  pass

func _on_xr_controller_3d_left_input_float_changed(name: String, value: float) -> void:
  if name == "pinch":
    var xr_tracker: XRPositionalTracker = XRServer.get_tracker(left_controller.tracker)
    if _left_hand_pinching:
      if value < RELEASED_THRESHOLD:
        _left_hand_pinching = false
        xr_tracker.set_input(THUMBSTICK_TELEPORT_ACTION, false)
        xr_tracker.set_input(PINCH_POINTER_ACTION, false)

        if _left_virtual_thumbstick:
          _left_virtual_thumbstick.release_virtual_thumbstick()
          _left_virtual_thumbstick.queue_free()
          _left_virtual_thumbstick = null
    else:
      if value > PRESSED_THRESHOLD:
        _left_hand_pinching = true
        if false:
          pass
        else:
          if menu_active or left_controller.get_node("FunctionPointer/Laser").visible:
            xr_tracker.set_input(PINCH_POINTER_ACTION, true)
          else:
            if movement_style == "teleportation":
              xr_tracker.set_input(THUMBSTICK_TELEPORT_ACTION, true)
            else:
              _left_virtual_thumbstick = XRVirtualThumbstickScene.instantiate()
              xr_origin.add_child(_left_virtual_thumbstick)
              _left_virtual_thumbstick.setup_virtual_thumbstick(left_controller, VIRTUAL_ROTATION_ACTION, Vector3(1.0, 0.0, 1.0))

func _on_xr_controller_3d_right_input_float_changed(name: String, value: float) -> void:
  if name == "pinch":
    if _right_hand_pinching:
      if value < RELEASED_THRESHOLD:
        _right_hand_pinching = false

        if _right_virtual_thumbstick:
          _right_virtual_thumbstick.release_virtual_thumbstick()
          _right_virtual_thumbstick.queue_free()
          _right_virtual_thumbstick = null
    else:
      if value > PRESSED_THRESHOLD:
        _right_hand_pinching = true

        if not _is_system_gesture_ready:
            _right_virtual_thumbstick = XRVirtualThumbstickScene.instantiate()
            xr_origin.add_child(_right_virtual_thumbstick)
            _right_virtual_thumbstick.setup_virtual_thumbstick(right_controller, VIRTUAL_ROTATION_ACTION, Vector3(1.0, 0.0, 0.0))

func _on_hand_tracking_aim_left_button_pressed(name: String) -> void:
  # Disabled original left-hand menu_gesture/menu_pressed because it conflicts with PICO OS 6 system menu gesture
  pass

func _on_hand_tracking_aim_left_button_released(name: String) -> void:
  _is_menu_gesture_ready = false

func _on_hand_tracking_aim_right_button_pressed(name: String) -> void:
    if name == "system_gesture":
        _is_system_gesture_ready = true

func _on_hand_tracking_aim_right_button_released(name: String) -> void:
    if name == "system_gesture":
        _is_system_gesture_ready = false

func _on_hand_tracking_left_tracking_changed(tracking: bool) -> void:
  left_hand_tracking.visible = tracking
  left_controller_hand.visible = not tracking
  left_controller_hand.rotation_degrees = Vector3.ZERO
  left_controller.get_node("FunctionPointer").active_button_action = PINCH_POINTER_ACTION if tracking else TRIGGER_POINTER_ACTION
  %XRToolsMovementDirect.input_action = VIRTUAL_ROTATION_ACTION if tracking else REAL_ROTATION_ACTION

func _on_hand_tracking_right_tracking_changed(tracking: bool) -> void:
  right_hand_tracking.visible = tracking
  right_controller_hand.visible = not tracking
  right_controller_hand.rotation_degrees = Vector3.ZERO
  %XRToolsMovementTurn.input_action = VIRTUAL_ROTATION_ACTION if tracking else REAL_ROTATION_ACTION
