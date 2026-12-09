class_name LDDialogTextField
extends TextEdit

signal raw_changed(raw: String)

enum TagMode {
	ALWAYS,
	AROUND_CURSOR,
}

const TEXT_COLOR: Color = Color.WHITE
const STYLED_COLOR: Color = Color("#a8c4ff")
const STATUS_COLORS: Dictionary[DialogTags.Status, Color] = {
	DialogTags.Status.VALID: Color(0.39215687, 0.5882353, 0.92941177, 0.8),
	DialogTags.Status.UNCLOSED: Color("#f2c14b"),
	DialogTags.Status.UNKNOWN: Color("#ee6b5f"),
}
const UNDO_MERGE_MSEC: int = 700

var mode: TagMode = TagMode.ALWAYS
var accent: Color = Color.WHITE

var _raw: String = ""
var _display: String = ""
var _map: PackedInt32Array = []
var _hidden: Array[Vector2i] = []
var _tint: Tint = Tint.new()
var _syncing: bool = false
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _last_edit: int = 0
var _reveal_pending: bool = false
var _overlay: RichTextLabel


func _init() -> void:
	syntax_highlighter = _tint
	lines_edited_from.connect(_on_edited.unbind(2))
	caret_changed.connect(_on_caret_changed)
	_overlay = RichTextLabel.new()
	_overlay.bbcode_enabled = true
	_overlay.fit_content = true
	_overlay.scroll_active = false
	_overlay.autowrap_mode = TextServer.AUTOWRAP_OFF
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_meta(&"gdss_mode", GDSS.GdssMode.DISABLE_SELF)
	add_child(_overlay)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		_place_overlay()
		_refresh_tint.call_deferred()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click and not click.pressed and _reveal_pending:
		_reveal_pending = false
		if not has_selection():
			_reveal_at.call_deferred(_raw_caret())
	if event.is_action_pressed(&"ui_redo", true, true):
		_step(_redo, _undo)
		accept_event()
	elif event.is_action_pressed(&"ui_undo", true, true):
		_step(_undo, _redo)
		accept_event()


func get_raw() -> String:
	return _raw


func set_raw(value: String) -> void:
	_raw = value
	_undo.clear()
	_redo.clear()
	_show(value.length())


func _on_edited() -> void:
	if _syncing or text == _display:
		return
	
	var old: String = _display
	var new: String = text
	var prefix: int = 0
	var limit: int = mini(old.length(), new.length())
	while prefix < limit and old[prefix] == new[prefix]:
		prefix += 1
	var suffix: int = 0
	while (
			suffix < limit - prefix
			and old[old.length() - 1 - suffix] == new[new.length() - 1 - suffix]
	):
		suffix += 1
	
	var inserted: String = new.substr(prefix, new.length() - suffix - prefix)
	var removed: PackedInt32Array = _map.slice(prefix, old.length() - suffix)
	var at: int = _raw_at(prefix)
	_remember()
	var raw: String = _raw
	for i: int in range(removed.size() - 1, -1, -1):
		raw = raw.erase(removed[i])
	_raw = raw.insert(at, inserted)
	
	var shifted: Array[Vector2i] = []
	for range_: Vector2i in _hidden:
		var before: int = 0
		for index: int in removed:
			if index < range_.x:
				before += 1
		var offset: int = -before + (inserted.length() if range_.x >= at else 0)
		shifted.append(range_ + Vector2i(offset, offset))
	_compose(shifted)
	raw_changed.emit(_raw)
	if _display != text:
		_show.call_deferred(at + inserted.length())
	elif mode == TagMode.AROUND_CURSOR:
		_reveal_at.call_deferred(at + inserted.length())


func _on_caret_changed() -> void:
	if _syncing or has_selection() or mode != TagMode.AROUND_CURSOR or text != _display:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_reveal_pending = true
		return
	_reveal_at(_raw_caret())


func _reveal_at(caret: int) -> void:
	if text != _display:
		return
	var concealed: Array[Vector2i] = _hidden_for(caret)
	if concealed != _hidden:
		_compose(concealed)
		_apply(caret)
	else:
		_refresh_tint()


func _show(caret: int) -> void:
	_compose(_hidden_for(caret))
	_apply(caret)


func _hidden_for(caret: int) -> Array[Vector2i]:
	var concealed: Array[Vector2i] = []
	if mode != TagMode.AROUND_CURSOR:
		return concealed
	
	var tags: Array[Dictionary] = DialogTags.scan(_raw)
	for tag: Dictionary in tags:
		if tag["status"] != DialogTags.Status.VALID:
			continue
		var partner: int = tag["partner"]
		var span: Vector2i = Vector2i(tag["start"], tag["end"])
		if partner >= 0:
			var other: Dictionary = tags[partner]
			span = Vector2i(mini(span.x, other["start"]), maxi(span.y, other["end"]))
		if caret < span.x or caret > span.y:
			concealed.append(Vector2i(tag["start"], tag["end"]))
	return concealed


func _compose(concealed: Array[Vector2i]) -> void:
	_hidden = concealed
	_display = ""
	_map = PackedInt32Array()
	var next: int = 0
	var i: int = 0
	while i < _raw.length():
		if next < concealed.size() and i == concealed[next].x:
			i = concealed[next].y
			next += 1
			continue
		_display += _raw[i]
		_map.append(i)
		i += 1
	_refresh_tint()


func _apply(caret: int) -> void:
	_syncing = true
	var scroll: float = scroll_vertical
	if text != _display:
		text = _display
	var index: int = _display_at(caret)
	var line: int = _display.substr(0, index).count("\n")
	set_caret_line(line, false)
	set_caret_column(index - (_display.rfind("\n", index - 1) + 1 if line > 0 else 0), false)
	scroll_vertical = scroll
	_syncing = false
	_refresh_tint()


func _refresh_tint() -> void:
	var colors: Array[Color] = []
	colors.resize(_raw.length())
	colors.fill(TEXT_COLOR)
	var tags: Array[Dictionary] = DialogTags.scan(_raw)
	for tag: Dictionary in tags:
		var partner: int = tag["partner"]
		if not tag["closing"] and partner >= 0 and _is_hidden(tag["start"]):
			var style: Color = _style_color(_raw.substr(tag["start"], tag["end"] - tag["start"]))
			for i: int in range(tag["end"], tags[partner]["start"]):
				if colors[i] == TEXT_COLOR:
					colors[i] = style
		for i: int in range(tag["start"], tag["end"]):
			colors[i] = STATUS_COLORS[tag["status"]]
	
	var lines: Dictionary[int, Dictionary] = {}
	var line: int = 0
	var column: int = 0
	var last: Color = TEXT_COLOR
	for d: int in _display.length():
		if _display[d] == "\n":
			line += 1
			column = 0
			last = TEXT_COLOR
			continue
		var color: Color = colors[_map[d]]
		if color != last or column == 0:
			lines.get_or_add(line, {})[column] = { "color": color }
			last = color
		column += 1
	_overlay.visible = mode == TagMode.AROUND_CURSOR
	if _overlay.visible:
		lines.clear()
		for row: int in get_line_count():
			lines[row] = { 0: { "color": Color.TRANSPARENT } }
		_overlay.text = _overlay_text(tags)
	_tint.lines = lines
	_tint.clear_highlighting_cache()
	queue_redraw()


func _overlay_text(tags: Array[Dictionary]) -> String:
	var shown: Dictionary[int, Color] = {}
	for tag: Dictionary in tags:
		if not _is_hidden(tag["start"]):
			for i: int in range(tag["start"], tag["end"]):
				shown[i] = STATUS_COLORS[tag["status"]]
	var ends: Dictionary[int, int] = {}
	for range_: Vector2i in _hidden:
		ends[range_.x] = range_.y
	
	var wraps: Dictionary[int, bool] = _wrap_starts()
	var bbcode: String = ""
	var shown_index: int = 0
	var i: int = 0
	while i < _raw.length():
		if ends.has(i):
			bbcode += _as_bbcode(_raw.substr(i, ends[i] - i))
			i = ends[i]
			continue
		if wraps.has(shown_index):
			bbcode += "\n"
		shown_index += 1
		var piece: String = "[lb]" if _raw[i] == "[" else _raw[i]
		if shown.has(i):
			piece = "[color=#%s]%s[/color]" % [shown[i].to_html(), piece]
		bbcode += piece
		i += 1
	return bbcode


func _wrap_starts() -> Dictionary[int, bool]:
	var starts: Dictionary[int, bool] = {}
	var base: int = 0
	for line: int in get_line_count():
		var at: int = base
		var rows: PackedStringArray = get_line_wrapped_text(line)
		for row: int in rows.size():
			if row > 0:
				starts[at] = true
			at += rows[row].length()
		base += get_line(line).length() + 1
	return starts


func _as_bbcode(tag: String) -> String:
	var tag_name: String = tag.trim_prefix("[").trim_prefix("/").get_slice("=", 0).trim_suffix("]")
	if tag_name == "speed" or tag_name == "pause":
		return ""
	if tag == "[b]":
		return "[color=#%s]" % accent.to_html()
	if tag == "[/b]":
		return "[/color]"
	return TextDisplay.format(tag)


func _place_overlay() -> void:
	if not has_theme_color_override(&"font_selected_color"):
		add_theme_color_override(&"font_selected_color", Color.TRANSPARENT)
	var style: StyleBox = get_theme_stylebox(&"normal")
	var spacing: int = get_theme_constant(&"line_spacing")
	TextDisplay.apply_fonts(_overlay, get_theme_font(&"font"), get_theme_font(&"font"))
	_overlay.add_theme_font_size_override(&"normal_font_size", get_theme_font_size(&"font_size"))
	_overlay.add_theme_color_override(&"default_color", get_theme_color(&"font_color"))
	_overlay.add_theme_constant_override(&"line_separation", spacing)
	_overlay.position = Vector2(
			style.get_margin(SIDE_LEFT),
			style.get_margin(SIDE_TOP) + spacing / 2.0,
	)
	_overlay.size.x = size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)


func _style_color(tag: String) -> Color:
	if tag.begins_with("[b]"):
		return accent
	if tag.begins_with("[color="):
		var value: String = tag.trim_prefix("[color=").trim_suffix("]")
		if Color.html_is_valid(value):
			return Color.html(value)
		return Color.from_string(value, STYLED_COLOR)
	return STYLED_COLOR


func _is_hidden(raw_index: int) -> bool:
	return _hidden.any(func(range_: Vector2i) -> bool: return range_.x == raw_index)


func _raw_at(index: int) -> int:
	return _map[index - 1] + 1 if index > 0 and index <= _map.size() else 0


func _raw_caret() -> int:
	var index: int = _caret_index()
	return _map[index] if index < _map.size() else _raw_at(index)


func _display_at(raw_index: int) -> int:
	var index: int = 0
	while index < _map.size() and _map[index] < raw_index:
		index += 1
	return index


func _caret_index() -> int:
	var line: int = get_caret_line()
	var index: int = get_caret_column()
	for i: int in line:
		index += get_line(i).length() + 1
	return index


func _remember() -> void:
	var now: int = Time.get_ticks_msec()
	if _undo.is_empty() or now - _last_edit > UNDO_MERGE_MSEC:
		_undo.append({ "raw": _raw, "caret": _raw_at(_caret_index()) })
	_last_edit = now
	_redo.clear()


func _step(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty():
		return
	
	to.append({ "raw": _raw, "caret": _raw_at(_caret_index()) })
	var state: Dictionary = from.pop_back()
	_raw = state["raw"]
	_last_edit = 0
	_show(state["caret"])
	raw_changed.emit(_raw)


class Tint:
	extends SyntaxHighlighter
	
	var lines: Dictionary[int, Dictionary] = {}
	
	
	func _get_line_syntax_highlighting(line: int) -> Dictionary:
		return lines.get(line, {})
