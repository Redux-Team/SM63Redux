class_name LDHotbarStore
extends RefCounted

const STATE_KEY: String = "hotbar_rows"
const ROW_KEY: String = "hotbar_row"
const LEGACY_IDS_KEY: String = "hotbar"
const LEGACY_VALUES_KEY: String = "hotbar_values"
const ROW_COUNT: int = 8

var row: int = 0:
	set(value):
		row = clampi(value, 0, ROW_COUNT - 1)

var _width: int
var _rows: Array[Array] = []
var _clock: int = 0


static func _placeable_id(id: String) -> String:
	var entry: ObjectRegistry.Entry = ObjectRegistry.get_entry(id)
	return id if entry and entry.browsable and not entry.is_region() else ""


static func _clear(slot: Dictionary) -> void:
	slot.merge({ "id": "", "values": {}, "pinned": false, "used": 0 }, true)


func _init(width: int) -> void:
	_width = width


func get_slot(index: int, at_row: int = row) -> Dictionary:
	return _rows.get(at_row).get(index)


func get_entry(index: int, at_row: int = row) -> ObjectRegistry.Entry:
	return ObjectRegistry.get_entry(get_slot(index, at_row).get("id"))


func is_empty(index: int) -> bool:
	return String(get_slot(index).get("id")).is_empty()


func assign(index: int, id: String) -> void:
	for slot: Dictionary in _rows.get(row):
		if slot.get("id") == id and not slot.get("pinned"):
			_clear(slot)
	
	var target: Dictionary = get_slot(index)
	if target.get("id") != id:
		target.set("values", {})
	_clock += 1
	target.merge({ "id": id, "pinned": true, "used": _clock }, true)


func toggle_pin(index: int) -> bool:
	var slot: Dictionary = get_slot(index)
	slot.set("pinned", not slot.get("pinned"))
	return slot.get("pinned")


func clear(index: int) -> void:
	_clear(get_slot(index))


func clear_row(at_row: int) -> void:
	for slot: Dictionary in _rows.get(at_row):
		_clear(slot)


func is_row_empty(at_row: int) -> bool:
	return _rows.get(at_row).all(func(slot: Dictionary) -> bool: return String(slot.get("id")).is_empty())


func remember(id: String) -> void:
	_clock += 1
	var slots: Array = _rows.get(row)
	for slot: Dictionary in slots:
		if slot.get("id") == id:
			slot.set("used", _clock)
			return
	
	var target: Dictionary = {}
	for slot: Dictionary in slots:
		if not slot.get("pinned") and String(slot.get("id")).is_empty():
			target = slot
			break
	
	if target.is_empty():
		for slot: Dictionary in slots:
			if not slot.get("pinned") and (target.is_empty() or slot.get("used") < target.get("used")):
				target = slot
	
	if not target.is_empty():
		target.merge({ "id": id, "values": {}, "used": _clock }, true)


func read(state: Dictionary) -> void:
	var saved: Array = state.get(STATE_KEY, [])
	_rows.clear()
	_clock = 0
	for at: int in ROW_COUNT:
		var stored: Array = saved.get(at) if at < saved.size() and saved.get(at) is Array else []
		var slots: Array[Dictionary] = []
		for index: int in _width:
			var data: Dictionary = {}
			if index < stored.size() and stored.get(index) is Dictionary:
				data = stored.get(index)
			var slot: Dictionary = {
				"id": _placeable_id(String(data.get("id", ""))),
				"values": (data.get("values") as Dictionary).duplicate() if data.get("values") is Dictionary else {},
				"pinned": bool(data.get("pinned", false)),
				"used": int(data.get("used", 0)),
			}
			_clock = maxi(_clock, slot.get("used"))
			slots.append(slot)
		_rows.append(slots)
	
	if saved.is_empty():
		_migrate(state)
	row = int(state.get(ROW_KEY, 0))


func write(state: Dictionary) -> void:
	state.set(STATE_KEY, _rows.duplicate(true))
	state.set(ROW_KEY, row)
	state.erase(LEGACY_IDS_KEY)
	state.erase(LEGACY_VALUES_KEY)


func _migrate(state: Dictionary) -> void:
	var ids: Array = state.get(LEGACY_IDS_KEY, [])
	var values: Array = state.get(LEGACY_VALUES_KEY, [])
	for index: int in mini(ids.size(), _width):
		if String(ids.get(index)).is_empty():
			continue
		
		var slot: Dictionary = get_slot(index, 0)
		slot.merge({ "id": String(ids.get(index)), "pinned": true }, true)
		if index < values.size() and values.get(index) is Dictionary:
			slot.set("values", (values.get(index) as Dictionary).duplicate())
