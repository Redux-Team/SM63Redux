class_name LDLayerGroups
extends RefCounted

var _level: LDLevelHandler


func _init(level: LDLevelHandler) -> void:
	_level = level


func get_data(group: StringName, area: LevelArea = _level.active_area) -> Dictionary:
	for entry: Dictionary in area.layer_groups:
		if entry.get("uuid") == group:
			return entry
	
	return {}


func get_members(group: StringName, area: LevelArea = _level.active_area) -> Array[LevelLayer]:
	return area.get_layers().filter(func(layer: LevelLayer) -> bool: return layer.group == group)


func contains_anchor(group: StringName) -> bool:
	return get_members(group).has(_level.get_anchor_layer())


func create(layer: LevelLayer) -> StringName:
	var group: StringName = StringName(Packer.generate_uuid())
	var layout: Dictionary = _level.capture_layout()
	var area: LevelArea = _level.active_area
	(layout.get("groups") as Array).append({ "uuid": group, "name": "Group %d" % (area.layer_groups.size() + 1) })
	(layout.get("membership") as Dictionary).set(layer, group)
	_level.commit_layout("Group Layer", layout)
	return group


func dissolve(group: StringName) -> void:
	var layout: Dictionary = _level.capture_layout()
	layout.set("groups", (layout.get("groups") as Array).filter(
			func(entry: Dictionary) -> bool: return entry.get("uuid") != group
	))
	var membership: Dictionary = layout.get("membership")
	for layer: LevelLayer in membership:
		if membership.get(layer) == group:
			membership.set(layer, &"")
	_level.commit_layout("Ungroup Layers", layout)


func set_property(group: StringName, property: StringName, value: Variant) -> void:
	if get_data(group).get(property) == value or (property == &"enabled" and not value and contains_anchor(group)):
		return
	
	if property == &"distance":
		var span: Vector2 = _level.depths.offset_range(group)
		value = clampf(value, span.x, span.y)
	var layout: Dictionary = _level.capture_layout()
	for entry: Dictionary in layout.get("groups"):
		if entry.get("uuid") == group:
			entry.set(property, value)
	_level.commit_layout("Edit Layer Group %s" % String(property).capitalize(), layout, UndoRedo.MERGE_ENDS)
