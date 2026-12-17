@tool
class_name TerrainDecorations
extends Node2D

const HASH_X: int = 2_654_435_761
const HASH_Y: int = 2_246_822_519
const HASH_TEXTURE: int = 374_761_393
const HASH_ORDER: int = 668_265_263
const DEBOUNCE: float = 0.15
const SURE_CAP: float = 2.0

static var _cache: GeometryCache = GeometryCache.new(512)

var _canvas_items: Array[RID] = []
var _signature: Array = []
var _placements: Dictionary[Texture2D, PackedVector2Array] = {}
var _generation: int = 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE and _canvas_items.is_empty():
		_draw_placements(_placements)
	if what == NOTIFICATION_EXIT_TREE:
		_clear()


func rebuild(outer: PackedVector2Array, holes: Array[PackedVector2Array], style: PolygonDecorationStyle, rng_seed: int, enabled: bool) -> void:
	if (
			not _canvas_items.is_empty()
			and is_inside_tree()
			and _is_active(outer, style, enabled)
			and _signature != _make_signature(outer, holes, style, rng_seed, enabled)
			and _cache.fetch(_make_key(outer, holes, style, rng_seed)) == null
	):
		_generation += 1
		_set_visible(false)
		get_tree().create_timer(DEBOUNCE).timeout.connect(
				_flush.bind(_generation, outer, holes.duplicate(), style, rng_seed, enabled), CONNECT_ONE_SHOT
		)
		return
	
	_generation += 1
	if not prepare(outer, holes, style, rng_seed, enabled) and not _canvas_items.is_empty():
		_set_visible(true)
		return
	
	_clear()
	if is_inside_tree():
		_draw_placements(_placements)


func prepare(outer: PackedVector2Array, holes: Array[PackedVector2Array], style: PolygonDecorationStyle, rng_seed: int, enabled: bool) -> bool:
	var active: bool = _is_active(outer, style, enabled)
	var signature: Array = _make_signature(outer, holes, style, rng_seed, enabled)
	if signature == _signature:
		return false
	
	_signature = signature
	_placements = {}
	if active and not Engine.is_editor_hint():
		var key: Array = _make_key(outer, holes, style, rng_seed)
		var cached: Variant = _cache.fetch(key)
		if cached != null:
			_placements = cached
		else:
			_placements = _scatter(outer, holes, style, rng_seed)
			_cache.store(key, _placements)
	return true


func _flush(generation: int, outer: PackedVector2Array, holes: Array[PackedVector2Array], style: PolygonDecorationStyle, rng_seed: int, enabled: bool) -> void:
	if generation != _generation:
		return
	
	if prepare(outer, holes, style, rng_seed, enabled) or _canvas_items.is_empty():
		_clear()
		if is_inside_tree():
			_draw_placements(_placements)
	else:
		_set_visible(true)


func _is_active(outer: PackedVector2Array, style: PolygonDecorationStyle, enabled: bool) -> bool:
	return enabled and style != null and not style.weightmap.is_empty() and style.max_count > 0 and outer.size() >= 3


func _make_signature(outer: PackedVector2Array, holes: Array[PackedVector2Array], style: PolygonDecorationStyle, rng_seed: int, enabled: bool) -> Array:
	return [outer, holes.duplicate(), style, rng_seed, _is_active(outer, style, enabled)]


func _make_key(outer: PackedVector2Array, holes: Array[PackedVector2Array], style: PolygonDecorationStyle, rng_seed: int) -> Array:
	var key: Array = [
		outer.duplicate(), holes.duplicate(), style, rng_seed, style.weightmap.duplicate(), style.density,
		style.edge_buffer, style.max_count,
	]
	return key


func _scatter(outer: PackedVector2Array, holes: Array[PackedVector2Array], style: PolygonDecorationStyle, rng_seed: int) -> Dictionary[Texture2D, PackedVector2Array]:
	var placements: Dictionary[Texture2D, PackedVector2Array] = {}
	var eroded: Array[PackedVector2Array] = Geometry2D.offset_polygon(outer, -style.edge_buffer)
	if eroded.is_empty() or eroded.front().size() < 3:
		return placements
	
	var grid: ScatterGrid = ScatterGrid.new(outer, eroded.front(), holes, style, rng_seed)
	if grid.cells <= 0:
		return placements
	
	if grid.expected_hits >= style.max_count * SURE_CAP:
		return _scatter_shuffled(grid, rng_seed)
	
	for row: int in range(grid.first_row, grid.last_row):
		var span: Vector2i = grid.row_span(row)
		for column: int in range(span.x, span.y):
			if grid.visit(row, column, placements):
				if row < grid.last_row - 1 or column < span.y - 1:
					return _scatter_shuffled(grid, rng_seed)
				return placements
	
	return placements


func _scatter_shuffled(grid: ScatterGrid, rng_seed: int) -> Dictionary[Texture2D, PackedVector2Array]:
	var placements: Dictionary[Texture2D, PackedVector2Array] = {}
	grid.reset()
	var cells: PackedVector2Array = PackedVector2Array()
	for row: int in range(grid.first_row, grid.last_row):
		var span: Vector2i = grid.row_span(row)
		for column: int in range(span.x, span.y):
			cells.append(Vector2(column, row))
	
	var order: RandomNumberGenerator = RandomNumberGenerator.new()
	order.seed = rng_seed ^ HASH_ORDER
	for i: int in cells.size():
		var j: int = order.randi_range(i, cells.size() - 1)
		var cell: Vector2 = cells.get(j)
		cells.set(j, cells.get(i))
		if grid.visit(int(cell.y), int(cell.x), placements):
			break
	
	return placements


func _draw_placements(placements: Dictionary[Texture2D, PackedVector2Array]) -> void:
	for texture: Texture2D in placements:
		var size: Vector2 = Vector2(texture.get_size())
		var item: RID = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(item, get_canvas_item())
		RenderingServer.canvas_item_set_default_texture_filter(item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
		for point: Vector2 in placements[texture]:
			RenderingServer.canvas_item_add_texture_rect(item, Rect2(point - size * 0.5, size), texture.get_rid())
		_canvas_items.append(item)


func _set_visible(shown: bool) -> void:
	for item: RID in _canvas_items:
		RenderingServer.canvas_item_set_visible(item, shown)


func _clear() -> void:
	for item: RID in _canvas_items:
		RenderingServer.free_rid(item)
	_canvas_items.clear()


class SpatialHash:
	const CELL_SIZE: float = 64.0
	
	var _cells: Dictionary[Vector2i, Array] = {}
	
	
	func insert(point: Vector2, half_size: Vector2) -> void:
		_cells.get_or_add(_key(point), []).append(Rect2(point - half_size, half_size * 2.0))
	
	
	func overlaps(point: Vector2, half_size: Vector2) -> bool:
		var rect: Rect2 = Rect2(point - half_size, half_size * 2.0)
		var center: Vector2i = _key(point)
		for y: int in range(-1, 2):
			for x: int in range(-1, 2):
				for other: Rect2 in _cells.get(center + Vector2i(x, y), []):
					if rect.intersects(other):
						return true
		
		return false
	
	
	func _key(point: Vector2) -> Vector2i:
		return Vector2i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE))


class ScatterGrid:
	var cells: int = 0
	var expected_hits: float = 0.0
	var first_row: int = 0
	var last_row: int = 0
	var first_column: int = 0
	var last_column: int = 0
	
	var _inner: PackedVector2Array
	var _holes: Array[PackedVector2Array] = []
	var _max_count: int
	var _seed: int
	var _origin: Vector2
	var _cell_size: float
	var _reach: Rect2
	var _textures: Array[Texture2D] = []
	var _weights: PackedFloat64Array = PackedFloat64Array()
	var _half_sizes: PackedVector2Array = PackedVector2Array()
	var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var _spatial_hash: SpatialHash = SpatialHash.new()
	var _placed: int = 0
	
	
	func _init(outer: PackedVector2Array, inner: PackedVector2Array, holes: Array[PackedVector2Array], style: PolygonDecorationStyle, rng_seed: int) -> void:
		_inner = inner
		_max_count = style.max_count
		_seed = rng_seed
		for hole: PackedVector2Array in holes:
			var grown: Array[PackedVector2Array] = Geometry2D.offset_polygon(hole, style.edge_buffer)
			if not grown.is_empty() and grown.front().size() >= 3:
				_holes.append(grown.front())
		for texture: Texture2D in style.weightmap:
			_textures.append(texture)
			_weights.append(style.weightmap.get(texture))
			_half_sizes.append(Vector2(texture.get_size()) * 0.5 if texture else Vector2.ZERO)
		
		var bounds: Rect2 = TerrainPolygon.get_bounds(outer)
		var area: float = bounds.size.x * bounds.size.y
		cells = int(area / 10000.0 * style.density)
		if cells <= 0:
			return
		
		_origin = bounds.position
		_cell_size = sqrt(area / float(cells))
		_reach = TerrainPolygon.get_bounds(inner)
		var reach: Rect2 = _reach
		var rows: int = maxi(1, ceili(bounds.size.y / _cell_size))
		var columns: int = maxi(1, ceili(bounds.size.x / _cell_size))
		first_row = clampi(floori((reach.position.y - _origin.y) / _cell_size) - 1, 0, rows)
		last_row = clampi(floori((reach.end.y - _origin.y) / _cell_size) + 2, first_row, rows)
		first_column = clampi(floori((reach.position.x - _origin.x) / _cell_size) - 1, 0, columns)
		last_column = clampi(floori((reach.end.x - _origin.x) / _cell_size) + 2, first_column, columns)
		var inside: float = absf(TerrainPolygon.signed_area(inner))
		for hole: PackedVector2Array in _holes:
			inside -= absf(TerrainPolygon.signed_area(hole))
		var miss: float = 1.0
		for index: int in _textures.size():
			if _textures.get(index):
				miss *= 1.0 - clampf(_weights.get(index) / 100.0, 0.0, 1.0)
		expected_hits = maxf(inside, 0.0) * 0.5 / (_cell_size * _cell_size) * (1.0 - miss)
	
	
	func reset() -> void:
		_spatial_hash = SpatialHash.new()
		_placed = 0
	
	
	func row_span(row: int) -> Vector2i:
		var top: float = _origin.y + row * _cell_size
		var band: PackedVector2Array = PackedVector2Array(
				[
					Vector2(_reach.position.x - 1.0, top - 1.0),
					Vector2(_reach.end.x + 1.0, top - 1.0),
					Vector2(_reach.end.x + 1.0, top + _cell_size + 1.0),
					Vector2(_reach.position.x - 1.0, top + _cell_size + 1.0),
				]
		)
		var low: float = INF
		var high: float = -INF
		for part: PackedVector2Array in Geometry2D.intersect_polygons(_inner, band):
			for point: Vector2 in part:
				low = minf(low, point.x)
				high = maxf(high, point.x)
		if low > high:
			return Vector2i(first_column, first_column)
		
		return Vector2i(
				clampi(floori((low - _origin.x) / _cell_size) - 1, first_column, last_column),
				clampi(floori((high - _origin.x) / _cell_size) + 2, first_column, last_column)
		)
	
	
	func visit(row: int, column: int, placements: Dictionary[Texture2D, PackedVector2Array]) -> bool:
		var cell_seed: int = _seed ^ (row * HASH_X) ^ (column * HASH_Y)
		var winners: int = 0
		for index: int in _textures.size():
			if _textures.get(index) == null:
				continue
			
			_rng.seed = cell_seed ^ (index * HASH_TEXTURE)
			if _rng.randf() * 100.0 <= _weights.get(index):
				winners |= 1 << index
		if winners == 0:
			return false
		
		_rng.seed = cell_seed
		var point: Vector2 = (
				_origin
				+ Vector2(column, row) * _cell_size
				+ Vector2(_rng.randf(), _rng.randf()) * _cell_size
		)
		if not Geometry2D.is_point_in_polygon(point, _inner):
			return false
		
		for hole: PackedVector2Array in _holes:
			if Geometry2D.is_point_in_polygon(point, hole):
				return false
		
		for index: int in _textures.size():
			if winners & (1 << index) == 0:
				continue
			
			var half_size: Vector2 = _half_sizes.get(index)
			if _spatial_hash.overlaps(point, half_size):
				continue
			
			_spatial_hash.insert(point, half_size)
			placements.get_or_add(_textures.get(index), PackedVector2Array()).append(point)
			_placed += 1
		
		return _placed >= _max_count
