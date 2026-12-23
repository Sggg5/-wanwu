extends Node

signal style_changed(style_id)

const _settings_ns = "arch_style"

const STYLES = [
  {
    "id": "modern",
    "label": "现代美术馆",
    "use_orig_textures": false,
    "wall": Color(0.93, 0.92, 0.89, 1.0),
    "flat_wall": Color(0.91, 0.90, 0.87, 1.0),
    "floor": Color(0.72, 0.67, 0.60, 1.0),
    "floor_roughness": 0.62,
    "stair": Color(0.68, 0.63, 0.56, 1.0),
    "stair_roughness": 0.64,
    "tile": Color(0.84, 0.82, 0.78, 1.0),
    "marble": Color(0.87, 0.84, 0.80, 1.0),
    "carpet": Color(0.49, 0.48, 0.45, 1.0),
    "accent_wall": Color(0.56, 0.36, 0.31, 1.0),
    "ceiling": Color(0.89, 0.88, 0.85, 1.0),
    "metal": Color(0.14, 0.15, 0.17, 1.0),
    "ambient_energy": 0.36,
    "ambient_color": Color(1.0, 0.98, 0.94, 1.0)
  },
  {
    "id": "classic",
    "label": "经典原版",
    "use_orig_textures": true,
    "wall": Color(1.0, 1.0, 1.0, 1.0),
    "flat_wall": Color(1.0, 1.0, 1.0, 1.0),
    "floor": Color(1.0, 1.0, 1.0, 1.0),
    "floor_roughness": 0.1,
    "stair": Color(1.0, 1.0, 1.0, 1.0),
    "stair_roughness": 0.1,
    "tile": Color(1.0, 1.0, 1.0, 1.0),
    "marble": Color(1.0, 1.0, 1.0, 1.0),
    "carpet": Color(1.0, 1.0, 1.0, 1.0),
    "accent_wall": Color(1.0, 1.0, 1.0, 1.0),
    "ceiling": Color(0.95, 0.95, 0.95, 1.0),
    "metal": Color(0.08, 0.08, 0.08, 1.0),
    "ambient_energy": 0.25,
    "ambient_color": Color(1.0, 1.0, 1.0, 1.0)
  },
  {
    "id": "wabi",
    "label": "东方侘寂",
    "use_orig_textures": false,
    "wall": Color(0.90, 0.88, 0.83, 1.0),
    "flat_wall": Color(0.88, 0.85, 0.80, 1.0),
    "floor": Color(0.45, 0.46, 0.45, 1.0),
    "floor_roughness": 0.78,
    "stair": Color(0.40, 0.42, 0.41, 1.0),
    "stair_roughness": 0.80,
    "tile": Color(0.54, 0.55, 0.53, 1.0),
    "marble": Color(0.79, 0.77, 0.74, 1.0),
    "carpet": Color(0.39, 0.40, 0.36, 1.0),
    "accent_wall": Color(0.26, 0.31, 0.32, 1.0),
    "ceiling": Color(0.86, 0.84, 0.79, 1.0),
    "metal": Color(0.17, 0.15, 0.13, 1.0),
    "ambient_energy": 0.32,
    "ambient_color": Color(0.99, 0.96, 0.90, 1.0)
  },
  {
    "id": "dark",
    "label": "暗夜画廊",
    "use_orig_textures": false,
    "wall": Color(0.20, 0.22, 0.25, 1.0),
    "flat_wall": Color(0.18, 0.20, 0.23, 1.0),
    "floor": Color(0.14, 0.15, 0.18, 1.0),
    "floor_roughness": 0.58,
    "stair": Color(0.12, 0.13, 0.16, 1.0),
    "stair_roughness": 0.60,
    "tile": Color(0.19, 0.20, 0.24, 1.0),
    "marble": Color(0.25, 0.27, 0.31, 1.0),
    "carpet": Color(0.15, 0.15, 0.17, 1.0),
    "accent_wall": Color(0.32, 0.19, 0.21, 1.0),
    "ceiling": Color(0.11, 0.12, 0.14, 1.0),
    "metal": Color(0.08, 0.08, 0.10, 1.0),
    "ambient_energy": 0.22,
    "ambient_color": Color(0.90, 0.93, 0.98, 1.0)
  }
]

var current_style_id = "modern"

var _mat_wall: StandardMaterial3D
var _mat_flat_wall: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_wood2: StandardMaterial3D
var _mat_tile: StandardMaterial3D
var _mat_marble: StandardMaterial3D
var _mat_marble21: StandardMaterial3D
var _mat_carpet: StandardMaterial3D
var _mat_red_wall: StandardMaterial3D
var _mat_ceiling: StandardMaterial3D
var _mat_black: StandardMaterial3D

var _orig_wood_tex: Texture2D
var _orig_wood2_tex: Texture2D
var _orig_tile_tex: Texture2D
var _orig_marble_tex: Texture2D
var _orig_marble21_tex: Texture2D
var _orig_carpet_tex: Texture2D
var _orig_red_wall_tex: Texture2D

func _ready():
  _mat_wall = load("res://assets/textures/white.tres") as StandardMaterial3D
  _mat_flat_wall = load("res://assets/textures/flat_white.tres") as StandardMaterial3D
  _mat_wood = load("res://assets/textures/wood.tres") as StandardMaterial3D
  _mat_wood2 = load("res://assets/textures/wood_2.tres") as StandardMaterial3D
  _mat_tile = load("res://assets/textures/tile82.tres") as StandardMaterial3D
  _mat_marble = load("res://assets/textures/marble.tres") as StandardMaterial3D
  _mat_marble21 = load("res://assets/textures/marble21.tres") as StandardMaterial3D
  _mat_carpet = load("res://assets/textures/carpet.tres") as StandardMaterial3D
  _mat_red_wall = load("res://assets/textures/red_wall.tres") as StandardMaterial3D
  _mat_ceiling = load("res://assets/textures/ceiling.tres") as StandardMaterial3D
  _mat_black = load("res://assets/textures/black.tres") as StandardMaterial3D

  # Cache original textures so Classic restores them identically
  if _mat_wood: _orig_wood_tex = _mat_wood.albedo_texture
  if _mat_wood2: _orig_wood2_tex = _mat_wood2.albedo_texture
  if _mat_tile: _orig_tile_tex = _mat_tile.albedo_texture
  if _mat_marble: _orig_marble_tex = _mat_marble.albedo_texture
  if _mat_marble21: _orig_marble21_tex = _mat_marble21.albedo_texture
  if _mat_carpet: _orig_carpet_tex = _mat_carpet.albedo_texture
  if _mat_red_wall: _orig_red_wall_tex = _mat_red_wall.albedo_texture

  var loaded = SettingsManager.get_settings(_settings_ns)
  if loaded and loaded.has("style_id"):
    apply_style(str(loaded.style_id), false)
  else:
    apply_style("modern", false)

func get_style_index() -> int:
  for i in range(STYLES.size()):
    if STYLES[i].id == current_style_id:
      return i
  return 0

func apply_style_by_index(idx: int):
  if idx >= 0 and idx < STYLES.size():
    apply_style(STYLES[idx].id, true)

func _apply_surface(mat: StandardMaterial3D, orig_tex: Texture2D, use_orig: bool, color: Color, roughness: float, metallic: float = 0.0):
  if not mat:
    return
  mat.albedo_texture = orig_tex if use_orig else null
  mat.albedo_color = color
  mat.roughness = roughness
  mat.metallic = metallic
  # Eliminate fake plastic emission glow on wood floors/stairs when using curated palettes
  mat.emission_enabled = use_orig
  mat.emission_energy_multiplier = 0.11 if use_orig else 0.0

func apply_style(style_id: String, save: bool = true):
  var chosen = STYLES[0]
  for s in STYLES:
    if s.id == style_id:
      chosen = s
      break

  current_style_id = chosen.id
  var use_orig: bool = chosen.use_orig_textures

  if _mat_wall:
    _mat_wall.albedo_color = chosen.wall
    _mat_wall.roughness = 0.90
  if _mat_flat_wall:
    _mat_flat_wall.albedo_color = chosen.flat_wall
    _mat_flat_wall.roughness = 0.88
  if _mat_ceiling:
    _mat_ceiling.albedo_color = chosen.ceiling
    _mat_ceiling.roughness = 0.94
  if _mat_black:
    _mat_black.albedo_color = chosen.metal
    _mat_black.roughness = 0.45
    _mat_black.metallic = 0.35

  # Unify floor, stairs, railings, tiles, marble, carpet and accent walls into one cohesive palette
  _apply_surface(_mat_wood, _orig_wood_tex, use_orig, chosen.floor, chosen.floor_roughness, 0.25 if use_orig else 0.0)
  _apply_surface(_mat_wood2, _orig_wood2_tex, use_orig, chosen.stair, chosen.stair_roughness, 0.15 if use_orig else 0.0)
  _apply_surface(_mat_tile, _orig_tile_tex, use_orig, chosen.tile, 0.65, 0.02)
  _apply_surface(_mat_marble, _orig_marble_tex, use_orig, chosen.marble, 0.52, 0.04)
  _apply_surface(_mat_marble21, _orig_marble21_tex, use_orig, chosen.marble, 0.52, 0.04)
  _apply_surface(_mat_carpet, _orig_carpet_tex, use_orig, chosen.carpet, 0.96, 0.0)
  _apply_surface(_mat_red_wall, _orig_red_wall_tex, use_orig, chosen.accent_wall, 0.88, 0.0)

  var env = GraphicsManager.get_env()
  if env:
    env.ambient_light_color = chosen.ambient_color
    env.ambient_light_energy = chosen.ambient_energy

  if save:
    SettingsManager.save_settings(_settings_ns, {"style_id": current_style_id})
  emit_signal("style_changed", current_style_id)
