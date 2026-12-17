class_name LDSelectTool
extends LDTool

const CLICK_THRESHOLD: float = 3.0

@export var move_tool: LDMoveTool
@export var box_color: Color = Color(0.39, 0.59, 0.93, 0.2)
@export var box_outline_color: Color = Color(0.39, 0.59, 0.93, 0.8)

var _box_start: Vector2
var _box_end: Vector2
var _boxing: bool = false
var _cycle_to: GameObject
var _press_screen: Vector2


func _deactivate() -> void:
	_boxing = false


func _cancel() -> void:
	_boxing = false
	move_tool._cancel()


func _tool_input(event: InputEvent, world_position: Vector2) -> bool:
	if move_tool.is_dragging():
		var handled: bool = move_tool.handle_drag(event, world_position)
		var released: InputEventMouseButton = event as InputEventMouseButton
		if released and released.button_index == MOUSE_BUTTON_LEFT and not released.pressed:
			_finish_cycle(released.position)
		return handled
	
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button and mouse_button.button_index == MOUSE_BUTTON_LEFT:
		if mouse_button.pressed:
			_press(mouse_button, world_position)
		else:
			_release(mouse_button)
		return true
	
	if event is InputEventMouseMotion and _boxing:
		_box_end = world_position
		return true
	
	if event is InputEventMouseMotion:
		editor.viewport_handler.set_cursor(
				Control.CURSOR_MOVE
				if editor.viewport_handler.overlay.highlight.pick(world_position)
				else cursor
		)
	return false


func _draw_overlay(overlay: LDOverlay) -> void:
	if _boxing:
		overlay.draw_world_rect(_get_box(), box_color, true)
		overlay.draw_world_rect(_get_box(), box_outline_color)


func _press(mouse_button: InputEventMouseButton, world_position: Vector2) -> void:
	var selection: LDSelection = editor.object_handler.selection
	var hit: GameObject = editor.viewport_handler.pick(world_position)
	_cycle_to = null
	if hit and hit.is_region():
		hit = _cycle_from(hit, world_position, mouse_button)
	if hit == null:
		_boxing = true
		_box_start = world_position
		_box_end = world_position
		editor.viewport_handler.set_cursor(Control.CURSOR_CROSS)
		if not (mouse_button.shift_pressed or mouse_button.ctrl_pressed):
			selection.clear()
		return
	
	if mouse_button.ctrl_pressed:
		selection.toggle(hit)
		return
	
	if mouse_button.shift_pressed:
		selection.add([hit])
	elif not selection.has(hit):
		selection.set_objects([hit])
	
	if mouse_button.double_click and editor.object_handler.text_editor.begin(hit):
		return
	
	move_tool.begin_drag(world_position)
	if selection.get_objects().size() == 1:
		editor.tool_handler.enter_edit_tool(hit)


func _release(mouse_button: InputEventMouseButton) -> void:
	if not _boxing:
		return
	
	_boxing = false
	editor.viewport_handler.reset_cursor()
	if editor.viewport_handler.to_screen(_box_start).distance_to(
			editor.viewport_handler.to_screen(_box_end)
	) <= CLICK_THRESHOLD:
		return
	
	var found: Array[GameObject] = editor.viewport_handler.objects_in_rect(_get_box())
	if mouse_button.shift_pressed or mouse_button.ctrl_pressed:
		editor.object_handler.selection.add(found)
	else:
		editor.object_handler.selection.set_objects(found)


func _cycle_from(hit: GameObject, world_position: Vector2, mouse_button: InputEventMouseButton) -> GameObject:
	var selected: Array[GameObject] = editor.object_handler.selection.get_objects()
	var stack: Array[GameObject] = editor.viewport_handler.regions_at(world_position)
	if selected.size() != 1 or not stack.has(selected.front()):
		return hit
	
	if stack.size() > 1 and not (mouse_button.shift_pressed or mouse_button.ctrl_pressed):
		_cycle_to = stack.get((stack.find(selected.front()) + 1) % stack.size())
		_press_screen = mouse_button.position
	return selected.front()


func _finish_cycle(screen_position: Vector2) -> void:
	var target: GameObject = _cycle_to
	_cycle_to = null
	if not is_instance_valid(target) or screen_position.distance_to(_press_screen) > CLICK_THRESHOLD:
		return
	
	editor.object_handler.selection.set_objects([target])
	editor.tool_handler.enter_edit_tool(target)


func _get_box() -> Rect2:
	return Rect2(_box_start, Vector2.ZERO).expand(_box_end)
