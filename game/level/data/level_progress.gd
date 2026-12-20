class_name LevelProgress
extends RefCounted

var _collected: Dictionary[StringName, bool] = {}


func has(uuid: StringName) -> bool:
	return not uuid.is_empty() and _collected.has(uuid)


func add(uuid: StringName) -> void:
	if not uuid.is_empty():
		_collected.set(uuid, true)


func clear() -> void:
	_collected.clear()


func is_empty() -> bool:
	return _collected.is_empty()
