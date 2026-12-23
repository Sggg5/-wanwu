extends Node3D

@onready var tracks = [
  preload("res://assets/sound/Music/MoAT Track 1 - Waiting on the Weather.ogg"),
  preload("res://assets/sound/Music/MoAT Track 2 - Comfort on the way.ogg"),
  preload("res://assets/sound/Music/MoAT Track 3 - Life is Older Than You Knew.ogg"),
  preload("res://assets/sound/Music/MoAT Track 4 - Blue Sky Inside.ogg"),
  preload("res://assets/sound/Music/MoAT Track 5 - Waiting for a ride.ogg"),
  preload("res://assets/sound/Music/MoAT Track 6 - Memory In Passing.ogg"),
  preload("res://assets/sound/Music/MoAT Track 7 - Blue Sky Outside.ogg"),
  preload("res://assets/sound/Music/MoAT Track 8 - Stillness After Closing.ogg"),
  preload("res://assets/sound/Music/Extra_01_Satie_Gymnopedie_No1.ogg"),
  preload("res://assets/sound/Music/Extra_02_Satie_Gymnopedie_No3.ogg"),
  preload("res://assets/sound/Music/Extra_03_Debussy_Clair_de_lune.ogg"),
]

@export var min_space_start: float = 1.5
@export var min_space: float = 4.0
@export var max_space: float = 8.0
var last_track = null

func _ready() -> void:
  var wait_time = randf_range(min_space_start, 3.0)
  if OS.is_debug_build():
    print("waiting for first track. time=", wait_time)
  get_tree().create_timer(wait_time).timeout.connect(_play_track)
  $AudioStreamPlayer.finished.connect(_reset_timer)

func _play_track():
  var track_idx
  if last_track == null:
    track_idx = randi() % len(tracks)
  else: 
   track_idx = (last_track + (randi() % (len(tracks) - 1))) % len(tracks)
  last_track = track_idx

  if OS.is_debug_build():
    print("playing music. track #", track_idx)

  $AudioStreamPlayer.stream = tracks[track_idx]
  $AudioStreamPlayer.seek(0.0)
  $AudioStreamPlayer.play()

func _reset_timer():
  var wait_time = randf_range(min_space, max_space)
  if OS.is_debug_build():
    print("waiting for next track. time=", wait_time)
  get_tree().create_timer(wait_time).timeout.connect(_play_track)
