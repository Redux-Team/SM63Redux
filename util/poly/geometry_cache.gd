class_name GeometryCache
extends RefCounted

var _limit: int
var _entries: Dictionary = {}
var _order: Array = []
var _lock: Mutex = Mutex.new()


func _init(limit: int) -> void:
	_limit = limit


func fetch(key: Array) -> Variant:
	_lock.lock()
	var value: Variant = _entries.get(key)
	_lock.unlock()
	return value


func store(key: Array, value: Variant) -> void:
	_lock.lock()
	if not _entries.has(key):
		_order.append(key)
		if _order.size() > _limit:
			_entries.erase(_order.pop_front())
	_entries.set(key, value)
	_lock.unlock()
