class_name LevelCuller
extends Node

@export var margin: float = 448.0
@export var frames_between_updates: int = 4

var floor_line: float = INF
var kill_line: float = INF

var _objects: Array[Node2D] = []
var _owners: Array[GameObject] = []
var _visuals: Dictionary[GameObject, bool] = {}
var _visual_order: Array[GameObject] = []
var _visuals_dirty: bool = false
var _object_cursor: int = 0
var _visual_cursor: int = 0
var _full_pass: bool = false


func _physics_process(_delta: float) -> void:
	var zoom: float = get_viewport().get_canvas_transform().get_scale().x
	_update_objects(get_viewport().get_visible_rect().grow(margin * zoom))
	_update_visuals(_visible_world_rect())
	_full_pass = false


func refresh() -> void:
	_full_pass = true


func track(object: Node2D, owner_object: GameObject = null) -> void:
	var colliders: Array[CollisionObject2D] = _colliders_of(object)
	for collider: CollisionObject2D in colliders:
		if collider is StaticBody2D:
			return
	
	_objects.append(object)
	_owners.append(owner_object)
	for collider: CollisionObject2D in colliders:
		collider.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE


func track_visuals(object: GameObject) -> void:
	if _visuals.has(object):
		return
	
	_visuals.set(object, false)
	_visuals_dirty = true
	object.tree_exiting.connect(_release.bind(object), CONNECT_ONE_SHOT)


func _update_objects(view: Rect2) -> void:
	var steps: int = mini(_steps(_objects.size()), _objects.size())
	while steps > 0:
		steps -= 1
		if _object_cursor >= _objects.size():
			_object_cursor = 0
		if not is_instance_valid(_objects.get(_object_cursor)):
			_objects.remove_at(_object_cursor)
			_owners.remove_at(_object_cursor)
			continue
		
		var object: Node2D = _objects.get(_object_cursor)
		var falling_out: bool = object is Entity and object.global_position.y > floor_line
		if falling_out and object.global_position.y > kill_line:
			if not object.is_queued_for_deletion():
				object.queue_free()
			_object_cursor += 1
			continue
		
		var awake: bool = falling_out or _is_in_view(object, _owners.get(_object_cursor), view)
		if awake != (object.process_mode != Node.PROCESS_MODE_DISABLED):
			_set_awake(object, awake)
		_object_cursor += 1


func _is_in_view(object: Node2D, owner_object: GameObject, view: Rect2) -> bool:
	if is_instance_valid(owner_object) and owner_object.game_root == object:
		return view.intersects(_canvas_bounds(owner_object))
	return view.has_point(object.get_global_transform_with_canvas().origin)


func _update_visuals(view: Rect2) -> void:
	if _visuals_dirty:
		_visuals_dirty = false
		_visual_order.assign(_visuals.keys())
	
	var count: int = _visual_order.size()
	for i: int in mini(_steps(count), count):
		var object: GameObject = _visual_order.get((_visual_cursor + i) % count)
		var culled: bool = not view.intersects(_canvas_bounds(object))
		if culled != _visuals.get(object):
			_visuals.set(object, culled)
			_apply_culled(object, culled)
	
	if count > 0:
		_visual_cursor = (_visual_cursor + _steps(count)) % count


func _steps(total: int) -> int:
	if _full_pass:
		return total
	return ceili(float(total) / maxi(frames_between_updates, 1))


func _release(object: GameObject) -> void:
	_apply_culled(object, false)
	_visuals.erase(object)
	_visuals_dirty = true


func _apply_culled(object: GameObject, culled: bool) -> void:
	RenderingServer.canvas_item_set_visible(object.get_canvas_item(), object.visible and not culled)


func _canvas_bounds(object: GameObject) -> Rect2:
	var anchor: Node2D = object
	if is_instance_valid(object.game_root) and object.game_root is Node2D:
		anchor = object.game_root
	
	return anchor.get_global_transform_with_canvas() * object.get_local_bounds()


func _visible_world_rect() -> Rect2:
	return get_viewport().get_visible_rect().grow(margin)


func _set_awake(object: Node2D, awake: bool) -> void:
	object.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
	for collider: CollisionObject2D in _colliders_of(object):
		var area: Area2D = collider as Area2D
		if area:
			area.monitoring = awake


func _colliders_of(object: Node2D) -> Array[CollisionObject2D]:
	var result: Array[CollisionObject2D] = []
	var stack: Array[Node] = [object]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var collider: CollisionObject2D = node as CollisionObject2D
		if collider:
			result.append(collider)
		
		stack.append_array(node.get_children())
	
	return result
