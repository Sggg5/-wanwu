extends HBoxContainer

const LANG_OPTIONS = [
  {"code": "zh", "label": "简体中文"},
  {"code": "en", "label": "English"},
]

var _buttons: Dictionary = {}

func _ready():
  GlobalMenuEvents.set_language.connect(_on_set_language)
  for opt in LANG_OPTIONS:
    var btn = Button.new()
    btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
    var code: String = opt["code"]
    btn.pressed.connect(func():
      LanguageManager.set_locale(code)
      _refresh_buttons(code)
    )
    add_child(btn)
    _buttons[code] = btn
  _refresh_buttons(LanguageManager.get_locale())

func _refresh_buttons(active_code: String) -> void:
  for opt in LANG_OPTIONS:
    var code: String = opt["code"]
    var label: String = opt["label"]
    var btn: Button = _buttons[code]
    btn.text = ("✓ " + label) if code == active_code else label

func _on_set_language(language: String) -> void:
  _refresh_buttons(language)
