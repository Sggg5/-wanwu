extends VBoxContainer

signal resume

var _data_ns = "data"
var _loaded_settings = false

func _on_back_pressed():
  _save_settings()
  emit_signal("resume")

func _ready():
  CacheControl.cache_size_result.connect(_show_cache_size)
  _add_data_source_selector()
  var settings = SettingsManager.get_settings(_data_ns)
  _loaded_settings = true
  if settings:
    $CacheOptions/CheckBox.button_pressed = settings.auto_limit_cache
    $CacheOptions/CacheSizeLimit.value = settings.get("cache_limit_size", 4e9) / 1e9
    $CacheOptions/CacheSizeLimit.editable = settings.auto_limit_cache

const DATA_SOURCES = [
  {"id": "auto",     "label": "自动（维基优先 → 百度兜底）"},
  {"id": "openmeme", "label": "热梗博物馆（离线 438 典藏 · 多源）"},
  {"id": "wiki",     "label": "仅维基百科"},
  {"id": "baidu",    "label": "仅百度百科（国内直连）"},
  {"id": "cma",      "label": "克利夫兰艺术博物馆（CC0 真迹）"},
]

func _add_data_source_selector():
  if has_node("DataSourceOptions"):
    return
  var container = VBoxContainer.new()
  container.name = "DataSourceOptions"
  var spacer = Label.new()
  spacer.text = "\n"
  container.add_child(spacer)

  var label = Label.new()
  label.text = "百科与馆藏数据源（点击直接切换）"
  container.add_child(label)

  var btns: Array[Button] = []
  var refresh = func():
    var active = ExhibitFetcher.get_data_source()
    for i in range(btns.size()):
      var prefix = "✓ " if DATA_SOURCES[i]["id"] == active else "   "
      btns[i].text = prefix + DATA_SOURCES[i]["label"]

  for i in range(DATA_SOURCES.size()):
    var btn = Button.new()
    btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
    var src_id: String = DATA_SOURCES[i]["id"]
    btn.pressed.connect(func():
      ExhibitFetcher.set_data_source(src_id)
      refresh.call()
    )
    btns.append(btn)
    container.add_child(btn)

  refresh.call()
  add_child(container)
  move_child(container, 1)

func _save_settings():
  SettingsManager.save_settings(_data_ns, _create_settings_obj())

func _check_box_toggled(toggled_on: bool):
  $CacheOptions/CacheSizeLimit.editable = toggled_on

func _create_settings_obj():
  return {
    "auto_limit_cache": $CacheOptions/CheckBox.button_pressed,
    "cache_limit_size": int($CacheOptions/CacheSizeLimit.value * 1e9),
    "data_source": ExhibitFetcher.get_data_source()
  }

func _on_visibility_changed():
  if visible:
    _refresh_cache_label()
  if _loaded_settings and not visible:
    _save_settings()

func _refresh_cache_label():
  $CacheOptions/CacheLabel.text = TranslationServer.translate("Cache (calculating size...)")
  CacheControl.calculate_cache_size()

func _show_cache_size(result):
  $CacheOptions/CacheLabel.text = TranslationServer.translate("Cache (%3.2f GB)") % [result / 1000000000.0]

func _on_clear_cache_pressed():
  CacheControl.clear_cache()
  _refresh_cache_label()

func _on_cache_size_limit_value_changed(value: float):
  $CacheOptions/CacheSizeLimitValue.text = "%d Gb" % int(value)
