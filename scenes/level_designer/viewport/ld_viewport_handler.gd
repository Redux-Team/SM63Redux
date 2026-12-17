class_name LDViewportHandler
extends LDHandler

const AXIS_THRESHOLD: float = 0.92
const CELL_SIZE: float = 256.0
const MAX_CELLS: int = 64
const BOUNDS_MARGIN: float = 1.0

@export var input_surface: Control
@export var camera_control: LDCameraControl
@export var overlay: LDOverlay
@export var touch_input: LDTouchInput
@export var snap_size: float = 4.0

var _indices: Dictionary[LevelLayer, PickIndex] = {}


static func resize_cursor(screen_direction: Vector2) -> Control.CursorShape:
	var direction: Vector2 = screen_direction.normalized()
	if absf(direction.x) > AXIS_THRESHOLD:
		return Control.CURSOR_HSIZE
	if absf(direction.y) > AXIS_THRESHOLD:
		return Control.CURSOR_VSIZE
	return Control.CURSOR_FDIAGSIZE if direction.x * direction.y > 0.0 else Control.CURSOR_BDIAGSIZE


func _setup() -> void:
	input_surface.gui_input.connect(_on_gui_input)
	editor.tool_handler.tool_changed.connect(_on_tool_changed.unbind(1))
	editor.level_handler.level_opened.connect(_forget_indices)
	editor.level_handler.area_changed.connect(_forget_indices.unbind(1))
	editor.level_handler.structure_changed.connect(_prune_indices)
	editor.history_handler.changed.connect(_forget_indices)


func get_world_mouse() -> Vector2:
	return editor.world.get_global_mouse_position()


func get_layer_mouse(layer: LevelLayer) -> Vector2:
	return to_layer(layer, get_world_mouse())


func to_layer(layer: LevelLayer, world_position: Vector2) -> Vector2:
	return layer.get_objects_root().get_global_transform().affine_inverse() * world_position


func to_screen(world_position: Vector2) -> Vector2:
	return editor.world.get_canvas_transform() * world_position


func snap(local_position: Vector2) -> Vector2:
	if Input.is_action_pressed(&"ld_snap_bypass"):
		return local_position
	
	return local_position.snapped(Vector2.ONE * snap_size)


func pick(world_position: Vector2) -> GameObject:
	if editor.mode == LDMode.REGION:
		var stack: Array[GameObject] = regions_at(world_position)
		return stack.front() if not stack.is_empty() else null
	
	var level: LDLevelHandler = editor.level_handler
	var layers: Array[LevelLayer] = level.get_selectable_layers()
	var live: Dictionary[Node, Array] = {}
	for object: GameObject in editor.object_handler.selection.get_objects():
		(live.get_or_add(object.get_parent(), []) as Array).append(object)
	
	var edited: LevelLayer = level.get_edit_layer()
	if layers.has(edited):
		var own: GameObject = _pick_in(edited, world_position, live)
		if own:
			return own
	
	for i: int in range(layers.size() - 1, -1, -1):
		var layer: LevelLayer = layers.get(i)
		if layer == edited:
			continue
		
		var hit: GameObject = _pick_in(layer, world_position, live)
		if hit:
			return hit
	
	return null


func regions_at(world_position: Vector2) -> Array[GameObject]:
	var regions: RegionLayer = editor.level_handler.active_area.regions
	var found: Array[GameObject] = []
	for object: GameObject in regions.get_objects():
		if _is_pickable(object, regions) and object.contains_point(world_position):
			found.append(object)
	
	found.sort_custom(
			func(a: GameObject, b: GameObject) -> bool:
				return a.get_global_bounds().get_area() < b.get_global_bounds().get_area()
	)
	return found


func objects_in_rect(world_rect: Rect2) -> Array[GameObject]:
	var found: Array[GameObject] = []
	var live: Dictionary[GameObject, bool] = {}
	for object: GameObject in editor.object_handler.selection.get_objects():
		live.set(object, true)
	
	for layer: LevelLayer in editor.level_handler.get_selectable_layers():
		var index: PickIndex = _index_of(layer)
		var local_rect: Rect2 = layer.get_objects_root().get_global_transform().affine_inverse() * world_rect
		for i: int in index.objects.size():
			var object: GameObject = index.objects.get(i)
			var rect: Rect2 = index.rects.get(i)
			var moving: bool = live.has(object)
			if not moving and not local_rect.intersects(rect):
				continue
			
			if (
					_is_pickable(object, layer)
					and ((not moving and local_rect.encloses(rect)) or _overlaps(object, world_rect))
			):
				found.append(object)
	
	return found


func store_view(area: LevelArea) -> void:
	camera_control.store_view(area)


func restore_view(area: LevelArea) -> void:
	camera_control.restore_view(area)


func set_cursor(shape: Control.CursorShape) -> void:
	input_surface.mouse_default_cursor_shape = shape


func reset_cursor() -> void:
	set_cursor(editor.tool_handler.active_tool.cursor)


func _pick_in(layer: LevelLayer, world_position: Vector2, live: Dictionary[Node, Array]) -> GameObject:
	var index: PickIndex = _index_of(layer)
	var point: Vector2 = to_layer(layer, world_position)
	var hits: PackedInt32Array = index.query(point)
	for object: GameObject in live.get(layer.get_objects_root(), []):
		var at: int = index.find(object, layer)
		if at >= 0 and (object.shape or PickIndex.bounds_of(object).has_point(point)):
			hits.append(at)
	
	hits.sort()
	var previous: int = -1
	for i: int in range(hits.size() - 1, -1, -1):
		var at: int = hits.get(i)
		if at == previous:
			continue
		
		previous = at
		var object: GameObject = index.objects.get(at)
		if _is_pickable(object, layer) and object.contains_point(world_position):
			return object
	
	return null


func _index_of(layer: LevelLayer) -> PickIndex:
	var index: PickIndex = _indices.get(layer)
	if index == null:
		index = PickIndex.new()
		_indices.set(layer, index)
	
	var revision: int = editor.object_handler.revision
	if index.revision != revision or index.count != layer.get_objects_root().get_child_count():
		index.build(layer, revision)
	
	return index


func _forget_indices() -> void:
	_indices.clear()


func _prune_indices() -> void:
	for layer: LevelLayer in _indices.keys():
		if layer.get_parent() != editor.level_handler.active_area:
			_indices.erase(layer)


func _is_pickable(object: GameObject, layer: LevelLayer) -> bool:
	return (
			is_instance_valid(object)
			and object.get_parent() == layer.get_objects_root()
			and object.visible
			and object.has_flag(GameObject.Flag.SELECTABLE)
			and (not object.is_region() or editor.level_handler.is_region_focused(object))
	)


func _overlaps(object: GameObject, world_rect: Rect2) -> bool:
	var bounds: Rect2 = object.get_global_bounds()
	if not world_rect.intersects(bounds):
		return false
	if object.shape == null or world_rect.encloses(bounds):
		return true
	
	var box: PackedVector2Array = PackedVector2Array(
			[
				world_rect.position,
				Vector2(world_rect.end.x, world_rect.position.y),
				world_rect.end,
				Vector2(world_rect.position.x, world_rect.end.y),
			]
	)
	var to_world: Transform2D = object.get_global_transform()
	var polygon: PolygonShape = object.shape as PolygonShape
	var outlines: Array[PackedVector2Array] = polygon.get_pieces() if polygon else object.get_outlines()
	for outline: PackedVector2Array in outlines:
		if not Geometry2D.intersect_polygons(box, to_world * outline).is_empty():
			return true
	
	return false


func _on_gui_input(event: InputEvent) -> void:
	if (
			touch_input.handle_input(event)
			or camera_control.handle_input(event)
			or editor.tool_handler.handle_input(event, get_world_mouse())
	):
		input_surface.accept_event()


func _on_tool_changed() -> void:
	reset_cursor()


class PickIndex:
	var revision: int = -1
	var count: int = -1
	var objects: Array[GameObject] = []
	var rects: Array[Rect2] = []
	var cells: Dictionary[Vector2i, Array] = {}
	var large: Array = []
	
	
	static func bounds_of(object: GameObject) -> Rect2:
		return (object.transform * object.get_local_bounds()).grow(BOUNDS_MARGIN)
	
	
	func build(layer: LevelLayer, at_revision: int) -> void:
		revision = at_revision
		count = layer.get_objects_root().get_child_count()
		objects = layer.get_objects()
		rects.clear()
		cells.clear()
		large.clear()
		for i: int in objects.size():
			var object: GameObject = objects.get(i)
			var rect: Rect2 = bounds_of(object)
			rects.append(rect)
			var first: Vector2i = Vector2i((rect.position / CELL_SIZE).floor())
			var last: Vector2i = Vector2i((rect.end / CELL_SIZE).floor())
			if (last.x - first.x + 1) * (last.y - first.y + 1) > MAX_CELLS:
				large.append(i)
				continue
			
			for x: int in range(first.x, last.x + 1):
				for y: int in range(first.y, last.y + 1):
					(cells.get_or_add(Vector2i(x, y), []) as Array).append(i)
	
	
	func find(object: GameObject, layer: LevelLayer) -> int:
		if object.get_parent() != layer.get_objects_root():
			return -1
		
		var at: int = object.get_index()
		return at if at < objects.size() and objects.get(at) == object else objects.find(object)
	
	
	func query(point: Vector2) -> PackedInt32Array:
		var hits: PackedInt32Array = []
		var members: Array = cells.get(Vector2i((point / CELL_SIZE).floor()), [])
		for at: int in members + large:
			if rects.get(at).has_point(point):
				hits.append(at)
		
		return hits
