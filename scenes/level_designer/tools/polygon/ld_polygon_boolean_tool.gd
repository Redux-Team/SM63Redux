@abstract class_name LDPolygonBooleanTool
extends LDPolygonStrokeTool

const GHOST_ALPHA: float = 0.85

@export var preview_root: Node2D
@export var result_color: Color = Color(0.49, 0.85, 0.34, 0.95)

var _ghosts: Array[GameObject] = []
var _ghost_sources: Array[GameObject] = []
var _hidden: Array[GameObject] = []
var _plan_cache: Plan


static func to_layer_rings(object: GameObject) -> Array:
	var rings: Array = []
	for ring: PackedVector2Array in (object.shape as PolygonShape).get_rings():
		var moved: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in ring:
			moved.append(point + object.position)
		rings.append(moved)
	
	return rings


func _deactivate() -> void:
	super()
	_clear_ghosts()


func _finish(points: PackedVector2Array) -> void:
	_clear_ghosts()
	var targets: Array[GameObject] = get_targets()
	if targets.is_empty():
		return
	
	var plan: Plan = _plan(targets, points)
	if plan.is_empty():
		return
	
	var selection: LDSelection = editor.object_handler.selection
	var had_selection: bool = not selection.get_objects().is_empty()
	var results: Array[GameObject] = apply_plan(plan)
	if had_selection:
		var kept: Array[GameObject] = targets.filter(
				func(target: GameObject) -> bool:
					return not plan.removed.has(target) and not results.has(target)
		)
		kept.append_array(results)
		selection.set_objects(kept)


func _stroke_changed() -> void:
	var stroke: PackedVector2Array = get_preview_points()
	var layer: LevelLayer = editor.level_handler.get_edit_layer()
	var targets: Array[GameObject] = []
	if is_active() and layer != null and stroke.size() >= PolygonShape.MIN_POINTS and is_simple(stroke):
		targets = get_targets()
	if targets.is_empty():
		_clear_ghosts()
		return
	
	_plan_cache = _plan(targets, stroke)
	preview_root.global_transform = layer.get_objects_root().get_global_transform()
	for object: GameObject in _hidden:
		if is_instance_valid(object) and not _plan_cache.affected.has(object):
			object.visible = true
	_hidden = _plan_cache.affected.duplicate()
	for object: GameObject in _hidden:
		object.visible = false
	
	var ghosts: Array[GameObject] = []
	var sources: Array[GameObject] = []
	for result: Dictionary in _plan_cache.outputs:
		var source: GameObject = result["source"]
		var ghost: GameObject = _take_ghost(source)
		var rings: Array[PackedVector2Array] = []
		for ring: PackedVector2Array in result["rings"]:
			rings.append(LDPolygonTool.localize(ring, ghost.position))
		(ghost.shape as PolygonShape).set_rings(rings, [])
		if not ghost.is_inside_tree():
			preview_root.add_child(ghost)
		ghosts.append(ghost)
		sources.append(source)
	for ghost: GameObject in _ghosts:
		ghost.free()
	_ghosts = ghosts
	_ghost_sources = sources


func _draw_overlay(overlay: LDOverlay) -> void:
	super(overlay)
	var layer: LevelLayer = editor.level_handler.get_edit_layer()
	if layer == null or _plan_cache == null or _ghosts.is_empty():
		return
	
	var to_world: Transform2D = layer.get_objects_root().get_global_transform()
	for result: Dictionary in _plan_cache.outputs:
		for ring: PackedVector2Array in result["rings"]:
			overlay.draw_world_polyline(to_world * TerrainPolygon.get_closed_points(ring), result_color, 2.0)


func apply_plan(plan: Plan) -> Array[GameObject]:
	var history: LDHistoryHandler.Action = editor.history_handler.create(_get_action_name())
	var results: Array[GameObject] = []
	for result: Dictionary in plan.outputs:
		var source: GameObject = result["source"]
		if result["spawned"]:
			results.append(spawn_copy(history, source, result["rings"]))
		else:
			set_shape(history, source, result["rings"])
			if not results.has(source):
				results.append(source)
	for object: GameObject in plan.removed:
		editor.object_handler.queue_removal(history, object)
	history.commit()
	return results


func get_targets() -> Array[GameObject]:
	var layer: LevelLayer = editor.level_handler.get_edit_layer()
	return editor.object_handler.selection.get_objects().filter(
			func(object: GameObject) -> bool:
				return (
					object.shape is PolygonShape
					and (editor.level_handler.active_area.get_layer_of(object) == layer)
				)
	)


func set_shape(history: LDHistoryHandler.Action, object: GameObject, shape: Array) -> void:
	var polygon: PolygonShape = object.shape as PolygonShape
	var rings: Array[PackedVector2Array] = []
	for ring: PackedVector2Array in shape:
		rings.append(LDPolygonTool.localize(ring, object.position))
	history.do(polygon.set_rings.bind(rings, [] as Array[Dictionary])).undo(
			polygon.set_rings.bind(polygon.get_rings(), polygon.get_toplines())
	)


func spawn_copy(history: LDHistoryHandler.Action, source: GameObject, shape: Array) -> GameObject:
	var data: ObjectData = source.to_data()
	data.uuid = StringName(Packer.generate_uuid())
	data.position = editor.viewport_handler.snap(TerrainPolygon.get_bounds(shape.front()).get_center())
	data.shape = {}
	var copy: GameObject = ObjectRegistry.spawn(data, GameObject.Context.EDITOR)
	var rings: Array[PackedVector2Array] = []
	for ring: PackedVector2Array in shape:
		rings.append(LDPolygonTool.localize(ring, data.position))
	(copy.shape as PolygonShape).set_rings(rings, [])
	editor.object_handler.queue_addition(history, copy, editor.level_handler.get_edit_layer())
	return copy


@abstract func _get_action_name() -> String


@abstract func _plan(targets: Array[GameObject], stroke: PackedVector2Array) -> Plan


func _take_ghost(source: GameObject) -> GameObject:
	var index: int = _ghost_sources.find(source)
	if index >= 0:
		_ghost_sources.remove_at(index)
		return _ghosts.pop_at(index)
	
	var data: ObjectData = source.to_data()
	data.shape = {}
	var spawned: GameObject = ObjectRegistry.spawn(data, GameObject.Context.EDITOR)
	spawned.modulate.a = GHOST_ALPHA
	return spawned


func _clear_ghosts() -> void:
	for ghost: GameObject in _ghosts:
		ghost.free()
	_ghosts.clear()
	_ghost_sources.clear()
	for object: GameObject in _hidden:
		if is_instance_valid(object):
			object.visible = true
	_hidden.clear()
	_plan_cache = null


class Plan:
	var outputs: Array[Dictionary] = []
	var removed: Array[GameObject] = []
	var affected: Array[GameObject] = []
	
	
	func output(source: GameObject, rings: Array, spawned: bool) -> void:
		outputs.append({ "source": source, "rings": rings, "spawned": spawned })
		if not affected.has(source):
			affected.append(source)
	
	
	func remove(object: GameObject) -> void:
		removed.append(object)
		if not affected.has(object):
			affected.append(object)
	
	
	func is_empty() -> bool:
		return outputs.is_empty() and removed.is_empty()
