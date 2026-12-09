class_name LDAreaPanel
extends LDPanel

const ROW_CLASS: String = "ListRow"
const NAME_CLASS: String = "FieldValue"
const THUMBNAIL_SIZE: Vector2 = Vector2(56.0, 32.0)
const ROW_HEIGHT: float = 40.0
const ROW_PADDING: float = 6.0
const WAVE_MASK: Texture2D = preload("uid://c0rwnbt8w3qel")

@export var row_container: VBoxContainer
@export var count_label: Label
@export var add_button: BaseButton
@export var move_up_button: BaseButton
@export var move_down_button: BaseButton
@export var remove_button: BaseButton
@export var detail_container: VBoxContainer
@export var switch_button: BaseButton
@export var preview: TextureRect
@export var edit_background_button: BaseButton
@export var background_panel: LDPanel

var _rows: Array[Button] = []
var _row_group: ButtonGroup = ButtonGroup.new()
var _selected: LevelArea
var _name_binding: PropertyBinding


func _setup() -> void:
	super()
	var level: LDLevelHandler = editor.level_handler
	level.structure_changed.connect(_refresh)
	level.area_changed.connect(_on_area_changed)
	add_button.pressed.connect(level.add_area)
	move_up_button.pressed.connect(func() -> void: level.move_area(_selected, -1))
	move_down_button.pressed.connect(func() -> void: level.move_area(_selected, 1))
	remove_button.pressed.connect(_on_remove)
	switch_button.pressed.connect(_switch)
	edit_background_button.pressed.connect(background_panel.open)
	level.background_changed.connect(_refresh.unbind(1))
	_name_binding = PropertyBinding.new(
			func() -> Variant: return _selected.area_name if _selected else "",
			func(value: Variant) -> void: level.rename_area(_selected, value),
			"Name",
			{ "type": TYPE_STRING },
	)
	var widget: PropertyWidget = PropertyWidget.create(_name_binding)
	LDForm.compact(widget)
	detail_container.add_child(widget)
	detail_container.move_child(widget, 1)


func _on_open() -> void:
	_selected = editor.level_handler.active_area
	_refresh()


func _on_area_changed(area: LevelArea) -> void:
	_selected = area
	_refresh()


func _refresh() -> void:
	var level: LDLevelHandler = editor.level_handler
	if not is_open():
		return
	
	if not level.areas.has(_selected):
		_selected = level.active_area
	
	for row: Button in _rows:
		row.button_group = null
	_rows.clear()
	LD.clear(row_container)
	
	for i: int in level.areas.size():
		var area: LevelArea = level.areas[i]
		var row: Button = _area_row(area, i)
		row_container.add_child(row)
		_rows.append(row)
	
	var at: int = level.areas.find(_selected)
	count_label.text = "%s in %d %s" % [
		_objects_text(_selected),
		_selected.get_layers().size(),
		"layer" if _selected.get_layers().size() == 1 else "layers",
	]
	LD.set_disabled(move_up_button, at <= 0)
	LD.set_disabled(move_down_button, at >= level.areas.size() - 1)
	LD.set_disabled(remove_button, level.areas.size() <= 1)
	LD.set_disabled(switch_button, _selected == level.active_area)
	LD.set_disabled(edit_background_button, _selected != level.active_area)
	Tooltip.set_text(
			edit_background_button,
			"" if _selected == level.active_area else "Switch to this area to edit its background",
	)
	preview.texture = LevelBackground.thumbnail_for(view, _selected.background, _refresh)
	_name_binding.refresh()


func _select(area: LevelArea) -> void:
	_selected = area
	_refresh()


func _area_row(area: LevelArea, index: int) -> Button:
	var row: Button = Button.new()
	row.toggle_mode = true
	row.button_group = _row_group
	row.focus_mode = Control.FOCUS_NONE
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.custom_minimum_size.y = ROW_HEIGHT
	row.set_pressed_no_signal(area == _selected)
	row.pressed.connect(_select.bind(area))
	row.gui_input.connect(_on_row_input.bind(area))
	GDSS.add_class(row, ROW_CLASS)
	Tooltip.set_text(row, "Double-click to switch to this area")
	
	var body: HBoxContainer = HBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = ROW_PADDING
	body.offset_right = -ROW_PADDING
	body.add_theme_constant_override(&"separation", 8)
	var thumbnail: TextureRect = TextureRect.new()
	thumbnail.texture = LevelBackground.thumbnail_for(view, area.background, _refresh)
	thumbnail.custom_minimum_size = THUMBNAIL_SIZE
	thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumbnail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(thumbnail)
	
	var name_label: Label = _row_label(
			area.area_name if not area.area_name.is_empty() else "Area %d" % (index + 1),
			NAME_CLASS,
	)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(name_label)
	row.add_child(body)
	return row


func _row_label(text: String, gdss_class: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GDSS.set_classes(label, PackedStringArray([gdss_class]))
	return label


func _objects_text(area: LevelArea) -> String:
	var count: int = area.get_all_objects().size()
	return "%d %s" % [count, "object" if count == 1 else "objects"]


func _on_row_input(event: InputEvent, area: LevelArea) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click and click.double_click and click.button_index == MOUSE_BUTTON_LEFT:
		_select(area)
		_switch()


func _switch() -> void:
	var area: LevelArea = _selected
	if area == editor.level_handler.active_area or Singleton.is_transitioning():
		return
	
	(
			Singleton.build_screen_transition()
			.set_wave()
			.set_texture(WAVE_MASK)
			.set_wave_scale(4.0)
			.set_hold_duration(0.0)
			.set_swap(editor.level_handler.set_active_area.bind(area))
			.done()
	)


func _on_remove() -> void:
	var level: LDLevelHandler = editor.level_handler
	var area: LevelArea = _selected
	var count: int = area.get_all_objects().size()
	if count == 0:
		level.remove_area(area)
		return
	
	UIConfirm.ask(
			view,
			"Remove Area",
			"Remove %s and the %s in it?" % [area.area_name, _objects_text(area)],
			"Remove",
			level.remove_area.bind(area),
	)
