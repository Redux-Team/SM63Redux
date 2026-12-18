class_name UIPicker
extends CanvasLayer

signal closed

const SCENE: String = "res://util/ui/picker/ui_picker.tscn"
const TEXTURE_EXTENSIONS: PackedStringArray = ["png", "svg", "webp", "jpg"]
const DEFAULT_TILE: Vector2 = Vector2(72.0, 72.0)
const SEARCH_THRESHOLD: int = 9
const MAX_COLUMNS: int = 6
const MAX_ROWS: float = 3.6
const SCREEN_SHARE: Vector2 = Vector2(0.8, 0.7)
const OPEN_DURATION: float = 0.18
const CLOSE_DURATION: float = 0.1
const START_SCALE: float = 0.9
const TILE_PADDING: float = 5.0
const TILE_GAP: int = 6
const HEADER_HEIGHT: float = 18.0
const SCROLL_INSET: float = 8.0
const SWATCH_SIZE: Vector2 = Vector2(18.0, 18.0)
const SWATCH_RADIUS: int = 5
const MAX_RECENT: int = 10
const TILE_CLASSES: PackedStringArray = ["EditorButton", "Tile"]
const ACTIVE_CLASS: String = "Active"
const LABEL_CLASS: String = "PickerTileLabel"
const THUMB_CLASS: String = "PickerThumb"
const HEADER_CLASS: String = "SectionHeader"
const DEFAULT_SWATCHES: PackedColorArray = [
	Color.WHITE,
	Color("#3c4454"),
	Color.BLACK,
	Color("#e85a5a"),
	Color("#ff9f43"),
	Color("#ffd43b"),
	Color("#51cf66"),
	Color("#3da4ff"),
	Color("#b07ae0"),
	Color("#ff7ab6"),
]

static var _recent_colors: PackedColorArray = PackedColorArray()
static var _texture_cache: Dictionary[String, Array] = {}

@export var root: Control
@export var backdrop: ColorRect
@export var frame: PanelContainer
@export var title_label: Label
@export var close_button: BaseButton
@export var search: LineEdit
@export var scroll: ScrollContainer
@export var sections: VBoxContainer
@export var empty_label: Label
@export var color_pane: Control
@export var color_picker: ColorPicker
@export var opacity_row: Control
@export var opacity_slider: UISlider
@export var opacity_label: Label
@export var swatches: GridContainer

var _tiles: Dictionary[Button, PickerOption] = {}
var _groups: Dictionary[Control, Array] = {}
var _current: Variant
var _on_pick: Callable
var _on_color: Callable
var _tile_size: Vector2 = DEFAULT_TILE
var _ui_scale: float = 1.0
var _tween: Tween
var _closing: bool = false
var _syncing: bool = false


static func open(source: Control, title: String, options: Array[PickerOption], current: Variant, on_pick: Callable, tile_size: Vector2 = DEFAULT_TILE) -> UIPicker:
	var picker: UIPicker = _spawn(source, title)
	picker._open_grid(options, current, on_pick, tile_size)
	return picker


static func open_color(source: Control, title: String, color: Color, on_change: Callable, edit_alpha: bool = true) -> UIPicker:
	var picker: UIPicker = _spawn(source, title)
	picker._open_color(color, on_change, edit_alpha)
	return picker


static func open_custom(source: Control, title: String, content: Control) -> UIPicker:
	var picker: UIPicker = _spawn(source, title)
	picker._open_custom(content)
	return picker


static func texture_options(directory: String, include_none: bool = true) -> Array[PickerOption]:
	var options: Array[PickerOption] = []
	if include_none:
		options.append(PickerOption.new(null, "None"))
	
	if not _texture_cache.has(directory):
		var found: Array[PickerOption] = []
		var folders: Dictionary[String, PackedStringArray] = {}
		for path: String in _collect_textures(directory):
			var folder: String = path.trim_prefix(directory).trim_prefix("/").get_base_dir()
			if not folders.has(folder):
				folders[folder] = PackedStringArray()
			folders[folder].append(path)
		for folder: String in folders:
			found.append_array(_folder_options(folder, folders[folder]))
		_texture_cache[directory] = found
	
	options.append_array(_texture_cache[directory])
	return options


static func _folder_options(folder: String, paths: PackedStringArray) -> Array[PickerOption]:
	var group: String = folder.trim_suffix("_0").capitalize()
	var names: PackedStringArray = PackedStringArray()
	for path: String in paths:
		names.append(path.get_file().get_basename())
	
	var shared: int = _shared_prefix(names) if names.size() > 1 else 0
	var options: Array[PickerOption] = []
	for i: int in paths.size():
		var texture: Texture2D = load(paths[i]) as Texture2D
		var short: String = names[i].substr(shared).capitalize()
		var label: String = "Layer %d" % (i + 1) if short.is_valid_int() else short
		options.append(PickerOption.new(texture, label, texture).in_group(group).with_tooltip(names[i].capitalize()))
	return options


static func _shared_prefix(names: PackedStringArray) -> int:
	var length: int = 0
	while length < names[0].length():
		var character: String = names[0][length]
		for candidate: String in names:
			if length >= candidate.length() or candidate[length] != character:
				return length
		length += 1
	return length


static func _collect_textures(directory: String) -> PackedStringArray:
	var paths: PackedStringArray = []
	for file: String in ResourceLoader.list_directory(directory):
		if file.ends_with("/"):
			paths.append_array(_collect_textures(directory.path_join(file)))
		elif TEXTURE_EXTENSIONS.has(file.get_extension()):
			paths.append(directory.path_join(file))
	
	return paths


static func _spawn(source: Control, title: String) -> UIPicker:
	var picker: UIPicker = (load(SCENE) as PackedScene).instantiate() as UIPicker
	var canvas_scale: Vector2 = source.get_global_transform_with_canvas().get_scale()
	picker._ui_scale = clampf(absf(canvas_scale.y), 0.5, 3.0)
	source.get_tree().root.add_child(picker)
	picker.title_label.text = title
	return picker


func _ready() -> void:
	close_button.pressed.connect(close)
	backdrop.gui_input.connect(_on_backdrop_input)
	search.text_changed.connect(_filter)
	root.resized.connect(_layout)
	color_picker.color_changed.connect(_on_color_changed)
	opacity_slider.value_changed.connect(_on_opacity_changed)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()


func close() -> void:
	if _closing:
		return
	
	_closing = true
	SFX.play(SFX.LD_CLOSE)
	if not _on_color.is_null():
		_remember(color_picker.color)
	
	_animate(_ui_scale * START_SCALE, 0.0, CLOSE_DURATION).finished.connect(_finish)


func _open_grid(options: Array[PickerOption], current: Variant, on_pick: Callable, tile_size: Vector2) -> void:
	_current = current
	_on_pick = on_pick
	_tile_size = tile_size
	search.visible = options.size() >= SEARCH_THRESHOLD
	var focus: Button = null
	var flows: Dictionary[String, HFlowContainer] = {}
	for option: PickerOption in options:
		if not flows.has(option.group):
			flows[option.group] = _add_section(option.group)
		var tile: Button = _make_tile(option)
		flows[option.group].add_child(tile)
		_tiles[tile] = option
		_groups[flows[option.group].get_parent() as Control].append(tile)
		if _is_current(option):
			focus = tile
	
	_present()
	if search.visible:
		search.grab_focus.call_deferred()
	elif focus:
		focus.grab_focus.call_deferred()
	if focus:
		scroll.ensure_control_visible.call_deferred(focus)


func _open_color(color: Color, on_change: Callable, edit_alpha: bool) -> void:
	search.visible = false
	scroll.visible = false
	color_pane.visible = true
	color_picker.edit_alpha = edit_alpha
	color_picker.color = color
	opacity_row.visible = edit_alpha
	_sync_opacity(color)
	_build_swatches()
	_style_color_picker(color_picker)
	_on_color = on_change
	_present()


func _open_custom(content: Control) -> void:
	search.visible = false
	scroll.visible = false
	empty_label.visible = false
	color_pane.add_sibling(content)
	_present()


func _present() -> void:
	SFX.play(SFX.LD_OPEN)
	_layout()
	frame.modulate = Color.TRANSPARENT
	backdrop.modulate = Color.TRANSPARENT
	frame.scale = Vector2.ONE * _ui_scale * START_SCALE
	_animate(_ui_scale, 1.0, OPEN_DURATION)


func _layout() -> void:
	if scroll.visible:
		var screen: Vector2 = root.size * SCREEN_SHARE / _ui_scale
		var step: Vector2 = _tile_size + Vector2.ONE * TILE_GAP
		var columns: int = clampi(floori(screen.x / step.x), 1, MAX_COLUMNS)
		columns = mini(columns, maxi(_widest_section(), 1))
		var rows: float = 0.0
		for section: Control in _groups:
			if section.visible:
				rows += ceilf(_visible_in(section) / float(columns))
		var headers: float = HEADER_HEIGHT * _visible_headers()
		var height: float = minf(maxf(rows, 1.0), MAX_ROWS) * step.y - TILE_GAP + headers
		scroll.custom_minimum_size = Vector2(
				columns * step.x - TILE_GAP + SCROLL_INSET, minf(height + SCROLL_INSET, screen.y)
		)
	
	frame.reset_size()
	frame.pivot_offset = frame.size / 2.0
	frame.position = ((root.size - frame.size) / 2.0).round()


func _animate(target_scale: float, target_alpha: float, duration: float) -> Tween:
	if _tween and _tween.is_valid():
		_tween.kill()
	
	var animated: bool = Settings.ui.animations.current_value
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(frame, ^"scale", Vector2.ONE * target_scale, duration if animated else 0.0)
	_tween.tween_property(
			frame, ^"modulate", Color(Color.WHITE, target_alpha), duration if animated else 0.0
	).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(
			backdrop, ^"modulate", Color(Color.WHITE, target_alpha), duration if animated else 0.0
	).set_trans(Tween.TRANS_CUBIC)
	return _tween


func _add_section(group: String) -> HFlowContainer:
	var section: VBoxContainer = VBoxContainer.new()
	section.add_theme_constant_override(&"separation", 4)
	if not group.is_empty():
		var header: Label = Label.new()
		header.text = group
		GDSS.set_classes(header, PackedStringArray([HEADER_CLASS]))
		section.add_child(header)
	
	var flow: HFlowContainer = HFlowContainer.new()
	flow.add_theme_constant_override(&"h_separation", TILE_GAP)
	flow.add_theme_constant_override(&"v_separation", TILE_GAP)
	section.add_child(flow)
	sections.add_child(section)
	_groups[section] = []
	return flow


func _make_tile(option: PickerOption) -> Button:
	var tile: Button = Button.new()
	tile.custom_minimum_size = _tile_size
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Tooltip.set_text(tile, option.tooltip if not option.tooltip.is_empty() else option.label)
	tile.set_meta(Tooltip.FOCUS_META, false)
	var classes: PackedStringArray = TILE_CLASSES.duplicate()
	if _is_current(option):
		classes.append(ACTIVE_CLASS)
	GDSS.set_classes(tile, classes)
	tile.pressed.connect(_pick.bind(option))
	
	var body: VBoxContainer = VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE)
	body.offset_left = TILE_PADDING
	body.offset_top = TILE_PADDING
	body.offset_right = -TILE_PADDING
	body.offset_bottom = -TILE_PADDING
	body.add_theme_constant_override(&"separation", 5 if option.cover else 3)
	body.add_child(_make_preview(option))
	
	var caption: Label = Label.new()
	caption.text = option.label
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GDSS.set_classes(caption, PackedStringArray([LABEL_CLASS]))
	body.add_child(caption)
	tile.add_child(body)
	return tile


func _make_preview(option: PickerOption) -> Control:
	var image: TextureRect = TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.clip_contents = true
	if option.cover and not option.is_empty():
		var thumb: Panel = Panel.new()
		thumb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		GDSS.set_classes(thumb, PackedStringArray([THUMB_CLASS]))
		image.texture = option.texture
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		thumb.add_child(image)
		return thumb
	
	if option.is_empty():
		image.texture = close_button.icon
		image.modulate = Color(Color.WHITE, 0.3)
		image.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	else:
		image.texture = option.texture
		image.stretch_mode = TextureRect.STRETCH_TILE if option.tiled else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return image


func _build_swatches() -> void:
	var colors: PackedColorArray = _recent_colors.duplicate()
	for color: Color in DEFAULT_SWATCHES:
		if not colors.has(color):
			colors.append(color)
	
	for color: Color in colors:
		var swatch: Button = Button.new()
		swatch.custom_minimum_size = SWATCH_SIZE
		swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		Tooltip.set_text(swatch, "#" + color.to_html(color.a < 1.0))
		GDSS.disable_gdss(swatch)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			swatch.add_theme_stylebox_override(state, _swatch_box(color, state == &"hover"))
		swatch.pressed.connect(_apply_swatch.bind(color))
		swatches.add_child(swatch)


func _swatch_box(color: Color, hovered: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(SWATCH_RADIUS)
	box.set_border_width_all(2)
	box.border_color = Color.WHITE if hovered else Color(Color.WHITE, 0.15)
	return box


func _style_color_picker(node: Node) -> void:
	for child: Node in node.get_children(true):
		if child is LineEdit:
			GDSS.set_classes(child, PackedStringArray(["InputField"]))
			GDSS.enable_gdss(child)
		elif child is Button:
			(child as Button).visible = false
		_style_color_picker(child)


func _apply_swatch(color: Color) -> void:
	SFX.play(SFX.LD_SELECT)
	var picked: Color = color
	if not color_picker.edit_alpha:
		picked.a = 1.0
	color_picker.color = picked
	_on_color_changed(picked)


func _sync_opacity(color: Color) -> void:
	_syncing = true
	opacity_slider.value = color.a
	_syncing = false
	opacity_label.text = "%d%%" % roundi(color.a * 100.0)


func _remember(color: Color) -> void:
	var index: int = _recent_colors.find(color)
	if index >= 0:
		_recent_colors.remove_at(index)
	
	_recent_colors.insert(0, color)
	if _recent_colors.size() > MAX_RECENT:
		_recent_colors.resize(MAX_RECENT)


func _visible_tiles() -> int:
	var count: int = 0
	for section: Control in _groups:
		count += _visible_in(section)
	return count


func _visible_in(section: Control) -> int:
	var count: int = 0
	for tile: Button in _groups[section]:
		if tile.visible:
			count += 1
	return count


func _widest_section() -> int:
	var widest: int = 0
	for section: Control in _groups:
		widest = maxi(widest, _visible_in(section))
	return widest


func _visible_headers() -> int:
	var count: int = 0
	for section: Control in _groups:
		if section.visible and section.get_child_count() > 1:
			count += 1
	return count


func _is_current(option: PickerOption) -> bool:
	return typeof(option.value) == typeof(_current) and option.value == _current


func _filter(query: String) -> void:
	var needle: String = query.strip_edges()
	var tiles: Array[Button] = _tiles.keys()
	var texts: PackedStringArray = []
	for tile: Button in tiles:
		texts.append(_tiles.get(tile).search_text())
	var found: Dictionary[int, bool] = {}
	if not needle.is_empty():
		for result: FuzzySearchMatch in Fuzzy.rank(needle, texts):
			found.set(result.original_index, true)
	
	for i: int in tiles.size():
		tiles.get(i).visible = needle.is_empty() or found.has(i)
	for section: Control in _groups:
		section.visible = _visible_in(section) > 0
	
	empty_label.visible = _visible_tiles() == 0
	scroll.visible = not empty_label.visible
	_layout()


func _pick(option: PickerOption) -> void:
	if _closing:
		return
	
	SFX.play(SFX.LD_CONFIRM)
	if not _on_pick.is_null():
		_on_pick.call(option.value)
	close()


func _finish() -> void:
	closed.emit()
	queue_free()


func _on_color_changed(color: Color) -> void:
	_sync_opacity(color)
	if not _on_color.is_null() and not _closing:
		_on_color.call(color)


func _on_opacity_changed(alpha: float) -> void:
	if _syncing:
		return
	
	var color: Color = color_picker.color
	color.a = alpha
	color_picker.color = color
	_on_color_changed(color)


func _on_backdrop_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		close()
