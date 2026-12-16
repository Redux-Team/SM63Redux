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

var _board: Panel
var _holder: Control
var _text: LDSignText
var _count: Label
var _footer: HBoxContainer
var _align_buttons: Array[Button] = []
var _lines: int = 1
var _last: String = ""
var _caret: Vector2i = Vector2i.ZERO


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override(&"separation", 10)
	_holder = Control.new()
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_holder.resized.connect(_fit)
	add_child(_holder)
	_board = Panel.new()
	GDSS.set_gdss_mode(_board, GDSS.GdssMode.DISABLE)
	_board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_holder.add_child(_board)
	_text = LDSignText.new()
	_text.placeholder = "Hey!"
	_board.add_child(_text)
	field = _text.field
	field.text_changed.connect(_on_text_changed)
	field.caret_changed.connect(_remember_caret)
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
	_text.align = align
	for i: int in _align_buttons.size():
		LDUi.set_active(_align_buttons.get(i), ALIGNS.get(i) == align)


func preferred_size() -> Vector2:
	var footer: float = BUTTON_SIZE + get_theme_constant(&"separation")
	return _board.custom_minimum_size * PREFERRED_ZOOM + Vector2(0.0, footer)


func show_board(style: StyleBox, text: String, color: Color, tilt: float) -> void:
	var board: StyleBoxTexture = style as StyleBoxTexture
	_board.add_theme_stylebox_override(&"panel", style)
	_board.custom_minimum_size = board.texture.get_size() * DialogBox.BOARD_SCALE
	_board.size = _board.custom_minimum_size
	_holder.custom_minimum_size = _board.custom_minimum_size
	_lines = DialogBox.lines_for(style)
	var corner: Vector2 = Vector2(board.get_margin(SIDE_LEFT), board.get_margin(SIDE_TOP))
	var far: Vector2 = Vector2(board.get_margin(SIDE_RIGHT), board.get_margin(SIDE_BOTTOM))
	_text.position = corner
	_text.size = _board.size - corner - far
	_text.rotation = deg_to_rad(tilt)
	_text.color = color
	_text.font_size = DialogBox.text_size_for(style)
	field.text = text
	_last = text
	_remember_caret()
	_text.refresh()
	_count_lines()
	_fit()


func _fit() -> void:
	var board: Vector2 = _board.size
	if board.x <= 0.0 or board.y <= 0.0:
		return
	var room: Vector2 = _holder.size
	var zoom: float = clampf(minf(room.x / board.x, room.y / board.y), 1.0, MAX_ZOOM)
	_board.scale = Vector2.ONE * zoom
	_board.position = ((room - board * zoom) / 2.0).floor()


func _on_text_changed() -> void:
	if _fits():
		_last = field.text
		_remember_caret()
		_count_lines()
		edited.emit(field.text)
		return
	
	field.text = _last
	field.set_caret_line(_caret.x)
	field.set_caret_column(_caret.y)
	_text.refresh()


func _fits() -> bool:
	return DialogGraph.split_pages(field.text).size() <= 1 and not field.text.contains("\n\n") and _used() <= _lines


func _used() -> int:
	return maxi(_text.line_count(), DialogBox.line_count_for(field.text, _text.size.x, _text.font_size))


func _remember_caret() -> void:
	if field.text == _last:
		_caret = Vector2i(field.get_caret_line(), field.get_caret_column())


func _count_lines() -> void:
	_count.text = "%d / %d lines" % [_used(), _lines]
