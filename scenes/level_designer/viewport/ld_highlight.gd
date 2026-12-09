class_name LDHighlight
extends LDComponent

enum HighlightState {
	NONE,
	HOVERED,
	SELECTED,
}

const OUTLINE_PAD: float = 2.0
const SHADER: Shader = preload("res://shader/ld_selection.gdshader")
const ORIGINAL: StringName = &"ld_original_material"
const IS_OVERLAY: StringName = &"ld_is_highlight_overlay"

var hovered: GameObject
var _states: Dictionary = {}
var _materials: Dictionary[HighlightState, ShaderMaterial] = {}
var _overlay_materials: Dictionary[HighlightState, ShaderMaterial] = {}
var _overlays: Dictionary = {}
var _tagged: Dictionary[String, ShaderMaterial] = {}
var _groups: Dictionary = {}
var _hover_dirty: bool = true


static func has_texture_visuals(object: GameObject) -> bool:
	return not object.shape is PolygonShape and not _collect(object).is_empty()


static func _collect(root: Node) -> Array[CanvasItem]:
	var items: Array[CanvasItem] = []
	for child: Node in root.get_children():
		if child.has_meta(IS_OVERLAY):
			continue
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		
		if _is_textured(child):
			items.append(child)
		items.append_array(_collect(child))
	
	return items


static func _is_textured(node: Node) -> bool:
	if node is Sprite2D:
		return (node as Sprite2D).texture != null
	if node is NinePatchRect:
		return (node as NinePatchRect).texture != null
	if node is TextureRect:
		var rect: TextureRect = node as TextureRect
		return rect.texture != null and rect.stretch_mode != TextureRect.STRETCH_TILE
	if node is Line2D:
		return (node as Line2D).texture != null
	
	return node is AnimatedSprite2D


func _process(_delta: float) -> void:
	_sync_overlays()
	if not _hover_dirty:
		return
	
	_hover_dirty = false
	var next: GameObject = null
	if _hover_allowed():
		next = editor.viewport_handler.pick(editor.viewport_handler.get_world_mouse())
	if next != hovered:
		hovered = next
		_sync()


func _setup() -> void:
	for state: HighlightState in [HighlightState.HOVERED, HighlightState.SELECTED]:
		_materials[state] = _make_material(state, null)
		_overlay_materials[state] = _make_material(state, null, true)
	editor.object_handler.selection.changed.connect(_sync)
	editor.object_handler.objects_changed.connect(_on_objects_changed)
	editor.level_handler.structure_changed.connect(_on_objects_changed)
	editor.tool_handler.tool_changed.connect(_mark_hover.unbind(1))
	editor.viewport_handler.input_surface.gui_input.connect(_on_gui_input)
	editor.viewport_handler.input_surface.mouse_exited.connect(_mark_hover)


func get_state(object: GameObject) -> HighlightState:
	return _states.get(object, HighlightState.NONE)


func _hover_allowed() -> bool:
	var input_surface: Control = editor.viewport_handler.input_surface
	if not input_surface.get_global_rect().has_point(input_surface.get_global_mouse_position()):
		return false
	
	var under_mouse: Control = input_surface.get_viewport().gui_get_hovered_control()
	if not under_mouse:
		return false
	if under_mouse != input_surface and not input_surface.is_ancestor_of(under_mouse):
		return false
	
	var tool: LDTool = editor.tool_handler.active_tool
	return tool is LDSelectTool or tool is LDMoveTool or tool is LDWidgetTool


func _mark_hover() -> void:
	_hover_dirty = true


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_hover_dirty = true


func _on_objects_changed() -> void:
	_hover_dirty = true
	for key: Variant in _states.keys():
		if is_instance_valid(key):
			_apply(key, HighlightState.NONE)
	_states.clear()
	_sync()


func _sync() -> void:
	var wanted: Dictionary[GameObject, HighlightState] = {}
	if is_instance_valid(hovered):
		wanted[hovered] = HighlightState.HOVERED
	for object: GameObject in editor.object_handler.selection.get_objects():
		wanted[object] = HighlightState.SELECTED
	
	for key: Variant in _states.keys():
		if not is_instance_valid(key):
			_states.erase(key)
		elif not wanted.has(key):
			_apply(key, HighlightState.NONE)
			_states.erase(key)
	
	for object: GameObject in wanted:
		var state: HighlightState = wanted[object]
		if _states.get(object, HighlightState.NONE) != state:
			_apply(object, state)
			_states[object] = state


func _apply(object: GameObject, state: HighlightState) -> void:
	if object.shape is PolygonShape:
		return
	
	var items: Array[CanvasItem] = _collect(object)
	var sprites: Array[Sprite2D] = []
	for item: CanvasItem in items:
		if item is Sprite2D:
			sprites.append(item as Sprite2D)
	var grouped: bool = sprites.size() > 1
	_apply_group(object, state if grouped else HighlightState.NONE, sprites)
	for item: CanvasItem in items:
		if item is Sprite2D:
			if not grouped:
				_apply_overlay(item as Sprite2D, state)
			continue
		
		if state == HighlightState.NONE:
			if item.has_meta(ORIGINAL):
				item.material = item.get_meta(ORIGINAL)
				item.remove_meta(ORIGINAL)
			continue
		
		if not item.has_meta(ORIGINAL):
			item.set_meta(ORIGINAL, item.material)
		var original: ShaderMaterial = item.get_meta(ORIGINAL) as ShaderMaterial
		var tag: Color = _tag_of(object, state)
		if original and original.get_shader_parameter(&"palette_texture") != null:
			item.material = _make_material(state, original, false, tag)
		elif tag.a > 0.0:
			item.material = _tagged_material(state, tag, false)
		else:
			item.material = _materials[state]


func _owning_object(node: Node) -> GameObject:
	var current: Node = node
	while current and not current is GameObject:
		current = current.get_parent()
	
	return current as GameObject


func _tag_of(object: GameObject, state: HighlightState) -> Color:
	if state != HighlightState.SELECTED or object == null:
		return Color(0, 0, 0, 0)
	
	return editor.level_handler.get_object_tag_color(object)


func _tagged_material(state: HighlightState, tag: Color, overlay: bool) -> ShaderMaterial:
	var key: String = "%d:%s:%s" % [state, tag.to_html(), overlay]
	if not _tagged.has(key):
		_tagged.set(key, _make_material(state, null, overlay, tag))
	
	return _tagged.get(key)


func _apply_overlay(sprite: Sprite2D, state: HighlightState) -> void:
	var overlay: Sprite2D = _overlays.get(sprite)
	if state == HighlightState.NONE:
		if overlay:
			overlay.queue_free()
			_overlays.erase(sprite)
		return
	
	if not overlay:
		overlay = Sprite2D.new()
		overlay.set_meta(IS_OVERLAY, true)
		_copy_frame(sprite, overlay)
		sprite.add_child(overlay)
		_overlays[sprite] = overlay
	
	var tag: Color = _tag_of(_owning_object(sprite), state)
	overlay.material = (
			_tagged_material(state, tag, true)
			if tag.a > 0.0
			else _overlay_materials[state]
	)


func _apply_group(object: GameObject, state: HighlightState, sprites: Array[Sprite2D]) -> void:
	var group: CompositeOutline = _groups.get(object)
	if state == HighlightState.NONE:
		if group:
			group.queue_free()
			_groups.erase(object)
		return
	
	if group == null:
		group = CompositeOutline.new()
		group.root = object
		group.sprites = sprites
		group.process_mode = Node.PROCESS_MODE_ALWAYS
		group.set_meta(IS_OVERLAY, true)
		object.add_child(group)
		_groups[object] = group
	var tag: Color = _tag_of(object, state)
	group.material = (
			_tagged_material(state, tag, true)
			if tag.a > 0.0
			else _overlay_materials[state]
	)


func _sync_overlays() -> void:
	for key: Variant in _groups.keys():
		if not is_instance_valid(key):
			_groups.erase(key)
	for key: Variant in _overlays.keys():
		if is_instance_valid(key):
			_copy_frame(key, _overlays[key])
		else:
			_overlays.erase(key)


func _copy_frame(sprite: Sprite2D, overlay: Sprite2D) -> void:
	var texture_size: Vector2 = sprite.texture.get_size() if sprite.texture else Vector2.ONE
	var frame: Rect2 = _frame_rect(sprite, texture_size)
	overlay.texture = sprite.texture
	overlay.centered = sprite.centered
	var shift: Vector2 = Vector2.ZERO if sprite.centered else Vector2.ONE * OUTLINE_PAD
	overlay.offset = sprite.offset - shift
	overlay.flip_h = sprite.flip_h
	overlay.flip_v = sprite.flip_v
	overlay.hframes = 1
	overlay.vframes = 1
	overlay.frame = 0
	overlay.region_enabled = true
	overlay.region_rect = frame.grow(OUTLINE_PAD)
	overlay.set_instance_shader_parameter(
			&"frame_uv",
			Vector4(
					frame.position.x / texture_size.x,
					frame.position.y / texture_size.y,
					frame.end.x / texture_size.x,
					frame.end.y / texture_size.y,
			),
	)


func _frame_rect(sprite: Sprite2D, texture_size: Vector2) -> Rect2:
	var area: Rect2 = (
			sprite.region_rect
			if sprite.region_enabled
			else Rect2(Vector2.ZERO, texture_size)
	)
	var cell: Vector2 = area.size / Vector2(maxi(sprite.hframes, 1), maxi(sprite.vframes, 1))
	var column: int = sprite.frame % maxi(sprite.hframes, 1)
	@warning_ignore("integer_division")
	var row: int = sprite.frame / maxi(sprite.hframes, 1)
	return Rect2(area.position + cell * Vector2(column, row), cell)


func _make_material(
		state: HighlightState,
		palette_source: ShaderMaterial,
		overlay: bool = false,
		tag: Color = Color(0, 0, 0, 0),
) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"state", state)
	material.set_shader_parameter(&"overlay", overlay)
	if tag.a > 0.0:
		material.set_shader_parameter(&"selected_outline", tag)
		material.set_shader_parameter(&"selected_fill", Color(tag, 0.25))
	if palette_source:
		material.set_shader_parameter(
				&"palette_texture",
				palette_source.get_shader_parameter(&"palette_texture"),
		)
	
	return material
