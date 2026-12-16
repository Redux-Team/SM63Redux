class_name CompositeOutline
extends Sprite2D

const PAD: int = 2

static var _images: Dictionary[Texture2D, Image] = {}

var root: Node2D
var sprites: Array[Sprite2D] = []

var _signature: Array = []
var _offset: Vector2 = Vector2.ZERO


static func _image_of(source: Texture2D) -> Image:
	if not _images.has(source):
		var image: Image = source.get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		_images[source] = image
	return _images[source]


func _ready() -> void:
	centered = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_refresh()


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	_refresh()
	_follow()


func _follow() -> void:
	var parent: Node2D = get_parent() as Node2D
	if parent == root or parent == null or not is_instance_valid(root):
		position = _offset
	else:
		var to_parent: Transform2D = parent.get_global_transform().affine_inverse()
		transform = to_parent * root.get_global_transform() * Transform2D(0.0, _offset)


func _refresh() -> void:
	var parts: Array[Dictionary] = []
	var signature: Array = []
	var to_root: Transform2D = root.get_global_transform().affine_inverse()
	for sprite: Sprite2D in sprites:
		if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or not sprite.texture:
			continue
		var region: Rect2i = _frame_rect(sprite)
		var corner: Vector2 = (to_root * sprite.get_global_transform()).origin + sprite.offset
		if sprite.centered:
			corner -= Vector2(region.size) / 2.0
		var part: Dictionary = {
			"sprite": sprite,
			"frame": region,
			"corner": Vector2i(corner.round()),
		}
		parts.append(part)
		signature.append_array([sprite.texture, region, part["corner"], sprite.flip_h, sprite.flip_v])
	if signature == _signature:
		return
	
	_signature = signature
	if parts.is_empty():
		texture = null
		return
	
	var bounds: Rect2i = Rect2i(parts[0]["corner"], (parts[0]["frame"] as Rect2i).size)
	for part: Dictionary in parts:
		bounds = bounds.merge(Rect2i(part["corner"], (part["frame"] as Rect2i).size))
	var image: Image = Image.create_empty(bounds.size.x + PAD * 2, bounds.size.y + PAD * 2, false, Image.FORMAT_RGBA8)
	for part: Dictionary in parts:
		var sprite: Sprite2D = part["sprite"]
		var piece: Image = _image_of(sprite.texture).get_region(part["frame"])
		if sprite.flip_h:
			piece.flip_x()
		if sprite.flip_v:
			piece.flip_y()
		var at: Vector2i = (part["corner"] as Vector2i) - bounds.position + Vector2i.ONE * PAD
		image.blend_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), at)
	texture = ImageTexture.create_from_image(image)
	_offset = Vector2(bounds.position - Vector2i.ONE * PAD)
	_follow()


func _frame_rect(sprite: Sprite2D) -> Rect2i:
	var area: Rect2i = (
			Rect2i(sprite.region_rect)
			if sprite.region_enabled
			else Rect2i(Vector2i.ZERO, Vector2i(sprite.texture.get_size()))
	)
	@warning_ignore("integer_division")
	var cell: Vector2i = area.size / Vector2i(maxi(sprite.hframes, 1), maxi(sprite.vframes, 1))
	var column: int = sprite.frame % maxi(sprite.hframes, 1)
	@warning_ignore("integer_division")
	var row: int = sprite.frame / maxi(sprite.hframes, 1)
	return Rect2i(area.position + cell * Vector2i(column, row), cell)
