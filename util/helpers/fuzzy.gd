class_name Fuzzy

static var _search: FuzzySearch = FuzzySearch.new()


static func rank(query: String, targets: PackedStringArray) -> Array[FuzzySearchMatch]:
	_search.max_results = targets.size()
	var ranked: Array[FuzzySearchMatch] = []
	ranked.assign(_search.search_all(query, targets))
	return ranked


static func highlight(found: FuzzySearchMatch, color: Color) -> String:
	var text: String = found.target
	var marked: String = ""
	var cursor: int = 0
	for span: Vector2i in found.get_matched_substrings():
		marked += text.substr(cursor, span.x - cursor)
		marked += "[color=#%s]%s[/color]" % [color.to_html(false), text.substr(span.x, span.y)]
		cursor = span.x + span.y
	
	return marked + text.substr(cursor)
