@tool
extends MeshInstance3D

@export_multiline var text = "[Replace me]"

func _ready() -> void:
  _apply_translated_text()
  if not Engine.is_editor_hint():
    _generate_mipmaps()
    GlobalMenuEvents.set_language.connect(_on_language_changed)

func _apply_translated_text() -> void:
  var rich = $SubViewport/Control/RichTextLabel
  var locale = TranslationServer.get_locale()
  if locale.begins_with("zh") and text.contains("Welcome to the Museum of All Things"):
    rich.text = "[b]欢迎来到万物博物馆[/b]\n\n这是一座可以按自己节奏自由漫游的无限博物馆。\n\n[b]大厅与导览[/b]\n\n你当前位于入口大厅。按下手柄 Y / B 键或菜单键，可随时打开菜单并返回大厅。\n\n大厅分为八大展翼（科技、文化、科学、地理、艺术、人物、历史、媒体），墙面地图标示了各展区方向，走进任意走廊即可进入展厅。"
  elif locale.begins_with("zh") and text.contains("Museum Exhibits"):
    rich.text = "[b]如何浏览展览[/b]\n\n每间展厅由百科与开放馆藏实时生成，推开门即可无限漫游。想直达某个主题，可前往大厅尽头的“搜索终端”输入中文拼音或关键词。\n\n[b]手柄操作[/b]\n• 左扳机：瞬移传送\n• 左摇杆：自由行走\n• 右摇杆：视角转向\n• Y / B 键：打开菜单\n\n[b]手势操作[/b]\n• 左手捏合：点按 / 移动\n• 右手捏合拖动：旋转视角\n• 轻点左手腕表“菜单”：打开菜单"
  else:
    rich.text = tr(text)

func _on_language_changed(_lang: String = "") -> void:
  _apply_translated_text()
  _generate_mipmaps()

func _generate_mipmaps(_lang: String = "") -> void:
  $SubViewport.render_target_update_mode = SubViewport.UPDATE_ONCE
  MipmapThread.get_viewport_texture_with_mipmaps($SubViewport, func(texture):
    $Sprite3D.texture = texture
  )
