class_name LDLayout
extends LDComponent

enum Kind {
	DOCKED,
	RAILS,
	COMMAND,
}

const MARGIN: float = 12.0
const COMPACT_TEST_SCALE: float = 0.8

@export var placed: Array[Control]
@export var history_buttons: Array[Control]
@export var dock: BoxContainer
@export var history_separator: Control
@export var history_bar: Control
@export var history_box: BoxContainer
@export var tool_rail: Control
@export var tools: LDToolRail
@export var panel_rail: Control
@export var bottom_bar: Control
@export var test_button: Control
@export var side_area: Control
@export var bottom_area: Control

var _snapshot: Dictionary[Control, Dictionary] = {}
var _homes: Dictionary[Control, Node] = {}
var _order: Dictionary[Control, int] = {}


func _setup() -> void:
	for control: Control in placed:
		_snapshot.set(control, _capture(control))
	
	for control: Control in _movable():
		_homes.set(control, control.get_parent())
		_order.set(control, control.get_index())
	
	Settings.level_designer.layout_changed.connect(apply)
	apply()


func apply() -> void:
	_restore()
	match Settings.level_designer.layout.current_value as Kind:
		Kind.RAILS:
			_rails()
		Kind.COMMAND:
			_command()
	
	tools.refresh_axis()
	_refit.call_deferred()


func _rails() -> void:
	history_separator.visible = false
	history_bar.visible = true
	for button: Control in history_buttons:
		button.reparent(history_box, false)
	
	_place(history_bar, Vector4(0, 1, 0, 1), Vector4(MARGIN, -MARGIN, MARGIN, -MARGIN), 1, 0)
	_place(bottom_bar, Vector4(0.5, 1, 0.5, 1), Vector4(0, -50, 0, -7), 2, 0)
	_place(panel_rail, Vector4(1, 0.5, 1, 0.5), Vector4(-52, 0, -16, 0), 0, 2)
	test_button.pivot_offset = test_button.size
	test_button.scale = Vector2.ONE * COMPACT_TEST_SCALE


func _command() -> void:
	tools.bar.vertical = false
	dock.visible = true
	tool_rail.reparent(dock, false)
	bottom_bar.reparent(dock, false)
	_place(dock, Vector4(0, 1, 0, 1), Vector4(MARGIN, -MARGIN, MARGIN, -MARGIN), 1, 0)
	_place(bottom_area, Vector4(0, 0.45, 1, 1), Vector4(MARGIN, 0, -MARGIN, -60), 1, 1)


func _place(control: Control, anchors: Vector4, offsets: Vector4, grow_x: int, grow_y: int) -> void:
	control.anchor_left = anchors.x
	control.anchor_top = anchors.y
	control.anchor_right = anchors.z
	control.anchor_bottom = anchors.w
	control.offset_left = offsets.x
	control.offset_top = offsets.y
	control.offset_right = offsets.z
	control.offset_bottom = offsets.w
	control.grow_horizontal = grow_x as Control.GrowDirection
	control.grow_vertical = grow_y as Control.GrowDirection


func _capture(control: Control) -> Dictionary:
	return {
		&"anchors": Vector4(
				control.anchor_left,
				control.anchor_top,
				control.anchor_right,
				control.anchor_bottom,
		),
		&"offsets": Vector4(
				control.offset_left,
				control.offset_top,
				control.offset_right,
				control.offset_bottom,
		),
		&"grow_x": control.grow_horizontal,
		&"grow_y": control.grow_vertical,
		&"visible": control.visible,
		&"scale": control.scale,
		&"pivot": control.pivot_offset,
	}


func _restore() -> void:
	for control: Control in _snapshot:
		var state: Dictionary = _snapshot.get(control)
		_place(
				control,
				state.get(&"anchors"),
				state.get(&"offsets"),
				state.get(&"grow_x"),
				state.get(&"grow_y"),
		)
		control.visible = state.get(&"visible")
		control.scale = state.get(&"scale")
		control.pivot_offset = state.get(&"pivot")
	
	for control: Control in _movable():
		if control.get_parent() != _homes.get(control):
			control.reparent(_homes.get(control), false)
	
	for control: Control in _movable():
		_homes.get(control).move_child(control, _order.get(control))
	
	dock.visible = false
	history_separator.visible = true
	tools.bar.vertical = true


func _movable() -> Array[Control]:
	var controls: Array[Control] = history_buttons.duplicate()
	controls.append_array([tool_rail, bottom_bar])
	return controls


func _refit() -> void:
	var interface: LDInterfaceHandler = editor.interface_handler
	if interface.current_panel and interface.is_panel_open():
		interface.current_panel.fit_view()
		interface.window.fit()
