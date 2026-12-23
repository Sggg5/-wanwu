extends Node3D

@export var starting_text: String = ""
@export var arrow: bool = true
@export var arrow_left: bool = true

static var max_lines = 4
var L_ARROW = "←"
var R_ARROW = "→"
var _text_value = ""

var text: String:
  get:
    return _text_value
  set(v):
    _text_value = v
    $Text.text = v.replace("$", "")
    call_deferred("_resize_text")

var left: bool:
  get:
    return $Arrow.text == L_ARROW
  set(v):
    $Arrow.text = L_ARROW if v else R_ARROW

func _resize_text():
  Util.resizeTextToPx($Text, $Text.width * max_lines)

func _ready():
  _build_stainless_rounded_sign()
  if starting_text:
    text = starting_text
  if not arrow:
    $Arrow.visible = false
  else:
    left = arrow_left

func _make_rounded_rect_prism(w: float, h: float, depth: float, r: float, segs: int = 8) -> ArrayMesh:
  var hw := w * 0.5
  var hh := h * 0.5
  var pts: Array[Vector2] = []
  var corners = [
    Vector3(hw - r, hh - r, 0.0),
    Vector3(-hw + r, hh - r, PI * 0.5),
    Vector3(-hw + r, -hh + r, PI),
    Vector3(hw - r, -hh + r, PI * 1.5),
  ]
  for c in corners:
    for i in range(segs + 1):
      var a: float = c.z + (PI * 0.5) * (float(i) / float(segs))
      pts.append(Vector2(c.x + cos(a) * r, c.y + sin(a) * r))

  var hz := depth * 0.5
  var st := SurfaceTool.new()
  st.begin(Mesh.PRIMITIVE_TRIANGLES)

  # Front face (+Z)
  st.set_normal(Vector3(0, 0, 1))
  for i in range(pts.size()):
    var p0 := pts[i]
    var p1 := pts[(i + 1) % pts.size()]
    st.add_vertex(Vector3(0, 0, hz))
    st.add_vertex(Vector3(p1.x, p1.y, hz))
    st.add_vertex(Vector3(p0.x, p0.y, hz))

  # Back face (-Z)
  st.set_normal(Vector3(0, 0, -1))
  for i in range(pts.size()):
    var p0 := pts[i]
    var p1 := pts[(i + 1) % pts.size()]
    st.add_vertex(Vector3(0, 0, -hz))
    st.add_vertex(Vector3(p0.x, p0.y, -hz))
    st.add_vertex(Vector3(p1.x, p1.y, -hz))

  # Side rim
  for i in range(pts.size()):
    var p0 := pts[i]
    var p1 := pts[(i + 1) % pts.size()]
    var edge := Vector3(p1.x - p0.x, p1.y - p0.y, 0.0)
    var n := Vector3(edge.y, -edge.x, 0.0).normalized()
    st.set_normal(n)
    st.add_vertex(Vector3(p0.x, p0.y, hz))
    st.add_vertex(Vector3(p1.x, p1.y, hz))
    st.add_vertex(Vector3(p1.x, p1.y, -hz))
    st.add_vertex(Vector3(p0.x, p0.y, hz))
    st.add_vertex(Vector3(p1.x, p1.y, -hz))
    st.add_vertex(Vector3(p0.x, p0.y, -hz))

  return st.commit()

func _build_stainless_rounded_sign() -> void:
  if has_node("StainlessSign"):
    return
  # Hide original sharp-cornered black sign.obj
  $MeshInstance3D.visible = false

  var root := Node3D.new()
  root.name = "StainlessSign"
  add_child(root)

  # Brushed satin stainless steel material
  var steel := StandardMaterial3D.new()
  steel.albedo_color = Color(0.80, 0.82, 0.85, 1.0)
  steel.metallic = 0.86
  steel.roughness = 0.28

  # Warm alabaster inset card face
  var face_mat := StandardMaterial3D.new()
  face_mat.albedo_color = Color(0.96, 0.95, 0.92, 1.0)
  face_mat.roughness = 0.72
  face_mat.metallic = 0.0

  # Slender stainless post (reaches securely into the rear mounting bracket of the sign head)
  var post := MeshInstance3D.new()
  var post_mesh := CylinderMesh.new()
  post_mesh.top_radius = 0.018
  post_mesh.bottom_radius = 0.020
  post_mesh.height = 1.48
  post_mesh.radial_segments = 20
  post_mesh.material = steel
  post.mesh = post_mesh
  post.position = Vector3(0, 0.74, -0.005)
  root.add_child(post)

  # Rear connector neck welded cleanly from post into the tilted back plate
  var neck := MeshInstance3D.new()
  var neck_mesh := CylinderMesh.new()
  neck_mesh.top_radius = 0.014
  neck_mesh.bottom_radius = 0.014
  neck_mesh.height = 0.06
  neck_mesh.radial_segments = 16
  neck_mesh.material = steel
  neck.mesh = neck_mesh
  neck.position = Vector3(0, 1.48, 0.012)
  neck.rotation_degrees = Vector3(90, 0, 0)
  root.add_child(neck)

  # Weighted circular stainless base
  var base := MeshInstance3D.new()
  var base_mesh := CylinderMesh.new()
  base_mesh.top_radius = 0.14
  base_mesh.bottom_radius = 0.15
  base_mesh.height = 0.024
  base_mesh.radial_segments = 28
  base_mesh.material = steel
  base.mesh = base_mesh
  base.position = Vector3(0, 0.012, -0.005)
  root.add_child(base)

  # Tilted rounded-corner sign head (matches original Label3D tilt of 12.8 deg)
  var head := Node3D.new()
  head.position = Vector3(0, 1.54, 0.028)
  head.rotation_degrees = Vector3(-12.8, 0, 0)
  root.add_child(head)

  var frame := MeshInstance3D.new()
  frame.mesh = _make_rounded_rect_prism(0.56, 0.72, 0.022, 0.052, 8)
  frame.material_override = steel
  head.add_child(frame)

  var face := MeshInstance3D.new()
  face.mesh = _make_rounded_rect_prism(0.505, 0.665, 0.008, 0.036, 8)
  face.material_override = face_mat
  face.position = Vector3(0, 0, 0.011)
  head.add_child(face)
