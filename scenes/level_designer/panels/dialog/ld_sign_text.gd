class_name LDSignText
extends Control

const BLINK_MSEC: int = 500
const CARET_WIDTH: float = 1.0
const SELECTION_COLOR: Color = Color(0.4, 0.6, 1.0, 0.45)
const PLACEHOLDER_ALPHA: float = 0.4
const BREAKS: int = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE

var field: TextEdit
var placeholder: String = ""
var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT:
	set(value):
		align = value
		queue_redraw()
var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()
var font_size: int = 9:
	set(value):
		font_size = value
		refresh()

var _paragraph: TextParagraph = TextParagraph.new()
var _anchor: int = -1
var _shaped: String = ""


func _init() -> void:
	clip_contents = false
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	_paragraph.break_flags = BREAKS
	field = TextEdit.new()
	field.modulate = Color.TRANSPARENT
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	field.text_changed.connect(refresh)
	field.caret_changed.connect(queue_redraw)
	field.focus_entered.connect(_on_focus_changed)
	field.focus_exited.connect(_on_focus_changed)
	add_child(field)
	resized.connect(
			func() -> void:
				pivot_offset = size / 2.0
				refresh()
	)
	set_process(false)


func refresh() -> void:
	_shaped = field.text
	_paragraph.clear()
	_paragraph.width = size.x
	_paragraph.add_string(field.text, DialogBox.FONT, font_size)
	queue_redraw()


func line_count() -> int:
	if field.text != _shaped:
		refresh()
	return maxi(_paragraph.get_line_count() + int(field.text.ends_with("\n")), 1)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var server: TextServer = TextServerManager.get_primary_interface()
	var canvas: RID = get_canvas_item()
	var ascent: float = DialogBox.FONT.get_ascent(font_size)
	line_count()
	if field.text.is_empty():
		var hint: TextLine = TextLine.new()
		hint.add_string(placeholder, DialogBox.FONT, font_size)
		hint.draw(canvas, _origin(0, hint.get_size().x), Color(color, PLACEHOLDER_ALPHA))
	var from: int = _index(field.get_selection_from_line(), field.get_selection_from_column())
	var to: int = _index(field.get_selection_to_line(), field.get_selection_to_column())
	for i: int in _paragraph.get_line_count():
		var line: RID = _paragraph.get_line_rid(i)
		var at: Vector2 = Vector2(_line_x(i), _origin(i, 0.0).y)
		if field.has_selection():
			for span: Vector2 in server.shaped_text_get_selection(line, from, to):
				draw_rect(Rect2(at.x + span.x, at.y, span.y - span.x, _line_height()), SELECTION_COLOR)
		server.shaped_text_draw(line, canvas, at + Vector2(0.0, ascent), -1.0, -1.0, color)
	if field.has_focus() and not field.has_selection() and Time.get_ticks_msec() % (BLINK_MSEC * 2) < BLINK_MSEC:
		var caret: int = _index(field.get_caret_line(), field.get_caret_column())
		var row: int = _row_of(caret)
		var x: float = _line_x(row)
		if row < _paragraph.get_line_count():
			var carets: Dictionary = server.shaped_text_get_carets(_paragraph.get_line_rid(row), caret)
			x += (carets.get(&"leading_rect", Rect2()) as Rect2).position.x
		draw_rect(Rect2(floorf(x), _origin(row, 0.0).y, CARET_WIDTH, _line_height()), color)


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		if not button.pressed:
			_anchor = -1
			return
		
		field.grab_focus()
		_anchor = _hit(button.position)
		_select(_anchor, _anchor)
		if button.double_click:
			field.select_word_under_caret()
		accept_event()
		return
	
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion and _anchor >= 0:
		_select(_anchor, _hit(motion.position))
		accept_event()


func _line_height() -> float:
	return DialogBox.FONT.get_height(font_size)


func _origin(row: int, width: float) -> Vector2:
	var step: float = _line_height() + DialogBox.LINE_SPACING
	var x: float = 0.0
	match align:
		HORIZONTAL_ALIGNMENT_CENTER:
			x = (size.x - width) / 2.0
		HORIZONTAL_ALIGNMENT_RIGHT:
			x = size.x - width
	return Vector2(floorf(x), maxi(row, 0) * step)


func _line_x(row: int) -> float:
	if row >= _paragraph.get_line_count():
		return _origin(row, 0.0).x
	return _origin(row, TextServerManager.get_primary_interface().shaped_text_get_width(_paragraph.get_line_rid(row))).x


func _row_of(index: int) -> int:
	if index >= field.text.length() and field.text.ends_with("\n"):
		return line_count() - 1
	for i: int in _paragraph.get_line_count():
		var span: Vector2i = _paragraph.get_line_range(i)
		if index < span.y or (index == span.y and i == _paragraph.get_line_count() - 1):
			return i
	return maxi(_paragraph.get_line_count() - 1, 0)


func _hit(point: Vector2) -> int:
	var count: int = _paragraph.get_line_count()
	if count == 0:
		return 0
	var step: float = _line_height() + DialogBox.LINE_SPACING
	var row: int = clampi(floori((point.y + DialogBox.LINE_SPACING / 2.0) / step), 0, count - 1)
	var line: RID = _paragraph.get_line_rid(row)
	var server: TextServer = TextServerManager.get_primary_interface()
	var span: Vector2i = _paragraph.get_line_range(row)
	var index: int = server.shaped_text_hit_test_position(line, point.x - _line_x(row))
	var end: int = span.y - 1 if span.y > span.x and field.text.substr(span.y - 1, 1) == "\n" else span.y
	return clampi(index, span.x, end)


func _select(origin: int, caret: int) -> void:
	var start: Vector2i = _position(origin)
	var end: Vector2i = _position(caret)
	if origin == caret:
		field.deselect()
		field.set_caret_line(end.x)
		field.set_caret_column(end.y)
	else:
		field.select(start.x, start.y, end.x, end.y)
	queue_redraw()


func _index(line: int, column: int) -> int:
	var index: int = column
	var lines: PackedStringArray = field.text.split("\n")
	for i: int in mini(line, lines.size()):
		index += lines.get(i).length() + 1
	return index


func _position(index: int) -> Vector2i:
	var before: String = field.text.left(index)
	var line: int = before.count("\n")
	return Vector2i(line, index - (before.rfind("\n") + 1))


func _on_focus_changed() -> void:
	set_process(field.has_focus())
	queue_redraw()
