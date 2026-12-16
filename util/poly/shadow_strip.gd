class_name ShadowStrip
extends RefCounted

const SHARP_LIMIT: float = 2.0
const MIN_AREA: float = 0.0001
const SLIVER_WIDTH: float = 0.01
const BATCH: int = 16

var points: PackedVector2Array = PackedVector2Array()
var uvs: PackedVector2Array = PackedVector2Array()
var indices: PackedInt32Array = PackedInt32Array()
var _groups: PackedInt32Array = PackedInt32Array()
var _last_up: int = 0
var _last_down: int = 0


func is_empty() -> bool:
	return indices.is_empty()


func add_line(line: PackedVector2Array, width: float, tile_aspect: float) -> void:
	var count: int = line.size()
	if count < 2 or width <= 0.0 or _length(line) == 0.0:
		return
	
	var half_width: float = width * 0.5
	var tile: float = width * tile_aspect
	var pos0: Vector2 = line.get(0)
	var normal0: Vector2 = (line.get(1) - pos0).normalized().orthogonal()
	var distance: float = 0.0
	_groups.append(indices.size())
	_last_up = _add_vertex(pos0 + normal0 * half_width, Vector2(0.0, 0.0))
	_last_down = _add_vertex(pos0 - normal0 * half_width, Vector2(0.0, 1.0))
	var was_straight: bool = false
	for i: int in range(1, count - 1):
		var pos1: Vector2 = line.get(i)
		var pos2: Vector2 = line.get(i + 1)
		var normal1: Vector2 = (pos2 - pos1).normalized().orthogonal()
		var up: bool = normal0.dot((pos2 - pos1).normalized()) > 0.0
		distance += pos0.distance_to(pos1)
		var straight: bool = normal0.is_equal_approx(normal1)
		if (
				straight
				and was_straight
				and i + 2 < count
				and normal1.is_equal_approx((line.get(i + 2) - pos2).normalized().orthogonal())
		):
			pos0 = pos1
			continue
		
		was_straight = straight
		var inner0: Vector2 = normal0 * (half_width if up else -half_width)
		var inner1: Vector2 = normal1 * (half_width if up else -half_width)
		var hit: Variant = Geometry2D.segment_intersects_segment(
				pos0 + inner0, pos1 + inner0, pos1 + inner1, pos2 + inner1
		)
		var corner_in: Vector2 = hit if hit != null else pos1 + inner0
		var corner_out: Vector2 = 2.0 * pos1 - corner_in if hit != null else pos1 - inner0
		var corner_up: Vector2 = corner_in if up else corner_out
		var corner_down: Vector2 = corner_out if up else corner_in
		var sharp: bool = (
				hit != null
				and corner_out.distance_squared_to(pos1) / (half_width * half_width) <= SHARP_LIMIT * SHARP_LIMIT
		)
		var u: float = distance / tile
		if sharp or hit == null:
			_add_quad(corner_up, corner_down, u)
		elif up:
			_add_quad(corner_up, pos1 - normal0 * half_width, u)
		else:
			_add_quad(pos1 + normal0 * half_width, corner_down, u)
		if not sharp:
			_add_bevel(pos1 + normal1 * (-half_width if up else half_width), up)
		if hit == null:
			_last_up = _add_vertex(pos1 + normal1 * half_width, Vector2(u, 0.0))
			_last_down = _add_vertex(pos1 - normal1 * half_width, Vector2(u, 1.0))
		if not straight:
			_groups.append(indices.size())
		normal0 = normal1
		pos0 = pos1
	
	var last: Vector2 = line.get(count - 1)
	distance += pos0.distance_to(last)
	_add_quad(last + normal0 * half_width, last - normal0 * half_width, distance / tile)


func clipped(pieces: Array[PackedVector2Array]) -> ShadowStrip:
	var result: ShadowStrip = ShadowStrip.new()
	result.points = points.duplicate()
	result.uvs = uvs.duplicate()
	var bounds: Array[Rect2] = []
	for piece: PackedVector2Array in pieces:
		bounds.append(TerrainPolygon.get_bounds(piece))
	
	_groups.append(indices.size())
	var group: int = 0
	while group < _groups.size() - 1:
		var last: int = mini(group + BATCH, _groups.size() - 1)
		var area: Rect2 = TerrainPolygon.get_bounds(_vertices(_groups.get(group), _groups.get(last))).grow(1.0)
		var local: Array[PackedVector2Array] = []
		for i: int in pieces.size():
			if bounds.get(i).intersects(area, true):
				local.append_array(Geometry2D.intersect_polygons(pieces.get(i), _rect_polygon(area)))
		result._add_groups(self, group, last, local)
		group = last
	_groups.resize(_groups.size() - 1)
	
	return result


func draw(item: RID, color: Color, texture: Texture2D) -> void:
	if is_empty():
		return
	
	RenderingServer.canvas_item_add_triangle_array(
			item, indices, points, PackedColorArray([color]), uvs, PackedInt32Array(), PackedFloat32Array(),
			texture.get_rid() if texture else RID()
	)


func _length(line: PackedVector2Array) -> float:
	var length: float = 0.0
	for i: int in range(1, line.size()):
		length += line.get(i).distance_to(line.get(i - 1))
	
	return length


func _add_vertex(point: Vector2, uv: Vector2) -> int:
	points.append(point)
	uvs.append(uv)
	return points.size() - 1


func _add_quad(up: Vector2, down: Vector2, u: float) -> void:
	var up_index: int = _add_vertex(up, Vector2(u, 0.0))
	var down_index: int = _add_vertex(down, Vector2(u, 1.0))
	indices.append_array([_last_up, down_index, _last_down, _last_up, up_index, down_index])
	_last_up = up_index
	_last_down = down_index


func _add_bevel(point: Vector2, up: bool) -> void:
	var outer: int = _last_down if up else _last_up
	var index: int = _add_vertex(point, uvs.get(outer))
	indices.append_array([outer, index, _last_up if up else _last_down])
	if up:
		_last_down = index
	else:
		_last_up = index


func _vertices(start: int, end: int) -> PackedVector2Array:
	var low: int = mini(mini(indices.get(start), indices.get(start + 1)), indices.get(start + 2))
	var high: int = maxi(maxi(indices.get(end - 3), indices.get(end - 2)), indices.get(end - 1))
	return points.slice(low, high + 1)


func _rect_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
			[rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	)


func _add_groups(source: ShadowStrip, first: int, last: int, local: Array[PackedVector2Array]) -> void:
	var start: int = source._groups.get(first)
	var end: int = source._groups.get(last)
	var escapes: Array[Rect2] = _escapes(Geometry2D.convex_hull(source._vertices(start, end)), local)
	if escapes.is_empty():
		indices.append_array(source.indices.slice(start, end))
		return
	
	if last - first > 1:
		for group: int in range(first, last):
			_add_groups(source, group, group + 1, local)
		return
	
	for corner: int in range(start, end, 3):
		var triangle: PackedVector2Array = PackedVector2Array(
				[
					source.points.get(source.indices.get(corner)),
					source.points.get(source.indices.get(corner + 1)),
					source.points.get(source.indices.get(corner + 2)),
				]
		)
		var area: Rect2 = TerrainPolygon.get_bounds(triangle)
		if escapes.any(func(escape: Rect2) -> bool: return escape.intersects(area, true)):
			_add_clipped(source, corner, triangle, local)
		else:
			indices.append_array(source.indices.slice(corner, corner + 3))


func _escapes(hull: PackedVector2Array, local: Array[PackedVector2Array]) -> Array[Rect2]:
	var outside: Array[PackedVector2Array] = [hull]
	for part: PackedVector2Array in local:
		var remaining: Array[PackedVector2Array] = []
		for piece: PackedVector2Array in outside:
			remaining.append_array(Geometry2D.clip_polygons(piece, part))
		outside = remaining
		if outside.is_empty():
			break
	
	var escapes: Array[Rect2] = []
	for piece: PackedVector2Array in outside:
		var extent: Rect2 = TerrainPolygon.get_bounds(piece)
		if absf(TerrainPolygon.signed_area(piece)) > SLIVER_WIDTH * maxf(extent.size.x, extent.size.y):
			escapes.append(extent.grow(0.5))
	
	return escapes


func _add_clipped(source: ShadowStrip, corner: int, triangle: PackedVector2Array, local: Array[PackedVector2Array]) -> void:
	var a: Vector2 = triangle.get(0)
	var b: Vector2 = triangle.get(1)
	var c: Vector2 = triangle.get(2)
	var full: float = (b - a).cross(c - a)
	if absf(full) < MIN_AREA:
		return
	
	var uv_a: Vector2 = source.uvs.get(source.indices.get(corner))
	var uv_b: Vector2 = source.uvs.get(source.indices.get(corner + 1))
	var uv_c: Vector2 = source.uvs.get(source.indices.get(corner + 2))
	for piece: PackedVector2Array in local:
		for part: PackedVector2Array in Geometry2D.intersect_polygons(triangle, piece):
			var base: int = points.size()
			for point: Vector2 in part:
				var wb: float = (point - a).cross(c - a) / full
				var wc: float = (b - a).cross(point - a) / full
				_add_vertex(point, uv_a + (uv_b - uv_a) * wb + (uv_c - uv_a) * wc)
			for index: int in Geometry2D.triangulate_polygon(part):
				indices.append(base + index)
