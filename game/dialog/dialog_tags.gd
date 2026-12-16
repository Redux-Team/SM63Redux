class_name DialogTags
extends RefCounted

enum Status {
	VALID,
	UNCLOSED,
	UNKNOWN,
}

const PAIRED: PackedStringArray = [
	"b", "i", "u", "s", "wave", "shake", "rainbow", "tornado", "fade", "pulse",
	"color", "bgcolor", "fgcolor", "font_size", "outline_size", "outline_color",
	"speed", "center", "right", "left", "fill", "code",
]
const SINGLE: PackedStringArray = ["pause", "lb", "rb", "br"]
const GLYPHS: PackedStringArray = ["[lb]", "[rb]", "[br]"]
const COLORED: PackedStringArray = ["color", "bgcolor", "fgcolor", "outline_color"]
const LIMITS: Dictionary[String, Vector2i] = {
	"font_size": Vector2i(5, 20),
	"outline_size": Vector2i(0, 4),
}

static var _pattern: RegEx = RegEx.create_from_string("\\[(/?)([a-zA-Z_]*)(?:[= ][^\\[\\]\\n]*)?\\]")
static var _hidden: RegEx = RegEx.create_from_string("\\[[^\\[\\]]*\\]")


static func scan(text: String) -> Array[Dictionary]:
	var tags: Array[Dictionary] = []
	var open: Array[int] = []
	for found: RegExMatch in _pattern.search_all(text):
		var name: String = found.get_string(2)
		var closing: bool = found.get_string(1) == "/"
		var tag: Dictionary = {
			"start": found.get_start(),
			"end": found.get_end(),
			"name": name,
			"closing": closing,
			"status": Status.UNKNOWN,
			"partner": -1,
		}
		var index: int = tags.size()
		tags.append(tag)
		if SINGLE.has(name) and not closing:
			tag["status"] = Status.VALID
		elif PAIRED.has(name) and not closing and _is_valid(name, found.get_string()):
			tag["status"] = Status.UNCLOSED
			open.append(index)
		elif PAIRED.has(name) and closing:
			tag["status"] = Status.UNCLOSED
			for i: int in range(open.size() - 1, -1, -1):
				var opener: Dictionary = tags[open[i]]
				if opener["name"] == name:
					opener["status"] = Status.VALID
					opener["partner"] = index
					tag["status"] = Status.VALID
					tag["partner"] = open[i]
					open.remove_at(i)
					break
	return tags


static func sanitize(text: String) -> String:
	var clean: String = ""
	var open: Array[RegExMatch] = []
	var from: int = 0
	for found: RegExMatch in _pattern.search_all(text):
		clean += text.substr(from, found.get_start() - from).replace("[", "[lb]")
		from = found.get_end()
		var name: String = found.get_string(2)
		var closing: bool = found.get_string(1) == "/"
		if SINGLE.has(name) and not closing:
			clean += found.get_string()
		elif PAIRED.has(name) and not closing and _is_valid(name, found.get_string()):
			clean += _limit(name, found.get_string())
			open.append(found)
		elif PAIRED.has(name) and closing:
			clean += _close(open, name)
		else:
			clean += "[lb]" + found.get_string().substr(1)
	clean += text.substr(from).replace("[", "[lb]")
	while not open.is_empty():
		clean += "[/%s]" % open.pop_back().get_string(2)
	return clean


static func plain(text: String) -> String:
	var flat: String = sanitize(text).replace("[lb]", "\u0001").replace("[rb]", "\u0002").replace("[br]", " ")
	flat = _hidden.sub(flat, "", true).replace("\u0001", "[").replace("\u0002", "]")
	return " ".join(flat.split("\n", false)).strip_edges()


static func visible_length(clean: String) -> int:
	var flat: String = clean
	for glyph: String in GLYPHS:
		flat = flat.replace(glyph, "_")
	return _hidden.sub(flat, "", true).length()


static func _close(open: Array[RegExMatch], name: String) -> String:
	var at: int = open.rfind_custom(func(tag: RegExMatch) -> bool: return tag.get_string(2) == name)
	if at < 0:
		return "[lb]/%s]" % name
	var closed: String = ""
	for i: int in range(open.size() - 1, at - 1, -1):
		closed += "[/%s]" % open.get(i).get_string(2)
	open.remove_at(at)
	for i: int in range(at, open.size()):
		closed += _limit(open.get(i).get_string(2), open.get(i).get_string())
	return closed


static func _limit(name: String, tag: String) -> String:
	if not LIMITS.has(name):
		return tag
	var bounds: Vector2i = LIMITS.get(name)
	var value: int = clampi(tag.trim_prefix("[" + name + "=").trim_suffix("]").to_int(), bounds.x, bounds.y)
	return "[%s=%d]" % [name, value]


static func _is_valid(name: String, tag: String) -> bool:
	var value: String = tag.trim_prefix("[" + name + "=").trim_suffix("]")
	if COLORED.has(name):
		return Color.from_string(value, Color.BLACK) == Color.from_string(value, Color.WHITE)
	return not LIMITS.has(name) or value.is_valid_int()
