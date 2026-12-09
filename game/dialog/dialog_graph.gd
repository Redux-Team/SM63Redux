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
		for raw: Variant in (parsed as Dictionary).get("messages", []):
			if raw is Dictionary:
				graph.messages.append(_clean(raw as Dictionary))
		graph.again = str((parsed as Dictionary).get("again", ""))
		for raw: Variant in (parsed as Dictionary).get("starts", []):
			if raw is Dictionary:
				graph.starts.append({
					"id": str((raw as Dictionary).get("id", _make_id())),
					"next": str((raw as Dictionary).get("next", "")),
					"mood": str((raw as Dictionary).get("mood", "")),
				})
		for raw: Variant in (parsed as Dictionary).get("ends", []):
			if raw is Dictionary:
				graph.ends.append({
					"id": str((raw as Dictionary).get("id", _make_id())),
					"owner": str((raw as Dictionary).get("owner", "")),
					"start": str((raw as Dictionary).get("start", "")),
				})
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
	for choice: Variant in raw.get("choices", []):
		if choice is Dictionary:
			choices.append({
				"text": str((choice as Dictionary).get("text", "")),
				"next": str((choice as Dictionary).get("next", "")),
			})
	var pos: Array = []
	var raw_pos: Variant = raw.get("pos", [])
	if raw_pos is Array and (raw_pos as Array).size() == 2:
		pos = [float(raw_pos[0]), float(raw_pos[1])]
	return {
		"id": str(raw.get("id", _make_id())),
		"pos": pos,
		"speaker": str(raw.get("speaker", "")),
		"mood": str(raw.get("mood", "")),
		"start": str(raw.get("start", "")),
		"text": str(raw.get("text", "")),
		"then": clampi(int(raw.get("then", Then.CONTINUE)), Then.CONTINUE, Then.END),
		"next": str(raw.get("next", NEXT_IN_LIST)),
		"choices": choices,
	}


static func _make_id() -> String:
	return "%08x" % (randi() & 0x7fffffff)


func to_json() -> String:
	return JSON.stringify({
		"messages": messages,
		"starts": starts,
		"ends": ends,
		"again": again,
	})


func is_empty() -> bool:
	return not messages.any(
			func(message: Dictionary) -> bool: return not split_pages(message["text"]).is_empty()
	)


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
	message["start"] = owner if not owner.is_empty() else (
			starts[0]["id"] if not starts.is_empty() else ""
	)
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
