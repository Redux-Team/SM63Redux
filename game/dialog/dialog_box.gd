class_name DialogBox
extends CanvasLayer

signal page_shown(index: int)
signal closed

const LINES: int = 4
const LINE_SPACING: int = 5
const BOARD_SCALE: float = 1.7
const PADDING: String = "\n\u200b"
const POP_OPEN: String = "[pop]"
const POP_CLOSE: String = "[/pop]"
const MARGIN: float = 10.0
const TEXT_WIDTH: float = 424.0
const TEXT_SIZE: int = 10
const BOARD_TEXT_SIZE: int = 9
const FONT_SLOTS: PackedStringArray = ["normal", "bold", "italics", "bold_italics", "mono"]
const FONT: Font = preload("uid://cf4ehcuf6rt7p")
const TITLE_OFFSET: Vector2 = Vector2(-22.0, -16.0)
const TITLE_TILT: float = -0.04
const CHOICE_CLASS: String = "DialogChoice"
const CHOICE_SELECTED_STATE: String = "selected"
const CHOICE_HELD_STATE: String = "held"
const CHOICE_STAGGER: float = 0.05
const CHOICE_GAP: float = 8.0
const CHOICE_OUT_TIME: float = 0.2
const CHOICE_DRIFT: float = 8.0
const CHOICE_WIDTH: float = 260.0
const CHOICE_LINE_SPACING: int = 3
const MIN_CHOICE_WIDTH: float = 80.0
const MAX_NAME_WIDTH: float = 240.0
const OPEN_GRACE_MSEC: int = 150
const OPEN_TIME: float = 0.24
const CLOSE_TIME: float = 0.12
const START_SCALE: Vector2 = Vector2(0.9, 0.9)
const RISE: float = 10.0
const TAG_START_SCALE: float = 0.5
const TAG_DELAY: float = 0.08
const PAUSES: Dictionary[String, float] = {
	".": 0.22,
	"!": 0.22,
	"?": 0.22,
	",": 0.1,
	";": 0.14,
	":": 0.14,
}

static var _control_tag: RegEx = RegEx.create_from_string("\\[(/?)(speed|pause)(?:=([0-9]*\\.?[0-9]+))?\\]")

@export var box: Control
@export var card: Control
@export var panel: PanelContainer
@export var text_label: RichTextLabel
@export var name_tag: PanelContainer
@export var name_label: Label
@export var progress: DialogProgress
@export var choice_list: VBoxContainer
@export var portrait: TextureRect
@export var font: Font
@export var punctuation_pauses: bool = false
@export_custom(PROPERTY_HINT_NONE, "suffix:chars/s") var type_speed: float = 30.0

var _level: Level
var _source: Talkable
var _graph: DialogGraph
var _message: Dictionary = {}
var _pop: DialogPopEffect = DialogPopEffect.new()
var _pages: PackedStringArray = []
var _page: int = 0
var _top_line: int = 0
var _shown: int = 0
var _total: int = 0
var _parsed: String = ""
var _body: String = ""
var _popping: bool = false
var _revealed_at: float = 0.0
var _speeds: Dictionary[int, float] = {}
var _pauses: Dictionary[int, float] = {}
var _speed: float = 1.0
var _wait: float = 0.0
var _typing: bool = false
var _choosing: bool = false
var _choice: int = 0
var _open: bool = false
var _opened_at: int = 0
var _closed_frame: int = -1
var _tween: Tween
var _slide_tween: Tween
var _board: PanelContainer
var _lines: int = LINES
var _trail: Dictionary[String, bool] = {}


static func format_page(page: String, highlight: Color, speeds: Dictionary[int, float], pauses: Dictionary[int, float]) -> String:
	var source: String = TextDisplay.format(DialogTags.sanitize(page))
	var kept: String = ""
	var stack: Array[float] = [1.0]
	var from: int = 0
	for found: RegExMatch in _control_tag.search_all(source):
		kept += source.substr(from, found.get_start() - from)
		from = found.get_end()
		var at: int = DialogTags.visible_length(kept)
		var value: float = float(found.get_string(3)) if found.get_string(3) != "" else 1.0
		if found.get_string(2) == "pause":
			pauses[at] = pauses.get(at, 0.0) + value
			continue
		
		if found.get_string(1) == "/":
			if stack.size() > 1:
				stack.pop_back()
		else:
			stack.append(maxf(value, 0.0))
		speeds[at] = stack.back()
	
	kept += source.substr(from)
	var color: String = "[color=#%s]" % highlight.to_html(false)
	return POP_OPEN + kept.replace("[b]", color).replace("[/b]", "[/color]") + POP_CLOSE


static func text_width_for(style: StyleBox) -> float:
	var board: StyleBoxTexture = style as StyleBoxTexture
	if board == null or board.texture == null:
		return TEXT_WIDTH
	var width: float = board.texture.get_width() * BOARD_SCALE
	return width - board.get_margin(SIDE_LEFT) - board.get_margin(SIDE_RIGHT)


static func text_size_for(style: StyleBox) -> int:
	var board: StyleBoxTexture = style as StyleBoxTexture
	return BOARD_TEXT_SIZE if board and board.texture else TEXT_SIZE


static func lines_for(style: StyleBox) -> int:
	var board: StyleBoxTexture = style as StyleBoxTexture
	if board == null or board.texture == null:
		return LINES
	var room: float = (
			board.texture.get_height() * BOARD_SCALE
			- board.get_margin(SIDE_TOP)
			- board.get_margin(SIDE_BOTTOM)
	)
	var line: float = FONT.get_height(BOARD_TEXT_SIZE) + LINE_SPACING
	return maxi(floori((room + LINE_SPACING) / line), 1)


static func box_breaks(page: String, width: float = TEXT_WIDTH, lines: int = LINES, text_size: int = TEXT_SIZE) -> PackedInt32Array:
	var ruler: RichTextLabel = _ruler(page, width, text_size)
	var breaks: PackedInt32Array = []
	for line: int in range(lines, ruler.get_line_count(), lines):
		breaks.append(ruler.get_line_range(line).x)
	ruler.free()
	return breaks


static func line_count_for(page: String, width: float, text_size: int) -> int:
	var ruler: RichTextLabel = _ruler(page, width, text_size)
	var count: int = ruler.get_line_count()
	ruler.free()
	return count


static func _ruler(page: String, width: float, text_size: int) -> RichTextLabel:
	var ruler: RichTextLabel = RichTextLabel.new()
	ruler.bbcode_enabled = true
	ruler.scroll_active = false
	ruler.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ruler.size = Vector2(width, TEXT_WIDTH)
	ruler.visible = false
	ruler.install_effect(DialogPopEffect.new())
	_apply_fonts(ruler, FONT, text_size)
	(Engine.get_main_loop() as SceneTree).root.add_child(ruler)
	var speeds: Dictionary[int, float] = {}
	var pauses: Dictionary[int, float] = {}
	ruler.text = format_page(page, Color.WHITE, speeds, pauses)
	return ruler


static func _apply_fonts(label: RichTextLabel, face: Font, size: int) -> void:
	TextDisplay.apply_fonts(label, face, face)
	for slot: String in FONT_SLOTS:
		label.add_theme_font_size_override(slot + "_font_size", size)


func _ready() -> void:
	_level = Level.of(self)
	UIScaleFit.attach(self, box.get_parent() as Control)
	visible = false
	_apply_fonts(text_label, font, TEXT_SIZE)
	panel.sort_children.connect(_tilt_text)
	text_label.resized.connect(func() -> void: text_label.scroll_to_line.call_deferred(_top_line))
	(portrait.get_parent() as Container).sort_children.connect(_tilt_text)
	_board = PanelContainer.new()
	_board.visible = false
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_meta(&"gdss_mode", GDSS.GdssMode.DISABLE_SELF)
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.sort_children.connect(_tilt_text)
	card.add_child(_board)
	card.move_child(_board, panel.get_index() + 1)
	_fit_lines()
	text_label.install_effect(_pop)
	set_process(false)


func _process(delta: float) -> void:
	if not _typing:
		if _popping and DialogPopEffect.now() - _revealed_at >= DialogPopEffect.POP_TIME:
			_set_popping(false)
		return
	if _is_halted():
		return
	
	_wait -= delta
	while _typing and _wait <= 0.0:
		_type_next()


func _input(event: InputEvent) -> void:
	if not _accepts_input():
		return
	
	if _choosing and _is_direction(event, -1):
		_select(_choice - 1)
	elif _choosing and _is_direction(event, 1):
		_select(_choice + 1)
	elif event.is_action_pressed(&"skip_dialogue"):
		skip()
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept"):
		advance()
	else:
		return
	
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _accepts_input() and not _choosing and _is_tap(event):
		advance()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _open


func is_busy() -> bool:
	return _open or Engine.get_process_frames() == _closed_frame


func open(source: Talkable) -> void:
	_source = source
	_graph = source.get_graph()
	var start: String = source.get_start()
	if start.is_empty():
		return
	
	_open = true
	_opened_at = Time.get_ticks_msec()
	card.modulate.a = 0.0
	visible = true
	set_process(true)
	_apply_style()
	_trail.clear()
	_show_message(start)
	await get_tree().process_frame
	_layout()
	_animate(true)


func advance() -> void:
	if _choosing:
		_pick(_choice)
	elif _typing:
		_reveal_lines()
	elif _shown < _total:
		_top_line += _lines
		text_label.scroll_to_line(_top_line)
		_continue_typing()
	elif _page + 1 < _pages.size():
		_show_page(_page + 1)
	else:
		_finish_message()


func skip() -> void:
	if _typing:
		_reveal_lines()


func close() -> void:
	if not _open:
		return
	
	_open = false
	_set_typing(false)
	_hide_choices()
	_closed_frame = Engine.get_process_frames()
	_animate(false)
	closed.emit()


func _show_message(id: String) -> void:
	_message = _graph.get_message(id)
	_trail[id] = true
	_pages = DialogGraph.split_pages(_message["text"])
	if _pages.is_empty():
		_pages = PackedStringArray([""])
	var speaker: String = DialogTags.plain(_message["speaker"])
	if speaker.is_empty():
		speaker = _source.speaker
	name_label.text = speaker
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var name_font: Font = name_label.get_theme_font(&"font")
	var name_width: float = name_font.get_string_size(speaker, 0, -1, name_label.get_theme_font_size(&"font_size")).x
	name_label.custom_minimum_size.x = minf(name_width, MAX_NAME_WIDTH)
	name_tag.visible = not speaker.is_empty()
	var mood: StringName = StringName(_message.get("mood", ""))
	_source.set_mood(mood)
	_show_portrait(mood)
	name_tag.reset_size()
	progress.pages = _pages.size()
	_show_page(0)


func _show_page(index: int) -> void:
	_page = index
	_top_line = 0
	_speeds.clear()
	_pauses.clear()
	_speed = 1.0
	var content: String = format_page(_pages[index], _highlight(), _speeds, _pauses)
	text_label.text = content
	_total = text_label.get_total_character_count()
	_parsed = text_label.get_parsed_text()
	_body = content.trim_prefix(POP_OPEN).trim_suffix(POP_CLOSE)
	_popping = true
	text_label.text = content + PADDING.repeat(_lines)
	text_label.scroll_to_line(0)
	_pop.reveal_times.clear()
	_shown = 0
	text_label.visible_characters = 0
	_continue_typing()
	page_shown.emit(index)


func _finish_message() -> void:
	match _message["then"] as DialogGraph.Then:
		DialogGraph.Then.CHOICES:
			if _message["choices"].is_empty():
				close()
			else:
				_show_choices()
		DialogGraph.Then.CONTINUE:
			var next: String = _graph.resolve_next(_message)
			if _trail.has(next):
				close()
			else:
				_go_to(next)
		_:
			close()


func _continue_typing() -> void:
	_set_popping(true)
	_wait = 0.0
	_set_typing(true)
	progress.show_page(_page, DialogProgress.Prompt.NONE)


func _type_next() -> void:
	if _pauses.has(_shown):
		_wait += _pauses[_shown]
		_pauses.erase(_shown)
		return
	if _shown >= _total or text_label.get_character_line(_shown) >= _top_line + _lines:
		_stop_typing()
		return
	
	_speed = _speeds.get(_shown, _speed)
	var character: String = _parsed[_shown] if _shown < _parsed.length() else ""
	_reveal(_shown + 1)
	if _speed > 0.0:
		var rate: float = type_speed * _source.text_speed * _speed
		var pause: float = PAUSES.get(character, 0.0) if punctuation_pauses else 0.0
		_wait += (1.0 + pause * type_speed) / rate


func _set_typing(typing: bool) -> void:
	if typing == _typing:
		return
	_typing = typing
	if is_instance_valid(_source):
		_source.set_talking(typing)


func _reveal(count: int) -> void:
	var time: float = DialogPopEffect.now()
	_revealed_at = time
	while _pop.reveal_times.size() < count:
		_pop.reveal_times.append(time)
	_shown = count
	text_label.visible_characters = count


func _reveal_lines() -> void:
	var end: int = _shown
	while end < _total and text_label.get_character_line(end) < _top_line + _lines:
		end += 1
	_reveal(end)
	for index: int in _pauses.keys():
		if index <= end:
			_pauses.erase(index)
	_stop_typing()


func _set_popping(popping: bool) -> void:
	if popping == _popping:
		return
	_popping = popping
	text_label.text = (POP_OPEN + _body + POP_CLOSE if popping else _body) + PADDING.repeat(_lines)
	text_label.visible_characters = _shown
	text_label.scroll_to_line(_top_line)


func _stop_typing() -> void:
	_set_typing(false)
	var more: bool = _shown < _total or _page + 1 < _pages.size()
	var choices: bool = _message["then"] == DialogGraph.Then.CHOICES and not _message["choices"].is_empty()
	if not more and choices:
		progress.show_page(_page, DialogProgress.Prompt.NONE)
		_show_choices()
		return
	
	progress.show_page(_page, DialogProgress.Prompt.NONE)


func _show_choices() -> void:
	if _choosing:
		return
	
	_choosing = true
	_clear_choices()
	var animated: bool = Settings.ui.animations.current_value
	var choices: Array = (_message["choices"] as Array).slice(0, DialogGraph.MAX_CHOICES)
	for i: int in choices.size():
		var button: Button = Button.new()
		var text: String = DialogTags.plain((choices[i] as Dictionary)["text"])
		button.text = text if not text.is_empty() else "..."
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override(&"line_spacing", CHOICE_LINE_SPACING)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		button.pressed.connect(_pick.bind(i))
		button.button_down.connect(GDSS.set_state.bind(button, CHOICE_HELD_STATE))
		button.button_up.connect(_select.bind(i))
		button.mouse_entered.connect(_select.bind(i))
		GDSS.set_classes(button, PackedStringArray([CHOICE_CLASS]))
		GDSS.set_instance_var(button, "dialog_accent", _source.accent)
		choice_list.add_child(button)
		if animated:
			button.modulate.a = 0.0
			var fade: PropertyTweener = button.create_tween().tween_property(button, ^"modulate:a", 1.0, OPEN_TIME)
			fade.set_delay(i * CHOICE_STAGGER)
	_select(0)
	_place_choices.call_deferred()


func _place_choices() -> void:
	var screen: float = (box.get_parent() as Control).size.x
	var left: float = box.get_global_rect().position.x
	var slack: float = maxf(left - MARGIN + TITLE_OFFSET.x, 0.0)
	var room: float = screen - MARGIN - CHOICE_GAP - card.size.x - (left - slack)
	var widest: float = 0.0
	for button: Button in choice_list.get_children():
		widest = maxf(widest, button.get_combined_minimum_size().x)
	var width: float = clampf(widest, MIN_CHOICE_WIDTH, maxf(minf(room, CHOICE_WIDTH), MIN_CHOICE_WIDTH))
	for button: Button in choice_list.get_children():
		if button.get_combined_minimum_size().x > width:
			_wrap_choice(button, width)
		button.custom_minimum_size.x = width
	
	await get_tree().process_frame
	if not _choosing:
		return
	
	var size: Vector2 = choice_list.get_combined_minimum_size()
	choice_list.size = size
	var top: float = minf((card.size.y - size.y) / 2.0, card.size.y - size.y)
	choice_list.position = Vector2(card.size.x + CHOICE_GAP, top)
	var home: Rect2 = box.get_global_rect()
	var overflow: float = home.end.x + CHOICE_GAP + size.x + MARGIN - screen
	_slide(-clampf(overflow, 0.0, slack))


func _wrap_choice(button: Button, width: float) -> void:
	var style: StyleBox = button.get_theme_stylebox(&"normal")
	var paragraph: TextParagraph = TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(button.text, button.get_theme_font(&"font"), button.get_theme_font_size(&"font_size"))
	paragraph.width = width - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)
	var lines: PackedStringArray = []
	for i: int in paragraph.get_line_count():
		var span: Vector2i = paragraph.get_line_range(i)
		lines.append(button.text.substr(span.x, span.y - span.x).strip_edges())
	button.text = "\n".join(lines)


func _slide(to: float) -> void:
	if _slide_tween and _slide_tween.is_valid():
		_slide_tween.kill()
	var time: float = OPEN_TIME if Settings.ui.animations.current_value else 0.0
	_slide_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_slide_tween.tween_property(card, ^"position:x", to, time)


func _hide_choices() -> void:
	_choosing = false
	_clear_choices()
	if not is_zero_approx(card.position.x):
		_slide(0.0)


func _clear_choices() -> void:
	for child: Node in choice_list.get_children():
		choice_list.remove_child(child)
		child.queue_free()


func _select(index: int) -> void:
	var count: int = choice_list.get_child_count()
	if count == 0:
		return
	
	_choice = posmod(index, count)
	for button: Node in choice_list.get_children():
		GDSS.set_state(button, CHOICE_SELECTED_STATE if button.get_index() == _choice else "")


func _pick(index: int) -> void:
	if not _choosing:
		return
	
	var choices: Array = _message["choices"]
	var target: String = str((choices[index] as Dictionary)["next"])
	_choosing = false
	_trail.clear()
	await _clear_away(index)
	_hide_choices()
	_go_to(target)


func _go_to(target: String) -> void:
	if _graph.is_end(target):
		_source.end_at(target)
	if _graph.index_of(target) < 0:
		close()
	else:
		_show_message(target)


func _clear_away(picked: int) -> void:
	if not Settings.ui.animations.current_value or choice_list.get_child_count() == 0:
		return
	
	var tween: Tween = create_tween().set_parallel().set_ease(Tween.EASE_IN)
	tween.set_trans(Tween.TRANS_CUBIC)
	for button: Node in choice_list.get_children():
		var control: Control = button as Control
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chosen: bool = control.get_index() == picked
		if chosen:
			control.modulate = Color(1.35, 1.35, 1.35)
		var drift: float = CHOICE_DRIFT if chosen else -CHOICE_DRIFT
		tween.tween_property(control, ^"position:x", control.position.x + drift, CHOICE_OUT_TIME)
		tween.tween_property(control, ^"modulate", Color(1.0, 1.0, 1.0, 0.0), CHOICE_OUT_TIME)
	await tween.finished


func _animate(shown: bool) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	
	var time: float = OPEN_TIME if shown else CLOSE_TIME
	if not Settings.ui.animations.current_value:
		time = 0.0
	card.pivot_offset = Vector2(card.size.x / 2.0, card.size.y)
	name_tag.pivot_offset = Vector2(0.0, name_tag.size.y)
	if shown:
		card.scale = START_SCALE
		card.position.y = RISE
		card.modulate.a = 0.0
		name_tag.scale = Vector2.ONE * TAG_START_SCALE
	
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var scale_to: Vector2 = Vector2.ONE if shown else START_SCALE
	var grow: PropertyTweener = _tween.tween_property(card, ^"scale", scale_to, time)
	_tween.tween_property(card, ^"position:y", 0.0 if shown else RISE, time)
	_tween.tween_property(card, ^"modulate:a", 1.0 if shown else 0.0, time * 0.6)
	if not shown:
		_tween.chain().tween_callback(_hide)
		return
	
	grow.set_trans(Tween.TRANS_BACK)
	var pop: PropertyTweener = _tween.tween_property(name_tag, ^"scale", Vector2.ONE, time)
	pop.set_trans(Tween.TRANS_BACK).set_delay(TAG_DELAY if time > 0.0 else 0.0)


func _highlight() -> Color:
	return _source.accent.lightened(0.35)


func _apply_style() -> void:
	var board: bool = _source.box_style != null
	var row: Control = portrait.get_parent() as Control
	if board:
		_board.add_theme_stylebox_override(&"panel", _source.box_style)
	var holder: PanelContainer = _board if board else panel
	if row.get_parent() != holder:
		row.reparent(holder, false)
	portrait.visible = not board and _source.portraits != null
	portrait.texture = null
	_board.visible = board
	panel.visible = not board
	_lines = lines_for(_source.box_style)
	_apply_fonts(text_label, font, text_size_for(_source.box_style))
	_fit_lines()
	GDSS.set_instance_var(name_tag, "dialog_accent", _source.accent)
	name_tag.rotation = TITLE_TILT
	progress.color = _source.text_color
	text_label.add_theme_color_override(&"default_color", _source.text_color)
	progress.accent = _highlight()


func _show_portrait(mood: StringName) -> void:
	if not portrait.visible:
		return
	portrait.texture = _source.get_portrait(mood)
	portrait.material = _source.portrait_materials.get(mood)


func _fit_lines() -> void:
	text_label.custom_minimum_size.y = (
			(font.get_height(text_size_for(_source.box_style if _source else null)) + LINE_SPACING)
			* _lines
			- LINE_SPACING
	)


func _frame() -> PanelContainer:
	return _board if _board.visible else panel


func _layout() -> void:
	var screen: float = (box.get_parent() as Control).size.x
	var frame: PanelContainer = _frame()
	var style: StyleBox = frame.get_theme_stylebox(&"panel")
	var width: float = text_width_for(style) + style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
	if portrait.visible and portrait.texture:
		var row: HBoxContainer = portrait.get_parent() as HBoxContainer
		width += portrait.texture.get_width() + row.get_theme_constant(&"separation")
	var height: float = frame.get_combined_minimum_size().y
	var board: StyleBoxTexture = style as StyleBoxTexture
	if board and board.texture:
		height = maxf(height, board.texture.get_height() * BOARD_SCALE)
	var half: float = minf(width, screen - MARGIN * 2.0) / 2.0
	box.offset_left = -half
	box.offset_right = half
	box.offset_bottom = -MARGIN
	box.offset_top = -MARGIN - height
	_tilt_text()
	name_tag.reset_size()
	name_tag.position = TITLE_OFFSET


func _tilt_text() -> void:
	var content: BoxContainer = text_label.get_parent() as BoxContainer
	var board: bool = _frame().get_theme_stylebox(&"panel") is StyleBoxTexture
	content.alignment = BoxContainer.ALIGNMENT_CENTER if board else BoxContainer.ALIGNMENT_BEGIN
	progress.visible = not board
	content.pivot_offset = content.size / 2.0
	content.rotation = deg_to_rad(_source.text_tilt) if is_instance_valid(_source) else 0.0
	text_label.horizontal_alignment = (
			_source.text_align
			if board and is_instance_valid(_source)
			else HORIZONTAL_ALIGNMENT_LEFT
	)


func _hide() -> void:
	visible = false
	set_process(false)


func _accepts_input() -> bool:
	return _open and not _is_halted() and Time.get_ticks_msec() - _opened_at >= OPEN_GRACE_MSEC


func _is_halted() -> bool:
	return _level != null and _level.is_world_frozen()


func _is_direction(event: InputEvent, direction: int) -> bool:
	if direction < 0:
		return event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"move_up")
	return event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"move_down")


func _is_tap(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click:
		return click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	return touch != null and touch.pressed
