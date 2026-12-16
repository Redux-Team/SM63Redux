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
var _followers: Dictionary = {}
var _applied: Dictionary = {}
var _contexts: Dictionary = {}
var _tagged: Dictionary[String, ShaderMaterial] = {}
var _groups: Dictionary = {}
var _textured: Dictionary = {}
var _outlined: Array[GameObject] = []
var _outlined_dirty: bool = true
var _hover_dirty: bool = true
var _sync_queued: bool = false
var _synced_revision: int = -1
var _picked: GameObject
var _picked_at: Vector2
var _picked_frame: int = -1


static func has_texture_visuals(object: GameObject) -> bool:
	return not object.shape is PolygonShape and not _collect(object).is_empty()


static func _collect(root: Node, items: Array[CanvasItem] = []) -> Array[CanvasItem]:
	for child: Node in root.get_children():
		if child.has_meta(IS_OVERLAY) or child.is_queued_for_deletion():
			continue
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		
		if _is_textured(child):
			items.append(child)
		_collect(child, items)
	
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for overlay: RID in _overlays.values():
			RenderingServer.free_rid(overlay)


func _process(_delta: float) -> void:
	for key: Variant in _groups.keys():
		if not is_instance_valid(key):
			_groups.erase(key)
		elif (key as Node).is_inside_tree():
			(_groups.get(key) as CompositeOutline).refresh()
	if not _hover_dirty:
		return
	
	_hover_dirty = false
	var next: GameObject = null
	if _hover_allowed():
		next = pick(editor.viewport_handler.get_world_mouse())
	if next != hovered:
		hovered = next
		_sync()


func _setup() -> void:
	for state: HighlightState in [HighlightState.HOVERED, HighlightState.SELECTED]:
		_materials[state] = _make_material(state, null)
		_overlay_materials[state] = _make_material(state, null, true)
	editor.object_handler.selection.changed.connect(_sync)
	editor.object_handler.objects_changed.connect(_on_objects_changed)
	editor.object_handler.objects_restyled.connect(_restyle)
	editor.level_handler.structure_changed.connect(_reset)
	editor.tool_handler.tool_changed.connect(_mark_hover.unbind(1))
	editor.viewport_handler.input_surface.gui_input.connect(_on_gui_input)
	editor.viewport_handler.input_surface.mouse_exited.connect(_mark_hover)


func get_state(object: GameObject) -> HighlightState:
	return _states.get(object, HighlightState.NONE)


func pick(world_position: Vector2) -> GameObject:
	var frame: int = Engine.get_process_frames()
	if frame != _picked_frame or world_position != _picked_at:
		_picked = editor.viewport_handler.pick(world_position)
		_picked_at = world_position
		_picked_frame = frame
	
	return _picked if is_instance_valid(_picked) else null


func needs_outline(object: GameObject) -> bool:
	if object.shape is PolygonShape:
		return true
	if _textured.has(object):
		return not _textured.get(object)
	
	return not has_texture_visuals(object)


func get_outlined() -> Array[GameObject]:
	if _outlined_dirty:
		_outlined_dirty = false
		_outlined = editor.object_handler.selection.get_objects().filter(needs_outline)
	
	return _outlined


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
	_picked_frame = -1
	_prune()
	if editor.object_handler.selection.revision != _synced_revision:
		_sync()


func _reset() -> void:
	_hover_dirty = true
	_picked_frame = -1
	for key: Variant in _states.keys():
		if is_instance_valid(key):
			_apply(key, HighlightState.NONE)
	_states.clear()
	_prune()
	_sync()


func _restyle(objects: Array[GameObject]) -> void:
	for object: GameObject in objects:
		if _states.has(object):
			_apply(object, HighlightState.NONE)
			_states.erase(object)
	if not _sync_queued:
		_sync_queued = true
		_flush_sync.call_deferred()


func _flush_sync() -> void:
	_sync_queued = false
	_prune()
	_sync()


func _prune() -> void:
	_outlined_dirty = true
	for key: Variant in _overlays.keys():
		if not is_instance_valid(key):
			RenderingServer.free_rid(_overlays.get(key))
			_overlays.erase(key)
			_followers.erase(key)
	for cache: Dictionary in [_applied, _textured]:
		for key: Variant in cache.keys():
			if not is_instance_valid(key):
				cache.erase(key)


func _sync() -> void:
	_synced_revision = editor.object_handler.selection.revision
	_contexts.clear()
	var wanted: Dictionary[GameObject, HighlightState] = {}
	if is_instance_valid(hovered):
		wanted.set(hovered, HighlightState.HOVERED)
	for object: GameObject in editor.object_handler.selection.get_objects():
		wanted.set(object, HighlightState.SELECTED)
	
	for key: Variant in _states.keys():
		if not is_instance_valid(key):
			_states.erase(key)
			_outlined_dirty = true
		elif not wanted.has(key):
			_apply(key, HighlightState.NONE)
			_states.erase(key)
	
	for object: GameObject in wanted:
		var state: HighlightState = wanted.get(object)
		if _states.get(object, HighlightState.NONE) != state:
			_apply(object, state)
			_states.set(object, state)


func _apply(object: GameObject, state: HighlightState) -> void:
	if state == HighlightState.SELECTED or _states.get(object, HighlightState.NONE) == HighlightState.SELECTED:
		_outlined_dirty = true
	if object.shape is PolygonShape:
		return
	
	_clear(object)
	if state == HighlightState.NONE:
		return
	
	var items: Array[CanvasItem] = _collect(object)
	_textured.set(object, not items.is_empty())
	_applied.set(object, items)
	var sprites: Array[Sprite2D] = []
	for item: CanvasItem in items:
		if item is Sprite2D:
			sprites.append(item as Sprite2D)
	var context: Array = _context_of(object)
	var tag: Color = context.front() if state == HighlightState.SELECTED else Color(0, 0, 0, 0)
	var overlay_material: ShaderMaterial = (
			_tagged_material(state, tag, true) if tag.a > 0.0 else _overlay_materials.get(state)
	)
	var grouped: bool = sprites.size() > 1
	if grouped:
		_add_group(object, sprites, overlay_material)
	for item: CanvasItem in items:
		if item is Sprite2D:
			if not grouped:
				_add_overlay(item as Sprite2D, overlay_material, context)
			continue
		
		if not item.has_meta(ORIGINAL):
			item.set_meta(ORIGINAL, item.material)
		var original: ShaderMaterial = item.get_meta(ORIGINAL) as ShaderMaterial
		if original and original.get_shader_parameter(&"palette_texture") != null:
			item.material = _palette_material(state, original.get_shader_parameter(&"palette_texture"), tag)
		elif tag.a > 0.0:
			item.material = _tagged_material(state, tag, false)
		else:
			item.material = _materials.get(state)


func _clear(object: GameObject) -> void:
	_textured.erase(object)
	var group: CompositeOutline = _groups.get(object)
	if group:
		group.queue_free()
		_groups.erase(object)
	
	for item: Variant in _applied.get(object, []):
		if not is_instance_valid(item):
			continue
		if _overlays.has(item):
			_remove_overlay(item)
		elif (item as Node).has_meta(ORIGINAL):
			(item as CanvasItem).material = (item as Node).get_meta(ORIGINAL)
			(item as Node).remove_meta(ORIGINAL)
	_applied.erase(object)


func _context_of(object: GameObject) -> Array:
	var parent: Node = object.get_parent()
	if not _contexts.has(parent):
		var inherited: Array = _inherit(parent, null)
		inherited.push_front(editor.level_handler.get_object_tag_color(object))
		inherited.push_back(parent)
		_contexts.set(parent, inherited)
	
	return _contexts.get(parent)


func _inherit(from: Node, stop: Node) -> Array:
	var filter: CanvasItem.TextureFilter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	var repeat: CanvasItem.TextureRepeat = CanvasItem.TEXTURE_REPEAT_PARENT_NODE
	var node: Node = from
	while node != stop and node is CanvasItem:
		if filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE:
			filter = (node as CanvasItem).texture_filter
		if repeat == CanvasItem.TEXTURE_REPEAT_PARENT_NODE:
			repeat = (node as CanvasItem).texture_repeat
		if filter != CanvasItem.TEXTURE_FILTER_PARENT_NODE and repeat != CanvasItem.TEXTURE_REPEAT_PARENT_NODE:
			return [filter, repeat, true]
		node = node.get_parent()
	
	return [filter, repeat, node == stop]


func _tagged_material(state: HighlightState, tag: Color, overlay: bool) -> ShaderMaterial:
	var key: String = "%d:%s:%s" % [state, tag.to_html(), overlay]
	if not _tagged.has(key):
		_tagged.set(key, _make_material(state, null, overlay, tag))
	
	return _tagged.get(key)


func _palette_material(state: HighlightState, palette: Texture2D, tag: Color) -> ShaderMaterial:
	var key: String = "%d:%s:%d" % [state, tag.to_html() if tag.a > 0.0 else "", palette.get_instance_id()]
	if not _tagged.has(key):
		_tagged.set(key, _make_material(state, palette, false, tag))
	
	return _tagged.get(key)


func _add_overlay(sprite: Sprite2D, material: ShaderMaterial, context: Array) -> void:
	if _overlays.has(sprite):
		_remove_overlay(sprite)
	var overlay: RID = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(overlay, sprite.get_canvas_item())
	RenderingServer.canvas_item_set_draw_index(overlay, sprite.get_child_count())
	RenderingServer.canvas_item_set_material(overlay, material.get_rid())
	var inherited: Array = _inherit(sprite, context.back())
	var filter: RenderingServer.CanvasItemTextureFilter = inherited.front()
	var repeat: RenderingServer.CanvasItemTextureRepeat = inherited.get(1)
	if inherited.back():
		filter = filter if filter != RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_DEFAULT else context.get(1)
		repeat = repeat if repeat != RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_DEFAULT else context.get(2)
	if filter != RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_DEFAULT:
		RenderingServer.canvas_item_set_default_texture_filter(overlay, filter)
	if repeat != RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_DEFAULT:
		RenderingServer.canvas_item_set_default_texture_repeat(overlay, repeat)
	var follow: Callable = _draw_overlay.bind(sprite, overlay)
	sprite.item_rect_changed.connect(follow)
	_overlays.set(sprite, overlay)
	_followers.set(sprite, follow)
	_draw_overlay(sprite, overlay)


func _remove_overlay(sprite: Sprite2D) -> void:
	sprite.item_rect_changed.disconnect(_followers.get(sprite))
	RenderingServer.free_rid(_overlays.get(sprite))
	_overlays.erase(sprite)
	_followers.erase(sprite)


func _add_group(object: GameObject, sprites: Array[Sprite2D], material: ShaderMaterial) -> void:
	var group: CompositeOutline = CompositeOutline.new()
	group.root = object
	group.sprites = sprites
	group.material = material
	group.set_meta(IS_OVERLAY, true)
	object.add_child(group)
	group.set_process(false)
	_groups.set(object, group)


func _draw_overlay(sprite: Sprite2D, overlay: RID) -> void:
	RenderingServer.canvas_item_clear(overlay)
	if not sprite.texture:
		return
	
	var texture_size: Vector2 = sprite.texture.get_size()
	var frame: Rect2 = _frame_rect(sprite, texture_size)
	var source: Rect2 = frame.grow(OUTLINE_PAD)
	var target: Rect2 = Rect2(sprite.offset - Vector2.ONE * OUTLINE_PAD, source.size)
	if sprite.centered:
		target.position -= frame.size / 2.0
	if sprite.flip_h:
		target.size.x = -target.size.x
	if sprite.flip_v:
		target.size.y = -target.size.y
	sprite.texture.draw_rect_region(overlay, target, source)
	RenderingServer.canvas_item_set_instance_shader_parameter(
			overlay, &"frame_uv",
			Vector4(
					frame.position.x / texture_size.x, frame.position.y / texture_size.y, frame.end.x / texture_size.x,
					frame.end.y / texture_size.y
			),
	)


func _frame_rect(sprite: Sprite2D, texture_size: Vector2) -> Rect2:
	var area: Rect2 = sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, texture_size)
	var cell: Vector2 = area.size / Vector2(maxi(sprite.hframes, 1), maxi(sprite.vframes, 1))
	var column: int = sprite.frame % maxi(sprite.hframes, 1)
	@warning_ignore("integer_division")
	var row: int = sprite.frame / maxi(sprite.hframes, 1)
	return Rect2(area.position + cell * Vector2(column, row), cell)


func _make_material(state: HighlightState, palette: Texture2D, overlay: bool = false, tag: Color = Color(0, 0, 0, 0)) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"state", state)
	material.set_shader_parameter(&"overlay", overlay)
	if tag.a > 0.0:
		material.set_shader_parameter(&"selected_outline", tag)
		material.set_shader_parameter(&"selected_fill", Color(tag, 0.25))
	if palette:
		material.set_shader_parameter(&"palette_texture", palette)
	
	return material
