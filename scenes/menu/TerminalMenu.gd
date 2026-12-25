extends Control

signal resume

const IME_URL = "https://inputtools.google.com/request?text=%s&itc=zh-t-i0-pinyin&num=6&cp=0&cs=1&ie=utf-8&oe=utf-8"
const KH_FONT: FontFile = preload("res://assets/fonts/KingHwaOldSong/KingHwa_OldSong.ttf")

var _pinyin_mode: bool = true
var _pinyin_buf: String = ""
var _candidates: Array[String] = []
var _candidate_lengths: Array[int] = []
var _pending_req: bool = false
var _last_queried: String = ""
var _request_token: int = 0

var _ime_http: HTTPRequest
var _debounce_timer: Timer
var _pinyin_label: Label
var _cand_row: HBoxContainer
var _mode_btn: Button
var _space_btn: Button
var _title_edit: LineEdit
var _search_btn: Button

func _ready() -> void:
  GlobalMenuEvents.open_terminal_menu.connect(reset)
  GlobalMenuEvents.terminal_result_ready.connect(_on_terminal_result_ready)
  GlobalMenuEvents.ui_cancel_pressed.connect(_resume)
  GlobalMenuEvents.ui_accept_pressed.connect(_handle_accept)
  ExhibitFetcher.search_complete.connect(_show_page_result)
  ExhibitFetcher.random_complete.connect(_show_page_result)

  _title_edit = $MarginContainer/SearchPage/ExhibitTitle
  _search_btn = $MarginContainer/SearchPage/ActionRow/SearchExhibit
  _add_openmeme_button()
  _build_pinyin_keyboard()
  reset()

func _add_openmeme_button() -> void:
  var start_page: VBoxContainer = $MarginContainer/StartPage
  if start_page.has_node("OpenMemeBtn"):
    return
  var btn := Button.new()
  btn.name = "OpenMemeBtn"
  btn.text = "进入热梗博物馆（438 典藏）"
  _style_button(btn, Color(1, 0.96, 0.88, 0.94), Color(1, 0.92, 0.76, 1.0), 26)
  btn.pressed.connect(func():
    GlobalMenuEvents.emit_reset_custom_door()
    var first_meme: String = "抽象（万物皆可抽象）"
    _on_terminal_result_ready(false, first_meme)
  )
  start_page.add_child(btn)

func _make_key_style(bg: Color, border: Color) -> StyleBoxFlat:
  var sb := StyleBoxFlat.new()
  sb.bg_color = bg
  sb.border_color = border
  sb.set_border_width_all(1)
  sb.set_corner_radius_all(10)
  sb.content_margin_left = 4
  sb.content_margin_right = 4
  sb.content_margin_top = 6
  sb.content_margin_bottom = 6
  return sb

func _style_button(btn: Button, bg: Color, hover_bg: Color, font_size: int = 24) -> void:
  btn.add_theme_font_override("font", KH_FONT)
  btn.add_theme_font_size_override("font_size", font_size)
  btn.add_theme_color_override("font_color", Color(0.08, 0.09, 0.12, 1))
  btn.add_theme_color_override("font_hover_color", Color(0.04, 0.05, 0.08, 1))
  btn.add_theme_color_override("font_pressed_color", Color(0.06, 0.25, 0.48, 1))
  btn.add_theme_stylebox_override("normal", _make_key_style(bg, Color(0.1, 0.12, 0.16, 0.18)))
  btn.add_theme_stylebox_override("hover", _make_key_style(hover_bg, Color(0.18, 0.52, 0.86, 0.72)))
  btn.add_theme_stylebox_override("focus", _make_key_style(hover_bg, Color(0.18, 0.52, 0.86, 0.72)))
  btn.add_theme_stylebox_override("pressed", _make_key_style(Color(0.80, 0.90, 0.99, 0.98), Color(0.12, 0.45, 0.82, 0.92)))

func _build_pinyin_keyboard() -> void:
  var search_page: VBoxContainer = $MarginContainer/SearchPage
  if search_page.has_node("ChineseIMEBox"):
    return

  _ime_http = HTTPRequest.new()
  _ime_http.timeout = 4.0
  _ime_http.request_completed.connect(_on_ime_completed)
  add_child(_ime_http)

  _debounce_timer = Timer.new()
  _debounce_timer.one_shot = true
  _debounce_timer.wait_time = 0.09
  _debounce_timer.timeout.connect(_query_ime_now)
  add_child(_debounce_timer)

  var box := VBoxContainer.new()
  box.name = "ChineseIMEBox"
  box.add_theme_constant_override("separation", 8)

  # Pinyin buffer display line
  _pinyin_label = Label.new()
  _pinyin_label.add_theme_font_override("font", KH_FONT)
  _pinyin_label.add_theme_font_size_override("font_size", 24)
  _pinyin_label.add_theme_color_override("font_color", Color(0.14, 0.36, 0.62, 1))
  _pinyin_label.text = "拼音模式：请点按下方字母键输入拼音"
  box.add_child(_pinyin_label)

  # Live candidate buttons row
  _cand_row = HBoxContainer.new()
  _cand_row.add_theme_constant_override("separation", 6)
  _cand_row.custom_minimum_size = Vector2(0, 50)
  for i in range(6):
    var cb := Button.new()
    cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    cb.text = ""
    cb.visible = false
    _style_button(cb, Color(0.92, 0.95, 0.99, 0.96), Color(0.84, 0.92, 1.0, 1.0), 24)
    var idx := i
    cb.pressed.connect(func(): _commit_candidate(idx))
    _cand_row.add_child(cb)
  box.add_child(_cand_row)

  # QWERTY rows
  var rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
  for r_idx in range(rows.size()):
    var row_str: String = rows[r_idx]
    var hbox := HBoxContainer.new()
    hbox.add_theme_constant_override("separation", 6)
    hbox.alignment = BoxContainer.ALIGNMENT_CENTER
    for c_idx in range(row_str.length()):
      var ch := row_str[c_idx]
      var kbtn := Button.new()
      kbtn.text = ch.to_upper()
      kbtn.custom_minimum_size = Vector2(56, 54)
      kbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
      _style_button(kbtn, Color(1, 1, 1, 0.88), Color(0.93, 0.97, 1.0, 1.0), 24)
      var captured := ch
      kbtn.pressed.connect(func(): _on_key_pressed(captured))
      hbox.add_child(kbtn)
    box.add_child(hbox)

  # Utility row: 中/EN, 空格/选词, 退格, 清空
  var ctrl := HBoxContainer.new()
  ctrl.add_theme_constant_override("separation", 8)

  _mode_btn = Button.new()
  _mode_btn.text = "中 / EN"
  _mode_btn.custom_minimum_size = Vector2(115, 52)
  _mode_btn.pressed.connect(_toggle_mode)
  _style_button(_mode_btn, Color(0.87, 0.92, 0.98, 0.95), Color(0.78, 0.87, 0.98, 1.0), 22)
  ctrl.add_child(_mode_btn)

  _space_btn = Button.new()
  _space_btn.text = "空格 / 选首词"
  _space_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
  _space_btn.custom_minimum_size = Vector2(0, 52)
  _space_btn.pressed.connect(_on_space_pressed)
  _style_button(_space_btn, Color(1, 1, 1, 0.88), Color(0.90, 0.95, 1.0, 1.0), 22)
  ctrl.add_child(_space_btn)

  var bs_btn := Button.new()
  bs_btn.text = "退格"
  bs_btn.custom_minimum_size = Vector2(105, 52)
  bs_btn.pressed.connect(_on_backspace_pressed)
  _style_button(bs_btn, Color(0.96, 0.93, 0.91, 0.95), Color(0.98, 0.88, 0.86, 1.0), 22)
  ctrl.add_child(bs_btn)

  var clr_btn := Button.new()
  clr_btn.text = "清空"
  clr_btn.custom_minimum_size = Vector2(90, 52)
  clr_btn.pressed.connect(_on_clear_pressed)
  _style_button(clr_btn, Color(0.95, 0.95, 0.96, 0.95), Color(0.90, 0.90, 0.93, 1.0), 22)
  ctrl.add_child(clr_btn)

  box.add_child(ctrl)

  # Insert right above ActionRow
  search_page.add_child(box)
  search_page.move_child(box, search_page.get_node("ActionRow").get_index())

func _toggle_mode() -> void:
  if _pinyin_buf.length() > 0:
    _title_edit.text += _pinyin_buf
    _clear_pinyin()
  _pinyin_mode = not _pinyin_mode
  _update_status_label()

func _on_key_pressed(ch: String) -> void:
  if _pinyin_mode:
    _pinyin_buf += ch
    _update_status_label()
    _debounce_timer.start()
  else:
    _title_edit.text += ch

func _on_space_pressed() -> void:
  if _pinyin_mode and _pinyin_buf.length() > 0:
    if _candidates.size() > 0:
      _commit_candidate(0)
    else:
      _title_edit.text += _pinyin_buf
      _clear_pinyin()
  else:
    _title_edit.text += " "

func _on_backspace_pressed() -> void:
  if _pinyin_mode and _pinyin_buf.length() > 0:
    _pinyin_buf = _pinyin_buf.substr(0, _pinyin_buf.length() - 1)
    _update_status_label()
    if _pinyin_buf.length() > 0:
      _debounce_timer.start()
    else:
      _clear_candidates()
  elif _title_edit.text.length() > 0:
    _title_edit.text = _title_edit.text.substr(0, _title_edit.text.length() - 1)

func _on_clear_pressed() -> void:
  _clear_pinyin()
  _title_edit.text = ""

func _clear_pinyin() -> void:
  _pinyin_buf = ""
  _debounce_timer.stop()
  _clear_candidates()
  _update_status_label()

func _clear_candidates() -> void:
  _candidates.clear()
  _candidate_lengths.clear()
  for child in _cand_row.get_children():
    child.visible = false
    child.text = ""

func _update_status_label() -> void:
  if not _pinyin_mode:
    _pinyin_label.text = "英文模式：点按字母直接输入（点“中 / EN”切回中文）"
    _space_btn.text = "空格"
  elif _pinyin_buf.length() == 0:
    _pinyin_label.text = "拼音模式：请点按下方字母键输入拼音"
    _space_btn.text = "空格 / 选首词"
  else:
    _pinyin_label.text = "拼音：" + _pinyin_buf
    _space_btn.text = "选首词 / 空格"

func _query_ime_now() -> void:
  if _pinyin_buf.is_empty():
    return
  if _pending_req:
    _ime_http.cancel_request()
    _pending_req = false
  _request_token += 1
  _last_queried = _pinyin_buf
  var url = IME_URL % _pinyin_buf.uri_encode()
  var err = _ime_http.request(url)
  if err == OK:
    _pending_req = true
  else:
    _pinyin_label.text = "拼音：" + _pinyin_buf + "（联想失败，可切换英文）"

func _on_ime_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
  _pending_req = false
  if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
    if _pinyin_buf.length() > 0:
      _pinyin_label.text = "拼音：" + _pinyin_buf + "（网络暂不可用，可切换英文）"
    return
  # If user typed more letters while this request was in flight, wait for newer result
  if _last_queried != _pinyin_buf and _pinyin_buf.length() > 0:
    _query_ime_now()
    return
  if _pinyin_buf.is_empty():
    _clear_candidates()
    return

  var text := body.get_string_from_utf8()
  var parsed = JSON.parse_string(text)
  if typeof(parsed) != TYPE_ARRAY or parsed.size() < 2 or parsed[0] != "SUCCESS":
    return
  var items = parsed[1]
  if typeof(items) != TYPE_ARRAY or items.size() == 0:
    return
  var entry = items[0]
  if typeof(entry) != TYPE_ARRAY or entry.size() < 2:
    return
  var cands = entry[1]
  var meta = entry[3] if entry.size() > 3 and typeof(entry[3]) == TYPE_DICTIONARY else {}
  var matched = meta.get("matched_length", [])

  _candidates.clear()
  _candidate_lengths.clear()
  var buttons = _cand_row.get_children()
  for i in range(buttons.size()):
    var b: Button = buttons[i]
    if i < cands.size():
      var word := str(cands[i])
      var mlen := _pinyin_buf.length()
      if i < matched.size():
        mlen = int(matched[i])
      _candidates.append(word)
      _candidate_lengths.append(mlen)
      b.text = word
      b.visible = true
    else:
      b.visible = false
      b.text = ""

func _commit_candidate(idx: int) -> void:
  if idx < 0 or idx >= _candidates.size():
    return
  var word := _candidates[idx]
  var mlen := _candidate_lengths[idx]
  _title_edit.text += word
  if mlen >= _pinyin_buf.length():
    _clear_pinyin()
  else:
    _pinyin_buf = _pinyin_buf.substr(mlen)
    _update_status_label()
    _debounce_timer.start()

func _resume():
  emit_signal("resume")

func reset():
  $MarginContainer/StartPage/RandomExhibit.disabled = false
  _search_btn.disabled = false
  _clear_pinyin()
  _switch_to_page("StartPage")
  $MarginContainer/StartPage/EnterExhibit.grab_focus()

func _switch_to_page(page):
  for vbox in $MarginContainer.get_children():
    vbox.visible = false
  get_node("MarginContainer/" + page).visible = true

func _go_to_search_page():
  _clear_pinyin()
  _switch_to_page("SearchPage")
  GlobalMenuEvents.emit_reset_custom_door()
  _title_edit.grab_focus()

func _get_random_page():
  $MarginContainer/StartPage/RandomExhibit.disabled = true
  GlobalMenuEvents.emit_reset_custom_door()
  ExhibitFetcher.fetch_random(null)

func _handle_accept():
  if _title_edit.has_focus():
    _search_exhibit()

func _search_exhibit():
  # Auto-commit top Chinese candidate if user hits Confirm directly
  if _pinyin_mode and _pinyin_buf.length() > 0:
    if _candidates.size() > 0:
      _commit_candidate(0)
    else:
      _title_edit.text += _pinyin_buf
      _clear_pinyin()

  var search_text = _title_edit.text.strip_edges()
  if len(search_text) > 0:
    _search_btn.disabled = true
    ExhibitFetcher.fetch_search(search_text, null)

func _show_page_result(page, _ctx):
  _clear_pinyin()
  _title_edit.text = ""
  _on_terminal_result_ready(not page, page)

func _on_terminal_result_ready(error: bool, page: String):
  _search_btn.disabled = false
  if error:
    _switch_to_page("ErrorPage")
    $MarginContainer/ErrorPage/Reset.grab_focus()
  else:
    _switch_to_page("ResultPage")
    GlobalMenuEvents.emit_set_custom_door(page)
    $MarginContainer/ResultPage/ResultLabel.text = "已找到展品：“%s”" % page
    $MarginContainer/ResultPage/Reset.grab_focus()

func _on_reset_pressed():
  reset()
  _resume()
