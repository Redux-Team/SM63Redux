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

static var _pattern: RegEx = RegEx.create_from_string(
		"\\[(/?)([a-zA-Z_]*)(?:[= ][^\\[\\]\\n]*)?\\]"
)


static func scan(text: String) -> Array[Dictionary]:
	var tags: Array[Dictionary] = []
	var open: Array[int] = []
	for found: RegExMatch in _pattern.search_all(text):
		var name: String = found.get_string(2).to_lower()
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
		elif PAIRED.has(name) and not closing:
			tag["status"] = Status.UNCLOSED
			open.append(index)
		elif PAIRED.has(name):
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
