extends MeshInstance3D

signal loaded

var image_url
var _image
var text
var title
var plate_style
var _caption_raw = ""
var _attribution_line = ""
static var _zh_translation_cache = {}
static var _depth_tex_cache = {}
static var _zip_depth_plugin = null
static var _zip_depth_connected := false
static var _zip_depth_listeners = {}
static var _frame_steel_mat: StandardMaterial3D
static var _frame_mat_card: StandardMaterial3D
static var _parallax_shader: Shader

var plate_margin = 0.05
var max_text_height = 0.5

@onready var plate_black = preload("res://assets/textures/black.tres")
@onready var plate_white = preload("res://assets/textures/flat_white.tres")

@onready var text_white = Color(0.8, 0.8, 0.8)
@onready var text_black = Color(0.0, 0.0, 0.0)
@onready var text_clear = Color(0.0, 0.0, 0.0, 0.0)

func get_image_size():
  return Vector2(_image.get_width(), _image.get_height())

func _update_text_plate():
  var aabb = $Label.get_aabb()
  if aabb.size.length() == 0:
    return

  if aabb.size.y > max_text_height:
    $Label.font_size -= 1
    call_deferred("_update_text_plate")
    return

  if not plate_style:
    return

  var plate = $Label/Plate
  plate.visible = true
  plate.scale = Vector3(aabb.size.x + 2 * plate_margin, 1, aabb.size.y + 2 * plate_margin)
  plate.position.y = -(aabb.size.y / 2.0)

func _on_image_loaded(url, image, _ctx):
  if url != image_url:
    return

  DataManager.loaded_image.disconnect(_on_image_loaded)
  _image = image
  var size = _image.get_size()
  if size.length() > 0:
    if not _parallax_shader:
      _parallax_shader = load("res://assets/shaders/parallax_painting.gdshader")
    if _parallax_shader:
      var sm := ShaderMaterial.new()
      sm.shader = _parallax_shader
      sm.set_shader_parameter("albedo_tex", _image)
      sm.set_shader_parameter("relief_depth", GraphicsManager.relief_depth)
      sm.set_shader_parameter("glass_sheen", 0.16)
      if _depth_tex_cache.has(image_url):
        sm.set_shader_parameter("depth_tex", _depth_tex_cache[image_url])
        sm.set_shader_parameter("has_depth", 1.0)
      else:
        sm.set_shader_parameter("has_depth", 0.0)
        _request_zip_depth(image_url, _image)
      material_override = sm
    else:
      material_override.set_shader_parameter("texture_albedo", _image)

  var label = $Label
  label.text = text
  call_deferred("_update_text_plate")

  var w = _image.get_width()
  var h = _image.get_height()
  var fw = float(w)
  var fh = float(h)

  if w != 0:
    var height = 2.0 if h > w else 2.0 * (fh / fw)
    var width = 2.0 if w > h else 2.0 * (fw / fh)

    mesh.size = Vector2(width, height)
    if mesh is PlaneMesh:
      mesh.subdivide_width = 36
      mesh.subdivide_depth = 36
    _build_3d_gallery_frame(width, height)
    label.position.z = (height / 2.0) + 0.26
    label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

    visible = true
    emit_signal("loaded")

func _exit_tree():
  if _zip_depth_plugin and _zip_depth_plugin.is_connected("depth_ready", Callable(self, "_on_zip_depth_ready")):
    _zip_depth_plugin.disconnect("depth_ready", Callable(self, "_on_zip_depth_ready"))
  if image_url and _zip_depth_listeners.has(image_url):
    _zip_depth_listeners[image_url].erase(self)

func _ensure_zip_depth_plugin():
  if not _zip_depth_plugin and Engine.has_singleton("ZipDepthPlugin"):
    _zip_depth_plugin = Engine.get_singleton("ZipDepthPlugin")

func _on_zip_depth_ready(id: String, depth_bytes: PackedByteArray) -> void:
  if id != image_url:
    return
  if _zip_depth_plugin and _zip_depth_plugin.is_connected("depth_ready", Callable(self, "_on_zip_depth_ready")):
    _zip_depth_plugin.disconnect("depth_ready", Callable(self, "_on_zip_depth_ready"))
  print("[ZIPDEPTH] ready ", id, " bytes=", depth_bytes.size())
  if depth_bytes.size() != 320 * 192:
    return
  if not _depth_tex_cache.has(id):
    var dimg := Image.create_from_data(320, 192, false, Image.FORMAT_L8, depth_bytes)
    _depth_tex_cache[id] = ImageTexture.create_from_image(dimg)
  var dtex: ImageTexture = _depth_tex_cache[id]
  if _zip_depth_listeners.has(id):
    var list: Array = _zip_depth_listeners[id]
    _zip_depth_listeners.erase(id)
    for item in list:
      if is_instance_valid(item) and item.material_override is ShaderMaterial:
        item.material_override.set_shader_parameter("depth_tex", dtex)
        item.material_override.set_shader_parameter("has_depth", 1.0)
  elif is_instance_valid(self) and material_override is ShaderMaterial:
    material_override.set_shader_parameter("depth_tex", dtex)
    material_override.set_shader_parameter("has_depth", 1.0)

func _request_zip_depth(url: String, tex) -> void:
  _ensure_zip_depth_plugin()
  if not _zip_depth_plugin:
    print("[ZIPDEPTH] plugin singleton missing!")
    return
  if not _zip_depth_plugin.is_connected("depth_ready", Callable(self, "_on_zip_depth_ready")):
    _zip_depth_plugin.connect("depth_ready", Callable(self, "_on_zip_depth_ready"))
  var already_pending := _zip_depth_listeners.has(url)
  if not already_pending:
    _zip_depth_listeners[url] = []
  _zip_depth_listeners[url].append(self)
  if already_pending:
    return
  var img: Image = null
  if tex is Image:
    img = tex
  elif tex is Texture2D:
    img = tex.get_image()
  if not img:
    print("[ZIPDEPTH] could not extract Image from ", typeof(tex), " for ", url)
    return
  var dup: Image = img.duplicate()
  if dup.is_compressed():
    dup.decompress()
  dup.clear_mipmaps()
  dup.convert(Image.FORMAT_RGB8)
  dup.resize(320, 192, Image.INTERPOLATE_BILINEAR)
  var rgb_bytes: PackedByteArray = dup.get_data()
  print("[ZIPDEPTH] submitting ", url, " bytes=", rgb_bytes.size())
  if rgb_bytes.size() == 320 * 192 * 3:
    _zip_depth_plugin.call("estimateDepthAsync", url, rgb_bytes)

func _build_3d_gallery_frame(w: float, h: float) -> void:
  # Hide the redundant original black frame inside WallItem so there is only ONE clean frame
  var parent_node := get_parent()
  if parent_node and parent_node.has_node("Frame"):
    parent_node.get_node("Frame").visible = false

  if has_node("GalleryFrame3D"):
    get_node("GalleryFrame3D").queue_free()

  if not _frame_steel_mat:
    _frame_steel_mat = StandardMaterial3D.new()
    _frame_steel_mat.albedo_color = Color(0.82, 0.84, 0.87, 1.0)
    _frame_steel_mat.metallic = 0.86
    _frame_steel_mat.roughness = 0.28

  var froot := Node3D.new()
  froot.name = "GalleryFrame3D"
  add_child(froot)

  # Single sleek brushed stainless steel frame wrapping directly around the artwork edge
  var rim_w := 0.042
  var rim_h := 0.046 # 4.6cm deep gallery shadowbox lip
  var y_mid := rim_h * 0.5 - 0.014

  var top_bar := MeshInstance3D.new()
  var tb := BoxMesh.new()
  tb.size = Vector3(w + rim_w * 2.0, rim_h, rim_w)
  tb.material = _frame_steel_mat
  top_bar.mesh = tb
  top_bar.position = Vector3(0, y_mid, -(h + rim_w) * 0.5)
  froot.add_child(top_bar)

  var bot_bar := MeshInstance3D.new()
  bot_bar.mesh = tb
  bot_bar.position = Vector3(0, y_mid, (h + rim_w) * 0.5)
  froot.add_child(bot_bar)

  var left_bar := MeshInstance3D.new()
  var lb := BoxMesh.new()
  lb.size = Vector3(rim_w, rim_h, h)
  lb.material = _frame_steel_mat
  left_bar.mesh = lb
  left_bar.position = Vector3(-(w + rim_w) * 0.5, y_mid, 0)
  froot.add_child(left_bar)

  var right_bar := MeshInstance3D.new()
  right_bar.mesh = lb
  right_bar.position = Vector3((w + rim_w) * 0.5, y_mid, 0)
  froot.add_child(right_bar)

func _on_image_complete(files, _ctx):
  if files.has(title):
    var data = ExhibitFetcher.get_result(title)
    if data:
      ExhibitFetcher.images_complete.disconnect(_on_image_complete)
      ExhibitFetcher.commons_images_complete.disconnect(_on_image_complete)
      _set_image(data)

func _localize_license(raw_license: String) -> String:
  var s = raw_license.strip_edges()
  var lower = s.to_lower()
  if lower == "public domain" or lower == "pd":
    return "公有领域"
  elif lower == "cc0" or lower.begins_with("cc0 "):
    return "CC0（放弃版权）"
  elif lower.begins_with("cc by-sa"):
    return s.replace("CC BY-SA", "知识共享署名-相同方式共享")
  elif lower.begins_with("cc by-nc-sa"):
    return s.replace("CC BY-NC-SA", "知识共享署名-非商业性使用-相同方式共享")
  elif lower.begins_with("cc by-nd"):
    return s.replace("CC BY-ND", "知识共享署名-禁止演绎")
  elif lower.begins_with("cc by"):
    return s.replace("CC BY", "知识共享署名")
  elif lower == "no restrictions":
    return "无版权限制"
  elif lower == "fal":
    return "自由艺术协议"
  elif lower == "gfdl":
    return "GNU 自由文档协议"
  elif lower == "fair use":
    return "合理使用"
  return s

func _localize_artist(raw_artist: String) -> String:
  var s = Util.strip_html(raw_artist).strip_edges()
  var lower = s.to_lower()
  if s == "" or lower == "unknown" or lower == "unknown author" or lower == "not specified":
    return "未知作者"
  elif lower == "anonymous":
    return "匿名"
  elif lower == "self-photographed" or lower == "own work":
    return "上传者自摄"
  return s

func _has_english_letters(s: String) -> bool:
  var re = RegEx.new()
  re.compile("[A-Za-z]{2,}")
  return re.search(s) != null

func _has_chinese_chars(s: String) -> bool:
  var re = RegEx.new()
  re.compile("[\\u4e00-\\u9fff]")
  return re.search(s) != null

func _should_translate_caption(s: String) -> bool:
  var locale = TranslationServer.get_locale()
  if not locale.begins_with("zh"):
    return false
  var cleaned = s.strip_edges()
  if cleaned == "":
    return false
  # Translate if it has English words and no Chinese characters yet
  return _has_english_letters(cleaned) and not _has_chinese_chars(cleaned)

func _rebuild_label_text(caption: String):
  if _attribution_line != "":
    text = caption + "\n" + _attribution_line
  else:
    text = caption
  var label = $Label
  if is_instance_valid(label):
    label.text = text
    call_deferred("_update_text_plate")

func _request_zh_caption_translation(original_caption: String):
  var clean_query = original_caption.replace("_", " ").strip_edges()
  if _zh_translation_cache.has(clean_query):
    _rebuild_label_text(_zh_translation_cache[clean_query])
    return

  var req = HTTPRequest.new()
  req.timeout = 8.0
  add_child(req)
  req.request_completed.connect(func(result, response_code, _headers, body):
    req.queue_free()
    if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
      return
    var json_str = body.get_string_from_utf8()
    var parsed = JSON.parse_string(json_str)
    if typeof(parsed) != TYPE_ARRAY or parsed.size() == 0:
      return
    var segments = parsed[0]
    if typeof(segments) != TYPE_ARRAY:
      return
    var translated = ""
    for seg in segments:
      if typeof(seg) == TYPE_ARRAY and seg.size() > 0 and typeof(seg[0]) == TYPE_STRING:
        translated += seg[0]
    translated = translated.strip_edges()
    if translated != "" and is_instance_valid(self):
      if _zh_translation_cache.size() > 300:
        _zh_translation_cache.clear()
      _zh_translation_cache[clean_query] = translated
      _rebuild_label_text(translated)
  )
  var url = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=zh-CN&dt=t&q=" + clean_query.uri_encode()
  req.request(url)

func _set_image(data):
  # ensure this wasn't handled after free
  var label = $Label
  if is_instance_valid(label) and (data.has("license_short_name") or data.has("artist")):
    var parts = []
    if data.has("license_short_name") and str(data.license_short_name).strip_edges() != "":
      parts.append("协议：" + _localize_license(str(data.license_short_name)))
    if data.has("artist") and str(data.artist).strip_edges() != "":
      parts.append("作者：" + _localize_artist(str(data.artist)))
    _attribution_line = " · ".join(parts)
    _rebuild_label_text(_caption_raw)

  if data.has("src"):
    image_url = Util.normalize_url(data.src)
    DataManager.loaded_image.connect(_on_image_loaded)
    DataManager.request_image(data.src)

func set_relief_depth(val: float) -> void:
  if material_override is ShaderMaterial:
    material_override.set_shader_parameter("relief_depth", val)

# Called when the node enters the scene tree for the first time.
func _ready():
  add_to_group("relief_painting")
  if not plate_style:
    pass
  elif plate_style == "white":
    $Label.modulate = text_black
    $Label.outline_modulate = text_clear
    $Label/Plate.material_override = plate_white
  elif plate_style == "black":
    $Label.modulate = text_white
    $Label.outline_modulate = text_black
    $Label/Plate.material_override = plate_black

func init(_title, _text, _plate_style = null):
  _caption_raw = Util.strip_markup(_text)
  text = _caption_raw
  title = _title
  plate_style = _plate_style

  if _should_translate_caption(_caption_raw):
    call_deferred("_request_zh_caption_translation", _caption_raw)

  var data = ExhibitFetcher.get_result(title)
  if data:
    _set_image(data)
  else:
    ExhibitFetcher.images_complete.connect(_on_image_complete)
    ExhibitFetcher.commons_images_complete.connect(_on_image_complete)
