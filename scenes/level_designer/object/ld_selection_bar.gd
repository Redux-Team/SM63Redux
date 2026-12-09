class_name LDSelectionBar
extends LDComponent

const GAP: float = 18.0
const MARGIN: float = 8.0
const FADE_DURATION: float = 0.12
const TERRAIN_DIR: String = "res://game/objects/terrain/"
const KIND_TILE: Vector2 = Vector2(84.0, 84.0)

@export var bar: Control
@export var avoid: Array[Control]
@export var move_button: BaseButton
@export var picker: LDLayerPicker
@export_group("Tools")
@export var properties_button: Control
@export var rotate_button: Control
@export var scale_button: Control
@export var topline_button: Control
@export var dialog_button: Control
@export var style_button: BaseButton
@export var tool_separator: Control

var _shown: bool = false
var _tween: Tween


func _process(_delta: float) -> void:
	if _shown:
		bar.reset_size()
		_place()


func _setup() -> void:
	bar.visible = false
	bar.modulate = Color.TRANSPARENT
	editor.object_handler.selection.changed.connect(_refresh)
	LD.bind_button(move_button, _pick_layer)
	LD.bind_button(style_button, _pick_kind)
	_refresh()


func _refresh() -> void:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	LD.set_disabled(move_button, objects.is_empty())
	_show_tools(objects)
	_set_shown(_has_tools())


func _show_tools(objects: Array[GameObject]) -> void:
	properties_button.visible = not LDInspector.get_shared_properties(objects).is_empty()
	rotate_button.visible = objects.any(
			func(object: GameObject) -> bool:
				return not LDRotateTool.get_ring_keys(object).is_empty()
	)
	scale_button.visible = objects.any(
			func(object: GameObject) -> bool:
				return object.has_flag(GameObject.Flag.SCALABLE)
	)
	topline_button.visible = LDToplineTool.is_available(objects)
	dialog_button.visible = objects.size() == 1 and LDDialogEditor.is_talkable(objects.front())
	style_button.visible = not objects.is_empty() and objects.all(_is_terrain)
	var editors: bool = properties_button.visible or dialog_button.visible or style_button.visible
	var tools: bool = rotate_button.visible or scale_button.visible or topline_button.visible
	tool_separator.visible = editors and tools
	var tool: LDTool = editor.tool_handler.active_tool
	if tool and tool.button and bar.is_ancestor_of(tool.button) and not tool.button.visible:
		editor.tool_handler.set_tool(editor.tool_handler.default_tool)


func _set_shown(shown: bool) -> void:
	if shown == _shown:
		return
	
	_shown = shown
	if _tween and _tween.is_valid():
		_tween.kill()
	
	if shown:
		bar.visible = true
		bar.reset_size()
		_place()
	
	var duration: float = FADE_DURATION if Settings.ui.animations.current_value else 0.0
	_tween = create_tween()
	_tween.tween_property(bar, ^"modulate", Color.WHITE if shown else Color.TRANSPARENT, duration)
	if not shown:
		_tween.tween_callback(bar.hide)


func _place() -> void:
	var hud: Control = bar.get_parent() as Control
	var screen: Rect2 = (
			editor.world.get_canvas_transform()
			* editor.object_handler.selection.get_global_bounds()
	)
	var to_hud: Transform2D = hud.get_global_transform().affine_inverse()
	var view: Rect2 = Rect2(Vector2.ZERO, hud.size)
	var rect: Rect2 = (to_hud * screen).intersection(view)
	if not rect.has_area():
		rect = to_hud * screen
	var limit: Vector2 = hud.size - bar.size - Vector2.ONE * MARGIN
	var window: LDWindow = editor.interface_handler.window
	if window.is_sheet():
		var sheet: Rect2 = to_hud * window.frame.get_global_rect()
		if window.is_bottom_sheet():
			limit.y = minf(limit.y, sheet.position.y - bar.size.y - MARGIN)
		else:
			limit.x = minf(limit.x, sheet.position.x - bar.size.x - MARGIN)
	
	var above: float = rect.position.y - GAP - bar.size.y
	var below: float = rect.end.y + GAP
	var y: float = rect.position.y + GAP
	if above >= MARGIN:
		y = above
	elif below <= limit.y:
		y = below
	var spot: Vector2 = Vector2(
			clampf(rect.get_center().x - bar.size.x / 2.0, MARGIN, limit.x),
			clampf(y, MARGIN, limit.y),
	)
	for control: Control in avoid:
		var blocked: Rect2 = to_hud * control.get_global_rect()
		if not control.is_visible_in_tree() or not blocked.intersects(Rect2(spot, bar.size)):
			continue
		
		if blocked.size.y > blocked.size.x:
			spot.x = (
					blocked.end.x + MARGIN
					if blocked.get_center().x < hud.size.x / 2.0
					else blocked.position.x - bar.size.x - MARGIN
			)
		else:
			spot.y = (
					blocked.end.y + MARGIN
					if blocked.get_center().y < hud.size.y / 2.0
					else blocked.position.y - bar.size.y - MARGIN
			)
	
	bar.position = spot.round()


func _has_tools() -> bool:
	for button: Control in [
			properties_button,
			style_button,
			dialog_button,
			rotate_button,
			scale_button,
			topline_button,
	]:
		if button.visible:
			return true
	
	return false


func _pick_kind() -> void:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	var options: Array[PickerOption] = []
	for entry: ObjectRegistry.Entry in _terrain_entries():
		options.append(PickerOption.new(entry.id, entry.display_name, entry.get_icon()))
	var first: StringName = objects.front().id
	var current: Variant = first if objects.all(
			func(object: GameObject) -> bool: return object.id == first
	) else null
	UIPicker.open(
			style_button,
			"Style",
			options,
			current,
			func(picked: Variant) -> void: editor.object_handler.change_kind(objects, picked),
			KIND_TILE,
	)


func _terrain_entries() -> Array[ObjectRegistry.Entry]:
	var entries: Array[ObjectRegistry.Entry] = []
	for entry: ObjectRegistry.Entry in ObjectRegistry.get_entries():
		if entry.path.begins_with(TERRAIN_DIR):
			entries.append(entry)
	entries.sort_custom(
			func(a: ObjectRegistry.Entry, b: ObjectRegistry.Entry) -> bool: return a.order < b.order
	)
	return entries


func _is_terrain(object: GameObject) -> bool:
	return object.scene_file_path.begins_with(TERRAIN_DIR)


func _pick_layer() -> void:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	picker.open(
			move_button,
			func(layer: LevelLayer) -> void: editor.object_handler.move_to_layer(objects, layer),
			_accepts.bind(objects),
			editor.level_handler.active_area.get_layer_of(objects.back()),
	)


func _accepts(layer: LevelLayer, objects: Array[GameObject]) -> bool:
	for object: GameObject in objects:
		if editor.object_handler.can_move_to_layer(object, layer):
			return true
	
	return false
