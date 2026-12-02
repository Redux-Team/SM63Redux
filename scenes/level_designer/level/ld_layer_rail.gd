class_name LDLayerRail
extends LDComponent

const ROW_CLASS: String = "ListRow"
const ADD_ICON_SIZE: int = 10
const ANCHOR_ICON_SIZE: int = 18
const GROUP_CLASS: String = "GroupRow"
const MEMBER_INDENT: float = 8.0
const CHIP_WIDTH: float = 88.0
const GAP: float = 6.0
const DURATION: float = 0.18
const START_RATIO: float = 0.7
const START_ROTATION: float = -0.06
const DOCK_WIDTH: float = 440.0
const DOCK_MIN_LEFT: float = 60.0
const DOCK_SHADOW: float = 3.0
const MARKER_COLOR: Color = Color("#6496ed")
const MARKER_HEIGHT: float = 2.0
const PREVIEW_ALPHA: float = 0.85

@export var rail: Control
@export var scroll: ScrollContainer
@export var chips: VBoxContainer
@export var panel_rail: Control
@export var dock_area: Control
@export var panel: LDLayerPanel
@export var add_icon: Texture2D

var _group: ButtonGroup = ButtonGroup.new()
var _tween: Tween
var _shown: bool = false
var _marker: ColorRect


func _process(_delta: float) -> void:
	if not rail.get_viewport().gui_is_dragging():
		_marker.visible = false
		set_process(false)


func _setup() -> void:
	var level: LDLevelHandler = editor.level_handler
	var interface: LDInterfaceHandler = editor.interface_handler
	level.layer_changed.connect(_rebuild.unbind(1))
	level.structure_changed.connect(_rebuild)
	panel.selection_changed.connect(_rebuild)
	interface.panel_changed.connect(_refresh_visibility.unbind(1))
	interface.window.closing.connect(_refresh_visibility)
	panel_rail.item_rect_changed.connect(_place)
	rail.visible = false
	_marker = ColorRect.new()
	_marker.top_level = true
	_marker.color = MARKER_COLOR
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.visible = false
	rail.add_child(_marker)
	set_process(false)
	_sync_dock.call_deferred()


func is_active() -> bool:
	return panel.is_open() and editor.interface_handler.window.is_open()


func _refresh_visibility() -> void:
	var shown: bool = is_active()
	if shown == _shown:
		return
	
	_shown = shown
	if shown:
		_rebuild()
	_animate(shown)


func _rebuild() -> void:
	var level: LDLevelHandler = editor.level_handler
	if not _shown or level.active_area == null:
		return
	
	LD.clear(chips)
	var layers: Array[LevelLayer] = level.active_area.get_layers()
	layers.reverse()
	var editing: StringName = panel.get_selected_group()
	var listed: Array[StringName] = []
	for layer: LevelLayer in layers:
		if layer.group.is_empty():
			chips.add_child(_chip(layer, editing.is_empty() and layer == level.active_layer))
			continue
		
		if listed.has(layer.group):
			continue
		
		listed.append(layer.group)
		chips.add_child(_group_chip(layer.group, editing == layer.group))
		for member: LevelLayer in layers:
			if member.group == layer.group:
				chips.add_child(_indent(
						_chip(member, editing.is_empty() and member == level.active_layer)
				))
	
	var add: Button = Button.new()
	add.icon = add_icon
	add.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add.custom_minimum_size.x = CHIP_WIDTH
	add.focus_mode = Control.FOCUS_NONE
	add.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add.add_theme_constant_override(&"icon_max_width", ADD_ICON_SIZE)
	add.pressed.connect(func() -> void: level.add_layer_in_front(level.active_layer))
	GDSS.add_class(add, ROW_CLASS)
	Tooltip.set_text(add, "New Layer", Tooltip.Placement.LEFT)
	chips.add_child(add)
	scroll.custom_minimum_size.y = minf(
			chips.get_combined_minimum_size().y,
			dock_area.size.y - _chrome().y,
	)
	rail.reset_size()
	_place()


func _group_chip(group: StringName, active: bool) -> Button:
	var level: LDLevelHandler = editor.level_handler
	var chip: Button = Button.new()
	chip.text = String(level.get_layer_group(group).get("name", "Group"))
	chip.icon = (panel.group_button as Button).icon
	chip.toggle_mode = true
	chip.button_group = _group
	chip.set_pressed_no_signal(active)
	chip.clip_text = true
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
	chip.custom_minimum_size.x = CHIP_WIDTH
	chip.focus_mode = Control.FOCUS_NONE
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.pressed.connect(panel.edit_group.bind(group))
	GDSS.set_classes(chip, PackedStringArray(["EditorButton", GROUP_CLASS]))
	Tooltip.set_text(chip, "Edit group", Tooltip.Placement.LEFT)
	return chip


func _indent(chip: Button) -> Control:
	var holder: MarginContainer = MarginContainer.new()
	holder.add_theme_constant_override(&"margin_left", int(MEMBER_INDENT))
	chip.custom_minimum_size.x = CHIP_WIDTH - MEMBER_INDENT
	holder.add_child(chip)
	return holder


func _chip(layer: LevelLayer, active: bool) -> Button:
	var level: LDLevelHandler = editor.level_handler
	var chip: Button = Button.new()
	chip.text = level.get_layer_label(layer)
	chip.toggle_mode = true
	chip.button_group = _group
	chip.set_pressed_no_signal(active)
	chip.clip_text = true
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.custom_minimum_size.x = CHIP_WIDTH
	chip.focus_mode = Control.FOCUS_NONE
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.modulate.a = 1.0 if layer.is_effective_visible() else 0.45
	chip.pressed.connect(panel.edit_layer.bind(layer))
	chip.set_drag_forwarding(
			_get_drag_data.bind(chip, layer),
			_can_drop_data.bind(chip, layer),
			_drop_data.bind(chip, layer),
	)
	GDSS.add_class(chip, ROW_CLASS)
	if layer == level.get_anchor_layer():
		Tooltip.set_text(chip, "Mario is on this layer", Tooltip.Placement.LEFT)
		chip.icon = ObjectRegistry.get_entry(LDLevelHandler.PLAYER_ID).icon
		chip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chip.add_theme_constant_override(&"icon_max_width", ANCHOR_ICON_SIZE)
	
	var tag: Color = LDLevelHandler.tag_color(layer.color_tag)
	if tag.a > 0.0:
		var stripe: ColorRect = ColorRect.new()
		stripe.color = tag
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		stripe.offset_right = 3.0
		chip.add_child(stripe)
	
	return chip


func _animate(shown: bool) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	
	rail.position = _target_position()
	rail.pivot_offset = Vector2(rail.size.x, 0.0)
	if shown:
		rail.visible = true
		rail.scale = Vector2.ONE * START_RATIO
		rail.rotation = START_ROTATION
		rail.modulate = Color.TRANSPARENT
	
	var duration: float = DURATION if Settings.ui.animations.current_value else 0.0
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(rail, ^"scale", Vector2.ONE * (1.0 if shown else START_RATIO), duration)
	_tween.tween_property(rail, ^"rotation", 0.0 if shown else -START_ROTATION, duration)
	_tween.tween_property(
			rail,
			^"modulate",
			Color.WHITE if shown else Color.TRANSPARENT,
			duration,
	).set_trans(Tween.TRANS_CUBIC)
	if not shown:
		_tween.chain().tween_callback(rail.hide)


func _place() -> void:
	_sync_dock()
	if _shown:
		rail.position = _target_position()


func _sync_dock() -> void:
	var width: float = (rail.get_parent() as Control).size.x
	var right: float = _target_position().x - GAP - DOCK_SHADOW - width
	dock_area.offset_right = right
	dock_area.offset_left = maxf(right - DOCK_WIDTH, DOCK_MIN_LEFT - width)


func _target_position() -> Vector2:
	var hud: Control = rail.get_parent() as Control
	var anchor: Rect2 = hud.get_global_transform().affine_inverse() * panel_rail.get_global_rect()
	var width: float = CHIP_WIDTH + _chrome().x
	var dock: Rect2 = Rect2(dock_area.position, dock_area.size)
	var top: float = minf(anchor.position.y, dock.end.y - rail.size.y)
	return Vector2(anchor.position.x - GAP - width, maxf(top, dock.position.y)).round()


func _chrome() -> Vector2:
	return rail.get_theme_stylebox(&"panel").get_minimum_size()


func _get_drag_data(_at: Vector2, chip: Button, layer: LevelLayer) -> Variant:
	var preview: Button = Button.new()
	preview.text = chip.text
	preview.custom_minimum_size = chip.size
	preview.position = -chip.size / 2.0
	preview.button_pressed = true
	preview.toggle_mode = true
	preview.modulate.a = PREVIEW_ALPHA
	GDSS.add_class(preview, ROW_CLASS)
	var holder: Control = Control.new()
	holder.add_child(preview)
	chip.set_drag_preview(holder)
	return { "rail_layer": layer }


func _can_drop_data(at: Vector2, data: Variant, chip: Button, layer: LevelLayer) -> bool:
	var dragged: LevelLayer = _dragged(data)
	if dragged == null or dragged == layer:
		_marker.visible = false
		return false
	
	var rect: Rect2 = chip.get_global_rect()
	var above: bool = at.y < chip.size.y / 2.0
	_marker.global_position = Vector2(
			rect.position.x,
			(rect.position.y if above else rect.end.y) - MARKER_HEIGHT / 2.0,
	)
	_marker.size = Vector2(rect.size.x, MARKER_HEIGHT)
	_marker.visible = true
	set_process(true)
	return true


func _drop_data(at: Vector2, data: Variant, chip: Button, layer: LevelLayer) -> void:
	_marker.visible = false
	var dragged: LevelLayer = _dragged(data)
	if dragged == null or dragged == layer:
		return
	
	editor.level_handler.move_layers([dragged], layer, at.y < chip.size.y / 2.0, layer.group)


func _dragged(data: Variant) -> LevelLayer:
	if data is Dictionary:
		return (data as Dictionary).get("rail_layer") as LevelLayer
	
	return null
