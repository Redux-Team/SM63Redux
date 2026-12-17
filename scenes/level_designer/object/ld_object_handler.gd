class_name LDObjectHandler
extends LDHandler

signal objects_changed
signal objects_restyled(objects: Array[GameObject])

const BY_PLACEMENT: int = -2

@export var selection: LDSelection
@export var clipboard: LDClipboard
@export var browser: LDObjectBrowserPanel
@export var inspector: LDInspectorPanel
@export var text_editor: LDTextEditor

var revision: int = 0
var _change_queued: bool = false


static func get_transforms(objects: Array[GameObject]) -> Array[Transform2D]:
	var transforms: Array[Transform2D] = []
	for object: GameObject in objects:
		transforms.append(object.transform)
	
	return transforms


func notify_changed() -> void:
	revision += 1
	if not _change_queued:
		_change_queued = true
		_flush_changed.call_deferred()


func spawn(object_id: StringName, local_position: Vector2) -> GameObject:
	var data: ObjectData = ObjectData.create(object_id)
	data.position = local_position
	editor.tool_handler.apply_placement_values(data)
	return ObjectRegistry.spawn(data, GameObject.Context.EDITOR)


func add_objects(objects: Array[GameObject], layer: LevelLayer, action_name: String = "Add Objects", select: bool = true) -> void:
	if objects.is_empty():
		return
	
	var action: LDHistoryHandler.Action = editor.history_handler.create(action_name)
	for object: GameObject in objects:
		if object.unique:
			for existing: GameObject in (editor.level_handler.active_area.get_all_objects()):
				if existing.id == object.id:
					queue_removal(action, existing)
		
		queue_addition(action, object, layer)
	
	action.commit()
	if select:
		selection.set_objects(objects)


func change_kind(objects: Array[GameObject], id: StringName) -> void:
	var area: LevelArea = editor.level_handler.active_area
	var action: LDHistoryHandler.Action = editor.history_handler.create("Change Style")
	var changed: Array[GameObject] = []
	for object: GameObject in objects:
		if object.id == id:
			changed.append(object)
			continue
		var data: ObjectData = object.to_data()
		data.id = id
		for property: ObjectProperty in object.properties:
			if property.group == LDInspectorPanel.HIDDEN_GROUP:
				data.values.erase(property.key)
		var replacement: GameObject = ObjectRegistry.spawn(data, GameObject.Context.EDITOR)
		if replacement == null:
			continue
		var layer: LevelLayer = area.get_layer_of(object)
		var at: int = object.get_index()
		action.do(_detach.bind(object)).undo(_attach.bind(object, layer, at)).keep_on_undo(object)
		action.do(_attach.bind(replacement, layer, at)).undo(_detach.bind(replacement)).keep_on_do(replacement)
		changed.append(replacement)
	
	action.commit()
	selection.set_objects(changed)


func remove_objects(objects: Array[GameObject], action_name: String = "Delete Objects") -> void:
	var removable: Array[GameObject] = objects.filter(
			func(object: GameObject) -> bool:
				return object.has_flag(GameObject.Flag.DELETABLE)
	)
	if removable.is_empty():
		return
	
	removable.sort_custom(
			func(a: GameObject, b: GameObject) -> bool:
				return a.get_index() < b.get_index()
	)
	var action: LDHistoryHandler.Action = editor.history_handler.create(action_name)
	for object: GameObject in removable:
		queue_removal(action, object)
	
	action.commit()


func transform_objects(objects: Array[GameObject], before: Array[Transform2D], after: Array[Transform2D], action_name: String, merge: bool = false) -> void:
	if before == after:
		return
	
	editor.history_handler.create(
			action_name, UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE
	).do(_set_transforms.bind(objects, after)).undo(_set_transforms.bind(objects, before)).commit()


func set_values(objects: Array[GameObject], key: StringName, value: Variant) -> void:
	var before: Array = []
	var after: Array = []
	for object: GameObject in objects:
		before.append(object.get_value(key))
		after.append(value)
	
	if before == after:
		return
	
	editor.history_handler.create("Set %s" % String(key).capitalize(), UndoRedo.MERGE_ENDS).do(
			_set_values.bind(objects, key, after)
	).undo(_set_values.bind(objects, key, before)).commit()


func commit_values(objects: Array[GameObject], key: StringName, before: Array, after: Array, action_name: String) -> void:
	if before == after:
		return
	
	editor.history_handler.create(action_name).do(_set_values.bind(objects, key, after)).undo(
			_set_values.bind(objects, key, before)
	).commit()


func reorder_objects(objects: Array[GameObject], to_front: bool) -> void:
	if objects.is_empty():
		return
	
	var sorted: Array[GameObject] = objects.duplicate()
	sorted.sort_custom(
			func(a: GameObject, b: GameObject) -> bool:
				return a.get_index() < b.get_index()
	)
	var before: Array[int] = []
	for object: GameObject in sorted:
		before.append(object.get_index())
	
	editor.history_handler.create("Bring to Front" if to_front else "Send to Back").do(
			_move_to_end.bind(sorted, to_front)
	).undo(_restore_indices.bind(sorted, before)).commit()


func can_move_to_layer(object: GameObject, layer: LevelLayer) -> bool:
	return (
			not layer.locked
			and object.is_region() == layer is RegionLayer
			and editor.level_handler.active_area.get_layer_of(object) != layer
			and not (object.id == LDLevelHandler.PLAYER_ID and layer.is_effective_decoration())
	)


func move_to_layer(objects: Array[GameObject], layer: LevelLayer) -> void:
	var moved: Array[GameObject] = objects.filter(
			func(object: GameObject) -> bool: return can_move_to_layer(object, layer)
	)
	if moved.is_empty():
		return
	
	moved.sort_custom(
			func(a: GameObject, b: GameObject) -> bool:
				return a.get_index() < b.get_index()
	)
	var area: LevelArea = editor.level_handler.active_area
	var action: LDHistoryHandler.Action = editor.history_handler.create(
			"Move to %s" % editor.level_handler.get_layer_label(layer)
	)
	for object: GameObject in moved:
		action.do(move_object_to.bind(object, layer, -1)).undo(
				move_object_to.bind(object, area.get_layer_of(object), object.get_index())
		)
	
	action.commit()
	editor.level_handler.set_active_layer(layer)


func move_to_neighbour_layer(objects: Array[GameObject], direction: int) -> void:
	if objects.is_empty():
		return
	
	var level: LDLevelHandler = editor.level_handler
	var origin: LevelLayer = level.active_area.get_layer_of(objects.back())
	var target: LevelLayer = level.get_neighbour(origin, direction)
	while target and target.locked:
		target = level.get_neighbour(target, direction)
	
	if target:
		move_to_layer(objects, target)


func move_object_to(object: GameObject, layer: LevelLayer, at: int) -> void:
	object.get_parent().remove_child(object)
	layer.add_object(object, at)
	var moved: Array[GameObject] = [object]
	objects_restyled.emit(moved)
	notify_changed()


func queue_addition(action: LDHistoryHandler.Action, object: GameObject, layer: LevelLayer) -> void:
	var level: LDLevelHandler = editor.level_handler
	var target: LevelLayer = level.active_area.regions if object.is_region() else layer
	if target is RegionLayer and not object.is_region():
		target = level.active_layer
	action.do(_attach.bind(object, target, BY_PLACEMENT)).undo(_detach.bind(object)).keep_on_do(object)


func queue_removal(action: LDHistoryHandler.Action, object: GameObject) -> void:
	var layer: LevelLayer = editor.level_handler.active_area.get_layer_of(object)
	action.do(_detach.bind(object)).undo(_attach.bind(object, layer, object.get_index())).keep_on_undo(object)


func _flush_changed() -> void:
	_change_queued = false
	objects_changed.emit()


func _attach(object: GameObject, layer: LevelLayer, at: int) -> void:
	layer.add_object(object, _placement_index(object, layer) if at == BY_PLACEMENT else at)
	notify_changed()


func _placement_index(object: GameObject, layer: LevelLayer) -> int:
	match object.placement:
		GameObject.Placement.BEHIND_ALL:
			return 0
		GameObject.Placement.BEHIND_PLAYER, GameObject.Placement.FRONT_PLAYER:
			for each: GameObject in layer.get_objects():
				if each.id == LDLevelHandler.PLAYER_ID:
					return each.get_index() + (1 if object.placement == GameObject.Placement.FRONT_PLAYER else 0)
	
	return -1


func _detach(object: GameObject) -> void:
	object.get_parent().remove_child(object)
	selection.forget(object)
	notify_changed()


func _move_to_end(objects: Array[GameObject], to_front: bool) -> void:
	for i: int in objects.size():
		var object: GameObject = objects[i if to_front else objects.size() - 1 - i]
		object.get_parent().move_child(object, -1 if to_front else 0)
	notify_changed()


func _restore_indices(objects: Array[GameObject], indices: Array[int]) -> void:
	for i: int in objects.size():
		var object: GameObject = objects[i]
		object.get_parent().move_child(object, indices[i])
	notify_changed()


func _set_transforms(objects: Array[GameObject], transforms: Array[Transform2D]) -> void:
	for i: int in objects.size():
		var object: GameObject = objects[i]
		object.transform = transforms[i]
		object.invalidate_bounds()
	
	notify_changed()


func _set_values(objects: Array[GameObject], key: StringName, values: Array) -> void:
	for i: int in objects.size():
		(objects[i] as GameObject).set_value(key, values[i])
	
	objects_restyled.emit(objects)
	notify_changed()
