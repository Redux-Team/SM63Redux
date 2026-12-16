class_name LDDialogGraphView
extends ScrollContainer

const CARD_WIDTH: float = 220.0
const COLUMN_GAP: float = 84.0
const ROW_GAP: float = 22.0
const ORIGIN: Vector2 = Vector2(150.0, 24.0)
const START_GAP: float = 70.0
const DOT_RADIUS: float = 6.0
const DOT_BORDER: float = 2.0
const INLET_Y: float = 20.0
const EDGE_WIDTH: float = 2.0
const EDGE_SAMPLES: int = 28
const ARROW_SIZE: float = 8.0
const ARROW_INSET: float = 3.0
const TEXT_HEIGHT: float = 40.0
const BUTTON_SIZE: float = 24.0
const EXPANDED_WIDTH: float = 380.0
const EXPANDED_TEXT_HEIGHT: float = 150.0
const MOVE_TIME: float = 0.22
const PAN_EDGE: float = 48.0
const PAN_SPEED: float = 700.0
const FADE_TIME: float = 0.16
const APPEAR_SCALE: float = 0.94
const EXPAND_INSET: float = 2.0
const MOOD_SIZE: float = 30.0
const ICON_SIZE: int = 10
const SWATCH_WIDTH: float = 3.0
const END_WIDTH: float = 150.0
const DOT_BACK: Color = Color(0.105882354, 0.16470589, 0.25490198)
const NEXT_COLOR: Color = Color(0.86, 0.87, 0.9)
const VALID_COLOR: Color = Color("#5fc47a")
const INVALID_COLOR: Color = Color("#e8645a")
const CHOICE_COLORS: Array[Color] = [
	Color("#6496ed"),
	Color("#f2b84b"),
	Color("#5fc47a"),
	Color("#d77be0"),
]
const CARD_CLASS: String = "DialogCard"
const END_CLASS: String = "CardEnd"
const ACTIVE_CLASS: String = "DialogCardActive"
const FIELD_CLASS: String = "InputField"
const ACTION_CLASSES: PackedStringArray = ["EditorButton", "Action"]
const PAGE_BREAK: String = "\n[color=#ffffff33]- - -[/color]\n"
const BOX_BREAK: String = "\u001e"
const EMPTY_TEXT: String = "[color=#ffffff59]Hey![/color]"

static var _tag: RegEx = RegEx.create_from_string("\\[[^\\[\\]]*\\]")

var panel: LDDialogPanel

var _world: Control
var _edges: Control
var _overlay: Control
var _starts: Dictionary[String, PanelContainer] = {}
var _cards: Dictionary[String, PanelContainer] = {}
var _ports: Array[Control] = []
var _links: Dictionary[Control, String] = {}
var _drag_port: Control
var _panning: bool = false
var _expanded: String = ""
var _expand_tween: Tween
var _previous: Dictionary[String, Vector2] = {}
var _layout_queued: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_world = Control.new()
	_world.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_world.gui_input.connect(_on_world_input)
	add_child(_world)
	_edges = Control.new()
	_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edges.draw.connect(_draw_edges)
	_world.add_child(_edges)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_world.add_child(_overlay)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	
	if _drag_port and is_instance_valid(_drag_port):
		_autopan(delta)
	_place_ports()
	_edges.queue_redraw()
	_overlay.queue_redraw()


func graph() -> DialogGraph:
	return panel.graph


func build() -> void:
	if _expand_tween and _expand_tween.is_valid():
		_expand_tween.kill()
	_previous.clear()
	for id: String in _cards:
		var card: PanelContainer = _cards[id]
		if graph().leads_somewhere(id):
			_previous[id] = card.position
			_world.remove_child(card)
			card.queue_free()
		else:
			_fade_out(card)
	for id: String in _starts:
		_previous[id] = _starts[id].position
		_world.remove_child(_starts[id])
		_starts[id].queue_free()
	for port: Control in _ports:
		_world.remove_child(port)
		port.queue_free()
	_cards.clear()
	_starts.clear()
	_ports.clear()
	_links.clear()
	var shown: Dictionary = graph().get_start_point(panel.tab)
	var marker: PanelContainer = _start_marker(shown, graph().start_index(shown["id"]))
	_world.add_child(marker)
	_starts[shown["id"]] = marker
	if graph().index_of(_expanded) < 0:
		_expanded = ""
	for message: Dictionary in graph().messages_of(panel.tab):
		var card: PanelContainer = _card(message)
		_world.add_child(card)
		_cards[message["id"]] = card
		if message["id"] == _expanded:
			_set_expansion(card, 1.0)
	for end: Dictionary in graph().ends_of(panel.tab):
		var card: PanelContainer = _end_card(end)
		_world.add_child(card)
		_cards[end["id"]] = card
	for port: Control in _ports:
		_world.move_child(port, -1)
	_world.move_child(_overlay, -1)
	_queue_layout()


func toggle_expand(id: String) -> void:
	var card: PanelContainer = _cards.get(id)
	if card == null:
		return
	
	var opening: bool = _expanded != id
	var other: PanelContainer = _cards.get(_expanded) if opening else null
	_expanded = id if opening else ""
	for open: PanelContainer in [card, other]:
		if open:
			var button: Button = open.get_meta(&"expand_button")
			var expanded: bool = open.get_meta(&"id") == _expanded
			button.icon = panel.collapse_icon if expanded else panel.expand_icon
	if _expand_tween and _expand_tween.is_valid():
		_expand_tween.kill()
	var from: Vector2 = Vector2(scroll_horizontal, scroll_vertical)
	var step: Callable = func(t: float) -> void:
		_set_expansion(card, t if opening else 1.0 - t)
		if other:
			_set_expansion(other, 1.0 - t)
		_layout(false)
		if opening:
			var centre: Vector2 = card.position + card.size / 2.0 - size / 2.0
			var at: Vector2 = from.lerp(centre, t)
			scroll_horizontal = roundi(at.x)
			scroll_vertical = roundi(at.y)
	if not LDUi.animates():
		step.call(1.0)
		return
	
	_expand_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_expand_tween.tween_method(step, 0.0, 1.0, MOVE_TIME)


func _autopan(delta: float) -> void:
	var mouse: Vector2 = get_local_mouse_position()
	var push: Vector2 = Vector2(_edge_push(mouse.x, size.x), _edge_push(mouse.y, size.y))
	if push.is_zero_approx():
		return
	scroll_horizontal += roundi(push.x * PAN_SPEED * delta)
	scroll_vertical += roundi(push.y * PAN_SPEED * delta)


func _edge_push(at: float, length: float) -> float:
	if at < PAN_EDGE:
		return -clampf(1.0 - at / PAN_EDGE, 0.0, 1.0)
	if at > length - PAN_EDGE:
		return clampf(1.0 - (length - at) / PAN_EDGE, 0.0, 1.0)
	return 0.0


func _on_world_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
		_panning = click.pressed
		if click.pressed:
			get_viewport().gui_release_focus()
		_world.accept_event()
	elif event is InputEventMouseMotion and _panning:
		var motion: Vector2 = (event as InputEventMouseMotion).relative
		scroll_horizontal -= int(motion.x)
		scroll_vertical -= int(motion.y)
		_world.accept_event()


func _start_marker(start: Dictionary, index: int) -> PanelContainer:
	var marker: PanelContainer = PanelContainer.new()
	marker.set_meta(&"id", start["id"])
	GDSS.set_classes(marker, PackedStringArray(["CardSelected"]))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	marker.add_child(row)
	var label: Label = Label.new()
	label.text = "Start"
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GDSS.set_classes(label, PackedStringArray(["FieldLabel", "FieldValue"]))
	row.add_child(label)
	if not panel.moods().is_empty():
		row.add_child(_expression_button() if index == 0 else _start_mood_button(start))
	row.add_child(_port(start["id"], -1, marker, true))
	return marker


func _expression_button() -> Button:
	var faces: Dictionary = panel.moods()
	var button: Button = _icon_button(faces[panel.expression()])
	button.custom_minimum_size = Vector2.ONE * MOOD_SIZE
	button.pressed.connect(
			func() -> void:
				panel.pick_mood(
						button,
						panel.expression(),
						func(picked: Variant) -> void:
							panel.set_expression(picked)
							button.icon = faces[picked],
				)
	)
	return button


func _start_mood_button(start: Dictionary) -> Button:
	var faces: Dictionary = panel.moods()
	var chosen: String = start.get("mood", "")
	var current: String = chosen if faces.has(chosen) else panel.expression()
	var button: Button = _icon_button(faces[current])
	button.custom_minimum_size = Vector2.ONE * MOOD_SIZE
	button.pressed.connect(
			func() -> void:
				panel.pick_mood(
						button,
						current,
						func(picked: Variant) -> void:
							start["mood"] = str(picked)
							panel.restructure(),
				)
	)
	return button


func _end_card(end: Dictionary) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size.x = END_WIDTH
	card.set_meta(&"id", end["id"])
	GDSS.set_classes(card, PackedStringArray([END_CLASS]))
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 5)
	card.add_child(rows)
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 3)
	var inset: Control = Control.new()
	inset.custom_minimum_size.x = DOT_RADIUS + DOT_BORDER
	header.add_child(inset)
	var title: Label = Label.new()
	title.text = "End"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GDSS.set_classes(title, PackedStringArray(["FieldLabel", "FieldValue"]))
	header.add_child(title)
	if graph().ends_of(end["owner"]).size() > 1:
		var remove: Button = _icon_button(panel.close_icon)
		remove.pressed.connect(
				func() -> void:
					graph().remove_end(end["id"])
					panel.restructure()
		)
		header.add_child(remove)
	rows.add_child(header)
	rows.add_child(_end_choice(end))
	return card


func _end_choice(end: Dictionary) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 2)
	var starts: Array[Dictionary] = graph().starts
	for i: int in starts.size():
		var start: Button = _icon_button(null)
		start.text = str(i + 1)
		LDUi.set_active(start, end["start"] == starts[i]["id"])
		start.pressed.connect(_set_end.bind(end, starts[i]["id"]))
		row.add_child(start)
	var stop: Button = _icon_button(panel.stop_icon)
	LDUi.set_active(stop, end["start"] == DialogGraph.STOP)
	stop.pressed.connect(_set_end.bind(end, DialogGraph.STOP))
	row.add_child(stop)
	var add: Button = _icon_button(panel.add_icon)
	add.pressed.connect(func() -> void: panel.add_tab(end))
	row.add_child(add)
	return row


func _set_end(end: Dictionary, start: String) -> void:
	end["start"] = start
	panel.restructure()


func _card(message: Dictionary) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size.x = CARD_WIDTH
	card.set_meta(&"id", message["id"])
	GDSS.set_classes(card, PackedStringArray([CARD_CLASS]))
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 5)
	card.add_child(rows)
	rows.add_child(_header(message))
	rows.add_child(_text(message, card))
	var choices: Array = message["choices"]
	var answering: bool = message["then"] == DialogGraph.Then.CHOICES and not choices.is_empty()
	if answering:
		for i: int in choices.size():
			rows.add_child(_answer(message, i, card))
	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 4)
	if not answering or choices.size() < DialogGraph.MAX_CHOICES:
		var add: Button = Button.new()
		add.text = "Response"
		add.icon = panel.add_icon
		add.add_theme_constant_override(&"icon_max_width", ICON_SIZE)
		add.focus_mode = Control.FOCUS_NONE
		add.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add.pressed.connect(_add_answer.bind(message))
		GDSS.set_classes(add, ACTION_CLASSES)
		footer.add_child(add)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(spacer)
	if not answering:
		var next: Label = Label.new()
		next.text = "next"
		next.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		GDSS.set_classes(next, PackedStringArray(["FieldLabel", "Mute"]))
		footer.add_child(next)
		footer.add_child(_port(message["id"], -1, card))
	rows.add_child(footer)
	return card


func _header(message: Dictionary) -> HBoxContainer:
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 3)
	var inset: Control = Control.new()
	inset.custom_minimum_size.x = DOT_RADIUS + DOT_BORDER
	header.add_child(inset)
	var number: Label = Label.new()
	number.text = "%d" % (graph().messages_of(panel.tab).find(message) + 1)
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GDSS.set_classes(number, PackedStringArray(["FieldLabel", "Mute"]))
	header.add_child(number)
	if not panel.moods().is_empty():
		header.add_child(_mood_button(message))
	var remove: Button = _icon_button(panel.close_icon)
	remove.pressed.connect(panel.remove_message.bind(message["id"]))
	header.add_child(remove)
	return header


func _mood_button(message: Dictionary) -> Button:
	var faces: Dictionary = panel.moods()
	var current: String = message.get("mood", "")
	var usual: String = panel.default_mood()
	var button: Button = _icon_button(faces.get(current, faces[usual]))
	button.custom_minimum_size = Vector2.ONE * MOOD_SIZE
	button.pressed.connect(
			func() -> void:
				panel.pick_mood(
						button,
						message.get("mood", "") if faces.has(message.get("mood", "")) else usual,
						func(picked: Variant) -> void:
							message["mood"] = picked
							button.icon = faces[picked]
							panel.commit(),
				)
	)
	return button


func _text(message: Dictionary, card: PanelContainer) -> VBoxContainer:
	var holder: VBoxContainer = VBoxContainer.new()
	var frame: PanelContainer = PanelContainer.new()
	frame.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	frame.set_meta(&"gdss_mode", GDSS.GdssMode.DISABLE_SELF)
	holder.add_child(frame)
	var preview: RichTextLabel = RichTextLabel.new()
	preview.bbcode_enabled = true
	preview.fit_content = true
	preview.scroll_active = false
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.set_meta(&"gdss_mode", GDSS.GdssMode.DISABLE_SELF)
	preview.install_effect(DialogPopEffect.new())
	preview.install_effect(SkewTextEffect.new())
	frame.add_child(preview)
	var text_edit: LDDialogTextField = panel.make_text_field()
	text_edit.visible = false
	text_edit.set_meta(&"message", message["id"])
	text_edit.scroll_fit_content_height = true
	text_edit.custom_minimum_size.y = TEXT_HEIGHT
	text_edit.set_raw(message["text"])
	holder.add_child(text_edit)
	var expand: Button = _expand_button(message["id"], text_edit)
	text_edit.add_child(expand)
	card.set_meta(&"field", text_edit)
	card.set_meta(&"expand_button", expand)
	_show_preview(preview, message["text"])
	text_edit.raw_changed.connect(
			func(raw: String) -> void:
				message["text"] = raw
				panel.touch()
				_queue_layout()
	)
	text_edit.focus_exited.connect(
			func() -> void:
				_show_preview.call_deferred(preview, text_edit.get_raw())
				frame.visible = true
				text_edit.visible = false
				_queue_layout()
	)
	frame.gui_input.connect(_on_preview_input.bind(frame, text_edit))
	_match_preview.call_deferred(frame, preview, text_edit)
	_track(text_edit, card)
	return holder


func _expand_button(id: String, field: TextEdit) -> Button:
	var button: Button = _icon_button(panel.collapse_icon if id == _expanded else panel.expand_icon)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.offset_left = -BUTTON_SIZE - EXPAND_INSET
	button.offset_right = -EXPAND_INSET
	button.offset_top = EXPAND_INSET
	button.offset_bottom = BUTTON_SIZE + EXPAND_INSET
	button.visible = false
	field.focus_entered.connect(func() -> void: button.visible = true)
	field.focus_exited.connect(
			func() -> void:
				button.visible = false
				_collapse_unfocused.call_deferred(id, field)
	)
	button.pressed.connect(toggle_expand.bind(id))
	return button


func _collapse_unfocused(id: String, field: Control) -> void:
	if _expanded == id and is_instance_valid(field) and not field.has_focus():
		toggle_expand(id)


func _on_preview_input(event: InputEvent, frame: PanelContainer, text_edit: TextEdit) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	
	frame.visible = false
	text_edit.visible = true
	text_edit.grab_focus()
	var last: int = text_edit.get_line_count() - 1
	text_edit.set_caret_line(last)
	text_edit.set_caret_column(text_edit.get_line(last).length())
	frame.accept_event()
	_queue_layout()


func _match_preview(frame: PanelContainer, preview: RichTextLabel, text_edit: TextEdit) -> void:
	if not is_instance_valid(text_edit):
		return
	
	var style: StyleBox = text_edit.get_theme_stylebox(&"normal")
	frame.add_theme_stylebox_override(&"panel", style)
	frame.custom_minimum_size.y = TEXT_HEIGHT
	preview.add_theme_font_override(&"normal_font", text_edit.get_theme_font(&"font"))
	preview.add_theme_font_size_override(&"normal_font_size", text_edit.get_theme_font_size(&"font_size"))
	preview.add_theme_color_override(&"default_color", text_edit.get_theme_color(&"font_color"))
	preview.add_theme_constant_override(&"line_separation", text_edit.get_theme_constant(&"line_spacing"))
	_queue_layout()


func _show_preview(preview: RichTextLabel, text: String) -> void:
	if not is_instance_valid(preview):
		return
	
	var pages: PackedStringArray = DialogGraph.split_pages(text)
	if pages.is_empty():
		preview.text = EMPTY_TEXT
		return
	
	var formatted: PackedStringArray = []
	var highlight: Color = panel.accent().lightened(0.35)
	for raw: String in pages:
		var page: String = DialogTags.sanitize(raw)
		var speeds: Dictionary[int, float] = {}
		var pauses: Dictionary[int, float] = {}
		var marked: String = _mark_breaks(page, DialogBox.box_breaks(
				page, panel.text_width(), panel.box_lines(), panel.text_size()
		))
		var shown: String = DialogBox.format_page(marked, highlight, speeds, pauses)
		formatted.append(shown.replace(BOX_BREAK, PAGE_BREAK))
	preview.text = PAGE_BREAK.join(formatted)


func _mark_breaks(page: String, breaks: PackedInt32Array) -> String:
	var tags: Dictionary[int, String] = {}
	for found: RegExMatch in _tag.search_all(page):
		tags[found.get_start()] = found.get_string()
	var marked: String = ""
	var shown: int = 0
	var next: int = 0
	var i: int = 0
	while i < page.length():
		if next < breaks.size() and shown == breaks.get(next):
			marked += BOX_BREAK
			next += 1
		var piece: String = tags.get(i, page.substr(i, 1))
		if not tags.has(i) or DialogTags.GLYPHS.has(piece):
			shown += 1
		marked += piece
		i += piece.length()
	return marked


func _answer(message: Dictionary, index: int, card: PanelContainer) -> HBoxContainer:
	var choice: Dictionary = message["choices"][index]
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 3)
	var swatch: ColorRect = ColorRect.new()
	swatch.color = CHOICE_COLORS[index]
	swatch.custom_minimum_size.x = SWATCH_WIDTH
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)
	var field: LineEdit = _line_edit(choice["text"], "Response %d" % (index + 1))
	field.text_changed.connect(
			func(text: String) -> void:
				choice["text"] = text
				panel.touch()
	)
	_track(field, card)
	row.add_child(field)
	var remove: Button = _icon_button(panel.close_icon)
	remove.pressed.connect(_remove_answer.bind(message, index))
	row.add_child(remove)
	row.add_child(_port(message["id"], index, card))
	return row


func _port(source: String, choice: int, card: Control, start: bool = false) -> Control:
	var anchor: Control = Control.new()
	anchor.custom_minimum_size = Vector2(DOT_RADIUS, DOT_RADIUS * 2.0)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var port: Control = Control.new()
	port.size = Vector2.ONE * DOT_RADIUS * 3.0
	port.mouse_default_cursor_shape = Control.CURSOR_CROSS
	port.set_meta(&"message", source)
	port.set_meta(&"choice", choice)
	port.set_meta(&"start", start)
	port.set_meta(&"anchor", anchor)
	port.set_meta(&"card", card)
	port.gui_input.connect(_on_port_input.bind(port))
	_world.add_child(port)
	_ports.append(port)
	return anchor


func _place_ports() -> void:
	var to_local: Transform2D = _world.get_global_transform().affine_inverse()
	for port: Control in _ports:
		var anchor: Control = port.get_meta(&"anchor")
		var card: PanelContainer = port.get_meta(&"card")
		if not is_instance_valid(anchor) or not is_instance_valid(card):
			continue
		var y: float = (to_local * anchor.get_global_rect().get_center()).y
		var center: Vector2 = Vector2(card.position.x + card.size.x, y).round()
		port.position = center - port.size / 2.0


func _port_center(port: Control) -> Vector2:
	return port.position + port.size / 2.0


func _port_color(port: Control) -> Color:
	var choice: int = port.get_meta(&"choice")
	return CHOICE_COLORS[choice] if choice >= 0 else NEXT_COLOR


func _port_target(port: Control) -> String:
	if port.get_meta(&"start"):
		var start: Dictionary = graph().get_start_point(port.get_meta(&"message"))
		if graph().index_of(start["next"]) >= 0:
			return start["next"]
		return graph().get_start(false) if graph().start_index(start["id"]) == 0 else ""
	var message: Dictionary = graph().get_message(port.get_meta(&"message"))
	if message.is_empty():
		return ""
	
	var choice: int = port.get_meta(&"choice")
	if choice >= 0:
		var target: String = message["choices"][choice]["next"]
		return target if graph().leads_somewhere(target) else ""
	return graph().resolve_next(message) if message["then"] == DialogGraph.Then.CONTINUE else ""


func _on_port_input(event: InputEvent, port: Control) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_drag_port = port
			get_viewport().gui_release_focus()
		elif _drag_port == port:
			_drag_port = null
			_drop(port, get_global_mouse_position())
		port.accept_event()
	elif click and click.button_index == MOUSE_BUTTON_RIGHT and click.pressed:
		_link(port, "")
		port.accept_event()


func _drop(port: Control, at: Vector2) -> void:
	var card: PanelContainer = _card_at(at)
	if card:
		if _can_drop(port, card.get_meta(&"id")):
			_link(port, card.get_meta(&"id"))
		return
	if not get_global_rect().has_point(at):
		return
	if port.get_meta(&"start"):
		_new_line(port)
		return
	
	var menu: PopupMenu = PopupMenu.new()
	menu.add_item("New line", 0)
	menu.add_item("End", 1)
	menu.id_pressed.connect(
			func(picked: int) -> void:
				if picked == 0:
					_new_line(port)
				else:
					_link(port, graph().add_end(panel.tab)["id"])
	)
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.position = Vector2i(get_viewport().get_mouse_position())
	menu.popup()


func _can_drop(port: Control, target: String) -> bool:
	if port.get_meta(&"start"):
		return graph().index_of(target) >= 0
	return graph().can_link(port.get_meta(&"message"), target)


func _new_line(port: Control) -> void:
	var message: Dictionary = graph().add_message(-1, panel.tab)
	panel.focus_next = message["id"]
	_link(port, message["id"])


func _link(port: Control, target: String) -> void:
	if port.get_meta(&"start"):
		graph().get_start_point(port.get_meta(&"message"))["next"] = target
		panel.restructure()
		return
	var message: Dictionary = graph().get_message(port.get_meta(&"message"))
	var choice: int = port.get_meta(&"choice")
	if choice >= 0:
		message["choices"][choice]["next"] = target
	elif target.is_empty():
		message["then"] = DialogGraph.Then.END
	else:
		message["then"] = DialogGraph.Then.CONTINUE
		message["next"] = target
	panel.restructure()


func _card_at(at: Vector2) -> PanelContainer:
	for card: PanelContainer in _cards.values():
		if card.get_global_rect().has_point(at):
			return card
	return null


func _add_answer(message: Dictionary) -> void:
	if message["then"] != DialogGraph.Then.CHOICES or message["choices"].is_empty():
		var carried: String = graph().resolve_next(message) if message["then"] == DialogGraph.Then.CONTINUE else ""
		message["then"] = DialogGraph.Then.CHOICES
		message["choices"] = [{ "text": "", "next": carried }]
	elif message["choices"].size() < DialogGraph.MAX_CHOICES:
		message["choices"].append({ "text": "", "next": "" })
	panel.restructure()


func _remove_answer(message: Dictionary, index: int) -> void:
	message["choices"].remove_at(index)
	if message["choices"].is_empty():
		message["then"] = DialogGraph.Then.END
	panel.restructure()


func _track(field: Control, card: PanelContainer) -> void:
	panel.track(field)
	field.focus_entered.connect(func() -> void: GDSS.set_classes(card, PackedStringArray([ACTIVE_CLASS])))
	field.focus_exited.connect(
			func() -> void:
				if is_instance_valid(card):
					GDSS.set_classes(card, PackedStringArray([CARD_CLASS]))
	)


func _queue_layout() -> void:
	if not _layout_queued:
		_layout_queued = true
		_layout.call_deferred()


func _layout(animate: bool = true) -> void:
	_layout_queued = false
	for port: Control in _ports:
		_links.set(port, _port_target(port))
	var depths: Dictionary[String, int] = _depths()
	var columns: Array[Array] = []
	var ids: Array[String] = []
	for message: Dictionary in graph().messages_of(panel.tab):
		ids.append(message["id"])
	for id: String in ids:
		var depth: int = depths.get(id, 0)
		while columns.size() <= depth:
			columns.append([])
		columns[depth].append(id)
	var finish: Array = []
	for end: Dictionary in graph().ends_of(panel.tab):
		finish.append(end["id"])
	columns.append(finish)
	
	var heights: Array[float] = []
	var widths: Array[float] = []
	var tallest: float = 0.0
	for column: Array in columns:
		var height: float = ROW_GAP * maxi(column.size() - 1, 0)
		var width: float = CARD_WIDTH
		for id: String in column:
			var card: PanelContainer = _cards.get(id)
			if card:
				card.size = card.get_combined_minimum_size()
				height += card.size.y
				width = maxf(width, card.size.x)
		heights.append(height)
		widths.append(width)
		tallest = maxf(tallest, height)
	
	var targets: Dictionary[Control, Vector2] = {}
	var lead: float = 0.0
	for marker: PanelContainer in _starts.values():
		marker.reset_size()
		lead = maxf(lead, marker.size.x + START_GAP)
	var x: float = maxf(ORIGIN.x, ORIGIN.y + lead)
	for i: int in columns.size():
		var y: float = ORIGIN.y + (tallest - heights[i]) / 2.0
		for id: String in columns[i]:
			var card: PanelContainer = _cards.get(id)
			if card == null:
				continue
			targets[card] = Vector2(x, y)
			y += card.size.y + ROW_GAP
		x += widths[i] + COLUMN_GAP
	
	_place_starts(targets)
	var content: Vector2 = Vector2(x - COLUMN_GAP + ORIGIN.y * 2.0, tallest + ORIGIN.y * 2.0)
	var shift: Vector2 = ((size - content) / 2.0).max(Vector2.ZERO)
	_world.custom_minimum_size = content.max(size)
	_edges.size = _world.custom_minimum_size
	_overlay.size = _world.custom_minimum_size
	for control: Control in targets:
		_move(control, (targets[control] + shift).round(), animate)
	_place_ports()


func _place_starts(targets: Dictionary[Control, Vector2]) -> void:
	var below: float = ORIGIN.y
	for start: Dictionary in [graph().get_start_point(panel.tab)]:
		var marker: PanelContainer = _starts.get(start["id"])
		if marker == null:
			continue
		var y: float = below
		var port: Control = _start_port(start["id"])
		var line: PanelContainer = _cards.get(_links.get(port, "")) if port else null
		if line and targets.has(line):
			y = maxf(below, targets[line].y + INLET_Y - marker.size.y / 2.0)
		targets[marker] = Vector2(ORIGIN.y, y)
		below = y + marker.size.y + ROW_GAP


func _start_port(id: String) -> Control:
	for port: Control in _ports:
		if port.get_meta(&"start") and port.get_meta(&"message") == id:
			return port
	return null


func _move(control: Control, target: Vector2, animate: bool) -> void:
	animate = animate and LDUi.animates()
	if control.has_meta(&"move_tween"):
		var running: Tween = control.get_meta(&"move_tween")
		if running and running.is_valid():
			running.kill()
	if not control.has_meta(&"placed"):
		control.set_meta(&"placed", true)
		var id: String = control.get_meta(&"id", "")
		if not _previous.has(id) or not animate:
			control.position = target
			if animate:
				_fade_in(control)
			return
		control.position = _previous[id]
	
	if not animate or control.position == target:
		control.position = target
		return
	
	var tween: Tween = control.create_tween().set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(control, ^"position", target, MOVE_TIME)
	control.set_meta(&"move_tween", tween)


func _fade_in(control: Control) -> void:
	control.pivot_offset = control.size / 2.0
	control.modulate.a = 0.0
	control.scale = Vector2.ONE * APPEAR_SCALE
	var tween: Tween = control.create_tween().set_parallel().set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(control, ^"modulate:a", 1.0, FADE_TIME)
	tween.tween_property(control, ^"scale", Vector2.ONE, FADE_TIME)


func _fade_out(card: Control) -> void:
	card.propagate_call(&"set", [&"mouse_filter", Control.MOUSE_FILTER_IGNORE])
	if not LDUi.animates():
		card.queue_free()
		return
	
	card.pivot_offset = card.size / 2.0
	var tween: Tween = card.create_tween().set_parallel().set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(card, ^"modulate:a", 0.0, FADE_TIME)
	tween.tween_property(card, ^"scale", Vector2.ONE * APPEAR_SCALE, FADE_TIME)
	tween.chain().tween_callback(card.queue_free)


func _set_expansion(card: PanelContainer, amount: float) -> void:
	if not is_instance_valid(card):
		return
	card.custom_minimum_size.x = lerpf(CARD_WIDTH, EXPANDED_WIDTH, amount)
	var field: Control = card.get_meta(&"field")
	field.custom_minimum_size.y = lerpf(TEXT_HEIGHT, EXPANDED_TEXT_HEIGHT, amount)
	card.reset_size()


func _depths() -> Dictionary[String, int]:
	var depths: Dictionary[String, int] = {}
	var order: Array[String] = []
	var entry: String = graph().get_start(false, panel.tab)
	if not entry.is_empty():
		order.append(entry)
	for message: Dictionary in graph().messages_of(panel.tab):
		if not order.has(message["id"]):
			order.append(message["id"])
	for id: String in order:
		_deepen(id, depths)
	return depths


func _deepen(root: String, depths: Dictionary[String, int]) -> void:
	var path: Array[String] = []
	var on_path: Dictionary[String, bool] = {}
	var pending: Array[Array] = []
	var next: String = root
	while true:
		var depth: int = path.size()
		if not on_path.has(next) and depths.get(next, -1) < depth:
			depths.set(next, depth)
			path.append(next)
			on_path.set(next, true)
			pending.append(graph().targets(graph().get_message(next)))
		while not pending.is_empty() and (pending.back() as Array).is_empty():
			pending.pop_back()
			on_path.erase(path.pop_back())
		if pending.is_empty():
			return
		next = (pending.back() as Array).pop_front()


func _inlet(card: PanelContainer) -> Vector2:
	return (card.position + Vector2(0.0, INLET_Y)).round()


func _draw_edges() -> void:
	for port: Control in _ports:
		var target: String = _links.get(port, "")
		if _cards.has(target):
			_draw_link(_port_center(port), _inlet(_cards[target]), _port_color(port))
	
	if _drag_port and is_instance_valid(_drag_port):
		var mouse: Vector2 = get_global_mouse_position()
		var hovered: PanelContainer = _card_at(mouse)
		var color: Color = _port_color(_drag_port)
		var to: Vector2 = _world.get_global_transform().affine_inverse() * mouse
		if hovered:
			var allowed: bool = _can_drop(_drag_port, hovered.get_meta(&"id"))
			color = VALID_COLOR if allowed else INVALID_COLOR
			to = _inlet(hovered)
		_draw_link(_port_center(_drag_port), to, color)


func _draw_overlay() -> void:
	for card: PanelContainer in _cards.values():
		_draw_dot(_inlet(card), NEXT_COLOR, true)
	for port: Control in _ports:
		_draw_dot(_port_center(port), _port_color(port), _links.get(port, "") != "")


func _draw_dot(center: Vector2, color: Color, filled: bool) -> void:
	_overlay.draw_circle(center, DOT_RADIUS + DOT_BORDER, DOT_BACK)
	_overlay.draw_circle(center, DOT_RADIUS, color if filled else DOT_BACK)
	if not filled:
		_overlay.draw_arc(center, DOT_RADIUS - DOT_BORDER / 2.0, 0.0, TAU, 24, color, DOT_BORDER)


func _draw_link(from: Vector2, to: Vector2, color: Color) -> void:
	var tip: Vector2 = to - Vector2(DOT_RADIUS + DOT_BORDER, 0.0)
	var base: Vector2 = tip - Vector2(ARROW_SIZE, 0.0)
	var end: Vector2 = base + Vector2(ARROW_INSET, 0.0)
	var bend: float = maxf(40.0, absf(end.x - from.x) / 2.0)
	var points: PackedVector2Array = []
	for i: int in EDGE_SAMPLES + 1:
		var t: float = float(i) / EDGE_SAMPLES
		points.append(from.bezier_interpolate(from + Vector2(bend, 0.0), end - Vector2(bend, 0.0), end, t))
	_edges.draw_polyline(points, color, EDGE_WIDTH)
	var side: Vector2 = Vector2(0.0, ARROW_SIZE * 0.6)
	_edges.draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), color)


func _line_edit(text: String, placeholder: String) -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_submitted.connect(edit.release_focus.unbind(1))
	GDSS.set_classes(edit, PackedStringArray([FIELD_CLASS]))
	return edit


func _icon_button(icon: Texture2D) -> Button:
	var button: Button = Button.new()
	button.icon = icon
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(BUTTON_SIZE, BUTTON_SIZE)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	GDSS.set_classes(button, PackedStringArray([LDStyle.MINI_ICON]))
	return button
