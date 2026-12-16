@abstract class_name MoodyNPC
extends Node2D

const TURN_REACH: float = 96.0
const GRAVITY: float = 900.0
const MAX_FALL_SPEED: float = 480.0
const FLOOR_MASK: int = 2050
const FLOOR_PROBE: float = 4.0

@export var body: Sprite2D
@export var head: Sprite2D
@export var talkable: Talkable
@export var head_sheet: Texture2D
@export var faces: Dictionary[StringName, int] = {}
@export var expression: StringName = &"":
	set(value):
		expression = value
		if is_node_ready():
			_show_face()
@export var head_bob: PackedInt32Array = [0]
@export_custom(PROPERTY_HINT_NONE, "suffix:fps") var idle_fps: float = 6.0
@export var fall_body: Texture2D
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var feet: float = 16.0
@export var gravity_enabled: bool = true:
	set(value):
		gravity_enabled = value
		if is_node_ready():
			set_physics_process(_level != null and gravity_enabled)

var _level: Level
var _clock: float = 0.0
var _talking: bool = false
var _conversing: bool = false
var _mood: StringName = &""
var _fall_speed: float = 0.0
var _falling: bool = false
var _idle_body: Texture2D
var _idle_frames: int = 1


func _ready() -> void:
	_level = Level.of(self)
	set_process(_level != null)
	set_physics_process(_level != null and gravity_enabled)
	_idle_body = body.texture
	_idle_frames = body.hframes
	talkable.mood_changed.connect(_show_face.unbind(1))
	talkable.talk_started.connect(_set_conversing.bind(true))
	talkable.talk_finished.connect(_set_conversing.bind(false))
	talkable.talking_changed.connect(
			func(talking: bool) -> void:
				_talking = talking
				_show_face()
	)
	_show_face()


func _process(delta: float) -> void:
	if _level.is_world_frozen():
		return
	
	_clock += delta
	body.frame = int(_clock * idle_fps) % body.hframes
	_animate(delta)
	head.position = Vector2(0.0, head_bob[body.frame % head_bob.size()]) + _head_offset()
	var player: Player = _level.get_player()
	if player and absf(player.global_position.x - global_position.x) <= TURN_REACH:
		_face(player.global_position.x < global_position.x)


func _physics_process(delta: float) -> void:
	if _level.is_time_stopped():
		return
	
	var foot: Vector2 = global_position + Vector2(0.0, feet * global_scale.y)
	var reach: float = maxf(_fall_speed, GRAVITY * delta) * delta
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			foot - Vector2(0.0, FLOOR_PROBE), foot + Vector2(0.0, reach + 1.0), FLOOR_MASK
	)
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position.y += hit.get("position").y - foot.y
		_fall_speed = 0.0
		_set_falling(false)
		return
	_fall_speed = minf(_fall_speed + GRAVITY * delta, MAX_FALL_SPEED)
	global_position.y += _fall_speed * delta
	_set_falling(true)


func _set_falling(falling: bool) -> void:
	if falling == _falling or fall_body == null:
		_falling = falling
		return
	_falling = falling
	body.texture = fall_body if falling else _idle_body
	body.hframes = 1 if falling else _idle_frames
	body.frame = 0


func set_pose(pose: String) -> void:
	expression = StringName(pose)


func _usual() -> StringName:
	if faces.has(Talkable.DEFAULT_MOOD):
		return Talkable.DEFAULT_MOOD
	return faces.keys().front() if not faces.is_empty() else &""


func _set_conversing(conversing: bool) -> void:
	_conversing = conversing
	_show_face()


func _show_face() -> void:
	_mood = talkable.get_mood()
	if not faces.has(_mood):
		_mood = _usual()
		if not _conversing:
			var waiting: StringName = talkable.get_waiting_mood()
			_mood = waiting if faces.has(waiting) else expression if faces.has(expression) else _usual()
	_wear_face()


func _wear_face() -> void:
	head.texture = head_sheet
	@warning_ignore("integer_division")
	head.hframes = maxi(head_sheet.get_width() / head_sheet.get_height(), 1)
	head.frame = faces.get(_mood, 0)


func _animate(_delta: float) -> void:
	pass


func _head_offset() -> Vector2:
	return Vector2.ZERO


func _face(flipped: bool) -> void:
	body.flip_h = flipped
	head.flip_h = flipped
