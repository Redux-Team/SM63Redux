class_name LDHotbarSlot
extends Button

signal tapped(slot: LDHotbarSlot)
signal held(slot: LDHotbarSlot)
signal secondary_tapped(slot: LDHotbarSlot)
signal secondary_held(slot: LDHotbarSlot)

const HOLD_TIME: float = 0.55
const PIN_SIZE: float = 9.0
const PIN_INSET: float = 1.0

@export var ring_color: Color = LDStyle.HIGHLIGHT
@export var active_ring_color: Color = Color.WHITE
@export var erase_color: Color = Color("e85a5a")

var index: int = 0
var pin_icon: Texture2D
var pinned: bool = false:
	set(value):
		pinned = value
		queue_redraw()
var _hold: float = -1.0
var _secondary: bool = false


func _ready() -> void:
	set_process(false)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)


func _process(delta: float) -> void:
	_hold += delta
	queue_redraw()
	if _hold >= HOLD_TIME:
		var secondary: bool = _secondary
		_stop_hold()
		(secondary_held if secondary else held).emit(self)


func _draw() -> void:
	if pinned and pin_icon:
		draw_texture_rect(
				pin_icon, Rect2(Vector2(size.x - PIN_SIZE - PIN_INSET, PIN_INSET), Vector2.ONE * PIN_SIZE), false
		)
	
	if _hold > 0.0:
		var radius: float = minf(size.x, size.y) / 2.0 - 2.0
		var color: Color = active_ring_color if GDSS.get_classes(self).has(LDStyle.ACTIVE) else ring_color
		draw_arc(
				size / 2.0, radius, -PI / 2.0, -PI / 2.0 + TAU * _hold / HOLD_TIME, 32,
				erase_color if _secondary else color, 2.0, true
		)


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	
	accept_event()
	if click.pressed:
		_secondary = true
		_hold = 0.0
		set_process(true)
	elif _secondary:
		if _hold >= 0.0:
			secondary_tapped.emit(self)
		_stop_hold()


func _on_button_down() -> void:
	_hold = 0.0
	set_process(true)


func _on_button_up() -> void:
	if _hold >= 0.0:
		tapped.emit(self)
	_stop_hold()


func _stop_hold() -> void:
	_hold = -1.0
	_secondary = false
	set_process(false)
	queue_redraw()
