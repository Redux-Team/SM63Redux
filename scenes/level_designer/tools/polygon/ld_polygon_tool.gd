class_name LDPolygonTool
extends LDPolygonBooleanTool

@export var preview_modulate: Color = Color(1.0, 1.0, 1.0, 0.6)
@export var invalid_modulate: Color = Color(1.0, 0.35, 0.35, 0.6)

var _preview: LDPreview


static func localize(points: PackedVector2Array, origin: Vector2) -> PackedVector2Array:
	var local: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		local.append(point - origin)
	
	return local


func _setup() -> void:
	_preview = LDPreview.new(preview_root)
	draw_fill = false
	editor.tool_handler.armed_changed.connect(_on_armed_changed.unbind(1))


func _can_begin(_world_position: Vector2) -> bool:
	return get_armed() != null or is_appending()


func is_appending() -> bool:
	return not super.get_targets().is_empty()


func get_targets() -> Array[GameObject]:
	var selected: Array[GameObject] = super()
	if not selected.is_empty():
		return selected
	
	var armed: ObjectRegistry.Entry = get_armed()
	if armed == null or get_layer() == null:
		return []
	
	return get_layer().get_objects().filter(
			func(object: GameObject) -> bool:
				return (
					object.id == armed.id
					and object.shape is PolygonShape
					and editor.tool_handler.matches_placement(object)
				)
	)


func _get_action_name() -> String:
	return "Draw %s" % get_armed().display_name if get_armed() else "Append Polygon"


func _finish(points: PackedVector2Array) -> void:
	_clear_ghosts()
	var targets: Array[GameObject] = get_targets()
	var plan: Plan = _plan(targets, points)
	if not plan.is_empty():
		var results: Array[GameObject] = apply_plan(plan)
		if is_appending():
			var kept: Array[GameObject] = targets.filter(
					func(target: GameObject) -> bool:
						return not plan.removed.has(target) and not results.has(target)
			)
			kept.append_array(results)
			editor.object_handler.selection.set_objects(kept)
		return
	
	if get_armed() == null:
		return
	
	var origin: Vector2 = editor.viewport_handler.snap(TerrainPolygon.get_bounds(points).get_center())
	var object: GameObject = spawn_armed(origin)
	(object.shape as PolygonShape).set_rings([localize(points, origin)], [{}])
	place([object], "Draw")


func _plan(targets: Array[GameObject], stroke: PackedVector2Array) -> Plan:
	var plan: Plan = Plan.new()
	var reached: Dictionary[GameObject, bool] = {}
	var reach: Rect2 = TerrainPolygon.get_bounds(stroke).grow(1.0)
	var grown: bool = true
	while grown:
		grown = false
		for object: GameObject in targets:
			var bounds: Rect2 = (object.shape as PolygonShape).get_local_bounds()
			bounds.position += object.position
			if not reached.has(object) and reach.intersects(bounds, true):
				reached.set(object, true)
				reach = reach.merge(bounds.grow(1.0))
				grown = true
	var candidates: Array[GameObject] = targets.filter(func(object: GameObject) -> bool: return reached.has(object))
	if candidates.is_empty():
		return plan
	
	var shapes: Array[Array] = []
	for candidate: GameObject in candidates:
		shapes.append(to_layer_rings(candidate))
	
	var result: Array = PolygonBoolean.union(shapes, stroke)
	var absorbed: Array = result.back()
	if absorbed.is_empty():
		return plan
	
	var merged: Array[GameObject] = []
	for shape: Array in absorbed:
		merged.append(candidates[shapes.find(shape)])
	
	plan.output(merged.front(), result.front(), false)
	for object: GameObject in merged.slice(1):
		plan.remove(object)
	
	return plan


func _stroke_changed() -> void:
	super()
	var points: PackedVector2Array = get_preview_points()
	if (
			points.size() < PolygonShape.MIN_POINTS
			or get_layer() == null
			or get_armed() == null
			or (_plan_cache and not _plan_cache.is_empty())
	):
		_preview.clear()
		return
	
	var preview: GameObject = _preview.show(self, preview_modulate if is_simple(points) else invalid_modulate)
	(preview.shape as PolygonShape).set_rings([points], [{}])


func _on_armed_changed() -> void:
	if is_active():
		reset()
