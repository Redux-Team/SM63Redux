class_name LDPolygonAddTool
extends LDPolygonBooleanTool


func _get_action_name() -> String:
	return "Add to Polygon"


func _plan(targets: Array[GameObject], stroke: PackedVector2Array) -> Plan:
	var plan: Plan = Plan.new()
	var primary: GameObject = targets.front()
	var pool: Array[GameObject] = targets.duplicate()
	for object: GameObject in editor.level_handler.get_edit_layer().get_objects():
		if object.id == primary.id and not pool.has(object):
			pool.append(object)
	
	var reached: Dictionary[GameObject, bool] = {}
	var reach: Rect2 = TerrainPolygon.get_bounds(stroke).grow(1.0)
	var grown: bool = true
	while grown:
		grown = false
		for object: GameObject in pool:
			var bounds: Rect2 = (object.shape as PolygonShape).get_local_bounds()
			bounds.position += object.position
			if not reached.has(object) and reach.intersects(bounds, true):
				reached.set(object, true)
				reach = reach.merge(bounds.grow(1.0))
				grown = true
	var candidates: Array[GameObject] = pool.filter(func(object: GameObject) -> bool: return reached.has(object))
	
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
	
	var keep: GameObject = primary if merged.has(primary) else merged.front()
	plan.output(keep, result.front(), false)
	for object: GameObject in merged:
		if object != keep:
			plan.remove(object)
	
	return plan
