class_name LDSpawns
extends RefCounted

signal changed

const SPAWN_ID: StringName = &"debug_spawn"
const STATE_KEY: String = "debug_spawns"

var _level: LDLevelHandler


func _init(level: LDLevelHandler) -> void:
	_level = level


func get_all(area: LevelArea = _level.active_area) -> Array[GameObject]:
	var spawns: Array[GameObject] = []
	for layer: LevelLayer in area.get_layers():
		for object: GameObject in layer.get_objects():
			if object.id == SPAWN_ID:
				spawns.append(object)
	
	return spawns


func get_active(area: LevelArea = _level.active_area) -> GameObject:
	return find_active(get_all(area), area)


func find_active(spawns: Array[GameObject], area: LevelArea = _level.active_area) -> GameObject:
	var active: Dictionary = _level.editor_state.get(STATE_KEY, {})
	var spawn_uuid: String = active.get(String(area.uuid), "")
	if spawn_uuid.is_empty():
		return null
	
	for spawn: GameObject in spawns:
		if spawn.uuid == spawn_uuid:
			return spawn
	
	return null


func set_active(spawn: GameObject) -> void:
	var spawns: Dictionary = _level.editor_state.get_or_add(STATE_KEY, {})
	if spawn:
		spawns.set(String(_level.active_area.uuid), String(spawn.uuid))
	else:
		spawns.erase(String(_level.active_area.uuid))
	changed.emit()


func step(direction: int) -> void:
	var spawns: Array[GameObject] = get_all()
	var at: int = clampi(spawns.find(find_active(spawns)) + 1 + direction, 0, spawns.size())
	set_active(spawns.get(at - 1) if at > 0 else null)


func get_label(spawn: GameObject, spawns: Array[GameObject] = get_all()) -> String:
	if spawn == null:
		return "Player Start"
	
	var spawn_name: String = spawn.get_value(&"spawn_name")
	if not spawn_name.is_empty():
		return spawn_name
	return "Spawn %d" % (spawns.find(spawn) + 1)
