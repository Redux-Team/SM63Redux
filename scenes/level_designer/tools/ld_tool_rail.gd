class_name LDToolRail
extends LDComponent

const ANIM_DURATION: float = 0.22
const THUMB_DURATION: float = 0.16

@export var bar: BoxContainer
@export var clip: Control
@export var placement_button: BaseButton
@export var hidden_buttons: Array[Control]
@export var selection_buttons: Array[Control]
@export var method_toggle: Control
@export var method_separator: Control
@export var method_thumb: Control
@export var tiles_button: BaseButton
@export var freeform_button: BaseButton
@export var placement_icons: Dictionary[ObjectShape.Kind, Texture2D]
@export var placement_tooltips: Dictionary[ObjectShape.Kind, String]

var _shown: Dictionary[Control, bool] = {}
var _tween: Tween
var _thumb_tween: Tween
var _dirty: bool = false
var _freeform: bool = false
var _last_tools: Dictionary[bool, LDTool] = {}


static func is_method_tool(tool: LDTool) -> bool:
	return tool is LDCellTool or tool is LDPolygonStrokeTool or tool is LDPolygonEditTool


static func is_freeform(tool: LDTool) -> bool:
	return not tool is LDCellTool


func _setup() -> void:
	for button: Control in hidden_buttons:
		button.visible = false
	clip.custom_minimum_size = Vector2(0.0, _bar_length())
	clip.clip_contents = false
	tiles_button.pressed.connect(set_freeform.bind(false))
	freeform_button.pressed.connect(set_freeform.bind(true))
	editor.tool_handler.armed_changed.connect(_on_armed_changed)
	editor.tool_handler.tool_changed.connect(_on_tool_changed)
	editor.object_handler.selection.changed.connect(_refresh)
	_on_armed_changed(null)


func set_freeform(freeform: bool) -> void:
	_freeform = freeform
	var tool: LDTool = _last_tools.get(freeform)
	if tool == null:
		tool = editor.tool_handler.get_tools().filter(
				func(candidate: LDTool) -> bool:
					return (
						is_method_tool(candidate)
						and is_freeform(candidate) == freeform
						and candidate.shape_kinds.has(ObjectShape.Kind.POLYGON)
					)
		).front()
	editor.tool_handler.set_tool(tool)
	_refresh()


func _on_armed_changed(entry: ObjectRegistry.Entry) -> void:
	var kind: ObjectShape.Kind = entry.get_shape_kind() if entry else ObjectShape.Kind.NONE
	if placement_icons.has(kind):
		placement_button.icon = placement_icons.get(kind)
	if placement_tooltips.has(kind):
		Tooltip.set_text(placement_button, placement_tooltips.get(kind), Tooltip.Placement.RIGHT)
	_refresh()


func _on_tool_changed(tool: LDTool) -> void:
	if is_method_tool(tool) and tool.button and (not tool.shape_kinds.is_empty() or _shown.get(tool.button, false)):
		_freeform = is_freeform(tool)
		_last_tools.set(_freeform, tool)
	_refresh()


func _refresh() -> void:
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	var polygon: bool = armed != null and armed.get_shape_kind() == ObjectShape.Kind.POLYGON
	var active: LDTool = editor.tool_handler.active_tool
	var placing: bool = active != null and not active.shape_kinds.is_empty()
	var selected: bool = not editor.object_handler.selection.get_objects().is_empty()
	var polygon_selected: bool = editor.object_handler.selection.get_objects().any(
			func(object: GameObject) -> bool: return object.shape is PolygonShape
	)
	var drawing: bool = active != null and is_method_tool(active) and is_freeform(active) == _freeform
	_set_shown(placement_button, armed != null and not polygon)
	for button: Control in selection_buttons:
		_set_shown(button, not placing and (selected or not polygon))
	_set_shown(method_toggle, polygon)
	_set_shown(method_separator, polygon or polygon_selected)
	for tool: LDTool in editor.tool_handler.get_tools():
		if tool.button and is_method_tool(tool):
			var appendable: bool = polygon_selected and (tool is LDPolygonTool or tool is LDPolygonCutTool)
			var method_shown: bool = polygon and is_freeform(tool) == _freeform and (drawing or not selected)
			_set_shown(tool.button, appendable or method_shown)
	LDUi.set_class(tiles_button, LDStyle.METHOD_ON, not _freeform)
	LDUi.set_class(freeform_button, LDStyle.METHOD_ON, _freeform)
	_slide_thumb()


func _slide_thumb() -> void:
	var target: float = (freeform_button if _freeform else tiles_button).position.y
	if is_equal_approx(method_thumb.position.y, target):
		return
	
	if _thumb_tween and _thumb_tween.is_valid():
		_thumb_tween.kill()
	
	if not method_toggle.is_visible_in_tree():
		method_thumb.position.y = target
		return
	
	_thumb_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_thumb_tween.tween_property(method_thumb, ^"position:y", target, LDUi.duration(THUMB_DURATION))


func _set_shown(button: Control, shown: bool) -> void:
	if _shown.get_or_add(button, button.visible) == shown:
		return
	
	_shown.set(button, shown)
	if not _dirty:
		_dirty = true
		_animate.call_deferred()


func _animate() -> void:
	_dirty = false
	if _tween and _tween.is_valid():
		_tween.kill()
	
	var showing: bool = false
	var hiding: bool = false
	for button: Control in _shown:
		showing = showing or (_shown.get(button) and not button.visible)
		hiding = hiding or (not _shown.get(button) and button.visible)
	for button: Control in _shown:
		if _shown.get(button) or (showing and hiding):
			button.visible = _shown.get(button)
	
	clip.clip_contents = true
	var duration: float = LDUi.duration(ANIM_DURATION)
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(clip, ^"custom_minimum_size:y", _bar_length(), duration)
	_tween.finished.connect(_settle)


func _settle() -> void:
	clip.clip_contents = false
	for button: Control in _shown:
		button.visible = _shown.get(button)
	
	var tool: LDTool = editor.tool_handler.active_tool
	var keeps_method: bool = is_method_tool(tool) and editor.tool_handler.armed != null
	if tool.button and not _shown.get(tool.button, true) and not keeps_method:
		editor.tool_handler.set_tool(editor.tool_handler.default_tool)


func _bar_length() -> float:
	var total: float = 0.0
	var count: int = 0
	for child: Node in bar.get_children():
		var item: Control = child as Control
		if item and _shown.get(item, item.visible):
			total += item.get_combined_minimum_size().y
			count += 1
	
	return total + bar.get_theme_constant(&"separation") * maxi(count - 1, 0)
