class_name LDLayerDepths
extends RefCounted

const SLACK: float = 0.001

var _level: LDLevelHandler


static func depth_of(layer: LevelLayer, group: Dictionary, distance: float) -> float:
	if not (layer.is_decoration or group.get("is_decoration", false)):
		return 0.0
	
	return distance + float(group.get("distance", 0.0))


static func _entry(groups: Array, uuid: StringName) -> Dictionary:
	for entry: Dictionary in groups:
		if entry.get("uuid") == uuid:
			return entry
	
	return {}


static func _within(depth: float, bounds: Vector2) -> bool:
	return depth >= bounds.x - SLACK and depth <= bounds.y + SLACK


static func _bounds(order: Array[LevelLayer], at: int, depths: Dictionary, skip: Array[LevelLayer]) -> Vector2:
	var low: float = LevelLayer.DISTANCE_MIN
	var high: float = LevelLayer.DISTANCE_MAX
	for i: int in order.size():
		var other: LevelLayer = order.get(i)
		if i == at or skip.has(other):
			continue
		
		if i > at:
			low = maxf(low, depths.get(other))
		else:
			high = minf(high, depths.get(other))
	
	return Vector2(minf(low, high), high)


func _init(level: LDLevelHandler) -> void:
	_level = level


func solve(layout: Dictionary, moved: Array[LevelLayer] = []) -> Dictionary:
	var order: Array[LevelLayer] = layout.get("order")
	var membership: Dictionary = layout.get("membership")
	var groups: Array = layout.get("groups")
	var depths: Dictionary = {}
	var changed: Array[LevelLayer] = moved.duplicate()
	for layer: LevelLayer in order:
		var group: Dictionary = _entry(groups, membership.get(layer, &""))
		depths.set(layer, depth_of(layer, group, layer.distance))
		if not changed.has(layer) and not is_equal_approx(depths.get(layer), layer.get_effective_distance()):
			changed.append(layer)
	
	var distances: Dictionary = {}
	for layer: LevelLayer in changed:
		var at: int = order.find(layer)
		var group: Dictionary = _entry(groups, membership.get(layer, &""))
		var bounds: Vector2 = _bounds(order, at, depths, changed)
		if layer.is_decoration or group.get("is_decoration", false):
			var offset: float = group.get("distance", 0.0)
			var fitted: float = clampf(
					clampf(layer.distance, bounds.x - offset, bounds.y - offset), LevelLayer.DISTANCE_MIN,
					LevelLayer.DISTANCE_MAX
			)
			if not is_equal_approx(fitted, layer.distance):
				distances.set(layer, fitted)
		elif not _within(0.0, bounds):
			return { "valid": false }
	
	return { "valid": true, "distances": distances }


func distance_range(layer: LevelLayer) -> Vector2:
	var order: Array[LevelLayer] = _level.active_area.get_layers()
	var bounds: Vector2 = _bounds(order, order.find(layer), _current(order), [layer])
	return _clamp_range(bounds - Vector2.ONE * layer.group_distance)


func offset_range(group: StringName) -> Vector2:
	var order: Array[LevelLayer] = _level.active_area.get_layers()
	var members: Array[LevelLayer] = _level.groups.get_members(group)
	var depths: Dictionary = _current(order)
	var offsets: Vector2 = Vector2(LevelLayer.DISTANCE_MIN, LevelLayer.DISTANCE_MAX)
	for member: LevelLayer in members:
		var bounds: Vector2 = _bounds(order, order.find(member), depths, members)
		offsets.x = maxf(offsets.x, bounds.x - member.distance)
		offsets.y = minf(offsets.y, bounds.y - member.distance)
	
	return _clamp_range(offsets)


func bounds_at(index: int) -> Vector2:
	var low: float = LevelLayer.DISTANCE_MIN
	var high: float = LevelLayer.DISTANCE_MAX
	for layer: LevelLayer in _level.active_area.get_layers():
		if layer.index >= index:
			low = maxf(low, layer.get_effective_distance())
		else:
			high = minf(high, layer.get_effective_distance())
	
	return Vector2(minf(low, high), high)


func can_be_ground(layer: LevelLayer) -> bool:
	if layer.group_decoration:
		return true
	
	var order: Array[LevelLayer] = _level.active_area.get_layers()
	return _within(0.0, _bounds(order, order.find(layer), _current(order), [layer]))


func can_group_be_ground(group: StringName) -> bool:
	var order: Array[LevelLayer] = _level.active_area.get_layers()
	var members: Array[LevelLayer] = _level.groups.get_members(group)
	var depths: Dictionary = _current(order)
	for member: LevelLayer in members:
		if not member.is_decoration and not _within(0.0, _bounds(order, order.find(member), depths, members)):
			return false
	
	return true


func _current(order: Array[LevelLayer]) -> Dictionary:
	var depths: Dictionary = {}
	for layer: LevelLayer in order:
		depths.set(layer, layer.get_effective_distance())
	
	return depths


func _clamp_range(span: Vector2) -> Vector2:
	var low: float = clampf(span.x, LevelLayer.DISTANCE_MIN, LevelLayer.DISTANCE_MAX)
	var high: float = clampf(span.y, LevelLayer.DISTANCE_MIN, LevelLayer.DISTANCE_MAX)
	return Vector2(minf(low, high), high)
