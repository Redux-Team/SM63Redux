class_name LDLevelHandler
extends LDHandler

signal level_opened
signal area_changed(area: LevelArea)
signal layer_changed(layer: LevelLayer)
signal structure_changed
signal background_changed(area: LevelArea)
signal music_changed(area: LevelArea)
signal custom_music_changed
signal info_changed

const PLAYER_ID: StringName = &"player_mario"
const UNFOCUSED_REGION_ALPHA: float = 0.25
const LAYER_PROPERTIES: Array[StringName] = [
	&"layer_name",
	&"distance",
	&"modulation",
	&"is_decoration",
	&"silhouette",
	&"enabled",
	&"editor_visible",
	&"locked",
	&"color_tag",
]
const TAG_COLORS: Array[Color] = [
	Color(0.0, 0.0, 0.0, 0.0),
	Color("#ff6b6b"),
	Color("#ffa94d"),
	Color("#ffd43b"),
	Color("#69db7c"),
	Color("#4dabf7"),
	Color("#b197fc"),
]

@export var background: LevelBackground
@export var ghost_tint: Color = Color(1.0, 1.0, 1.0, 0.2)
@export var fade_duration: float = 0.25
@export var depth_duration: float = 0.2

var areas: Array[LevelArea] = []
var spawns: LDSpawns = LDSpawns.new(self)
var groups: LDLayerGroups = LDLayerGroups.new(self)
var depths: LDLayerDepths = LDLayerDepths.new(self)
var active_area: LevelArea
var active_layer: LevelLayer
var level_name: String = ""
var description: String = ""
var kickout: bool = true
var obfuscate_shines: bool = false
var extras: Dictionary = {}
var custom_music: Array[Dictionary] = []
var editor_state: Dictionary = {}
var focus_enabled: bool = false:
	set(value):
		focus_enabled = value
		refresh_layer_visuals(true)
var modulation_enabled: bool = true:
	set(value):
		modulation_enabled = value
		refresh_layer_visuals()


var _visual_tween: Tween
var _focus_distance: float = 0.0
var _players: Dictionary[LevelArea, WeakRef] = {}


static func build_areas(data: LevelData) -> Array[LevelArea]:
	var built: Array[LevelArea] = []
	for area_data: AreaData in data.areas:
		built.append(LevelArea.build(area_data, GameObject.Context.EDITOR))
	
	return built


static func tag_color(tag: int) -> Color:
	return TAG_COLORS.get(tag) if tag > 0 and tag < TAG_COLORS.size() else Color(0, 0, 0, 0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_detached_areas()


func _unhandled_input(event: InputEvent) -> void:
	editor.run_shortcuts(event, { &"ld_layer_up": step_layer.bind(1), &"ld_layer_down": step_layer.bind(-1) })


func _setup() -> void:
	editor.object_handler.selection.changed.connect(_follow_selection)
	editor.tool_handler.armed_changed.connect(_follow_armed)
	editor.mode_changed.connect(_on_mode_changed)
	editor.object_handler.objects_changed.connect(_show_regions)
	area_changed.connect(_show_regions.unbind(1))


func new_level() -> void:
	open(LevelData.create())


func open(data: LevelData, built: Array[LevelArea] = []) -> void:
	editor.history_handler.clear()
	if active_area:
		editor.world.remove_child(active_area)
	_free_detached_areas()
	_players.clear()
	areas.clear()
	active_area = null
	active_layer = null
	level_name = data.level_name
	description = data.description
	extras = data.extras
	_set_custom_music(data.custom_music.duplicate())
	editor_state = data.editor.duplicate(true)
	kickout = data.kickout
	obfuscate_shines = data.obfuscate_shines
	areas.assign(built if not built.is_empty() else build_areas(data))
	for area: LevelArea in areas:
		_ensure_player(area)
	var active_index: int = data.editor.get("active_area", 0)
	set_active_area(areas[clampi(active_index, 0, areas.size() - 1)])
	level_opened.emit()


func capture() -> LevelData:
	editor.viewport_handler.store_view(active_area)
	var data: LevelData = LevelData.new()
	data.level_name = level_name
	data.description = description
	data.kickout = kickout
	data.obfuscate_shines = obfuscate_shines
	data.extras = extras
	data.custom_music = custom_music.duplicate()
	data.editor = editor_state.duplicate(true)
	data.editor["active_area"] = areas.find(active_area)
	for area: LevelArea in areas:
		data.areas.append(area.capture())
	
	return data


func set_active_area(area: LevelArea) -> void:
	if area == active_area:
		return
	
	if active_area:
		editor.viewport_handler.store_view(active_area)
		editor.world.remove_child(active_area)
	
	active_area = area
	editor.world.add_child(area)
	editor.viewport_handler.restore_view(area)
	background.apply_data(area.background)
	area_changed.emit(area)
	var layer: LevelLayer = area.get_layer(area.active_layer)
	set_active_layer(layer if layer else area.get_layers().front())
	spawns.changed.emit()


func set_active_layer(layer: LevelLayer) -> void:
	var switched: bool = active_layer != null and active_layer != layer
	active_layer = layer
	active_area.active_layer = layer.index
	refresh_layer_visuals(switched)
	layer_changed.emit(layer)


func step_layer(direction: int) -> void:
	if editor.mode == LDMode.REGION:
		return
	
	var layers: Array[LevelLayer] = active_area.get_layers()
	var at: int = clampi(layers.find(active_layer) + direction, 0, layers.size() - 1)
	set_active_layer(layers[at])


func refresh_layer_visuals(animate: bool = false) -> void:
	if active_area == null:
		return
	
	if _visual_tween and _visual_tween.is_valid():
		_visual_tween.kill()
	
	var duration: float = fade_duration if animate and LDUi.animates() else 0.0
	if duration > 0.0:
		_visual_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	
	var focus: float = active_layer.get_effective_distance() if focus_enabled and active_layer else 0.0
	if duration > 0.0:
		_visual_tween.tween_method(_set_focus_distance, _focus_distance, focus, depth_duration)
	else:
		_set_focus_distance(focus)
	
	var shown: Array[LevelLayer] = active_area.get_layers().filter(
			func(layer: LevelLayer) -> bool:
				return layer == active_layer or layer.is_effective_visible()
	)
	var active_index: int = shown.find(active_layer)
	for layer: LevelLayer in active_area.get_layers():
		layer.modulation_enabled = modulation_enabled
		var target: Color = Color.WHITE
		if focus_enabled and layer != active_layer:
			target = ghost_tint if absi(shown.find(layer) - active_index) == 1 else Color(1.0, 1.0, 1.0, 0.0)
		if duration <= 0.0:
			layer.tint = target
			continue
		
		_visual_tween.tween_property(layer, ^"tint", target, duration)


func add_layer_in_front(layer: LevelLayer) -> void:
	_add_layer_at(layer.index + 1)


func get_neighbour(layer: LevelLayer, direction: int) -> LevelLayer:
	var layers: Array[LevelLayer] = active_area.get_layers()
	var at: int = layers.find(layer) + direction
	return layers[at] if at >= 0 and at < layers.size() else null


func get_object_tag_color(object: GameObject) -> Color:
	var layer: LevelLayer = active_area.get_layer_of(object) if active_area else null
	return tag_color(layer.color_tag) if layer else Color(0, 0, 0, 0)


func can_merge_down(layer: LevelLayer) -> bool:
	var target: LevelLayer = get_neighbour(layer, -1)
	return target != null and layer != get_anchor_layer() and not target.locked and layer.group == target.group


func merge_down(layer: LevelLayer) -> void:
	if not can_merge_down(layer):
		return
	
	var target: LevelLayer = get_neighbour(layer, -1)
	var objects: LDObjectHandler = editor.object_handler
	var action: LDHistoryHandler.Action = editor.history_handler.create(
			"Merge %s into %s" % [get_layer_label(layer), get_layer_label(target)]
	)
	for object: GameObject in layer.get_objects():
		action.do(objects.move_object_to.bind(object, target, -1)).undo(
				objects.move_object_to.bind(object, layer, object.get_index())
		)
	
	action.do(_detach_layer.bind(active_area, layer)).undo(
			_attach_layer.bind(active_area, layer)
	).keep_on_undo(layer).commit()
	set_active_layer(target)


func duplicate_layer(layer: LevelLayer) -> void:
	var data: LayerData = layer.to_data()
	data.uuid = StringName(Packer.generate_uuid())
	data.index = layer.index + 1
	if not data.layer_name.is_empty():
		data.layer_name += " Copy"
	
	for object: GameObject in layer.get_objects():
		if not object.unique:
			data.objects.append(object.to_data().duplicate_with_new_uuid())
	
	var copy: LevelLayer = LevelLayer.build(data, GameObject.Context.EDITOR)
	var shifted: Array[LevelLayer] = active_area.get_layers().filter(
			func(each: LevelLayer) -> bool: return each.index >= data.index
	)
	(
			editor.history_handler.create("Duplicate Layer")
			.do(_shift_layers.bind(active_area, shifted, 1))
			.do(_attach_layer.bind(active_area, copy))
			.undo(_detach_layer.bind(active_area, copy))
			.undo(_shift_layers.bind(active_area, shifted, -1))
			.keep_on_do(copy)
			.commit()
	)


func get_edit_layer() -> LevelLayer:
	return active_area.regions if editor.mode == LDMode.REGION else active_layer


func get_selectable_layers() -> Array[LevelLayer]:
	if editor.mode == LDMode.REGION:
		return [active_area.regions] as Array[LevelLayer]
	
	var layers: Array[LevelLayer] = [active_layer]
	if not focus_enabled:
		layers = active_area.get_layers()
	return layers.filter(func(layer: LevelLayer) -> bool: return layer.is_effective_visible() and not layer.locked)


func get_selectable_objects() -> Array[GameObject]:
	var objects: Array[GameObject] = []
	for layer: LevelLayer in get_selectable_layers():
		objects.append_array(layer.get_objects())
	
	return objects


func get_anchor_layer(area: LevelArea = active_area) -> LevelLayer:
	var known: WeakRef = _players.get(area)
	var player: GameObject = known.get_ref() as GameObject if known else null
	if player == null or not area.is_ancestor_of(player):
		player = _find_player(area)
		_players.set(area, weakref(player))
	
	var layer: LevelLayer = area.get_layer_of(player) if player else null
	return layer if layer else area.get_layer(0)


func get_layer_label(layer: LevelLayer, use_name: bool = true) -> String:
	if use_name and not layer.layer_name.is_empty():
		return layer.layer_name
	
	var area: LevelArea = layer.get_parent() as LevelArea
	if area == null:
		area = active_area
	
	var layers: Array[LevelLayer] = area.get_layers()
	var offset: int = layers.find(layer) - layers.find(get_anchor_layer(area))
	if offset == 0:
		return "Main"
	
	return "%s %d" % ["Front" if offset > 0 else "Back", absi(offset)]


func remove_layer(layer: LevelLayer) -> void:
	if active_area.get_layers().size() <= 1:
		return
	
	(
			editor.history_handler.create("Remove Layer")
			.do(_detach_layer.bind(active_area, layer))
			.undo(_attach_layer.bind(active_area, layer))
			.keep_on_undo(layer)
			.commit()
	)


func move_layer(layer: LevelLayer, direction: int) -> void:
	var other: LevelLayer = get_neighbour(layer, direction)
	if other:
		move_layers([layer], other, direction > 0, layer.group)


func can_move_layer(layer: LevelLayer, direction: int) -> bool:
	var other: LevelLayer = get_neighbour(layer, direction)
	return other != null and can_move_layers([layer], other, direction > 0, layer.group)


func move_layers(moved: Array[LevelLayer], target: LevelLayer, in_front: bool, group: StringName) -> void:
	var layout: Dictionary = _moved_layout(moved, target, in_front, group)
	if not layout.is_empty():
		commit_layout("Move Layers", layout, UndoRedo.MERGE_DISABLE, moved)


func can_move_layers(moved: Array[LevelLayer], target: LevelLayer, in_front: bool, group: StringName) -> bool:
	var layout: Dictionary = _moved_layout(moved, target, in_front, group)
	return not layout.is_empty() and depths.solve(layout, moved).get("valid")


func set_layer_property(layer: LevelLayer, property: StringName, value: Variant) -> void:
	if property == &"distance":
		var span: Vector2 = depths.distance_range(layer)
		value = clampf(value, span.x, span.y)
	var current: Variant = layer.get(property)
	if (
			not LAYER_PROPERTIES.has(property)
			or current == value
			or (current is float and value is float and is_equal_approx(current, value))
			or (property == &"enabled" and not value and layer == get_anchor_layer())
	):
		return
	
	if property == &"is_decoration" and not value and not depths.can_be_ground(layer):
		SFX.play(SFX.LD_DENY)
		return
	
	var action: LDHistoryHandler.Action = (
			editor.history_handler.create("Edit Layer %s" % String(property).capitalize(), UndoRedo.MERGE_ENDS)
			.do(_set_layer_property.bind(layer, property, value))
			.undo(_set_layer_property.bind(layer, property, layer.get(property)))
	)
	if property == &"is_decoration" and value:
		var span: Vector2 = depths.distance_range(layer)
		var fitted: float = clampf(layer.distance, span.x, span.y)
		action.do(_set_layer_property.bind(layer, &"distance", fitted))
		action.undo(_set_layer_property.bind(layer, &"distance", layer.distance))
	action.commit()


func set_background(area: LevelArea, data: Dictionary, action_name: String = "Edit Background", merge: UndoRedo.MergeMode = UndoRedo.MERGE_DISABLE) -> void:
	(
			editor.history_handler.create(action_name, merge)
			.do(_apply_background.bind(area, data))
			.undo(_apply_background.bind(area, area.background))
			.commit()
	)


func set_music(area: LevelArea, key: StringName, value: Variant) -> void:
	if area.get(key) == value:
		return
	
	(
			editor.history_handler.create("Change Music")
			.do(_apply_music.bind(area, key, value))
			.undo(_apply_music.bind(area, key, area.get(key)))
			.commit()
	)


func add_custom_music(path: String) -> Error:
	var format: String = path.get_extension().to_lower()
	if not MusicTrack.CUSTOM_FORMATS.has(format):
		return ERR_FILE_UNRECOGNIZED
	
	var entry: Dictionary = {
		"id": StringName("custom_" + Packer.generate_uuid()),
		"name": path.get_file().get_basename(),
		"format": format,
		"data": FileAccess.get_file_as_bytes(path),
	}
	if MusicTrack.from_custom(entry) == null:
		return ERR_INVALID_DATA
	
	var entries: Array[Dictionary] = custom_music.duplicate()
	entries.append(entry)
	_commit_custom_music("Add Song", entries)
	return OK


func edit_custom_music(id: StringName, key: String, value: String) -> void:
	var entries: Array[Dictionary] = []
	for entry: Dictionary in custom_music:
		var edited: Dictionary = entry.duplicate()
		if edited.get("id") == id:
			if edited.get(key, "") == value:
				return
			edited.set(key, value)
		entries.append(edited)
	_commit_custom_music("Edit Song", entries)


func remove_custom_music(id: StringName) -> void:
	var entries: Array[Dictionary] = custom_music.filter(
			func(entry: Dictionary) -> bool:
				return entry.get("id") != id
	)
	_commit_custom_music("Remove Song", entries)


func set_level_name(value: String) -> void:
	_commit_info("Rename Level", &"level_name", value.strip_edges())


func set_description(value: String) -> void:
	_commit_info("Edit Level Description", &"description", value)


func set_kickout(value: bool) -> void:
	_commit_toggle("Toggle Shine Kickout", &"kickout", value)


func set_obfuscate_shines(value: bool) -> void:
	_commit_toggle("Toggle Obfuscate Shine Data", &"obfuscate_shines", value)


func get_shines() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for area: LevelArea in areas:
		for object: GameObject in area.get_all_objects():
			if object.id == LevelGoals.OBJECT_IDS.get(LevelGoals.Kind.SHINE):
				entries.append(LevelGoals.make_entry(object.uuid, object.get_values()))
	return LevelGoals.sorted(entries)


func get_test_mission() -> StringName:
	var uuid: StringName = StringName(str(editor_state.get("test_mission", "")))
	return uuid if LevelGoals.find_index(get_shines(), uuid) >= 0 else &""


func set_test_mission(uuid: StringName) -> void:
	editor_state.set("test_mission", String(uuid))
	info_changed.emit()


func add_area() -> void:
	var area: LevelArea = LevelArea.build(AreaData.create("Area %d" % (areas.size() + 1)), GameObject.Context.EDITOR)
	_ensure_player(area)
	(
			editor.history_handler.create("Add Area")
			.do(_insert_area.bind(area, areas.size()))
			.undo(_remove_area.bind(area))
			.keep_on_do(area)
			.commit()
	)


func remove_area(area: LevelArea) -> void:
	if areas.size() <= 1:
		return
	
	(
			editor.history_handler.create("Remove Area")
			.do(_remove_area.bind(area))
			.undo(_insert_area.bind(area, areas.find(area)))
			.keep_on_undo(area)
			.commit()
	)


func move_area(area: LevelArea, direction: int) -> void:
	var at: int = areas.find(area)
	var target: int = at + direction
	if target < 0 or target >= areas.size():
		return
	
	(
			editor.history_handler.create("Move Area")
			.do(_place_area.bind(area, target))
			.undo(_place_area.bind(area, at))
			.commit()
	)


func rename_area(area: LevelArea, area_name: String) -> void:
	if area.area_name == area_name or area_name.is_empty():
		return
	
	(
			editor.history_handler.create("Rename Area", UndoRedo.MERGE_ENDS)
			.do(_set_area_name.bind(area, area_name))
			.undo(_set_area_name.bind(area, area.area_name))
			.commit()
	)


func dismantle() -> void:
	editor.object_handler.selection.clear()
	editor.history_handler.clear()
	var objects: Array[GameObject] = []
	for area: LevelArea in areas:
		if is_instance_valid(area):
			objects.append_array(area.get_all_objects())
	
	await Teardown.free_nodes(objects, get_tree())


func _add_layer_at(index: int) -> void:
	var data: LayerData = LayerData.create(index)
	var bounds: Vector2 = depths.bounds_at(index)
	if bounds.x > LDLayerDepths.SLACK or bounds.y < -LDLayerDepths.SLACK:
		data.is_decoration = true
		data.distance = clampf(0.0, bounds.x, bounds.y)
	var layer: LevelLayer = LevelLayer.new()
	layer.apply_data(data)
	var shifted: Array[LevelLayer] = active_area.get_layers().filter(
			func(each: LevelLayer) -> bool: return each.index >= index
	)
	(
			editor.history_handler.create("Add Layer")
			.do(_shift_layers.bind(active_area, shifted, 1))
			.do(_attach_layer.bind(active_area, layer))
			.undo(_detach_layer.bind(active_area, layer))
			.undo(_shift_layers.bind(active_area, shifted, -1))
			.keep_on_do(layer)
			.commit()
	)


func _set_focus_distance(focus: float) -> void:
	_focus_distance = focus
	if active_area == null:
		return
	
	for layer: LevelLayer in active_area.get_layers():
		layer.focus_distance = focus


func capture_layout(area: LevelArea = active_area) -> Dictionary:
	var membership: Dictionary = {}
	for layer: LevelLayer in area.get_layers():
		membership[layer] = layer.group
	
	return {
		"order": area.get_layers(),
		"membership": membership,
		"groups": area.layer_groups.duplicate(true),
	}


func commit_layout(action_name: String, layout: Dictionary, merge: UndoRedo.MergeMode = UndoRedo.MERGE_DISABLE, moved: Array[LevelLayer] = []) -> void:
	var solved: Dictionary = depths.solve(layout, moved)
	if not solved.get("valid"):
		SFX.play(SFX.LD_DENY)
		return
	
	var action: LDHistoryHandler.Action = (
			editor.history_handler.create(action_name, merge)
			.do(_apply_layout.bind(active_area, layout))
			.undo(_apply_layout.bind(active_area, capture_layout(active_area)))
	)
	var distances: Dictionary = solved.get("distances")
	for layer: LevelLayer in distances:
		action.do(_set_layer_property.bind(layer, &"distance", distances.get(layer)))
		action.undo(_set_layer_property.bind(layer, &"distance", layer.distance))
	action.commit()


func _moved_layout(moved: Array[LevelLayer], target: LevelLayer, in_front: bool, group: StringName) -> Dictionary:
	if moved.has(target) or (moved.has(get_anchor_layer()) and groups.get_data(group).get("is_decoration", false)):
		return {}
	
	var layout: Dictionary = capture_layout(active_area)
	var order: Array[LevelLayer] = layout.get("order")
	var membership: Dictionary = layout.get("membership")
	for layer: LevelLayer in moved:
		order.erase(layer)
	var at: int = order.find(target) + (1 if in_front else 0)
	for i: int in moved.size():
		order.insert(at + i, moved.get(i))
		membership.set(moved.get(i), group)
	return layout


func _apply_layout(area: LevelArea, layout: Dictionary) -> void:
	var order: Array[LevelLayer] = layout["order"]
	var indices: Array[int] = []
	for layer: LevelLayer in order:
		indices.append(layer.index)
	indices.sort()
	
	var membership: Dictionary = layout["membership"]
	for i: int in order.size():
		var layer: LevelLayer = order[i]
		layer.index = indices[i]
		layer.group = membership.get(layer, &"")
	area.layer_groups.assign((layout["groups"] as Array).duplicate(true))
	area.apply_layer_groups()
	area.sort_layers()
	refresh_layer_visuals()
	structure_changed.emit()


func _follow_selection() -> void:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	if focus_enabled or objects.is_empty():
		return
	
	var layer: LevelLayer = active_area.get_layer_of(objects.back())
	if layer and layer != active_layer and not layer is RegionLayer:
		set_active_layer(layer)


func is_region_focused(object: GameObject) -> bool:
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	return armed == null or object.id == armed.id


func _follow_armed(entry: ObjectRegistry.Entry) -> void:
	if entry:
		editor.mode = LDMode.REGION if entry.is_region() else LDMode.OBJECT
	_show_regions()


func _on_mode_changed() -> void:
	editor.object_handler.selection.clear()
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	if armed and armed.is_region() != (editor.mode == LDMode.REGION):
		editor.tool_handler.disarm()
	_show_regions()


func _show_regions() -> void:
	if active_area == null:
		return
	
	active_area.regions.editor_visible = editor.mode == LDMode.REGION
	for region: GameObject in active_area.regions.get_objects():
		region.modulate.a = 1.0 if is_region_focused(region) else UNFOCUSED_REGION_ALPHA


func _apply_background(area: LevelArea, data: Dictionary) -> void:
	area.background = data
	if area == active_area:
		background.apply_data(data)
	background_changed.emit(area)


func _commit_custom_music(action_name: String, entries: Array[Dictionary]) -> void:
	(
			editor.history_handler.create(action_name)
			.do(_set_custom_music.bind(entries))
			.undo(_set_custom_music.bind(custom_music.duplicate()))
			.commit()
	)


func _commit_info(action_name: String, key: StringName, value: String) -> void:
	if str(get(key)) == value:
		return
	
	(
			editor.history_handler.create(action_name, UndoRedo.MERGE_ENDS)
			.do(_set_info.bind(key, value))
			.undo(_set_info.bind(key, get(key)))
			.commit()
	)


func _commit_toggle(action_name: String, key: StringName, value: bool) -> void:
	if get(key) == value:
		return
	
	(
			editor.history_handler.create(action_name)
			.do(_set_info.bind(key, value))
			.undo(_set_info.bind(key, get(key)))
			.commit()
	)


func _set_info(key: StringName, value: Variant) -> void:
	set(key, value)
	info_changed.emit()


func _set_custom_music(entries: Array[Dictionary]) -> void:
	custom_music = entries
	MusicDB.set_custom(entries)
	custom_music_changed.emit()


func _apply_music(area: LevelArea, key: StringName, value: Variant) -> void:
	area.set(key, value)
	music_changed.emit(area)


func _find_player(area: LevelArea) -> GameObject:
	for layer: LevelLayer in area.get_layers():
		for object: GameObject in layer.get_objects():
			if object.unique and object.id == PLAYER_ID:
				return object
	
	return null


func _ensure_player(area: LevelArea) -> void:
	if area.get_all_objects().any(func(object: GameObject) -> bool: return object.id == PLAYER_ID):
		return
	
	var data: ObjectData = ObjectData.create(PLAYER_ID)
	var player: GameObject = ObjectRegistry.spawn(data, GameObject.Context.EDITOR)
	var layer: LevelLayer = area.get_layer(0)
	if player and layer:
		layer.add_object(player)


func _attach_layer(area: LevelArea, layer: LevelLayer) -> void:
	area.insert_layer(layer)
	area.apply_layer_groups()
	if area == active_area:
		set_active_layer(layer)
	structure_changed.emit()


func _detach_layer(area: LevelArea, layer: LevelLayer) -> void:
	var layers: Array[LevelLayer] = area.get_layers()
	var neighbour: LevelLayer = layers[maxi(layers.find(layer) - 1, 0)]
	area.remove_layer(layer)
	if area == active_area and active_layer == layer:
		set_active_layer(neighbour if neighbour != layer else area.get_layers().front())
	refresh_layer_visuals()
	structure_changed.emit()


func _shift_layers(area: LevelArea, layers: Array[LevelLayer], amount: int) -> void:
	for layer: LevelLayer in layers:
		layer.index += amount
	area.sort_layers()


func _place_area(area: LevelArea, at: int) -> void:
	areas.erase(area)
	areas.insert(at, area)
	structure_changed.emit()


func _set_layer_property(layer: LevelLayer, property: StringName, value: Variant) -> void:
	layer.set(property, value)
	if property == &"editor_visible":
		refresh_layer_visuals()
	structure_changed.emit()


func _insert_area(area: LevelArea, at: int) -> void:
	areas.insert(at, area)
	set_active_area(area)
	structure_changed.emit()


func _remove_area(area: LevelArea) -> void:
	var at: int = areas.find(area)
	areas.erase(area)
	if area == active_area:
		set_active_area(areas[clampi(at - 1, 0, areas.size() - 1)])
	structure_changed.emit()


func _set_area_name(area: LevelArea, area_name: String) -> void:
	area.area_name = area_name
	structure_changed.emit()


func _free_detached_areas() -> void:
	for area: LevelArea in areas:
		if is_instance_valid(area) and not area.is_inside_tree():
			area.free()
