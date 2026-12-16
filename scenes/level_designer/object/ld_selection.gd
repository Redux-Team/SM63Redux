class_name LDSelection
extends LDComponent

signal changed

@export var deselect_button: BaseButton
@export var delete_button: BaseButton

var revision: int = 0
var _objects: Array[GameObject] = []
var _members: Dictionary = {}
var _forgotten: bool = false
var _bounds: Rect2 = Rect2()
var _bounds_frame: int = -1


func _unhandled_input(event: InputEvent) -> void:
	var objects: LDObjectHandler = editor.object_handler
	var shortcuts: Dictionary = {
		&"ld_select_all": func() -> void: set_objects(editor.level_handler.get_selectable_objects()),
		&"ld_delete": func() -> void: objects.remove_objects(get_objects()),
		&"ld_move_to_layer_front": func() -> void: objects.move_to_neighbour_layer(get_objects(), 1),
		&"ld_move_to_layer_back": func() -> void: objects.move_to_neighbour_layer(get_objects(), -1),
	}
	if not editor.interface_handler.is_panel_open():
		shortcuts.set(&"ld_back", clear)
	editor.run_shortcuts(event, shortcuts)


func _setup() -> void:
	LDUi.bind_button(deselect_button, clear)
	LDUi.bind_button(delete_button, func() -> void: editor.object_handler.remove_objects(get_objects()))
	changed.connect(_refresh_buttons)
	_refresh_buttons()
	editor.level_handler.level_opened.connect(clear)
	editor.level_handler.area_changed.connect(clear.unbind(1))
	editor.level_handler.structure_changed.connect(_prune)
	editor.object_handler.objects_changed.connect(_prune)


func get_objects() -> Array[GameObject]:
	_drop_forgotten()
	return _objects.duplicate()


func set_objects(objects: Array[GameObject]) -> void:
	_objects.clear()
	_members.clear()
	_forgotten = false
	for object: GameObject in objects:
		if not _members.has(object) and _is_selectable(object):
			_objects.append(object)
			_members.set(object, true)
	
	_changed()


func add(objects: Array[GameObject]) -> void:
	_drop_forgotten()
	for object: GameObject in objects:
		if not _members.has(object) and _is_selectable(object):
			_objects.append(object)
			_members.set(object, true)
	
	_changed()


func toggle(object: GameObject) -> void:
	_drop_forgotten()
	if _members.has(object):
		_objects.erase(object)
		_members.erase(object)
	elif _is_selectable(object):
		_objects.append(object)
		_members.set(object, true)
	
	_changed()


func clear() -> void:
	_drop_forgotten()
	if _objects.is_empty():
		return
	
	_objects.clear()
	_members.clear()
	_changed()


func has(object: GameObject) -> bool:
	return _members.has(object)


func is_empty() -> bool:
	return _members.is_empty()


func get_global_bounds() -> Rect2:
	var frame: int = Engine.get_process_frames()
	if frame == _bounds_frame:
		return _bounds
	
	_drop_forgotten()
	_bounds = Rect2()
	for i: int in _objects.size():
		var rect: Rect2 = _objects.get(i).get_global_bounds()
		_bounds = rect if i == 0 else _bounds.merge(rect)
	_bounds_frame = frame
	return _bounds


func forget(object: GameObject) -> void:
	if _members.has(object):
		_members.erase(object)
		_forgotten = true
		_bounds_frame = -1
		revision += 1


func _drop_forgotten() -> void:
	if _members.size() != _objects.size():
		_objects = _objects.filter(func(object: Variant) -> bool: return _members.has(object))


func _changed() -> void:
	_bounds_frame = -1
	revision += 1
	changed.emit()


func _prune() -> void:
	_drop_forgotten()
	_bounds_frame = -1
	var kept: Array[GameObject] = _objects.filter(
			func(object: GameObject) -> bool:
				return is_instance_valid(object) and object.is_inside_tree()
	)
	if kept.size() != _objects.size() or _forgotten:
		_forgotten = false
		_objects = kept
		_members.clear()
		for object: GameObject in kept:
			_members.set(object, true)
		_changed()


func _is_selectable(object: GameObject) -> bool:
	return is_instance_valid(object) and object.is_inside_tree() and object.has_flag(GameObject.Flag.SELECTABLE)


func _refresh_buttons() -> void:
	_drop_forgotten()
	LDUi.set_disabled(deselect_button, _objects.is_empty())
	LDUi.set_disabled(
			delete_button,
			not _objects.any(func(object: GameObject) -> bool: return (object.has_flag(GameObject.Flag.DELETABLE))),
	)
