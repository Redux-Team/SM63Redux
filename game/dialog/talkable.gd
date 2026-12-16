class_name Talkable
extends Node2D

signal talk_started
signal page_shown(index: int)
signal talk_finished
signal mood_changed(mood: StringName)
signal talking_changed(talking: bool)

const UNLOCK_DELAY: float = 0.1
const DEFAULT_MOOD: StringName = &"normal"

static var _focused: Talkable
static var _claim: Talkable
static var _claim_distance: float = INF
static var _claim_frame: int = -1

@export_multiline var dialog: String = "":
	set(value):
		dialog = value
		_rebuild()
@export_multiline var text: String = "":
	set(value):
		text = value
		_rebuild()
@export var speaker: String = ""
@export var accent: Color = Color("#4f7fd9")
@export var text_speed: float = 1.0
@export var box_style: StyleBox
@export var text_color: Color = Color.WHITE
@export_range(-10.0, 10.0, 0.1, "degrees") var text_tilt: float = 0.0
@export var text_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
@export var visual: Node2D
@export var stand_at: Marker2D
@export var outline_material: Material = preload("res://util/entity/carry_outline.tres")
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var reach: Vector2 = Vector2(36.0, 32.0)
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var fade_time: float = 0.15
@export_group("Portrait")
@export var portraits: Texture2D
@export var portrait_faces: Dictionary[StringName, int] = {}
@export var portrait_materials: Dictionary[StringName, Material] = {}

var _graph: DialogGraph = DialogGraph.new()
var _returning: bool = false
var _entry: String = ""
var _silent: bool = false
var _level: Level
var _player: Player
var _outline: CompositeOutline
var _glowing: bool = false
var _talking: bool = false
var _mood: StringName = &""
var _tween: Tween


func _ready() -> void:
	_level = Level.of(self)
	if _level == null or visual == null:
		set_process(false)
		return
	
	var sprites: Array[Node] = visual.find_children("*", "Sprite2D", true, false)
	if visual is Sprite2D:
		sprites.append(visual)
	_outline = CompositeOutline.new()
	_outline.root = visual
	for sprite: Node in sprites:
		_outline.sprites.append(sprite as Sprite2D)
	_outline.material = outline_material
	_outline.modulate.a = 0.0
	visual.add_sibling.call_deferred(_outline)


func _process(_delta: float) -> void:
	var frame: int = Engine.get_process_frames()
	if _claim_frame != frame:
		_focused = _claim if _claim_frame == frame - 1 and is_instance_valid(_claim) else null
		_claim = null
		_claim_distance = INF
		_claim_frame = frame
	if _talking:
		return
	
	var player: Player = _level.get_player()
	var near: bool = (
			player != null
			and not _graph.is_empty()
			and not _silent
			and not _level.dialog.is_open()
			and _in_reach(player)
	)
	if near:
		var distance: float = global_position.distance_to(player.global_position)
		if distance < _claim_distance:
			_claim = self
			_claim_distance = distance
	var focused: bool = near and _focused == self
	if focused != _glowing:
		_glow(focused)
	if focused and Input.is_action_just_pressed(&"interact") and _can_start(player):
		_start(player)


func get_portrait(mood: StringName) -> Texture2D:
	if portraits == null or portrait_faces.is_empty():
		return null
	var count: int = 0
	for index: int in portrait_faces.values():
		count = maxi(count, index + 1)
	var width: float = portraits.get_width() / float(count)
	var face: AtlasTexture = AtlasTexture.new()
	face.atlas = portraits
	var index: int = portrait_faces.get(mood, portrait_faces.get(DEFAULT_MOOD, portrait_faces.values().front()))
	face.region = Rect2(width * index, 0.0, width, portraits.get_height())
	return face


func get_mood() -> StringName:
	return _mood


func set_mood(mood: StringName) -> void:
	if mood != _mood:
		_mood = mood
		mood_changed.emit(mood)


func set_talking(talking: bool) -> void:
	talking_changed.emit(talking)


func get_graph() -> DialogGraph:
	return _graph


func get_start() -> String:
	return _graph.get_start(_returning and _entry.is_empty(), _entry)


func get_waiting_mood() -> StringName:
	if _graph == null or _entry.is_empty():
		return &""
	return StringName(_graph.get_start_point(_entry).get("mood", ""))


func end_at(id: String) -> void:
	var end: Dictionary = _graph.get_end(id)
	if end.is_empty():
		return
	if end["start"] == DialogGraph.STOP:
		_silent = true
	else:
		_entry = end["start"]
	mood_changed.emit(_mood)


func is_talking() -> bool:
	return _talking


func _rebuild() -> void:
	_graph = DialogGraph.from_json(dialog) if not dialog.is_empty() else DialogGraph.from_text(text)


func _in_reach(player: Player) -> bool:
	var offset: Vector2 = player.global_position - global_position
	return absf(offset.x) <= reach.x and absf(offset.y) <= reach.y


func _can_start(player: Player) -> bool:
	return (
			player.is_on_floor()
			and _level.dialog != null
			and not _level.dialog.is_busy()
			and not _level.is_world_frozen()
	)


func _start(player: Player) -> void:
	_talking = true
	_player = player
	_glowing = false
	if _tween:
		_tween.kill()
	if _outline:
		_outline.modulate.a = 0.0
	player.controls.locked = true
	player.velocity = Vector2.ZERO
	player.disable()
	player.sprite.flip_h = global_position.x < player.global_position.x
	if stand_at:
		player.start_reading(stand_at.global_position.x)
	_level.set_soft_paused(true)
	get_parent().process_mode = Node.PROCESS_MODE_ALWAYS
	_level.camera.controls_locked = true
	_level.dialog.page_shown.connect(page_shown.emit)
	_level.dialog.closed.connect(_on_dialog_closed, CONNECT_ONE_SHOT)
	talk_started.emit()
	_level.dialog.open(self)


func _glow(shown: bool) -> void:
	_glowing = shown
	if _tween:
		_tween.kill()
	if _outline == null:
		return
	_tween = create_tween().set_parallel()
	_tween.tween_property(_outline, ^"modulate:a", 1.0 if shown else 0.0, fade_time)


func _on_dialog_closed() -> void:
	_level.dialog.page_shown.disconnect(page_shown.emit)
	_level.set_soft_paused(false)
	get_parent().process_mode = Node.PROCESS_MODE_INHERIT
	set_mood(&"")
	_level.camera.controls_locked = false
	if is_instance_valid(_player):
		if stand_at:
			_player.stop_reading()
		_player.enable()
	_talking = false
	_returning = true
	talk_finished.emit()
	await get_tree().create_timer(UNLOCK_DELAY).timeout
	if is_instance_valid(_player) and not _level.dialog.is_open():
		_player.controls.locked = false
