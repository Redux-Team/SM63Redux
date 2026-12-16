class_name SpinningBlock
extends Prop

@export var rect: Control
@export var body: Node2D

var _level: Level
var _speed: float = 1.0
var _wait: float = 2.0


static func get_degrees(elapsed: float, speed: float, wait: float) -> float:
	if is_zero_approx(speed):
		return 0.0
	
	var cycle: float = 1.0 / absf(speed)
	var wait_cycle: float = cycle + wait
	var phase: float = fmod(elapsed, wait_cycle)
	var base: float = 90.0 * floori(elapsed / wait_cycle) * signf(speed)
	var progress: float = clampf((phase - wait) / cycle, 0.0, 1.0)
	return wrapf(base + 90.0 * signf(speed) * progress, 0.0, 360.0)


func _on_init() -> void:
	_level = Level.of(self)
	_read_properties()


func _on_property_changed(_key: StringName, _value: Variant) -> void:
	_read_properties()


func _physics_process(_delta: float) -> void:
	var elapsed: float = _level.get_time() if _level else Time.get_ticks_msec() / 1000.0
	var degrees: float = get_degrees(elapsed, _speed, _wait)
	rect.rotation_degrees = degrees
	body.rotation_degrees = degrees


func _read_properties() -> void:
	_speed = get_property(&"b_rotate_speed", 1.0)
	_wait = get_property(&"b_wait_time", 2.0)
