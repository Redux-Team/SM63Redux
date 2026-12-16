class_name LDLayerPanel
extends LDPanel

signal selection_changed

const ACTION_CLASSES: PackedStringArray = ["EditorButton", "Action"]
const ROW_HEIGHT: float = 26.0
const ICON_SIZE: float = 12.0
const NOTE_WIDTH: float = 160.0
const LOCKED_ALPHA: float = 0.6
const FIELD_SECTIONS: Dictionary[StringName, String] = {
	&"layer_name": "Layer",
	&"color_tag": "Layer",
	&"enabled": "Layer",
	&"modulation": "Appearance",
	&"silhouette": "Appearance",
	&"distance": "Depth",
}
const GROUP_SECTION: String = "Group"
const TAB_KEY: StringName = &"is_decoration"
const DECORATION_TABS: Dictionary = {
	"type": TYPE_INT,
	"widget": &"segmented",
	"hint_string": "Ground,Decoration",
}
const DEPTH_INFO: Dictionary = {
	"type": TYPE_FLOAT,
	"hint": PROPERTY_HINT_RANGE,
	"hint_string": "-0.8,9.0,0.1",
	"format": "%.1f",
}

@export var add_button: BaseButton
@export var group_button: BaseButton
@export var move_up_button: BaseButton
@export var move_down_button: BaseButton
@export var remove_button: BaseButton
@export var detail_container: VBoxContainer
@export var lock_icon: Texture2D
@export var unlock_icon: Texture2D
@export var visible_icon: Texture2D
@export var hidden_icon: Texture2D
@export var select_icon: Texture2D
@export var duplicate_icon: Texture2D
@export var merge_icon: Texture2D
@export var section_scene: PackedScene

var _bindings: Array[PropertyBinding] = []
var _widgets: Dictionary[StringName, PropertyWidget] = {}
var _group_bindings: Array[PropertyBinding] = []
var _group_widgets: Dictionary[StringName, PropertyWidget] = {}
var _selected_group: StringName = &""
var _anchor_note: Label
var _group_actions: HBoxContainer
var _ungroup_button: Button
var _sections: Dictionary[String, LDFoldSection] = {}
var _actions: HFlowContainer
var _merge_button: Button
var _visible_button: Button
var _lock_button: Button
var _anchor: LevelLayer
var _refreshing: bool = false


func _setup() -> void:
	super()
	var level: LDLevelHandler = editor.level_handler
	level.layer_changed.connect(_on_layer_changed.unbind(1))
	level.structure_changed.connect(_refresh)
	editor.object_handler.objects_changed.connect(_on_objects_changed)
	add_button.pressed.connect(func() -> void: level.add_layer_in_front(level.active_layer))
	group_button.pressed.connect(_on_group_pressed)
	move_up_button.pressed.connect(func() -> void: level.move_layer(level.active_layer, 1))
	move_down_button.pressed.connect(func() -> void: level.move_layer(level.active_layer, -1))
	remove_button.pressed.connect(_on_remove)
	Tooltip.set_text(add_button, "New Layer")
	Tooltip.set_text(group_button, "New Group from Layer")
	Tooltip.set_text(move_up_button, "Move Forward")
	Tooltip.set_text(move_down_button, "Move Backward")
	Tooltip.set_text(remove_button, "Delete Layer")


func _on_open() -> void:
	_refresh()


func edit_layer(layer: LevelLayer) -> void:
	_selected_group = &""
	if layer == editor.level_handler.active_layer:
		_refresh()
		selection_changed.emit()
	else:
		editor.level_handler.set_active_layer(layer)


func edit_group(group: StringName) -> void:
	_selected_group = group
	_refresh()
	selection_changed.emit()


func get_selected_group() -> StringName:
	return _selected_group


func _on_layer_changed() -> void:
	_selected_group = &""
	if _widgets.is_empty() and editor.level_handler.active_layer:
		_build_fields()
	_refresh()


func _on_objects_changed() -> void:
	var level: LDLevelHandler = editor.level_handler
	if is_open() and level.active_area and level.get_anchor_layer() != _anchor:
		_refresh()


func _refresh() -> void:
	var level: LDLevelHandler = editor.level_handler
	if level.active_layer == null or not is_open():
		return
	
	if not _selected_group.is_empty() and level.groups.get_data(_selected_group).is_empty():
		_selected_group = &""
	
	if _widgets.is_empty():
		_build_fields()
	
	_refreshing = true
	var layers: Array[LevelLayer] = level.active_area.get_layers()
	var layer: LevelLayer = level.active_layer
	_anchor = level.get_anchor_layer()
	var anchored: bool = layer == _anchor
	var grouped: bool = not _selected_group.is_empty()
	var group_anchored: bool = grouped and level.groups.contains_anchor(_selected_group)
	var group_decoration: bool = grouped and level.groups.get_data(_selected_group).get("is_decoration", false)
	LDUi.set_disabled(group_button, grouped or not layer.group.is_empty())
	LDUi.set_disabled(move_up_button, grouped or not level.can_move_layer(layer, 1))
	LDUi.set_disabled(move_down_button, grouped or not level.can_move_layer(layer, -1))
	LDUi.set_disabled(remove_button, grouped or anchored or layers.size() <= 1)
	for widget: PropertyWidget in _widgets.values():
		widget.visible = not grouped
	for widget: PropertyWidget in _group_widgets.values():
		widget.visible = grouped
	
	_widgets.get(&"layer_name").call(&"set_placeholder", level.get_layer_label(layer, false))
	_widgets.get(&"layer_name").set_editable(not anchored)
	_lock_tabs(_widgets.get(TAB_KEY), anchored or (layer.is_decoration and not level.depths.can_be_ground(layer)))
	_widgets.get(&"enabled").set_editable(not anchored)
	_widgets.get(&"distance").visible = not grouped and layer.is_decoration
	_widgets.get(&"silhouette").visible = not grouped and layer.is_effective_decoration()
	_lock_tabs(
			_group_widgets.get(TAB_KEY),
			group_anchored or (group_decoration and not level.depths.can_group_be_ground(_selected_group))
	)
	_group_widgets.get(&"enabled").set_editable(not group_anchored)
	_group_widgets.get(&"distance").visible = group_decoration
	_limit(_widgets.get(&"distance"), level.depths.distance_range(layer))
	if grouped:
		_limit(_group_widgets.get(&"distance"), level.depths.offset_range(_selected_group))
	_anchor_note.visible = not grouped and anchored
	_group_actions.visible = not grouped and not layer.group.is_empty()
	_ungroup_button.visible = grouped
	_actions.visible = not grouped
	LDUi.set_disabled(_merge_button, not level.can_merge_down(layer))
	_visible_button.text = "Hide" if layer.editor_visible else "Show"
	_visible_button.icon = hidden_icon if layer.editor_visible else visible_icon
	_lock_button.text = "Unlock" if layer.locked else "Lock"
	_lock_button.icon = unlock_icon if layer.locked else lock_icon
	for binding: PropertyBinding in _bindings + _group_bindings:
		binding.refresh()
	_refreshing = false
	
	for section: LDFoldSection in _sections.values():
		section.visible = section.content.get_children().any(
				func(child: Node) -> bool: return (child as Control).visible
		)


func _limit(widget: PropertyWidget, span: Vector2) -> void:
	var hint: String = "%s,%s,0.1" % [span.x, span.y]
	if widget.binding.info.get("hint_string") == hint:
		return
	
	widget.binding.info = widget.binding.info.merged({ "hint_string": hint }, true)
	widget.binding = widget.binding


func _add_detail_section(heading: String) -> void:
	var section: LDFoldSection = section_scene.instantiate() as LDFoldSection
	detail_container.add_child(section)
	section.setup(heading, true)
	_sections[heading] = section


func _add_tab(widget: PropertyWidget) -> void:
	(widget.get(&"label") as Control).visible = false
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_button.get_parent().add_child(widget)


func _lock_tabs(tabs: PropertyWidget, locked: bool) -> void:
	tabs.modulate.a = LOCKED_ALPHA if locked else 1.0
	for button: Node in tabs.find_children("*", "Button", true, false):
		(button as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP


func _build_fields() -> void:
	var level: LDLevelHandler = editor.level_handler
	for heading: String in ["Layer", "Appearance", "Depth", GROUP_SECTION]:
		_add_detail_section(heading)
	
	var swatches: PackedStringArray = []
	for color: Color in LDLevelHandler.TAG_COLORS:
		swatches.append("#" + color.to_html())
	
	_add_field(&"layer_name", "Name", { "type": TYPE_STRING })
	_add_field(&"color_tag", "Tag", { "type": TYPE_INT, "widget": &"swatches", "hint_string": ",".join(swatches) })
	_add_field(&"enabled", "Enabled", { "type": TYPE_BOOL })
	_add_field(&"modulation", "Tint", { "type": TYPE_COLOR })
	_add_field(&"silhouette", "Show Silhouette", { "type": TYPE_BOOL })
	_add_bound(
			TAB_KEY, "Type", func() -> Variant: return int(level.active_layer.is_decoration),
			func(value: Variant) -> void: level.set_layer_property(level.active_layer, &"is_decoration", bool(value)),
			DECORATION_TABS
	)
	_add_field(&"distance", "Distance", DEPTH_INFO)
	_add_group_field(&"name", "Group Name", "", { "type": TYPE_STRING })
	_add_group_bound(
			TAB_KEY, "Type", func() -> Variant: return int(level.groups.get_data(_selected_group).get(TAB_KEY, false)),
			func(value: Variant) -> void: level.groups.set_property(_selected_group, &"is_decoration", bool(value)),
			DECORATION_TABS
	)
	_add_group_field(&"distance", "Distance Offset", 0.0, DEPTH_INFO)
	_add_group_field(&"modulation", "Tint", Color.WHITE, { "type": TYPE_COLOR })
	_add_group_field(&"enabled", "Enabled", true, { "type": TYPE_BOOL })
	_anchor_note = Label.new()
	_anchor_note.text = "Mario is on this layer so it always stays enabled and on the ground."
	_anchor_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_anchor_note.custom_minimum_size.x = NOTE_WIDTH
	_anchor_note.modulate.a = 0.55
	GDSS.add_class(_anchor_note, LDStyle.MUTE)
	_sections["Layer"].content.add_child(_anchor_note)
	_group_actions = HBoxContainer.new()
	_group_actions.alignment = BoxContainer.ALIGNMENT_END
	_group_actions.add_theme_constant_override(&"separation", 6)
	_sections["Layer"].content.add_child(_group_actions)
	_detail_button("Edit Group", func() -> void: edit_group(level.active_layer.group), _group_actions)
	_detail_button("Remove from Group", _leave_group, _group_actions)
	_ungroup_button = _detail_button(
			"Ungroup", func() -> void: level.groups.dissolve(_selected_group), _sections[GROUP_SECTION].content
	)
	var push: Control = Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_container.add_child(push)
	_actions = HFlowContainer.new()
	_actions.add_theme_constant_override(&"h_separation", 6)
	_actions.add_theme_constant_override(&"v_separation", 6)
	detail_container.add_child(_actions)
	_action_button("Select", select_icon, "Select every object on this layer", _select_objects)
	_action_button(
			"Duplicate", duplicate_icon, "Duplicate this layer and its objects",
			func() -> void: level.duplicate_layer(level.active_layer)
	)
	_visible_button = _action_button(
			"Hide",
			hidden_icon,
			"Hide this layer in the editor",
			func() -> void: level.set_layer_property(
					level.active_layer, &"editor_visible", not level.active_layer.editor_visible
			),
	)
	_lock_button = _action_button(
			"Lock", lock_icon, "Stop objects on this layer from being edited",
			func() -> void: level.set_layer_property(level.active_layer, &"locked", not level.active_layer.locked)
	)
	_merge_button = _action_button(
			"Merge Down", merge_icon, "Merge into the layer behind",
			func() -> void: level.merge_down(level.active_layer)
	)
	Tooltip.set_text(_merge_button, "Merge into the layer behind", Tooltip.Placement.UNDER)


func _action_button(text: String, icon: Texture2D, tip: String, on_press: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.icon = icon
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(on_press)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = ROW_HEIGHT
	button.add_theme_constant_override(&"icon_max_width", int(ICON_SIZE))
	GDSS.set_classes(button, ACTION_CLASSES)
	Tooltip.set_text(button, tip, Tooltip.Placement.ABOVE)
	_actions.add_child(button)
	return button


func _select_objects() -> void:
	var layer: LevelLayer = editor.level_handler.active_layer
	var objects: Array[GameObject] = []
	if layer.is_effective_visible() and not layer.locked:
		objects = layer.get_objects()
	editor.object_handler.selection.set_objects(objects)


func _detail_button(text: String, on_press: Callable, parent: Control) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(on_press)
	GDSS.set_classes(button, ACTION_CLASSES)
	parent.add_child(button)
	return button


func _add_group_field(property: StringName, label: String, default: Variant, info: Dictionary) -> void:
	var level: LDLevelHandler = editor.level_handler
	_add_group_bound(
			property,
			label,
			func() -> Variant: return (level.groups.get_data(_selected_group).get(property, default)),
			func(value: Variant) -> void:
				if property != &"name" or not String(value).is_empty():
					level.groups.set_property(_selected_group, property, value),
			info,
	)


func _add_group_bound(key: StringName, label: String, getter: Callable, setter: Callable, info: Dictionary) -> void:
	var binding: PropertyBinding = PropertyBinding.new(getter, _unless_refreshing(setter), label, info)
	var widget: PropertyWidget = PropertyWidget.create(binding)
	LDForm.compact(widget)
	if key == TAB_KEY:
		_add_tab(widget)
	else:
		_sections[GROUP_SECTION].content.add_child(widget)
	_group_bindings.append(binding)
	_group_widgets.set(key, widget)


func _add_field(property: StringName, label: String, info: Dictionary) -> void:
	var level: LDLevelHandler = editor.level_handler
	_add_bound(
			property, label, func() -> Variant: return level.active_layer.get(property),
			func(value: Variant) -> void: level.set_layer_property(level.active_layer, property, value), info
	)


func _add_bound(key: StringName, label: String, getter: Callable, setter: Callable, info: Dictionary) -> void:
	var binding: PropertyBinding = PropertyBinding.new(getter, _unless_refreshing(setter), label, info)
	var widget: PropertyWidget = PropertyWidget.create(binding)
	LDForm.compact(widget)
	if key == TAB_KEY:
		_add_tab(widget)
	else:
		_sections[FIELD_SECTIONS.get(key, "Layer")].content.add_child(widget)
	_bindings.append(binding)
	_widgets.set(key, widget)


func _unless_refreshing(setter: Callable) -> Callable:
	return func(value: Variant) -> void:
		if not _refreshing:
			setter.call(value)


func _on_group_pressed() -> void:
	var level: LDLevelHandler = editor.level_handler
	if _selected_group.is_empty() and level.active_layer.group.is_empty():
		_selected_group = level.groups.create(level.active_layer)
		_refresh()


func _leave_group() -> void:
	var level: LDLevelHandler = editor.level_handler
	var others: Array[LevelLayer] = level.groups.get_members(level.active_layer.group)
	others.erase(level.active_layer)
	if others.is_empty():
		level.groups.dissolve(level.active_layer.group)
	else:
		level.move_layers([level.active_layer], others.back(), true, &"")


func _on_remove() -> void:
	var level: LDLevelHandler = editor.level_handler
	var layer: LevelLayer = level.active_layer
	var count: int = layer.get_objects().size()
	if count == 0:
		level.remove_layer(layer)
		return
	
	UIConfirm.ask(
			view,
			"Delete Layer",
			"Delete %s and the %d %s on it?" % [
				level.get_layer_label(layer),
				count,
				"object" if count == 1 else "objects",
			],
			"Delete",
			level.remove_layer.bind(layer),
	)
