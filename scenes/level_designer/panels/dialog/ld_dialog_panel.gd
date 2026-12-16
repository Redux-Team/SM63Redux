class_name LDDialogPanel
extends LDPanel

const DIALOG_KEY: StringName = &"dialog"
const TEXT_KEY: StringName = &"text"
const SPEAKER_KEY: StringName = &"speaker"
const CHARACTER_GROUP: StringName = &"Character"
const MOODS_META: StringName = &"dialog_moods"
const MOOD_TINTS_META: StringName = &"dialog_mood_tints"
const EXPRESSION_KEY: StringName = &"expression"
const COLOR_KEY: StringName = &"name_color"
const DEFAULT_ACCENT: Color = Color("#4f7fd9")
const NAME_WIDTH: float = 150.0
const SLIDER_WIDTH: float = 80.0
const MOOD_TILE: Vector2 = Vector2(84.0, 84.0)
const ALIGN_KEY: StringName = &"text_align"
const SIGN_MARGIN: Vector2 = Vector2(48.0, 32.0)

@export var body: VBoxContainer
@export var add_icon: Texture2D
@export var close_icon: Texture2D
@export var expand_icon: Texture2D
@export var collapse_icon: Texture2D
@export var stop_icon: Texture2D
@export var align_icons: Array[Texture2D]

var graph: DialogGraph = DialogGraph.new()
var tab: String = ""
var focus_next: String = ""

var _object: GameObject
var _view: LDDialogGraphView
var _name_row: HBoxContainer
var _name_field: LineEdit
var _settings: HBoxContainer
var _tabs: HFlowContainer
var _toolbar_row: HBoxContainer
var _frame: PanelContainer
var _sign: LDSignBoard
var _sign_limit: Vector2 = Vector2.ZERO
var _bindings: Array[PropertyBinding] = []
var _accent: Color
var _tints: Dictionary[String, Texture2D] = {}
var _editing: int = 0
var _dirty: bool = false


static func is_talkable(object: GameObject) -> bool:
	return object != null and object.get_object_property(DIALOG_KEY) != null


func _setup() -> void:
	super()
	editor.object_handler.selection.changed.connect(_on_selection_changed)
	editor.object_handler.objects_changed.connect(_on_objects_changed)
	_toolbar_row = _toolbar()
	body.add_child(_toolbar_row)
	_tabs = HFlowContainer.new()
	_tabs.add_theme_constant_override(&"h_separation", 4)
	_tabs.add_theme_constant_override(&"v_separation", 4)
	body.add_child(_tabs)
	_frame = PanelContainer.new()
	_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	GDSS.set_classes(_frame, PackedStringArray(["Inset"]))
	body.add_child(_frame)
	_view = LDDialogGraphView.new()
	_view.panel = self
	_frame.add_child(_view)
	_sign = LDSignBoard.new()
	_sign.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sign.edited.connect(
			func(text: String) -> void:
				graph.messages[0]["text"] = text
				touch()
	)
	track(_sign.field)
	_sign.add_align_buttons(align_icons)
	_sign.align_changed.connect(
			func(align: HorizontalAlignment) -> void:
				var objects: Array[GameObject] = [_object]
				editor.object_handler.set_values(objects, ALIGN_KEY, align)
	)
	body.add_child(_sign)


func fit_view() -> void:
	super()
	if _sign_limit != Vector2.ZERO:
		view.custom_minimum_size = view.custom_minimum_size.min(_sign_limit)


func get_title() -> String:
	var object: GameObject = _talkable()
	return "Dialog - %s" % object.display_name if object else "Dialog"


func _on_open() -> void:
	_load()
	rebuild()


func _on_close() -> void:
	commit()


func touch() -> void:
	_dirty = true


func commit() -> void:
	_dirty = false
	if not is_instance_valid(_object) or _stored() == graph.to_json():
		return
	
	var objects: Array[GameObject] = [_object]
	var before: Array = [_object.get_value(DIALOG_KEY)]
	editor.object_handler.commit_values(objects, DIALOG_KEY, before, [graph.to_json()], "Edit dialogue")


func restructure() -> void:
	commit()
	rebuild()


func rebuild() -> void:
	_editing = 0
	var board: bool = is_sign()
	_toolbar_row.visible = not board
	_tabs.visible = not board
	_frame.visible = not board
	_sign.visible = board
	if board:
		var talker: Talkable = _talker()
		var text: String = graph.messages[0]["text"]
		_sign.show_board(_box_style(), text, talker.text_color, talker.text_tilt)
		var align: Variant = _object.get_value(ALIGN_KEY)
		_sign.set_align(int(align) as HorizontalAlignment if align != null else talker.text_align)
		_resize(_sign.preferred_size() + SIGN_MARGIN)
		return
	_resize(Vector2.ZERO)
	if graph.start_index(tab) < 0:
		tab = graph.starts[0]["id"]
	_build_tabs()
	_view.build()
	if not focus_next.is_empty():
		_grab_text.call_deferred(focus_next)
	focus_next = ""


func track(field: Control) -> void:
	field.focus_entered.connect(func() -> void: _editing += 1)
	field.focus_exited.connect(
			func() -> void:
				_editing = maxi(_editing - 1, 0)
				commit()
	)


func make_text_field() -> LDDialogTextField:
	var field: LDDialogTextField = LDDialogTextField.new()
	field.mode = Settings.level_designer.dialog_tags.current_value as LDDialogTextField.TagMode
	field.accent = accent().lightened(0.35)
	field.placeholder_text = "Hey!"
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	GDSS.set_classes(field, PackedStringArray(["InputField"]))
	return field


func show_tab(id: String) -> void:
	if id == tab:
		return
	commit()
	tab = id
	rebuild()


func add_tab(from: Dictionary = {}) -> String:
	var start: Dictionary = graph.add_start()
	var line: Dictionary = graph.add_message(-1, start["id"])
	start["next"] = line["id"]
	if not from.is_empty():
		from.set("start", start.get("id"))
	commit()
	tab = start["id"]
	focus_next = line["id"]
	rebuild.call_deferred()
	return start["id"]


func remove_message(id: String) -> void:
	if graph.messages_of(tab).size() <= 1:
		var only: Dictionary = graph.get_message(id)
		only["text"] = ""
		only["speaker"] = ""
		only["choices"] = []
		only["then"] = DialogGraph.Then.END
	else:
		graph.remove_message(id)
	restructure()


func accent() -> Color:
	if _object == null or _object.get_object_property(COLOR_KEY) == null:
		return DEFAULT_ACCENT
	var value: Variant = _object.get_value(COLOR_KEY)
	return value if value is Color else DEFAULT_ACCENT


func moods() -> Dictionary:
	if _object == null:
		return {}
	var faces: Dictionary = _object.get_meta(MOODS_META, {})
	var tints: Dictionary = _object.get_meta(MOOD_TINTS_META, {})
	if tints.is_empty():
		return faces
	
	var tinted: Dictionary = faces.duplicate()
	for mood: Variant in tints:
		if faces.has(mood):
			tinted[mood] = _tinted(faces[mood], tints[mood])
	return tinted


func text_width() -> float:
	return DialogBox.text_width_for(_box_style())


func box_lines() -> int:
	return DialogBox.lines_for(_box_style())


func is_sign() -> bool:
	var board: StyleBoxTexture = _box_style() as StyleBoxTexture
	return board != null and board.texture != null


func text_size() -> int:
	return DialogBox.text_size_for(_box_style())


func expression() -> String:
	var faces: Dictionary = moods()
	if faces.is_empty():
		return ""
	var value: Variant = _object.get_value(EXPRESSION_KEY) if _object.get_object_property(EXPRESSION_KEY) else null
	return str(value) if value != null and faces.has(str(value)) else default_mood()


func default_mood() -> String:
	var faces: Dictionary = moods()
	var normal: String = Talkable.DEFAULT_MOOD
	return normal if faces.has(normal) else str(faces.keys().front())


func set_expression(mood: String) -> void:
	if _object.get_object_property(EXPRESSION_KEY) == null:
		return
	var objects: Array[GameObject] = [_object]
	editor.object_handler.set_values(objects, EXPRESSION_KEY, mood)


func pick_mood(source: Control, current: String, on_pick: Callable) -> void:
	var faces: Dictionary = moods()
	var options: Array[PickerOption] = []
	for mood: String in faces:
		options.append(PickerOption.new(mood, mood.capitalize(), faces[mood]))
	UIPicker.open(source, "Mood", options, current, on_pick, MOOD_TILE)


func _toolbar() -> HBoxContainer:
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 2)
	bar.add_child(_name_input())
	_settings = HBoxContainer.new()
	_settings.add_theme_constant_override(&"separation", 12)
	bar.add_child(_settings)
	return bar


func _name_input() -> HBoxContainer:
	_name_row = HBoxContainer.new()
	_name_row.add_theme_constant_override(&"separation", 6)
	var label: Label = Label.new()
	label.text = "Name"
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GDSS.set_classes(label, PackedStringArray([LDStyle.FIELD_LABEL]))
	_name_row.add_child(label)
	_name_field = LineEdit.new()
	_name_field.custom_minimum_size = Vector2(NAME_WIDTH, LDForm.FIELD_HEIGHT)
	_name_field.placeholder_text = "No name"
	_name_field.text_submitted.connect(func(_text: String) -> void: _name_field.release_focus())
	_name_field.focus_exited.connect(_commit_name)
	GDSS.set_classes(_name_field, PackedStringArray(["InputField"]))
	_name_row.add_child(_name_field)
	var gap: Control = Control.new()
	gap.custom_minimum_size.x = 10.0
	_name_row.add_child(gap)
	return _name_row


func _commit_name() -> void:
	if not is_instance_valid(_object) or _object.get_object_property(SPEAKER_KEY) == null:
		return
	if _name_field.text == str(_object.get_value(SPEAKER_KEY)):
		return
	
	var objects: Array[GameObject] = [_object]
	editor.object_handler.set_values(objects, SPEAKER_KEY, _name_field.text)


func _talkable() -> GameObject:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	if objects.size() != 1 or not is_talkable(objects.front()):
		return null
	return objects.front()


func _on_selection_changed() -> void:
	var object: GameObject = _talkable()
	if object == null:
		close()
	elif is_open() and object != _object:
		commit()
		_load()
		rebuild()
		editor.interface_handler.window.set_title(get_title())


func _on_objects_changed() -> void:
	if not is_open() or _dirty or _editing > 0 or not is_instance_valid(_object):
		return
	for binding: PropertyBinding in _bindings:
		binding.refresh()
	if _stored() != graph.to_json() or accent() != _accent:
		_load()
		rebuild()


func _stored() -> String:
	var value: Variant = _object.get_value(DIALOG_KEY)
	return str(value) if value != null else ""


func _load() -> void:
	_object = _talkable()
	_dirty = false
	if _object == null:
		return
	
	var stored: String = _stored()
	var legacy: Variant = _object.get_value(TEXT_KEY)
	graph = (
			DialogGraph.from_json(stored)
			if not stored.is_empty()
			else DialogGraph.from_text(str(legacy) if legacy != null else "")
	)
	if graph.messages.is_empty():
		graph.add_message()
	graph.pin_links()
	var speaker: ObjectProperty = _object.get_object_property(SPEAKER_KEY)
	var named: bool = speaker != null
	_name_field.max_length = speaker.max_length if named else 0
	_name_row.visible = named
	_name_field.text = str(_object.get_value(SPEAKER_KEY)) if named else ""
	_accent = accent()
	_build_settings()


func _build_settings() -> void:
	LDUi.clear(_settings)
	_bindings.clear()
	for property: ObjectProperty in _object.properties:
		if property.group != CHARACTER_GROUP or property.key == SPEAKER_KEY:
			continue
		
		var key: StringName = property.key
		var binding: PropertyBinding = PropertyBinding.new(
				func() -> Variant: return _object.get_value(key),
				func(value: Variant) -> void:
					var objects: Array[GameObject] = [_object]
					editor.object_handler.set_values(objects, key, value),
				property.get_label(),
				property.to_info(_object.icon),
		)
		var widget: PropertyWidget = PropertyWidget.create(binding)
		if widget == null:
			continue
		
		LDForm.compact(widget, 0.0)
		var label: Label = widget.get(&"label") as Label
		if label:
			label.clip_text = false
			label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		for slider: Node in widget.find_children("*", "Range", true, false):
			(slider as Control).custom_minimum_size.x = SLIDER_WIDTH
		_settings.add_child(widget)
		_bindings.append(binding)


func _tinted(face: Texture2D, tint: Color) -> Texture2D:
	var key: String = "%s:%s" % [face.get_rid(), tint.to_html()]
	if _tints.has(key):
		return _tints[key]
	
	var image: Image = face.get_image()
	image.convert(Image.FORMAT_RGBA8)
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.0:
				var glow: Color = pixel.lerp(tint, tint.a) + Color(tint, 0.0) * 0.12
				glow.a = pixel.a
				image.set_pixel(x, y, glow.clamp())
	_tints[key] = ImageTexture.create_from_image(image)
	return _tints[key]


func _build_tabs() -> void:
	LDUi.clear(_tabs)
	for i: int in graph.starts.size():
		var id: String = graph.starts[i]["id"]
		var button: Button = Button.new()
		button.text = "Dialogue %d" % (i + 1)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		GDSS.set_classes(button, PackedStringArray(["EditorButton", "Action"]))
		LDUi.set_active(button, id == tab)
		button.pressed.connect(show_tab.bind(id))
		_tabs.add_child(button)
	var add: Button = _tab_icon(add_icon, "New dialogue")
	add.pressed.connect(func() -> void: add_tab())
	_tabs.add_child(add)
	if graph.start_index(tab) > 0:
		var spacer: Control = Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.add_child(spacer)
		var remove: Button = _tab_icon(close_icon, "Delete this dialogue")
		remove.pressed.connect(
				func() -> void:
					graph.remove_start(tab)
					tab = graph.starts[0]["id"]
					restructure()
		)
		_tabs.add_child(remove)


func _tab_icon(icon: Texture2D, tip: String) -> Button:
	var button: Button = Button.new()
	button.icon = icon
	button.expand_icon = true
	button.custom_minimum_size = Vector2(LDForm.FIELD_HEIGHT, LDForm.FIELD_HEIGHT)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	GDSS.set_classes(button, PackedStringArray(["MiniIcon"]))
	Tooltip.set_text(button, tip, Tooltip.Placement.UNDER)
	return button


func _box_style() -> StyleBox:
	var talker: Talkable = _talker()
	return talker.box_style if talker else null


func _resize(limit: Vector2) -> void:
	if _sign_limit == limit:
		return
	_sign_limit = limit
	fit_view()
	refit()


func _talker() -> Talkable:
	if _object:
		for node: Node in _object.find_children("*", "Node2D", true, false):
			if node is Talkable:
				return node as Talkable
	return null


func _grab_text(id: String) -> void:
	for text_edit: Node in _view.find_children("*", "TextEdit", true, false):
		if text_edit.get_meta(&"message", "") == id:
			(text_edit as TextEdit).grab_focus()
			return
