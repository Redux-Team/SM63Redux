class_name LDSelectionBar
extends LDComponent

const GAP: float = 18.0
const MARGIN: float = 8.0
const FADE_DURATION: float = 0.12

@export var bar: Control
@export var avoid: Array[Control]
@export var move_button: BaseButton
@export var picker: LDLayerPicker

var _shown: bool = false
var _tween: Tween


func _process(_delta: float) -> void:
	if _shown:
		_place()


func _setup() -> void:
	bar.visible = false
	bar.modulate = Color.TRANSPARENT
	editor.object_handler.selection.changed.connect(_refresh)
	LD.bind_button(move_button, _pick_layer)
	_refresh()


func _refresh() -> void:
	_set_shown(not editor.object_handler.selection.is_empty())


func _set_shown(shown: bool) -> void:
	if shown == _shown:
		return
	
	_shown = shown
	if _tween and _tween.is_valid():
		_tween.kill()
	
	if shown:
		bar.visible = true
		bar.reset_size()
		_place()
	
	var duration: float = FADE_DURATION if Settings.ui.animations.current_value else 0.0
	_tween = create_tween()
	_tween.tween_property(bar, ^"modulate", Color.WHITE if shown else Color.TRANSPARENT, duration)
	if not shown:
		_tween.tween_callback(bar.hide)


func _place() -> void:
	var hud: Control = bar.get_parent() as Control
	var screen: Rect2 = (
			editor.world.get_canvas_transform()
			* editor.object_handler.selection.get_global_bounds()
	)
	var to_hud: Transform2D = hud.get_global_transform().affine_inverse()
	var rect: Rect2 = to_hud * screen
	var limit: Vector2 = hud.size - bar.size - Vector2.ONE * MARGIN
	var window: LDWindow = editor.interface_handler.window
	if window.is_sheet():
		var sheet: Rect2 = to_hud * window.frame.get_global_rect()
		if window.is_bottom_sheet():
			limit.y = minf(limit.y, sheet.position.y - bar.size.y - MARGIN)
		else:
			limit.x = minf(limit.x, sheet.position.x - bar.size.x - MARGIN)
	
	var above: float = rect.position.y - GAP - bar.size.y
	var spot: Vector2 = Vector2(
			clampf(rect.get_center().x - bar.size.x / 2.0, MARGIN, limit.x),
			clampf(above if above >= MARGIN else rect.end.y + GAP, MARGIN, limit.y),
	)
	for control: Control in avoid:
		var blocked: Rect2 = to_hud * control.get_global_rect()
		if not control.is_visible_in_tree() or not blocked.intersects(Rect2(spot, bar.size)):
			continue
		
		spot.x = (
				blocked.end.x + MARGIN
				if blocked.get_center().x < hud.size.x / 2.0
				else blocked.position.x - bar.size.x - MARGIN
		)
	
	bar.position = spot.round()


func _pick_layer() -> void:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	picker.open(
			move_button,
			func(layer: LevelLayer) -> void: editor.object_handler.move_to_layer(objects, layer),
			_accepts.bind(objects),
			editor.level_handler.active_area.get_layer_of(objects.back()),
	)


func _accepts(layer: LevelLayer, objects: Array[GameObject]) -> bool:
	for object: GameObject in objects:
		if editor.object_handler.can_move_to_layer(object, layer):
			return true
	
	return false
