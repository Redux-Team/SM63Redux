@tool
class_name LevelBackground
extends Background

const PRESETS_ROOT: String = "res://game/backgrounds/"
const DEFAULT_PRESET: StringName = &"mushroom_hills"
const PREVIEW_SIZE: Vector2i = Vector2i(640, 360)
const THUMBNAIL_SIZE: Vector2i = Vector2i(256, 144)
const MAX_DATA_THUMBNAILS: int = 32

static var _presets: Dictionary[StringName, Dictionary] = {}
static var _thumbnails: Dictionary[StringName, Texture2D] = {}
static var _data_thumbnails: Dictionary[int, Texture2D] = {}
static var _pending: Dictionary[int, bool] = {}
static var _rendering: bool = false


static func get_preset_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for file: String in ResourceLoader.list_directory(PRESETS_ROOT):
		if file.get_extension() == "tscn":
			ids.append(StringName(file.get_basename()))
	
	return ids


static func get_preset_name(id: StringName) -> String:
	return String(id).capitalize()


static func load_preset(id: StringName) -> Dictionary:
	if not _presets.has(id):
		var scene: PackedScene = load(PRESETS_ROOT.path_join("%s.tscn" % id)) as PackedScene
		var root: Background = scene.instantiate() as Background if scene else null
		_presets[id] = encode(root) if root else {}
		if root:
			root.free()
	
	return (_presets[id] as Dictionary).duplicate(true)


static func get_thumbnail(id: StringName) -> Texture2D:
	return _thumbnails.get(id)


static func render_thumbnails(host: Node) -> void:
	if _rendering:
		return
	
	_rendering = true
	for id: StringName in get_preset_ids():
		if not _thumbnails.has(id) and is_instance_valid(host):
			_thumbnails[id] = await render_thumbnail(host, load_preset(id))
	_rendering = false


static func thumbnail_for(host: Node, data: Dictionary, on_ready: Callable) -> Texture2D:
	var resolved: Dictionary = resolve(data)
	var key: int = hash(resolved)
	if _data_thumbnails.has(key):
		var cached: Texture2D = _data_thumbnails.get(key)
		_data_thumbnails.erase(key)
		_data_thumbnails.set(key, cached)
		return cached
	
	if not _pending.has(key):
		_pending[key] = true
		_store_thumbnail(host, resolved, key, on_ready)
	return null


static func render_thumbnail(host: Node, data: Dictionary) -> Texture2D:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = PREVIEW_SIZE
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var preview: LevelBackground = LevelBackground.new()
	preview.apply_data(data)
	viewport.add_child(preview)
	host.add_child(viewport)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(viewport):
		return null
	
	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()
	image.resize(THUMBNAIL_SIZE.x, THUMBNAIL_SIZE.y, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)


static func resolve(data: Dictionary) -> Dictionary:
	return data if not data.is_empty() else load_preset(DEFAULT_PRESET)


static func encode(source: Background) -> Dictionary:
	return {
		"texture": ResourceCodec.encode(source.background_texture),
		"autoscroll": source.autoscroll,
		"follow_camera": source.follow_camera,
		"layers": ResourceCodec.encode(source.layers),
	}


static func decode_layers(data: Dictionary) -> Array[BackgroundLayer]:
	var decoded: Array[BackgroundLayer] = []
	for item: Variant in ResourceCodec.decode(data.get("layers", [])):
		if item is BackgroundLayer:
			decoded.append(item)
	
	return decoded


static func _store_thumbnail(host: Node, data: Dictionary, key: int, on_ready: Callable) -> void:
	var texture: Texture2D = await render_thumbnail(host, data)
	_pending.erase(key)
	if texture:
		while _data_thumbnails.size() >= MAX_DATA_THUMBNAILS:
			_data_thumbnails.erase(_data_thumbnails.keys().front())
		_data_thumbnails.set(key, texture)
	if on_ready.is_valid():
		on_ready.call()


func apply_data(data: Dictionary) -> void:
	var resolved: Dictionary = resolve(data)
	_batching = true
	background_texture = ResourceCodec.decode(resolved.get("texture")) as Texture2D
	autoscroll = resolved.get("autoscroll", Vector2.ZERO)
	follow_camera = resolved.get("follow_camera", true)
	layers = decode_layers(resolved)
	_batching = false
	_refresh_background()
