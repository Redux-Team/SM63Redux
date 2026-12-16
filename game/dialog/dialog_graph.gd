class_name DialogGraph
extends RefCounted

enum Then {
	CONTINUE,
	CHOICES,
	END,
}

const MAX_CHOICES: int = 4
const NEXT_IN_LIST: String = ""
const STOP: String = "stop"

static var _page_break: RegEx = RegEx.create_from_string("\\n[ \\t]*\\n")

var messages: Array[Dictionary] = []
var starts: Array[Dictionary] = []
var ends: Array[Dictionary] = []
var again: String = ""


static func from_json(source: String) -> DialogGraph:
	var graph: DialogGraph = DialogGraph.new()
	var json: JSON = JSON.new()
	var parsed: Variant = json.data if json.parse(source) == OK else null
	if parsed is Dictionary:
		var root: Dictionary = parsed
		for raw: Dictionary in _records(root.get("messages")):
			graph.messages.append(_clean(raw))
		graph.again = _text(root.get("again"))
		for raw: Dictionary in _records(root.get("starts")):
			graph.starts.append({
				"id": _text(raw.get("id"), _make_id()),
				"next": _text(raw.get("next")),
				"mood": _text(raw.get("mood")),
			})
		for raw: Dictionary in _records(root.get("ends")):
			graph.ends.append({
				"id": _text(raw.get("id"), _make_id()),
				"owner": _text(raw.get("owner")),
				"start": _text(raw.get("start")),
			})
	graph._unique_ids()
	graph._ensure_start()
	graph._assign_owners()
	graph._ensure_ends()
	return graph


static func from_text(text: String) -> DialogGraph:
	var graph: DialogGraph = DialogGraph.new()
	if not text.strip_edges().is_empty():
		graph.add_message().set("text", text.strip_edges())
	graph._ensure_start()
	graph._assign_owners()
	graph._ensure_ends()
	return graph


static func split_pages(text: String) -> PackedStringArray:
	var pages: PackedStringArray = []
	var normalized: String = text.replace("\r", "")
	for page: String in _page_break.sub(normalized, "\u001f", true).split("\u001f"):
		var trimmed: String = page.strip_edges()
		if not trimmed.is_empty():
			pages.append(trimmed)
	return pages


static func _clean(raw: Dictionary) -> Dictionary:
	var choices: Array[Dictionary] = []
	for choice: Dictionary in _records(raw.get("choices")).slice(0, MAX_CHOICES):
		choices.append({ "text": _text(choice.get("text")), "next": _text(choice.get("next")) })
	var pos: Array = []
	var raw_pos: Variant = raw.get("pos")
	if raw_pos is Array and (raw_pos as Array).size() == 2 and (raw_pos as Array).all(_is_number):
		pos = [float((raw_pos as Array).front()), float((raw_pos as Array).back())]
	var then: Variant = raw.get("then")
	return {
		"id": _text(raw.get("id"), _make_id()),
		"pos": pos,
		"speaker": _text(raw.get("speaker")),
		"mood": _text(raw.get("mood")),
		"start": _text(raw.get("start")),
		"text": _text(raw.get("text")),
		"then": clampi(int(then), Then.CONTINUE, Then.END) if _is_number(then) else Then.CONTINUE,
		"next": _text(raw.get("next"), NEXT_IN_LIST),
		"choices": choices,
	}


static func _records(value: Variant) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	if value is Array:
		for item: Variant in value:
			if item is Dictionary:
				records.append(item)
	return records


static func _text(value: Variant, fallback: String = "") -> String:
	if value is String or value is StringName:
		return str(value)
	return str(value) if _is_number(value) else fallback


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _make_id() -> String:
	return "%08x" % (randi() & 0x7fffffff)


func to_json() -> String:
	return JSON.stringify({ "messages": messages, "starts": starts, "ends": ends, "again": again })


func is_empty() -> bool:
	return not messages.any(func(message: Dictionary) -> bool: return not split_pages(message["text"]).is_empty())


func duplicate_graph() -> DialogGraph:
	return DialogGraph.from_json(to_json())


func get_message(id: String) -> Dictionary:
	var index: int = index_of(id)
	return messages[index] if index >= 0 else {}


func index_of(id: String) -> int:
	for i: int in messages.size():
		if messages[i]["id"] == id:
			return i
	return -1


func get_start(returning: bool, start_id: String = "") -> String:
	var start: Dictionary = get_start_point(start_id)
	if start_id.is_empty() and returning and index_of(again) >= 0:
		return again
	if not start.is_empty() and index_of(start["next"]) >= 0:
		return start["next"]
	var own: Array[Dictionary] = messages_of(start.get("id", ""))
	if not own.is_empty():
		return own[0]["id"]
	return messages[0]["id"] if not messages.is_empty() and start_index(start_id) <= 0 else ""


func get_start_point(id: String) -> Dictionary:
	for start: Dictionary in starts:
		if start["id"] == id:
			return start
	return starts[0] if not starts.is_empty() else {}


func start_index(id: String) -> int:
	for i: int in starts.size():
		if starts[i]["id"] == id:
			return i
	return -1


func add_start() -> Dictionary:
	var start: Dictionary = { "id": _make_id(), "next": "", "mood": "" }
	starts.append(start)
	add_end(start["id"])
	return start


func remove_start(id: String) -> void:
	var index: int = start_index(id)
	if index <= 0:
		return
	starts.remove_at(index)
	for message: Dictionary in messages_of(id):
		remove_message(message["id"])
	ends = ends.filter(func(end: Dictionary) -> bool: return end["owner"] != id)
	for end: Dictionary in ends:
		if end["start"] == id:
			end["start"] = starts[0]["id"]


func messages_of(start_id: String) -> Array[Dictionary]:
	return messages.filter(func(message: Dictionary) -> bool: return message["start"] == start_id)


func ends_of(start_id: String) -> Array[Dictionary]:
	return ends.filter(func(end: Dictionary) -> bool: return end["owner"] == start_id)


func get_end(id: String) -> Dictionary:
	for end: Dictionary in ends:
		if end["id"] == id:
			return end
	return {}


func is_end(id: String) -> bool:
	return not get_end(id).is_empty()


func add_end(owner: String) -> Dictionary:
	var end: Dictionary = { "id": _make_id(), "owner": owner, "start": owner }
	ends.append(end)
	return end


func remove_end(id: String) -> void:
	var end: Dictionary = get_end(id)
	if end.is_empty() or ends_of(end["owner"]).size() <= 1:
		return
	ends = ends.filter(func(other: Dictionary) -> bool: return other["id"] != id)
	for message: Dictionary in messages:
		if message["next"] == id:
			message["then"] = Then.END
			message["next"] = ""
		for choice: Dictionary in message["choices"]:
			if choice["next"] == id:
				choice["next"] = ""


func leads_somewhere(id: String) -> bool:
	return index_of(id) >= 0 or is_end(id)


func resolve_next(message: Dictionary) -> String:
	if message["next"] != NEXT_IN_LIST and leads_somewhere(message["next"]):
		return message["next"]
	
	for i: int in range(index_of(message["id"]) + 1, messages.size()):
		if messages[i]["start"] == message["start"]:
			return messages[i]["id"]
	return ""


func reaches(from: String, to: String) -> bool:
	var seen: Dictionary[String, bool] = {}
	var queue: Array[String] = [from]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		if id == to:
			return true
		if seen.has(id) or index_of(id) < 0:
			continue
		seen[id] = true
		queue.append_array(targets(get_message(id)))
	return false


func targets(message: Dictionary) -> Array[String]:
	var result: Array[String] = []
	if message.is_empty():
		return result
	if message["then"] == Then.CHOICES:
		for choice: Dictionary in message["choices"]:
			if leads_somewhere(choice["next"]):
				result.append(choice["next"])
	elif message["then"] == Then.CONTINUE:
		var next: String = resolve_next(message)
		if not next.is_empty():
			result.append(next)
	return result


func can_link(from: String, to: String) -> bool:
	return from != to and not reaches(to, from)


func pin_links() -> void:
	for message: Dictionary in messages:
		if message["then"] != Then.CONTINUE or message["next"] != NEXT_IN_LIST:
			continue
		var next: String = resolve_next(message)
		message["next"] = ""
		if next.is_empty() or not can_link(message["id"], next):
			message["then"] = Then.END
		else:
			message["next"] = next


func add_message(after: int = -1, owner: String = "") -> Dictionary:
	var message: Dictionary = _clean({})
	message["start"] = owner if not owner.is_empty() else (starts[0]["id"] if not starts.is_empty() else "")
	var at: int = messages.size() if after < 0 else after + 1
	messages.insert(at, message)
	return message


func remove_message(id: String) -> void:
	var index: int = index_of(id)
	if index < 0:
		return
	
	messages.remove_at(index)
	if again == id:
		again = ""
	for start: Dictionary in starts:
		if start["next"] == id:
			start["next"] = ""
	for message: Dictionary in messages:
		if message["next"] == id:
			message["next"] = NEXT_IN_LIST
		for choice: Dictionary in message["choices"]:
			if choice["next"] == id:
				choice["next"] = ""


func move_message(id: String, offset: int) -> void:
	var index: int = index_of(id)
	var target: int = clampi(index + offset, 0, messages.size() - 1)
	if index < 0 or target == index:
		return
	
	var message: Dictionary = messages[index]
	messages.remove_at(index)
	messages.insert(target, message)


func _unique_ids() -> void:
	var taken: Dictionary[String, bool] = { STOP: true }
	for record: Dictionary in starts + messages + ends:
		var id: String = record.get("id")
		while id.is_empty() or taken.has(id):
			id = _make_id()
		record.set("id", id)
		taken.set(id, true)


func _ensure_start() -> void:
	if starts.is_empty():
		var first: String = messages[0]["id"] if not messages.is_empty() else ""
		starts.append({ "id": _make_id(), "next": first, "mood": "" })


func _assign_owners() -> void:
	var owners: Dictionary[String, String] = {}
	for start: Dictionary in starts:
		var queue: Array[String] = [get_start(false, start["id"])]
		while not queue.is_empty():
			var id: String = queue.pop_front()
			if id.is_empty() or owners.has(id):
				continue
			owners[id] = start["id"]
			queue.append_array(targets(get_message(id)))
	var first: String = starts[0]["id"]
	for message: Dictionary in messages:
		if start_index(message["start"]) < 0:
			message["start"] = owners.get(message["id"], first)
	for end: Dictionary in ends:
		if start_index(end["owner"]) < 0:
			end["owner"] = owners.get(end["id"], first)


func _ensure_ends() -> void:
	for start: Dictionary in starts:
		if ends_of(start["id"]).is_empty():
			add_end(start["id"])
