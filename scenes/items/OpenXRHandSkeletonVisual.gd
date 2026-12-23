extends Node3D

@export var tracker_name: StringName = &"/user/hand_tracker/left"
@export var is_right: bool = false

const LEFT_HAND_GLTF = preload("res://assets/models/hands/LeftHandHumanoid.gltf")
const RIGHT_HAND_GLTF = preload("res://assets/models/hands/RightHandHumanoid.gltf")

var _hand_root: Node3D
var _tracker: XRHandTracker
var _skel: Skeleton3D
var _smooth_poses: Array[Transform3D] = []
var _smooth_initialized := false
var _bone_lengths: Array[float] = []

func _ready() -> void:
	transform = Transform3D.IDENTITY

	var scene: PackedScene = RIGHT_HAND_GLTF if is_right else LEFT_HAND_GLTF
	_hand_root = scene.instantiate()
	add_child(_hand_root)

	# Smooth PICO OS 6 frosted translucent alabaster hand material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.94, 0.97, 0.60)
	mat.roughness = 0.50
	mat.metallic = 0.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.rim_enabled = true
	mat.rim = 0.35
	mat.rim_tint = 0.20
	_apply_material(_hand_root, mat)

	var skeletons := _hand_root.find_children("*", "Skeleton3D", true, false)
	if skeletons.size() > 0:
		_skel = skeletons[0]
		var n := mini(_skel.get_bone_count(), 25)
		_smooth_poses.resize(n)
		_bone_lengths.resize(n)
		for b in range(n):
			_smooth_poses[b] = _skel.get_bone_global_rest(b)
			_bone_lengths[b] = _skel.get_bone_rest(b).origin.length()

func _apply_material(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_material(child, mat)

func _process(delta: float) -> void:
	_tracker = XRServer.get_tracker(tracker_name) as XRHandTracker
	var active: bool = (_tracker != null and _tracker.has_tracking_data)
	if _hand_root:
		_hand_root.visible = active
	if not active or not _skel:
		_smooth_initialized = false
		return

	var count := mini(_skel.get_bone_count(), 25)
	# Frame-rate-independent smoothing factors (eliminates micro-jitter while staying responsive)
	var pos_k := clampf(1.0 - exp(-delta * 24.0), 0.12, 1.0)
	var rot_k := clampf(1.0 - exp(-delta * 20.0), 0.10, 1.0)

	# Build smoothed raw global transforms first
	for b in range(count):
		var oxr_j := b + 1
		var flags := _tracker.get_hand_joint_flags(oxr_j)
		if (flags & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID) == 0 or (flags & XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID) == 0:
			continue
		var target := _tracker.get_hand_joint_transform(oxr_j)
		if not _smooth_initialized:
			_smooth_poses[b] = target
		else:
			var p := _smooth_poses[b].origin.lerp(target.origin, pos_k)
			var q := _smooth_poses[b].basis.get_rotation_quaternion().slerp(target.basis.get_rotation_quaternion(), rot_k)
			_smooth_poses[b] = Transform3D(Basis(q), p)

	_smooth_initialized = true

	# Apply root (wrist) position+rotation, and rotation-preserving rest-length child bones (zero wrinkles!)
	for b in range(count):
		var parent_idx := _skel.get_bone_parent(b)
		if parent_idx < 0:
			_skel.set_bone_global_pose(b, _smooth_poses[b])
		else:
			var p_pos := _skel.get_bone_global_pose(parent_idx).origin
			var raw_dir := _smooth_poses[b].origin - _smooth_poses[parent_idx].origin
			var blen := _bone_lengths[b]
			var fixed_pos := _smooth_poses[b].origin
			if blen > 0.002 and raw_dir.length() > 0.001:
				fixed_pos = p_pos + raw_dir.normalized() * blen
			_skel.set_bone_global_pose(b, Transform3D(_smooth_poses[b].basis, fixed_pos))
