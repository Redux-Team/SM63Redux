class_name LDObjectBrowserPanel
extends LDPanel

enum Scope {
	BOTH,
	ALL,
	CATEGORY,
}

const CHIP_CLASS: String = "Chip"
const LEADING_CATEGORY: StringName = &"Solids"
const PREBUILD_DELAY: float = 1.5

@export var search: LineEdit
@export var category_bar: HBoxContainer
@export var category_scroll: Control
@export var groups: VBoxContainer
@export var group_scene: PackedScene
@export var entry_scene: PackedScene
@export var highlight_color: Color = LDStyle.HIGHLIGHT
@export var build_budget_usec: int = 3000
@export var region_size: Vector2 = Vector2(380, 280)

var _category: StringName = &""
var _chips: ButtonGroup = ButtonGroup.new()
var _steps: Array[Callable] = []
var _sections: Dictionary[String, LDObjectGroup] = {}
var _tiles: Array[LDObjectEntry] = []
var _query: String = ""
var _searched: bool = false
var _prepared: bool = false
var _prebuild_at: int = 0


static func _all_section(entry: ObjectRegistry.Entry) -> String:
	return String(entry.biome) if not entry.biome.is_empty() else _category_section(entry)


static func _category_section(entry: ObjectRegistry.Entry) -> String:
	return String(entry.group) if not entry.group.is_empty() else String(entry.category)


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() < _prebuild_at or Singleton.is_transitioning():
		return
	
	_prepare()
	_build(build_budget_usec)
	if _steps.is_empty():
		set_process(false)


func _setup() -> void:
	super()
	_chips.pressed.connect(_on_chip_pressed)
	search.text_changed.connect(_on_search_changed)
	editor.level_handler.level_opened.connect(_on_level_opened)
	editor.mode_changed.connect(_on_mode_changed)
	if toggle_button:
		toggle_button.mouse_entered.connect(_schedule_prebuild.bind(0.0))
	_on_level_opened()


func fit_view() -> void:
	super()
	if handler and presentation == LDWindow.Presentation.MODAL and _regions():
		view.custom_minimum_size = region_size


func get_title() -> String:
	if _regions():
		return "Regions"
	
	return "Objects - %s" % (String(_category) if not _category.is_empty() else "All")


func _on_open() -> void:
	_prepare()
	_build(0)
	var regions: bool = _regions()
	category_scroll.visible = not regions
	search.placeholder_text = "Search regions..." if regions else "Search objects..."
	_filter()


func _on_mode_changed() -> void:
	if is_open():
		close()


func _on_level_opened() -> void:
	_schedule_prebuild(LDUi.duration(PREBUILD_DELAY))


func _schedule_prebuild(delay: float) -> void:
	if _prepared and _steps.is_empty():
		return
	
	_prebuild_at = Time.get_ticks_msec() + roundi(delay * 1000.0)
	set_process(true)


func _prepare() -> void:
	if _prepared:
		return
	
	_prepared = true
	var entries: Array[ObjectRegistry.Entry] = []
	entries.assign(
			ObjectRegistry.get_entries().filter(
					func(entry: ObjectRegistry.Entry) -> bool:
						return entry.browsable or entry.is_region()
	))
	entries.sort_custom(_compare)
	var objects: Array[ObjectRegistry.Entry] = entries.filter(
			func(entry: ObjectRegistry.Entry) -> bool: return not entry.is_region()
	)
	for category: StringName in _categories(objects):
		_steps.append(_add_chip.bind(category))
	for section: String in _section_names(entries):
		_steps.append(_add_section.bind(section))
	for entry: ObjectRegistry.Entry in entries:
		_steps.append(_add_entry.bind(entry))


func _categories(entries: Array[ObjectRegistry.Entry]) -> Array[StringName]:
	var categories: Array[StringName] = [&""]
	for entry: ObjectRegistry.Entry in entries:
		if not categories.has(entry.category):
			categories.append(entry.category)
	categories.sort_custom(
			func(a: StringName, b: StringName) -> bool:
				return (a.is_empty() or (not b.is_empty() and String(a) < String(b)))
	)
	return categories


func _add_chip(category: StringName) -> void:
	var chip: Button = Button.new()
	chip.text = String(category) if not category.is_empty() else "All"
	chip.name = chip.text.validate_node_name()
	chip.toggle_mode = true
	chip.button_group = _chips
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.set_meta(&"category", category)
	chip.set_pressed_no_signal(category == _category)
	GDSS.add_class(chip, CHIP_CLASS)
	category_bar.add_child(chip)


func _on_chip_pressed(chip: BaseButton) -> void:
	_category = chip.get_meta(&"category")
	SFX.play(SFX.LD_SELECT)
	_filter()
	if is_open():
		editor.interface_handler.window.set_title(get_title())


func _on_search_changed(text: String) -> void:
	_query = text.strip_edges().to_lower()
	_filter()


func _section_names(entries: Array[ObjectRegistry.Entry]) -> Array[String]:
	var primary: Dictionary[String, String] = {}
	for entry: ObjectRegistry.Entry in entries:
		for section: String in [_all_section(entry), _category_section(entry)]:
			if not primary.has(section) or String(entry.category) < primary[section]:
				primary[section] = String(entry.category)
	
	var names: Array[String] = primary.keys()
	names.sort_custom(
			func(a: String, b: String) -> bool:
				return (primary[a] < primary[b] if primary[a] != primary[b] else a < b)
	)
	return names


func _add_section(section: String) -> void:
	var group_view: LDObjectGroup = group_scene.instantiate()
	group_view.set_group_name(section)
	group_view.visible = false
	groups.add_child(group_view)
	_sections.set(section, group_view)


func _build(budget_usec: int) -> void:
	var deadline: int = Time.get_ticks_usec() + budget_usec
	var cost: int = 0
	while not _steps.is_empty():
		var started: int = Time.get_ticks_usec()
		if budget_usec > 0 and cost > 0 and started + cost > deadline:
			return
		
		var step: Callable = _steps.pop_front()
		step.call()
		cost = Time.get_ticks_usec() - started


func _add_entry(entry: ObjectRegistry.Entry) -> void:
	var all_section: String = _all_section(entry)
	var category_section: String = _category_section(entry)
	if all_section == category_section:
		_add_tile(entry, all_section, Scope.BOTH)
	else:
		_add_tile(entry, all_section, Scope.ALL)
		_add_tile(entry, category_section, Scope.CATEGORY)


func _add_tile(entry: ObjectRegistry.Entry, section: String, scope: Scope) -> void:
	var group_view: LDObjectGroup = _sections[section]
	var tile: LDObjectEntry = entry_scene.instantiate()
	tile.setup(entry)
	tile.pressed.connect(_on_entry_pressed.bind(entry))
	tile.set_meta(&"group", group_view)
	tile.set_meta(&"scope", scope)
	group_view.list.add_child(tile)
	_tiles.append(tile)
	_apply_filter(tile)
	if tile.visible:
		group_view.visible = true


func _filter() -> void:
	var shown: Dictionary[LDObjectGroup, bool] = {}
	for tile: LDObjectEntry in _tiles:
		_apply_filter(tile)
		if tile.visible:
			shown[tile.get_meta(&"group")] = true
	
	for group_view: LDObjectGroup in _sections.values():
		group_view.visible = shown.has(group_view)
		if _searched or not _query.is_empty():
			_sort_group(group_view)
	_searched = not _query.is_empty()


func _apply_filter(tile: LDObjectEntry) -> void:
	var entry: ObjectRegistry.Entry = tile.entry
	var scope: Scope = tile.get_meta(&"scope")
	if entry.is_region() != _regions():
		tile.visible = false
		return
	
	if _query.is_empty():
		tile.visible = (
				scope != Scope.CATEGORY
				if _category.is_empty() or _regions()
				else scope != Scope.ALL and entry.category == _category
		)
		tile.set_meta(&"score", 0)
		Tooltip.set_text(tile, entry.display_name, Tooltip.Placement.UNDER)
		return
	
	var score: int = _fuzzy_score(_query, entry.display_name.to_lower()) if scope != Scope.CATEGORY else 0
	tile.visible = score > 0
	tile.set_meta(&"score", score)
	if tile.visible:
		Tooltip.set_text(tile, _highlight(_query, entry.display_name), Tooltip.Placement.UNDER)


func _sort_group(group_view: LDObjectGroup) -> void:
	var tiles: Array[Node] = group_view.list.get_children()
	var sorted: Array[Node] = tiles.duplicate()
	sorted.sort_custom(
			func(a: Node, b: Node) -> bool:
				return _compare_tiles(a as LDObjectEntry, b as LDObjectEntry)
	)
	if sorted == tiles:
		return
	
	for i: int in sorted.size():
		group_view.list.move_child(sorted[i], i)


func _compare_tiles(a: LDObjectEntry, b: LDObjectEntry) -> bool:
	var score_a: int = a.get_meta(&"score", 0)
	var score_b: int = b.get_meta(&"score", 0)
	if score_a != score_b:
		return score_a > score_b
	
	return _compare(a.entry, b.entry)


func _on_entry_pressed(entry: ObjectRegistry.Entry) -> void:
	SFX.play(SFX.LD_CONFIRM)
	editor.tool_handler.arm(entry)
	close()


func _regions() -> bool:
	return editor.mode == LDMode.REGION


func _compare(first: ObjectRegistry.Entry, second: ObjectRegistry.Entry) -> bool:
	if first.category != second.category:
		return (
				first.category == LEADING_CATEGORY
				or (second.category != LEADING_CATEGORY and String(first.category) < String(second.category))
		)
	if first.order != second.order:
		return first.order < second.order
	return first.display_name < second.display_name


func _fuzzy_score(query: String, text: String) -> int:
	if text == query:
		return 1000
	if text.begins_with(query):
		return 800
	if text.contains(query):
		return 600
	
	var matched: int = 0
	var last: int = -1
	var bonus: int = 0
	for i: int in text.length():
		if matched >= query.length():
			break
		if text.unicode_at(i) == query.unicode_at(matched):
			if last >= 0:
				bonus += maxi(0, 10 - (i - last))
			last = i
			matched += 1
	
	return 200 + bonus if matched == query.length() else 0


func _highlight(query: String, text: String) -> String:
	if query.is_empty():
		return text
	
	var lower: String = text.to_lower()
	var marked: Array[int] = []
	var start: int = lower.find(query)
	if start >= 0:
		marked.assign(range(start, start + query.length()))
	else:
		var matched: int = 0
		for i: int in lower.length():
			if matched < query.length() and lower.unicode_at(i) == query.unicode_at(matched):
				marked.append(i)
				matched += 1
	
	var colour: String = highlight_color.to_html(false)
	var result: String = ""
	for i: int in text.length():
		var character: String = text.substr(i, 1)
		result += "[color=#%s]%s[/color]" % [colour, character] if marked.has(i) else character
	
	return result
