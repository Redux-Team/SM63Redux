class_name LDBackgroundPanel
extends LDPanel

const INDENT: int = 14
const DISABLED_ALPHA: float = 0.45
const DROP_EDGE: float = 0.3
const PRESET_TILE: Vector2 = Vector2(156.0, 100.0)
const PRESET_ORDER: Array[StringName] = [&"mushroom_hills", &"snowy_peaks", &"blue_stone_cavern"]

@export var preset_button: BaseButton
@export var row_container: VBoxContainer
@export var add_button: BaseButton
@export var add_group_button: BaseButton
@export var duplicate_button: BaseButton
@export var move_up_button: BaseButton
@export var move_down_button: BaseButton
@export var remove_button: BaseButton
@export var detail_container: VBoxContainer
@export var section_scene: PackedScene
@export var group_icon: Texture2D
@export var group_open_icon: Texture2D

var _data: Dictionary = {}
var _layers: Array[BackgroundLayer] = []
var _selection: PackedInt32Array = PackedInt32Array()
var _open_groups: Array[PackedInt32Array] = []
var _revealed: PackedInt32Array = PackedInt32Array()
var _rows: Array[Button] = []
var _row_paths: Array[PackedInt32Array] = []
var _row_group: ButtonGroup = ButtonGroup.new()
var _bindings: Array[PropertyBinding] = []
var _signature: String = ""
var _field_path: PackedInt32Array = PackedInt32Array()
var _expanded: Dictionary[String, bool] = {}
var _marker: LDDropMarker


static func _drag_source(data: Variant) -> PackedInt32Array:
	if data is Dictionary and (data as Dictionary).has("background_path"):
		return (data as Dictionary)["background_path"]
	
	return PackedInt32Array()


func _setup() -> void:
	super()
	var level: LDLevelHandler = editor.level_handler
	level.background_changed.connect(_refresh.unbind(1))
	level.area_changed.connect(_on_area_changed.unbind(1))
	preset_button.pressed.connect(_choose_preset)
	add_button.pressed.connect(_insert.bind(BackgroundLayer2D))
	add_group_button.pressed.connect(_on_group_pressed)
	duplicate_button.pressed.connect(_duplicate)
	move_up_button.pressed.connect(_move.bind(-1))
	move_down_button.pressed.connect(_move.bind(1))
	remove_button.pressed.connect(_remove)
	_marker = LDDropMarker.new()
	view.add_child(_marker)


func _on_open() -> void:
	_refresh()
	LevelBackground.render_thumbnails(view)


func _on_area_changed() -> void:
	_selection = PackedInt32Array()
	if _signature.is_empty() and editor.level_handler.active_area:
		_data = LevelBackground.resolve(editor.level_handler.active_area.background)
		_layers = LevelBackground.decode_layers(_data)
		_rebuild_fields()
	_refresh()


func _choose_preset() -> void:
	var options: Array[PickerOption] = []
	var ids: Array[StringName] = LevelBackground.get_preset_ids()
	ids.sort_custom(
			func(a: StringName, b: StringName) -> bool:
				return _preset_rank(a) < _preset_rank(b)
	)
	for id: StringName in ids:
		options.append(
				PickerOption.new(
						id, LevelBackground.get_preset_name(id), LevelBackground.get_thumbnail(id)
				).with_cover()
		)
	UIPicker.open(preset_button, "Background Presets", options, null, _apply_preset, PRESET_TILE)


func _preset_rank(id: StringName) -> int:
	var rank: int = PRESET_ORDER.find(id)
	return rank if rank >= 0 else PRESET_ORDER.size()


func _refresh() -> void:
	if not is_open() or editor.level_handler.active_area == null:
		return
	
	_data = LevelBackground.resolve(editor.level_handler.active_area.background)
	_layers = LevelBackground.decode_layers(_data)
	if not _selection.is_empty() and LDBackgroundTree.layer_at(_layers, _selection) == null:
		_selection = PackedInt32Array()
	
	_reveal()
	_rebuild_rows()
	_rebuild_fields()
	var siblings: Array[BackgroundLayer] = LDBackgroundTree.siblings(_layers, _selection)
	var index: int = _selection[_selection.size() - 1] if not _selection.is_empty() else -1
	LDUi.set_disabled(move_up_button, index <= 0)
	LDUi.set_disabled(move_down_button, index < 0 or index >= siblings.size() - 1)
	LDUi.set_disabled(remove_button, index < 0)
	LDUi.set_disabled(duplicate_button, index < 0)
	var selected: BackgroundLayer = LDBackgroundTree.layer_at(_layers, _selection)
	Tooltip.set_text(
			add_group_button,
			("Ungroup" if selected is BackgroundLayerGroup else "Group Layer" if selected else "Add Group"),
	)


func _rebuild_rows() -> void:
	var specs: Array[Dictionary] = [
		{
			"path": PackedInt32Array(),
			"text": "Backdrop",
			"icon": ResourceCodec.decode(_data.get("texture")) as Texture2D,
			"enabled": true,
		},
	]
	_add_rows(_layers, PackedInt32Array(), specs)
	var paths: Array[PackedInt32Array] = []
	for spec: Dictionary in specs:
		paths.append(spec.get("path"))
	if paths != _row_paths:
		for row: Button in _rows:
			row.button_group = null
		_rows.clear()
		LDUi.clear(row_container)
		_row_paths = paths
		for path: PackedInt32Array in paths:
			_add_row(path, maxi(path.size() - 1, 0))
	
	for i: int in specs.size():
		var spec: Dictionary = specs.get(i)
		var row: Button = _rows.get(i)
		row.text = spec.get("text")
		row.icon = spec.get("icon")
		row.modulate.a = 1.0 if spec.get("enabled") else DISABLED_ALPHA
		row.set_pressed_no_signal(spec.get("path") == _selection)


func _add_rows(layers: Array[BackgroundLayer], prefix: PackedInt32Array, specs: Array[Dictionary]) -> void:
	for i: int in layers.size():
		var layer: BackgroundLayer = layers.get(i)
		var path: PackedInt32Array = prefix.duplicate()
		path.append(i)
		var expanded: bool = _open_groups.has(path)
		specs.append({
			"path": path,
			"text": LDBackgroundTree.label_of(layer),
			"icon": (
					(group_open_icon if expanded else group_icon)
					if layer is BackgroundLayerGroup
					else layer.get(&"texture") as Texture2D
			),
			"enabled": layer.enabled,
		})
		if layer is BackgroundLayerGroup and expanded:
			_add_rows((layer as BackgroundLayerGroup).layers, path, specs)


func _add_row(path: PackedInt32Array, depth: int) -> void:
	var row: Button = LDUi.list_row(path == _selection, _select.bind(path), _row_group)
	row.expand_icon = true
	row.add_theme_constant_override(&"icon_max_width", 22)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = true
	row.set_drag_forwarding(_get_drag_data.bind(row, path), _can_drop_data.bind(row, path), _drop_data.bind(row, path))
	var indent: MarginContainer = MarginContainer.new()
	indent.add_theme_constant_override(&"margin_left", INDENT * depth)
	indent.add_child(row)
	row_container.add_child(indent)
	_rows.append(row)


func _select(path: PackedInt32Array) -> void:
	_selection = path
	if LDBackgroundTree.layer_at(_layers, path) is BackgroundLayerGroup:
		if _open_groups.has(path):
			_open_groups.erase(path)
		else:
			_open_groups.append(path)
	_revealed = path
	_refresh()


func _reveal() -> void:
	if _selection == _revealed:
		return
	
	_revealed = _selection
	for depth: int in range(1, _selection.size()):
		var ancestor: PackedInt32Array = _selection.slice(0, depth)
		if not _open_groups.has(ancestor):
			_open_groups.append(ancestor)


func _rebuild_fields() -> void:
	var layer: BackgroundLayer = LDBackgroundTree.layer_at(_layers, _selection)
	var fields: Array[Dictionary] = _backdrop_fields() if _selection.is_empty() else _layer_fields(layer)
	var signature: String = "%s|%s" % [
		(layer.get_script() as Script).resource_path if layer else "",
		",".join(fields.map(func(field: Dictionary) -> String: return field["name"])),
	]
	if signature != _signature or _selection != _field_path:
		_release_field_focus()
	_field_path = _selection
	if signature == _signature:
		for binding: PropertyBinding in _bindings:
			binding.refresh()
		return
	
	_signature = signature
	_bindings.clear()
	LDUi.clear(detail_container)
	
	var sections: Dictionary[String, LDFoldSection] = {}
	for section_title: String in LDBackgroundSchema.SECTION_ORDER:
		for field: Dictionary in fields:
			if field["section"] != section_title:
				continue
			
			var binding: PropertyBinding = PropertyBinding.new(
					field["getter"], field["setter"], field["label"], field["info"]
			)
			var widget: PropertyWidget = PropertyWidget.create(binding)
			if widget == null:
				continue
			
			if not sections.has(section_title):
				sections[section_title] = _add_section(section_title)
			_compact(widget)
			sections[section_title].content.add_child(widget)
			_bindings.append(binding)


func _release_field_focus() -> void:
	if not detail_container.is_inside_tree():
		return
	
	var focus: Control = detail_container.get_viewport().gui_get_focus_owner()
	if focus and detail_container.is_ancestor_of(focus):
		focus.release_focus()


func _add_section(section_title: String) -> LDFoldSection:
	var section: LDFoldSection = section_scene.instantiate() as LDFoldSection
	detail_container.add_child(section)
	section.setup(section_title, _expanded.get(section_title, not LDBackgroundSchema.COLLAPSED.has(section_title)))
	section.toggled.connect(func(expanded: bool) -> void: _expanded[section_title] = expanded)
	return section


func _compact(widget: PropertyWidget) -> void:
	for option: Node in widget.find_children("*", "OptionButton", true, false):
		(option as OptionButton).fit_to_longest_item = false
		(option as OptionButton).clip_text = true
	LDForm.compact(widget)


func _backdrop_fields() -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	var texture: Texture2D = ResourceCodec.decode(_data.get("texture")) as Texture2D
	if texture == null or texture is GradientTexture2D:
		fields.append(_backdrop_color_field("top_color", "Top Color", 1))
		fields.append(_backdrop_color_field("bottom_color", "Bottom Color", 0))
	else:
		fields.append(_backdrop_field("texture", "Texture", LDBackgroundSchema.texture_info(), "Sky"))
	
	var autoscroll: Dictionary = LDBackgroundSchema.ranged({ "type": TYPE_VECTOR2 }, &"autoscroll")
	fields.append(_backdrop_field("autoscroll", "Autoscroll", autoscroll, "Motion"))
	fields.append(_backdrop_field("follow_camera", "Follow Camera", { "type": TYPE_BOOL }, "Motion"))
	return fields


func _backdrop_field(key: String, label: String, info: Dictionary, section: String) -> Dictionary:
	return {
		"name": key,
		"section": section,
		"label": label,
		"info": info,
		"getter": func() -> Variant: return ResourceCodec.decode(_data.get(key)),
		"setter": func(value: Variant) -> void:
			_edit(
				"Edit %s" % label,
				func(data: Dictionary, _layers_copy: Array[BackgroundLayer]) -> void:
					data[key] = ResourceCodec.encode(value)
			),
	}


func _backdrop_color_field(key: String, label: String, stop: int) -> Dictionary:
	return {
		"name": key,
		"section": "Sky",
		"label": label,
		"info": { "type": TYPE_COLOR },
		"getter": func() -> Variant: return LDBackgroundSchema.gradient_colors(_data)[stop],
		"setter": func(value: Variant) -> void:
			_edit(
				"Edit %s" % label,
				func(data: Dictionary, _layers_copy: Array[BackgroundLayer]) -> void:
					var colors: PackedColorArray = LDBackgroundSchema.gradient_colors(data)
					colors[stop] = value
					data["texture"] = ResourceCodec.encode(LDBackgroundSchema.gradient_texture(colors))
			),
	}


func _layer_fields(layer: BackgroundLayer) -> Array[Dictionary]:
	var fields: Array[Dictionary] = LDBackgroundSchema.layer_fields(layer)
	for field: Dictionary in fields:
		var key: StringName = field.get("name")
		field.set("getter", _get_layer_value.bind(key))
		field.set("setter", _set_layer_value.bind(key, field.get("label")))
	
	return fields


func _get_layer_value(key: StringName) -> Variant:
	var target: BackgroundLayer = LDBackgroundTree.layer_at(_layers, _field_path)
	return target.get(key) if target else null


func _set_layer_value(value: Variant, key: StringName, label: String) -> void:
	var path: PackedInt32Array = _field_path
	_edit(
			"Edit %s" % label,
			func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
				var target: BackgroundLayer = LDBackgroundTree.layer_at(layers, path)
				var current: Variant = target.get(key)
				target.set(
					key, (value if typeof(current) in [TYPE_NIL, TYPE_OBJECT] else type_convert(value, typeof(current)))
				),
			UndoRedo.MERGE_ENDS,
	)


func _get_drag_data(_at: Vector2, row: Button, path: PackedInt32Array) -> Variant:
	if path.is_empty():
		return null
	
	row.set_drag_preview(LDUi.drag_preview(row))
	return { "background_path": path }


func _can_drop_data(at: Vector2, data: Variant, row: Button, path: PackedInt32Array) -> bool:
	var source: PackedInt32Array = _drag_source(data)
	if source.is_empty() or LDBackgroundTree.contains(source, path):
		_marker.visible = false
		return false
	
	var placement: int = _placement(at, row, path)
	if placement == 0:
		_marker.show_box(row.get_global_rect())
	else:
		_marker.show_line(row.get_global_rect(), placement > 0)
	return true


func _drop_data(at: Vector2, data: Variant, row: Button, path: PackedInt32Array) -> void:
	_marker.visible = false
	var source: PackedInt32Array = _drag_source(data)
	var placement: int = _placement(at, row, path)
	if path.is_empty():
		_move_to(source, PackedInt32Array(), 0)
	elif placement == 0:
		_move_to(source, path, -1)
	else:
		var index: int = path[path.size() - 1]
		_move_to(source, path.slice(0, path.size() - 1), index + 1 if placement > 0 else index)


func _placement(at: Vector2, row: Button, path: PackedInt32Array) -> int:
	var ratio: float = at.y / maxf(row.size.y, 1.0)
	if path.is_empty():
		return 1
	
	var target: BackgroundLayer = LDBackgroundTree.layer_at(_layers, path)
	if target is BackgroundLayerGroup and ratio > DROP_EDGE and ratio < 1.0 - DROP_EDGE:
		return 0
	
	return -1 if ratio < 0.5 else 1


func _move_to(source: PackedInt32Array, parent_path: PackedInt32Array, index: int) -> void:
	_edit(
			"Move Background Layer",
			func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
				var parent: BackgroundLayerGroup = (
					LDBackgroundTree.layer_at(layers, parent_path) as BackgroundLayerGroup
					if not parent_path.is_empty()
					else null
				)
				var target: Array[BackgroundLayer] = (parent.layers if parent else layers)
				var siblings: Array[BackgroundLayer] = LDBackgroundTree.siblings(layers, source)
				var source_index: int = source[source.size() - 1]
				var layer: BackgroundLayer = siblings[source_index]
				siblings.remove_at(source_index)
				var at: int = target.size() if index < 0 else index
				if is_same(siblings, target) and source_index < at:
					at -= 1
				target.insert(clampi(at, 0, target.size()), layer)
				_selection = LDBackgroundTree.path_of(layers, layer)
	)


func _on_group_pressed() -> void:
	var selected: BackgroundLayer = LDBackgroundTree.layer_at(_layers, _selection)
	if selected == null:
		_insert(BackgroundLayerGroup)
		return
	
	var source: PackedInt32Array = _selection
	var index: int = source[source.size() - 1]
	if selected is BackgroundLayerGroup:
		_edit(
				"Ungroup Background Layers",
				func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
					var siblings: Array[BackgroundLayer] = LDBackgroundTree.siblings(layers, source)
					var group: BackgroundLayerGroup = siblings[index]
					siblings.remove_at(index)
					for i: int in group.layers.size():
						siblings.insert(index + i, group.layers[i])
					_selection = source
		)
		return
	
	_edit(
			"Group Background Layer",
			func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
				var siblings: Array[BackgroundLayer] = LDBackgroundTree.siblings(layers, source)
				var group: BackgroundLayerGroup = BackgroundLayerGroup.new()
				group.layer_name = "Group"
				group.layers.append(siblings[index])
				siblings[index] = group
				_selection = source
	)


func _insert(type: Script) -> void:
	var parent_path: PackedInt32Array = _selection
	var target: BackgroundLayer = LDBackgroundTree.layer_at(_layers, _selection)
	var path: PackedInt32Array = _selection.duplicate()
	if target is BackgroundLayerGroup:
		path.append((target as BackgroundLayerGroup).layers.size())
	elif _selection.is_empty():
		path = PackedInt32Array([_layers.size()])
	else:
		parent_path = _selection.slice(0, _selection.size() - 1)
		path[path.size() - 1] = path[path.size() - 1] + 1
	
	var layer: BackgroundLayer = type.new() as BackgroundLayer
	layer.layer_name = "Group" if layer is BackgroundLayerGroup else "Layer"
	_selection = path
	_edit(
			"Add Background Layer",
			func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
				var siblings: Array[BackgroundLayer] = layers
				var parent: BackgroundLayer = LDBackgroundTree.layer_at(layers, parent_path)
				if parent is BackgroundLayerGroup:
					siblings = (parent as BackgroundLayerGroup).layers
				siblings.insert(path[path.size() - 1], layer)
	)


func _duplicate() -> void:
	if _selection.is_empty():
		return
	
	var source: PackedInt32Array = _selection
	var index: int = source[source.size() - 1]
	_selection = source.duplicate()
	_selection[source.size() - 1] = index + 1
	_edit(
			"Duplicate Background Layer",
			func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
				var siblings: Array[BackgroundLayer] = LDBackgroundTree.siblings(layers, source)
				siblings.insert(
					index + 1, ResourceCodec.decode(ResourceCodec.encode(siblings[index])) as BackgroundLayer
				)
	)


func _move(direction: int) -> void:
	if _selection.is_empty():
		return
	
	var source: PackedInt32Array = _selection
	var index: int = source[source.size() - 1]
	_selection = source.duplicate()
	_selection[source.size() - 1] = index + direction
	_edit(
			"Move Background Layer",
			func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
				var siblings: Array[BackgroundLayer] = LDBackgroundTree.siblings(layers, source)
				var layer: BackgroundLayer = siblings[index]
				siblings.remove_at(index)
				siblings.insert(index + direction, layer)
	)


func _remove() -> void:
	if _selection.is_empty():
		return
	
	var source: PackedInt32Array = _selection
	var index: int = source[source.size() - 1]
	_selection = source.slice(0, source.size() - 1)
	if index > 0:
		_selection.append(index - 1)
	
	_edit(
			"Remove Background Layer",
			func(_data_copy: Dictionary, layers: Array[BackgroundLayer]) -> void:
				LDBackgroundTree.siblings(layers, source).remove_at(index)
	)


func _apply_preset(id: StringName) -> void:
	_release_field_focus()
	var level: LDLevelHandler = editor.level_handler
	_selection = PackedInt32Array()
	level.set_background(level.active_area, LevelBackground.load_preset(id), "Apply Background Preset")


func _edit(action_name: String, mutate: Callable, merge: UndoRedo.MergeMode = UndoRedo.MERGE_DISABLE) -> void:
	_release_field_focus()
	var level: LDLevelHandler = editor.level_handler
	var data: Dictionary = LevelBackground.resolve(level.active_area.background).duplicate(true)
	var layers: Array[BackgroundLayer] = LevelBackground.decode_layers(data)
	mutate.call(data, layers)
	data["layers"] = ResourceCodec.encode(layers)
	level.set_background(level.active_area, data, action_name, merge)
