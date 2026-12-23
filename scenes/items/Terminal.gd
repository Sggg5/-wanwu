extends Node3D

func _ready() -> void:
  # Built-in Chinese Pinyin IME is rendered directly on TerminalMenu inside Viewport2Din3D
  if has_node("VirtualKeyboard"):
    $VirtualKeyboard.visible = false
