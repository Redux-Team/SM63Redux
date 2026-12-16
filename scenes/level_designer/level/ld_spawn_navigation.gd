class_name LDSpawnNavigation
extends LDNavigator

var _spawns: Array[GameObject] = []
var _active: GameObject


func _setup() -> void:
	super()
	editor.level_handler.spawns.changed.connect(_refresh)
	editor.object_handler.objects_changed.connect(_refresh)


func _refresh() -> void:
	if not _is_ready():
		return
	
	var spawns: LDSpawns = editor.level_handler.spawns
	_spawns = spawns.get_all()
	_active = spawns.find_active(_spawns)
	super()
	for spawn: GameObject in _spawns:
		var debug_spawn: DebugSpawn = spawn as DebugSpawn
		if debug_spawn:
			debug_spawn.set_active(spawn == _active)


func _step(direction: int) -> void:
	editor.level_handler.spawns.step(direction)


func _is_ready() -> bool:
	return editor.level_handler.active_area != null


func _get_label() -> String:
	return editor.level_handler.spawns.get_label(_active, _spawns)


func _at_start() -> bool:
	return _active == null


func _at_end() -> bool:
	return _spawns.is_empty() or _active == _spawns.back()
