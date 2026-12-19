class_name LDPolygonCutTool
extends LDPolygonBooleanTool


func get_targets() -> Array[GameObject]:
	var selected: Array[GameObject] = super()
	if not selected.is_empty() or get_layer() == null:
		return selected
	
	return get_layer().get_objects().filter(
			func(object: GameObject) -> bool:
				return (
					object.shape is PolygonShape
					and object.visible
					and object.has_flag(GameObject.Flag.SELECTABLE)
					and (not object.is_region() or editor.level_handler.is_region_focused(object))
				)
	)


func _get_action_name() -> String:
	return "Cut Polygon"


func _plan(targets: Array[GameObject], stroke: PackedVector2Array) -> Plan:
	var plan: Plan = Plan.new()
	var reach: Rect2 = TerrainPolygon.get_bounds(stroke)
	for target: GameObject in targets:
		var rings: Array = to_layer_rings(target)
		if not reach.intersects(TerrainPolygon.get_bounds(rings.front())):
			continue
		
		var pieces: Array[Array] = PolygonBoolean.subtract(rings, stroke)
		if pieces.is_empty():
			plan.remove(target)
			continue
		
		if pieces.size() == 1 and pieces.front() == rings:
			continue
		
		plan.output(target, pieces.front(), false)
		for piece: Array in pieces.slice(1):
			plan.output(target, piece, true)
	
	return plan
