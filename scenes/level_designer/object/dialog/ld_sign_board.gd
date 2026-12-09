class_name LDSignBoard
extends VBoxContainer

signal edited(text: String)
signal align_changed(align: HorizontalAlignment)

const MAX_ZOOM: float = 3.0
const PREFERRED_ZOOM: float = 1.5
const BUTTON_SIZE: float = 26.0
const ALIGNS: Array[HorizontalAlignment] = [
	HORIZONTAL_ALIGNMENT_LEFT,
	HORIZONTAL_ALIGNMENT_CENTER,
	HORIZONTAL_ALIGNMENT_RIGHT,
]

var field: TextEdit

var _board: PanelContainer
var _holder: Control
var _count: Label
var _preview: Label
var _footer: HBoxContainer
var _align_buttons: Array[Button] = []
var _align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
var _color: Color = Color.WHITE
var _lines: int = 1
var _last: String = ""
var _tilt: float = 0.0


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override(&"separation", 10)
	_holder = Control.new()
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_holder.resized.connect(_fit)
	add_child(_holder)
	_board = PanelContainer.new()
	_board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_holder.add_child(_board)
	field = TextEdit.new()
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.scroll_fit_content_height = true
	field.placeholder_text = "Hey!"
	field.add_theme_font_override(&"font", DialogBox.FONT)
	field.add_theme_constant_override(&"line_spacing", DialogBox.LINE_SPACING)
	for style: StringName in [&"normal", &"focus", &"read_only"]:
		field.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	field.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	field.text_changed.connect(_on_text_changed)
	field.resized.connect(func() -> void: field.pivot_offset = field.size / 2.0)
	field.focus_entered.connect(_show_preview)
	field.focus_exited.connect(_show_preview)
	_board.add_child(field)
	_preview = Label.new()
	GDSS.set_gdss_mode(_preview, GDSS.GdssMode.DISABLE)
	_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.add_theme_font_override(&"font", DialogBox.FONT)
	_preview.add_theme_constant_override(&"line_spacing", DialogBox.LINE_SPACING)
	_board.add_child(_preview)
	_board.sort_children.connect(
			func() -> void:
				for words: Control in [field, _preview]:
					words.pivot_offset = words.size / 2.0
					words.rotation = _tilt
	)
	_footer = HBoxContainer.new()
	_footer.alignment = BoxContainer.ALIGNMENT_CENTER
	_footer.add_theme_constant_override(&"separation", 4)
	add_child(_footer)
	_count = Label.new()
	_count.custom_minimum_size.x = 96.0
	GDSS.set_classes(_count, PackedStringArray(["FieldLabel", "Mute"]))
	_footer.add_child(_count)


func add_align_buttons(icons: Array[Texture2D]) -> void:
	for i: int in ALIGNS.size():
		var button: Button = Button.new()
		button.icon = icons[i]
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.custom_minimum_size = Vector2.ONE * BUTTON_SIZE
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		GDSS.set_classes(button, PackedStringArray(["MiniIcon"]))
		button.pressed.connect(
				func() -> void:
					set_align(ALIGNS[i])
					align_changed.emit(ALIGNS[i])
		)
		_footer.add_child(button)
		_align_buttons.append(button)


func set_align(align: HorizontalAlignment) -> void:
	_align = align
	_preview.horizontal_alignment = align
	for i: int in _align_buttons.size():
		LD.set_active(_align_buttons[i], ALIGNS[i] == align)
	_show_preview()


func preferred_size() -> Vector2:
	var footer: float = BUTTON_SIZE + get_theme_constant(&"separation")
	return _board.custom_minimum_size * PREFERRED_ZOOM + Vector2(0.0, footer)


func show_board(style: StyleBox, text: String, color: Color, tilt: float) -> void:
	var board: StyleBoxTexture = style as StyleBoxTexture
	_board.add_theme_stylebox_override(&"panel", style)
	_board.custom_minimum_size = board.texture.get_size() * DialogBox.BOARD_SCALE
	_holder.custom_minimum_size = _board.custom_minimum_size
	_lines = DialogBox.lines_for(style)
	field.custom_minimum_size.x = DialogBox.text_width_for(style)
	field.add_theme_font_size_override(&"font_size", DialogBox.text_size_for(style))
	_color = color
	field.add_theme_color_override(&"font_color", color)
	_preview.add_theme_font_size_override(&"font_size", DialogBox.text_size_for(style))
	_preview.add_theme_color_override(&"font_color", color)
	field.add_theme_color_override(&"font_placeholder_color", Color(color, 0.4))
	field.add_theme_color_override(&"caret_color", color)
	_tilt = deg_to_rad(tilt)
	field.rotation = _tilt
	field.text = text
	_last = text
	_count_lines.call_deferred()
	_show_preview()
	_fit()


func _fit() -> void:
	_board.reset_size()
	var board: Vector2 = _board.size
	if board.x <= 0.0 or board.y <= 0.0:
		return
	var room: Vector2 = _holder.size
	var zoom: float = clampf(minf(room.x / board.x, room.y / board.y), 1.0, MAX_ZOOM)
	_board.scale = Vector2.ONE * zoom
	_board.position = ((room - board * zoom) / 2.0).floor()


func _show_preview() -> void:
	var shown: bool = _align != HORIZONTAL_ALIGNMENT_LEFT and not field.has_focus()
	_preview.visible = shown
	_preview.text = field.text
	field.add_theme_color_override(&"font_color", Color(_color, 0.0) if shown else _color)


func _on_text_changed() -> void:
	if _fits():
		_last = field.text
		_count_lines()
		edited.emit(field.text)
		return
	
	var line: int = field.get_caret_line()
	var column: int = field.get_caret_column()
	field.text = _last
	field.set_caret_line(mini(line, field.get_line_count() - 1))
	field.set_caret_column(column - 1)


func _fits() -> bool:
	return (
			DialogGraph.split_pages(field.text).size() <= 1
			and not field.text.contains("\n\n")
			and _used() <= _lines
	)


func _used() -> int:
	var used: int = 0
	for i: int in field.get_line_count():
		used += field.get_line_wrap_count(i) + 1
	return used


func _count_lines() -> void:
	_count.text = "%d / %d lines" % [_used(), _lines]
