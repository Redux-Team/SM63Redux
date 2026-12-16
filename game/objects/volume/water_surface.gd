class_name WaterSurface
extends Node2D

const SHADER: Shader = preload("res://game/objects/volume/water_surface.gdshader")
const SIMPLE_SHADER: Shader = preload("res://game/objects/volume/water_surface_simple.gdshader")
const REST_THRESHOLD: float = 0.05
const VIEW_MARGIN: float = 64.0
const META: StringName = &"water_surface"

@export var shape: PolygonShape
@export var surface: PolygonSurface
@export var area: Area2D
@export var body: CollisionObject2D
@export var back_buffer: BackBufferCopy
@export_group("Band", "band_")
@export var band_texture: Texture2D
@export_custom(PROPERTY_HINT_NONE, "suffix:px/s") var band_scroll: float = 0.0
@export_group("Deform", "deform_")
@export var deform_texture: Texture2D
@export var deform_strength: float = 0.003
@export var deform_scale: float = 0.003
@export var deform_speed: float = 0.06
@export_group("Ripple", "ripple_")
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var ripple_amplitude: float = 1.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var ripple_wavelength: float = 32.0
@export_custom(PROPERTY_HINT_NONE, "suffix:Hz") var ripple_speed: float = 1.0
@export_group("Waves")
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var column_size: float = 4.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var corner_taper: float = 8.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var max_height: float = 12.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px/s") var wave_speed: float = 150.0
@export var stiffness: float = 20.0
@export var damping: float = 6.0
@export_group("Bodies")
@export var splash_strength: float = 0.8
@export var wake_strength: float = 0.4
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var splash_width: float = 24.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var reach: float = 32.0

var _rows: Array[Row] = []
var _rings: Array[Ring] = []
var _strips: Array[PackedVector2Array] = []
var _calm: bool = true
var _headroom: float = 0.0
var _image: Image
var _texture: ImageTexture = ImageTexture.new()
var _heights: Image
var _height_texture: ImageTexture = ImageTexture.new()
var _width: int = 1
var _bounds: Rect2
var _material: ShaderMaterial = ShaderMaterial.new()
var _editor: bool = false
var _effects: int = -1
var _flat: bool = false
var _fill_color: Color = Color.WHITE
var _band_rect: Rect2i
var _authored_band_scroll: float = 0.0
var _authored_ripple_amplitude: float = 0.0
var _authored_max_height: float = 0.0


static func of(collider: Object) -> WaterSurface:
	return collider.get_meta(META) as WaterSurface if collider and collider.has_meta(META) else null


static func _velocity_of(body: Node2D) -> Vector2:
	if body is CharacterBody2D:
		return (body as CharacterBody2D).velocity
	if body is RigidBody2D:
		return (body as RigidBody2D).linear_velocity
	
	return Vector2.ZERO


static func _axis_of(normal: Vector2) -> Vector2:
	if absf(normal.y) >= absf(normal.x):
		return Vector2(0.0, signf(normal.y))
	
	return Vector2(signf(normal.x), 0.0)


func _ready() -> void:
	set_physics_process(false)
	var object: GameObject = GameObject.of(self)
	_editor = object != null and object.context == GameObject.Context.EDITOR
	_authored_band_scroll = band_scroll
	_authored_ripple_amplitude = ripple_amplitude
	_authored_max_height = max_height
	if band_texture:
		_band_rect = band_texture.get_image().get_used_rect()
	shape.changed.connect(_rebuild)
	surface.style_changed.connect(_apply_fill)
	if is_instance_valid(area):
		area.body_entered.connect(_on_body_crossed)
		area.body_exited.connect(_on_body_crossed)
	if is_instance_valid(body):
		body.set_meta(META, self)
	if not _editor:
		Settings.graphics.effects_changed.connect(_apply_effects)
	_apply_effects()


func _physics_process(delta: float) -> void:
	if not _is_in_view():
		if not _calm:
			_settle()
		set_physics_process(area.has_overlapping_bodies())
		return
	
	for body: Node2D in area.get_overlapping_bodies():
		if body.can_process():
			disturb(body.global_position, _velocity_of(body), 0.0, wake_strength * delta)
	
	if _calm:
		set_physics_process(area.has_overlapping_bodies())
		return
	
	var steps: int = ceili(wave_speed * delta / column_size / 0.7)
	var speed: float = wave_speed / column_size
	var energy: float = 0.0
	for ring: Ring in _rings:
		for i: int in steps:
			energy = maxf(energy, ring.step(delta / steps, speed, stiffness, damping, max_height))
	
	if energy < REST_THRESHOLD:
		_settle()
	else:
		_upload()


func _draw() -> void:
	if _flat:
		_draw_flat()
		return
	for piece: PackedVector2Array in shape.get_pieces():
		draw_colored_polygon(piece, Color.WHITE)
	for strip: PackedVector2Array in _strips:
		var outside: PackedVector2Array = PackedVector2Array()
		outside.resize(strip.size())
		outside.fill(Vector2.ONE)
		draw_colored_polygon(strip, Color.WHITE, outside)


func disturb(global_point: Vector2, velocity: Vector2, push: float, drag: float) -> void:
	if _flat:
		return
	var point: Vector2 = shape.get_global_transform().affine_inverse() * global_point
	var target: Row = null
	var nearest: float = reach
	for row: Row in _rows:
		var distance: float = absf(row.depth_at(point))
		if row.covers(point) and distance <= nearest:
			target = row
			nearest = distance
	
	if target == null:
		return
	
	var force: float = velocity.dot(-target.normal) * push + absf(velocity.dot(target.normal.orthogonal())) * drag
	if is_zero_approx(force):
		return
	
	target.push(point, maxf(splash_width / column_size * 0.5, 1.0), force)
	_calm = false
	set_physics_process(true)


func _apply_effects() -> void:
	var effects: SettingsCategoryGraphics.Effects = Settings.graphics.effects()
	if effects == _effects:
		return
	_effects = effects
	var simple: bool = _editor or effects != SettingsCategoryGraphics.Effects.FULL
	_flat = not _editor and effects == SettingsCategoryGraphics.Effects.MINIMAL
	var still: bool = _editor or _flat
	band_scroll = 0.0 if still else _authored_band_scroll
	ripple_amplitude = 0.0 if still else _authored_ripple_amplitude
	max_height = 0.0 if still else _authored_max_height
	_headroom = ceilf(max_height + ripple_amplitude) + 1.0
	if is_instance_valid(back_buffer):
		back_buffer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED if simple else BackBufferCopy.COPY_MODE_VIEWPORT
	_material.shader = SIMPLE_SHADER if simple else SHADER
	material = null if _flat else _material
	if band_texture:
		_material.set_shader_parameter(&"band_texture", band_texture)
		var start: Vector2i = _band_rect.position
		var size: Vector2i = _band_rect.size
		_material.set_shader_parameter(&"band_rect", Vector4i(start.x, start.y, size.x, size.y))
	_material.set_shader_parameter(&"deform_texture", deform_texture)
	for parameter: StringName in [
			&"band_scroll",
			&"deform_strength",
			&"deform_scale",
			&"deform_speed",
			&"ripple_amplitude",
			&"ripple_wavelength",
			&"ripple_speed",
			&"column_size",
			&"corner_taper",
	]:
		_material.set_shader_parameter(parameter, get(parameter))
	_material.set_shader_parameter(&"headroom", _headroom + 2.0)
	_material.set_shader_parameter(&"surface_data", _texture)
	_material.set_shader_parameter(&"surface_heights", _height_texture)
	_calm = true
	if _flat:
		set_physics_process(false)
	_apply_fill()
	_rebuild()


func _apply_fill() -> void:
	var base: PolygonBaseStyle = surface.get_base_style()
	_fill_color = (base.color if base else Color.WHITE) * surface.fill_color
	_material.set_shader_parameter(&"fill_color", _fill_color)
	if _flat:
		queue_redraw()


func _draw_flat() -> void:
	for piece: PackedVector2Array in shape.get_pieces():
		draw_colored_polygon(piece, _fill_color)
	if band_texture == null or _band_rect.size.y <= 0:
		return
	var origin: Vector2 = global_position.round()
	for row: Row in _rows:
		_draw_band(row, origin)


func _draw_band(row: Row, origin: Vector2) -> void:
	var texture_size: Vector2 = band_texture.get_size()
	var depth: float = _band_rect.size.y
	var side: float = 1.0 if row.normal.x + row.normal.y > 0.0 else -1.0
	var shift: int = roundi(origin.x if row.is_horizontal() else origin.y)
	var top: float = _band_rect.position.y / texture_size.y
	var bottom: float = (_band_rect.position.y + depth) / texture_size.y
	var points: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for along: int in range(floori(row.left), ceili(row.right)):
		var edge: float = floorf(row.rest_at(along + 0.5) + 0.5)
		var far: float = edge - side * depth
		var u: float = _band_rect.position.x + posmod(along + shift, _band_rect.size.x)
		var left_u: float = u / texture_size.x
		var right_u: float = (u + 1.0) / texture_size.x
		var corners: Array[Vector2] = [
			Vector2(along, edge),
			Vector2(along + 1.0, edge),
			Vector2(along + 1.0, far),
			Vector2(along, far),
		]
		var corner_uvs: Array[Vector2] = [
			Vector2(left_u, top),
			Vector2(right_u, top),
			Vector2(right_u, bottom),
			Vector2(left_u, bottom),
		]
		for index: int in [0, 1, 2, 0, 2, 3]:
			points.append(row.from_row(corners.get(index)))
			uvs.append(corner_uvs.get(index))
	if points.is_empty():
		return
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(points.size())
	colors.fill(Color.WHITE)
	RenderingServer.canvas_item_add_triangle_array(
			get_canvas_item(), PackedInt32Array(), points, colors, uvs, PackedInt32Array(), PackedFloat32Array(),
			band_texture.get_rid()
	)


func _rebuild() -> void:
	var bounds: Rect2 = shape.get_local_bounds()
	_bounds = bounds.grow(_headroom)
	_width = ceili(maxf(bounds.size.x, bounds.size.y) / column_size) + 3
	_rows.clear()
	_rings.clear()
	_strips.clear()
	_add_runs(TerrainPolygon.ensure_clockwise(TerrainPolygon.clean_polygon(shape.outer)), bounds, false)
	for hole: PackedVector2Array in shape.holes:
		_add_runs(TerrainPolygon.ensure_counter_clockwise(TerrainPolygon.clean_polygon(hole)), bounds, true)
	var count: int = maxi(_rows.size(), 1)
	var rest: PackedFloat32Array = PackedFloat32Array()
	for row: Row in _rows:
		rest.append_array(row.to_texels(row.rest))
	if rest.is_empty():
		rest.resize(_width)
		rest.fill(0.0)
	_image = Image.create_from_data(_width, count, false, Image.FORMAT_RF, rest.to_byte_array())
	_image.convert(Image.FORMAT_RGBAF)
	for y: int in _rows.size():
		_image.set_pixel(0, y, (_rows.get(y) as Row).get_header())
	_texture.set_image(_image)
	_heights = Image.create_empty(_width, count, false, Image.FORMAT_RF)
	_height_texture.set_image(_heights)
	_material.set_shader_parameter(&"surface_count", _rows.size())
	_upload()
	queue_redraw()


func _add_runs(ring: PackedVector2Array, bounds: Rect2, hole: bool) -> void:
	var count: int = ring.size()
	if count < 3:
		return
	
	var loop: Ring = Ring.new()
	_rings.append(loop)
	var normals: Array[Vector2] = []
	for i: int in count:
		normals.append(_axis_of(TerrainPolygon.edge_normal(ring.get(i), ring.get((i + 1) % count))))
	var start: int = 0
	while start < count - 1 and normals.get(start) == normals.get(posmod(start - 1, count)):
		start += 1
	
	var run: PackedVector2Array = PackedVector2Array([ring.get(start)])
	for k: int in count:
		var i: int = (start + k) % count
		var next: int = (i + 1) % count
		run.append(ring.get(next))
		if k == count - 1 or normals.get(next) != normals.get(i):
			var row: Row = Row.new(run, normals.get(i), bounds, column_size, loop)
			row.pad_to(_width)
			var strip: PackedVector2Array = row.get_strip(_headroom)
			_rows.append(row)
			_strips.append_array(
					Geometry2D.intersect_polygons(strip, ring)
					if hole
					else Geometry2D.clip_polygons(strip, ring)
			)
			run = PackedVector2Array([ring.get(next)])


func _upload() -> void:
	var heights: PackedFloat32Array = PackedFloat32Array()
	for row: Row in _rows:
		heights.append_array(row.to_texels(row.get_heights()))
	if heights.is_empty():
		heights.resize(_width)
		heights.fill(0.0)
	_heights.set_data(_width, _heights.get_height(), false, Image.FORMAT_RF, heights.to_byte_array())
	_height_texture.update(_heights)


func _settle() -> void:
	_calm = true
	for ring: Ring in _rings:
		ring.settle()
	_upload()


func _is_in_view() -> bool:
	var view: Rect2 = get_viewport().get_visible_rect().grow(VIEW_MARGIN)
	return view.intersects(get_global_transform_with_canvas() * _bounds)


func _on_body_crossed(body: Node2D) -> void:
	if _flat:
		return
	disturb(body.global_position, _velocity_of(body), splash_strength, 0.0)
	set_physics_process(true)


class Row:
	var normal: Vector2
	var points: PackedVector2Array
	var origin: float
	var first: int
	var left: float
	var right: float
	var rest: PackedFloat32Array
	var _ring: Ring
	var _offset: int
	var _reversed: bool
	var _column_size: float
	var _lead: PackedFloat32Array
	var _tail: PackedFloat32Array
	
	
	func _init(run: PackedVector2Array, axis: Vector2, bounds: Rect2, column_size: float, ring: Ring) -> void:
		normal = axis
		points = run
		origin = bounds.position.x if is_horizontal() else bounds.position.y
		_column_size = column_size
		var mapped: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in run:
			mapped.append(_to_row(point))
		_reversed = mapped.get(0).x > mapped.get(mapped.size() - 1).x
		if _reversed:
			mapped.reverse()
		left = mapped.get(0).x
		right = mapped.get(mapped.size() - 1).x
		first = floori((left - origin) / column_size)
		var at: int = 0
		for c: int in range(first, ceili((right - origin) / column_size) + 1):
			var x: float = clampf(origin + c * column_size, left, right)
			while at < mapped.size() - 2 and mapped.get(at + 1).x < x:
				at += 1
			var a: Vector2 = mapped.get(at)
			var b: Vector2 = mapped.get(at + 1)
			rest.append(lerpf(a.y, b.y, inverse_lerp(a.x, b.x, x) if b.x != a.x else 0.0))
		_ring = ring
		_offset = ring.extend(rest.size())
	
	
	func is_horizontal() -> bool:
		return normal.y != 0.0
	
	
	func get_header() -> Color:
		var code: int = (0 if is_horizontal() else 2) + (1 if normal.x + normal.y > 0.0 else 0)
		return Color(code, origin, left, right)
	
	
	func get_heights() -> PackedFloat32Array:
		var heights: PackedFloat32Array = _ring.height.slice(_offset, _offset + rest.size())
		if _reversed:
			heights.reverse()
		
		return heights
	
	
	func pad_to(width: int) -> void:
		_lead.resize(first + 1)
		_lead.fill(0.0)
		_tail.resize(maxi(width - first - 1 - rest.size(), 0))
		_tail.fill(0.0)
	
	
	func to_texels(values: PackedFloat32Array) -> PackedFloat32Array:
		return _lead + values + _tail
	
	
	func get_strip(headroom: float) -> PackedVector2Array:
		var strip: PackedVector2Array = points.duplicate()
		for point: Vector2 in TerrainPolygon.reverse_points(points):
			strip.append(point + normal * headroom)
		
		return strip
	
	
	func covers(point: Vector2) -> bool:
		var along: float = _to_row(point).x
		return along >= left and along < right
	
	
	func depth_at(point: Vector2) -> float:
		var mapped: Vector2 = _to_row(point)
		return (normal.x + normal.y) * (rest_at(mapped.x) - mapped.y)
	
	
	func rest_at(along: float) -> float:
		var column: float = clampf(_column_of(along), 0.0, rest.size() - 1.0)
		return lerpf(rest.get(floori(column)), rest.get(ceili(column)), fmod(column, 1.0))
	
	
	func push(point: Vector2, spread: float, force: float) -> void:
		_ring.push(_index_of(_column_of(_to_row(point).x)), spread, force)
	
	
	func _index_of(column: float) -> float:
		return _offset + (rest.size() - 1 - column if _reversed else column)
	
	
	func _column_of(along: float) -> float:
		return (along - origin) / _column_size - first
	
	
	func from_row(point: Vector2) -> Vector2:
		return _to_row(point)
	
	
	func _to_row(point: Vector2) -> Vector2:
		return point if is_horizontal() else Vector2(point.y, point.x)


class Ring:
	const SILENT: float = 0.001
	
	var height: PackedFloat32Array
	var velocity: PackedFloat32Array
	var _low: int = 0
	var _high: int = -1
	
	
	func extend(count: int) -> int:
		var offset: int = height.size()
		height.resize(offset + count)
		velocity.resize(offset + count)
		return offset
	
	
	func push(center: float, spread: float, force: float) -> void:
		var extent: int = ceili(spread * 3.0)
		var from: int = floori(center) - extent
		var to: int = ceili(center) + extent
		for i: int in range(from, to + 1):
			var offset: float = (i - center) / spread
			var index: int = posmod(i, height.size())
			var profile: float = (1.0 - offset * offset) * exp(-offset * offset * 0.5)
			velocity.set(index, velocity.get(index) + force * profile)
		_cover(from if _high < _low else mini(_low, from), to if _high < _low else maxi(_high, to))
	
	
	func step(delta: float, speed: float, stiffness: float, damping: float, limit: float) -> float:
		var count: int = height.size()
		if _high < _low:
			return 0.0
		
		_cover(_low - 1, _high + 1)
		var tension: float = speed * speed
		var energy: float = 0.0
		var first: float = height.get(0)
		var previous: float = height.get(posmod(_low - 1, count))
		var h: float = height.get(_low)
		for i: int in range(_low, _high + 1):
			var next: float = first if i == count - 1 else height.get(i + 1)
			var v: float = velocity.get(i)
			v += ((previous + next - 2.0 * h) * tension - h * stiffness - v * damping) * delta
			velocity.set(i, v)
			energy = maxf(energy, absf(v) + absf(h))
			height.set(i, clampf(h + v * delta, -limit, limit))
			previous = h
			h = next
		while _low <= _high and _silence(_low):
			_low += 1
		while _high >= _low and _silence(_high):
			_high -= 1
		
		return energy
	
	
	func settle() -> void:
		height.fill(0.0)
		velocity.fill(0.0)
		_low = 0
		_high = -1
	
	
	func _silence(index: int) -> bool:
		if absf(height.get(index)) + absf(velocity.get(index)) >= SILENT:
			return false
		
		height.set(index, 0.0)
		velocity.set(index, 0.0)
		return true
	
	
	func _cover(from: int, to: int) -> void:
		var wraps: bool = from < 0 or to >= height.size()
		_low = 0 if wraps else from
		_high = height.size() - 1 if wraps else to
