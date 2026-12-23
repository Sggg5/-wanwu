@tool
extends Node3D

@export var mesh_instance: Mesh
@export var material_override: Material
@export var area_size: Vector3 = Vector3(10, 0, 10)
@export var instance_count: int = 120
@export var max_leaves_per_plant: int = 11
@export var max_leaf_scale = 1.15
@export var min_leaf_scale = 0.48

var multimesh_instance: MultiMeshInstance3D

const LEAF_TINTS = [
  Color(0.84, 0.90, 0.78, 1.0),
  Color(0.70, 0.80, 0.64, 1.0),
  Color(0.58, 0.69, 0.54, 1.0),
  Color(0.88, 0.93, 0.82, 1.0),
]

const BLOSSOM_TINTS = [
  Color(0.95, 0.92, 0.86, 1.0), # warm ivory
  Color(0.92, 0.80, 0.76, 1.0), # muted blush
  Color(0.92, 0.86, 0.70, 1.0), # soft champagne ochre
]

func _ready() -> void:
  var random = RandomNumberGenerator.new()
  random.seed = 42026

  # Calculate how many distinct potted/floral arrangements fit nicely inside area_size
  var span = maxf(area_size.x, area_size.z)
  var arrangement_count = clampi(int(round(span / 1.85)), 1, 5)
  var origins: Array[Vector3] = []

  if arrangement_count == 1:
    origins.append(Vector3.ZERO)
  else:
    var along_z = area_size.z >= area_size.x
    var length = area_size.z if along_z else area_size.x
    var step = (length * 0.78) / float(arrangement_count - 1)
    var start = -(length * 0.39)
    for k in range(arrangement_count):
      var offset = start + step * k
      var jitter = random.randf_range(-0.12, 0.12)
      if along_z:
        origins.append(Vector3(jitter, 0.0, offset))
      else:
        origins.append(Vector3(offset, 0.0, jitter))

  # Shared lightweight botanical materials
  var pot_mat = StandardMaterial3D.new()
  pot_mat.albedo_color = Color(0.76, 0.71, 0.64, 1.0)
  pot_mat.roughness = 0.88

  var rim_mat = StandardMaterial3D.new()
  rim_mat.albedo_color = Color(0.62, 0.56, 0.49, 1.0)
  rim_mat.roughness = 0.82

  var stem_mat = StandardMaterial3D.new()
  stem_mat.albedo_color = Color(0.28, 0.24, 0.18, 1.0)
  stem_mat.roughness = 0.90

  var pot_mesh = CylinderMesh.new()
  pot_mesh.top_radius = 0.24
  pot_mesh.bottom_radius = 0.17
  pot_mesh.height = 0.30
  pot_mesh.radial_segments = 16

  var rim_mesh = CylinderMesh.new()
  rim_mesh.top_radius = 0.26
  rim_mesh.bottom_radius = 0.25
  rim_mesh.height = 0.05
  rim_mesh.radial_segments = 16

  var stem_mesh = CylinderMesh.new()
  stem_mesh.top_radius = 0.014
  stem_mesh.bottom_radius = 0.024
  stem_mesh.height = 0.52
  stem_mesh.radial_segments = 8

  # Blossom petals (subtle museum floral accent)
  var blossom_mat = StandardMaterial3D.new()
  blossom_mat.vertex_color_use_as_albedo = true
  blossom_mat.roughness = 0.78
  var blossom_mesh = SphereMesh.new()
  blossom_mesh.radius = 0.065
  blossom_mesh.height = 0.09
  blossom_mesh.radial_segments = 10
  blossom_mesh.rings = 6

  var leaves_multimesh = MultiMesh.new()
  leaves_multimesh.transform_format = MultiMesh.TRANSFORM_3D
  leaves_multimesh.use_colors = true
  leaves_multimesh.instance_count = instance_count
  if mesh_instance:
    mesh_instance.surface_set_material(0, material_override)
    leaves_multimesh.mesh = mesh_instance

  var blossom_count = arrangement_count * 7
  var blossom_mm = MultiMesh.new()
  blossom_mm.transform_format = MultiMesh.TRANSFORM_3D
  blossom_mm.use_colors = true
  blossom_mm.instance_count = blossom_count
  blossom_mm.mesh = blossom_mesh

  var leaf_idx = 0
  var blossom_idx = 0
  var leaves_per_pot = max(1, int(instance_count / arrangement_count))

  for o in origins:
    # Ceramic/travertine planter pot sitting inside the trough
    var pot = MeshInstance3D.new()
    pot.mesh = pot_mesh
    pot.material_override = pot_mat
    pot.position = o + Vector3(0, 0.15, 0)
    add_child(pot)

    var rim = MeshInstance3D.new()
    rim.mesh = rim_mesh
    rim.material_override = rim_mat
    rim.position = o + Vector3(0, 0.30, 0)
    add_child(rim)

    # 3 gracefully branching woody stems per pot
    var stem_tips: Array[Vector3] = []
    for s in range(3):
      var s_yaw = (TAU * float(s) / 3.0) + random.randf_range(-0.35, 0.35)
      var s_tilt = random.randf_range(0.14, 0.32)
      var s_h = random.randf_range(0.42, 0.62)
      var stem = MeshInstance3D.new()
      stem.mesh = stem_mesh
      stem.material_override = stem_mat
      stem.scale = Vector3(1.0, s_h / 0.52, 1.0)
      var s_basis = Basis().rotated(Vector3.UP, s_yaw).rotated(Vector3.RIGHT, s_tilt)
      stem.basis = s_basis
      stem.position = o + Vector3(0, 0.28, 0) + s_basis.y * (s_h * 0.45)
      add_child(stem)
      stem_tips.append(o + Vector3(0, 0.28, 0) + s_basis.y * (s_h * 0.92))

    # Foliage blades fanned naturally from the stems
    var pot_tint = LEAF_TINTS[random.randi() % LEAF_TINTS.size()]
    for l in range(leaves_per_pot):
      if leaf_idx >= instance_count:
        break
      var anchor = stem_tips[l % stem_tips.size()]
      var yaw = (TAU * float(l) / float(leaves_per_pot)) + random.randf_range(-0.25, 0.25)
      var tilt = random.randf_range(0.28, 0.78)
      var scale_factor = random.randf_range(min_leaf_scale, max_leaf_scale) * 0.78
      var l_basis = Basis().rotated(Vector3.UP, yaw).rotated(Vector3.RIGHT, tilt).scaled(Vector3.ONE * scale_factor)
      var l_pos = Vector3(anchor.x, o.y + random.randf_range(0.34, 0.58), anchor.z)
      leaves_multimesh.set_instance_transform(leaf_idx, Transform3D(l_basis, l_pos))
      var shade = random.randf_range(0.86, 1.12)
      leaves_multimesh.set_instance_color(leaf_idx, Color(
        clampf(pot_tint.r * shade, 0.0, 1.0),
        clampf(pot_tint.g * shade, 0.0, 1.0),
        clampf(pot_tint.b * shade, 0.0, 1.0),
        1.0
      ))
      leaf_idx += 1

    # Soft floral blossom clusters perched around the upper stem tips
    var b_tint = BLOSSOM_TINTS[random.randi() % BLOSSOM_TINTS.size()]
    for b in range(7):
      if blossom_idx >= blossom_count:
        break
      var tip = stem_tips[b % stem_tips.size()]
      var offset = Vector3(
        random.randf_range(-0.14, 0.14),
        random.randf_range(0.02, 0.18),
        random.randf_range(-0.14, 0.14)
      )
      var bs = random.randf_range(0.75, 1.25)
      var b_basis = Basis().rotated(Vector3.UP, random.randf_range(0, TAU)).scaled(Vector3(bs, bs * 0.85, bs))
      blossom_mm.set_instance_transform(blossom_idx, Transform3D(b_basis, tip + offset))
      var bshade = random.randf_range(0.92, 1.08)
      blossom_mm.set_instance_color(blossom_idx, Color(
        clampf(b_tint.r * bshade, 0.0, 1.0),
        clampf(b_tint.g * bshade, 0.0, 1.0),
        clampf(b_tint.b * bshade, 0.0, 1.0),
        1.0
      ))
      blossom_idx += 1

  multimesh_instance = MultiMeshInstance3D.new()
  multimesh_instance.multimesh = leaves_multimesh
  add_child(multimesh_instance)

  var blossom_instance = MultiMeshInstance3D.new()
  blossom_instance.multimesh = blossom_mm
  blossom_instance.material_override = blossom_mat
  add_child(blossom_instance)
