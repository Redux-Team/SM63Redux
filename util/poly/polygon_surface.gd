@tool
class_name PolygonSurface
extends Node2D

signal style_changed

enum LineMode {
	TOPLINE,
	EDGES_ONLY,
	NONE,
}

const DEFAULT_TOPLINE_THRESHOLD: float = 0.55

static var _shadow_cache: GeometryCache = GeometryCache.new(256)

@export var line_mode: LineMode = LineMode.TOPLINE:
	set(value):
		line_mode = value
		_style_changed()
@export var base_style: PolygonBaseStyle:
	set(value):
		base_style = value
		_style_changed()
@export var topline_style: PolygonToplineStyle:
	set(value):
		topline_style = value
		_style_changed()
@export var decoration_style: PolygonDecorationStyle:
	set(value):
		decoration_style = value
		_style_changed()
@export_group("Nodes")
@export var fill: Polygon2D
@export var shadow_container: Node2D
@export var decorations: TerrainDecorations
@export var outline_container: Node2D
@export var topline_container: Node2D

var base_style_name: String = "":
	set(value):
		base_style_name = value
		_style_changed()
var topline_style_name: String = "":
	set(value):
		topline_style_name = value
		_style_changed()
var decoration_style_name: String = "":
	set(value):
		decoration_style_name = value
		_style_changed()
var fill_color: Color = Color.WHITE:
	set(value):
		fill_color = value
		queue_rebuild()
var decorations_enabled: bool = true:
	set(value):
		decorations_enabled = value
		queue_rebuild()
var rng_seed: int = 0:
	set(value):
		rng_seed = value
		queue_rebuild()

var _shape: PolygonShape
var _queued: bool = false
var _shadow: ShadowStrip = ShadowStrip.new()
var _shadow_key: Array = []


func _ready() -> void:
	if shadow_container and not shadow_container.draw.is_connected(_draw_shadow):
		shadow_container.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		shadow_container.draw.connect(_draw_shadow)
	queue_rebuild()


func draw_shape(shape: PolygonShape) -> void:
	_shape = shape
	if not is_inside_tree():
		if decorations:
			decorations.prepare(shape.outer, shape.holes, get_decoration_style(), rng_seed, decorations_enabled)
		_prepare_shadow()
	queue_rebuild()


func get_base_style() -> PolygonBaseStyle:
	var preset: PolygonBaseStyle = PolygonStyleRegistry.find(
			PolygonStyleRegistry.Kind.BASE, base_style_name
	) as PolygonBaseStyle
	return preset if preset else base_style


func get_topline_style() -> PolygonToplineStyle:
	var preset: PolygonToplineStyle = PolygonStyleRegistry.find(
			PolygonStyleRegistry.Kind.TOPLINE, topline_style_name
	) as PolygonToplineStyle
	return preset if preset else topline_style


func get_decoration_style() -> PolygonDecorationStyle:
	var preset: PolygonDecorationStyle = PolygonStyleRegistry.find(
			PolygonStyleRegistry.Kind.DECORATION, decoration_style_name
	) as PolygonDecorationStyle
	return preset if preset else decoration_style


func get_topline_threshold() -> float:
	var style: PolygonToplineStyle = get_topline_style()
	return style.angle_threshold if style else DEFAULT_TOPLINE_THRESHOLD


func queue_rebuild() -> void:
	if _queued or not is_inside_tree():
		return
	
	_queued = true
	rebuild.call_deferred()


func rebuild() -> void:
	_queued = false
	if not is_inside_tree() or _shape == null:
		return
	
	var base: PolygonBaseStyle = get_base_style()
	if fill:
		_apply_fill(_shape.get_pieces())
		fill.texture = base.texture if base else null
		fill.color = (base.color if base else Color.WHITE) * fill_color
	
	if decorations:
		decorations.rebuild(_shape.outer, _shape.holes, get_decoration_style(), rng_seed, decorations_enabled)
	
	var toplines: TerrainPolygon.NodeReuse = TerrainPolygon.NodeReuse.new(topline_container)
	var outlines: TerrainPolygon.NodeReuse = TerrainPolygon.NodeReuse.new(outline_container)
	if _shape.outer.size() >= 3 and line_mode != LineMode.NONE:
		if line_mode == LineMode.TOPLINE:
			_build_toplines(toplines)
		if base:
			_build_outlines(outlines, base.make_outline_style())
	toplines.finish()
	outlines.finish()
	_prepare_shadow()
	if shadow_container:
		var style: PolygonToplineStyle = get_topline_style()
		var shaded: bool = style != null and not _shadow.is_empty()
		shadow_container.material = TerrainPolygon.make_line_material(style.make_shadow_style()) if shaded else null
		shadow_container.queue_redraw()


func _prepare_shadow() -> void:
	if shadow_container == null or _shape == null:
		return
	
	var style: PolygonToplineStyle = get_topline_style()
	if style == null or style.shadow_texture == null or line_mode != LineMode.TOPLINE or _shape.outer.size() < 3:
		_shadow = ShadowStrip.new()
		_shadow_key = []
		return
	
	var key: Array = [
		style, style.shadow_texture, style.shadow_width, style.shadow_gap, style.cap_left, style.cap_right,
		style.cap_inset, _shape.get_topline_segments(), _shape.get_pieces(),
	]
	if key == _shadow_key:
		return
	
	_shadow_key = key
	var cached: ShadowStrip = _shadow_cache.fetch(key)
	if cached:
		_shadow = cached
		return
	
	var strip: ShadowStrip = ShadowStrip.new()
	var shadow: TerrainPolygon.LineStyle = style.make_shadow_style()
	var caps: TerrainPolygon.CapStyle = style.make_cap_style()
	for segment: PackedVector2Array in _shape.get_topline_segments():
		TerrainPolygon.add_topline_shadow(strip, segment, shadow, caps, style.shadow_gap)
	_shadow = strip.clipped(_shape.get_pieces()) if not strip.is_empty() else strip
	if not is_inside_tree():
		_shadow_cache.store(key, _shadow)


func _apply_fill(pieces: Array[PackedVector2Array]) -> void:
	if pieces.size() <= 1:
		fill.polygons = []
		fill.polygon = pieces.front() if not pieces.is_empty() else PackedVector2Array()
		return
	
	var points: PackedVector2Array = PackedVector2Array()
	var indices: Array = []
	for piece: PackedVector2Array in pieces:
		indices.append(PackedInt32Array(range(points.size(), points.size() + piece.size())))
		points.append_array(piece)
	fill.polygon = points
	fill.polygons = indices


func _build_toplines(nodes: TerrainPolygon.NodeReuse) -> void:
	var style: PolygonToplineStyle = get_topline_style()
	if style == null:
		return
	
	var line: TerrainPolygon.LineStyle = style.make_line_style()
	var caps: TerrainPolygon.CapStyle = style.make_cap_style()
	if topline_container:
		for segment: PackedVector2Array in _shape.get_topline_segments():
			TerrainPolygon.add_topline_segment(nodes, segment, line, caps)


func _build_outlines(nodes: TerrainPolygon.NodeReuse, style: TerrainPolygon.LineStyle) -> void:
	if outline_container == null:
		return
	
	TerrainPolygon.add_outline(
			nodes, TerrainPolygon.get_closed_points(TerrainPolygon.ensure_clockwise(_shape.outer)), style
	)
	for hole: PackedVector2Array in _shape.holes:
		TerrainPolygon.add_outline(
				nodes, TerrainPolygon.get_closed_points(TerrainPolygon.ensure_counter_clockwise(hole)), style
		)


func _draw_shadow() -> void:
	var style: PolygonToplineStyle = get_topline_style()
	if style:
		_shadow.draw(shadow_container.get_canvas_item(), style.shadow_color, style.shadow_texture)


func _style_changed() -> void:
	queue_rebuild()
	style_changed.emit()
