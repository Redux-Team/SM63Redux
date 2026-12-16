class_name LDWindow
extends Panel

signal closing
signal closed

enum Presentation {
	MODAL,
	SHEET,
	DOCK,
}

const ANIM_DURATION: float = 0.18
const START_RATIO: float = 0.7
const START_ROTATION: float = -0.06
const SWITCH_DURATION: float = 0.16
const RESIZE_DURATION: float = 0.14
const SETTLE_MSEC: int = 60
const SCROLLBAR_GAP: int = 10
const PADDED_META: StringName = &"ld_scroll_padded"

@export var fade: Control
@export var frame: PanelContainer
@export var content: Container
@export var scroll: ScrollContainer
@export var title_plate: Control
@export var title_margin: MarginContainer
@export var title_space: int = 18
@export var title_label: Label
@export var close_button: BaseButton
@export var backdrop: BlurRect
@export var dock_backdrop: BlurRect
@export var backdrop_tint: Color = Color(0.0, 0.0, 0.0, 0.4)
@export var screen_margin: float = 16.0
@export var side_area: Control
@export var dock_area: Control
@export var bottom_area: Control

var ui_scale: float = 1.0
var _view_scale: Vector2 = Vector2.ONE
var _fit: float = 1.0
var _backdrop_weight: float = 0.0
var _dim: float = 1.0
var _open: bool = false
var _presentation: Presentation = Presentation.MODAL
var _rail_focus: bool = false
var _tween: Tween
var _resize_tween: Tween
var _fit_queued: bool = false
var _settle_at: int = 0


func _enter_tree() -> void:
	get_viewport().size_changed.connect(_on_viewport_resized)
	if is_node_ready():
		_on_viewport_resized()


func _ready() -> void:
	visible = false
	close_button.pressed.connect(close)
	content.minimum_size_changed.connect(queue_fit)
	backdrop.gui_input.connect(_on_backdrop_input)
	dock_backdrop.gui_input.connect(_on_backdrop_input)
	_set_backdrop(0.0)
	set_process(false)
	_release_scrollbars(scroll)


func _process(_delta: float) -> void:
	_set_backdrop(_backdrop_weight * _dim)
	if is_sheet():
		frame.position = _sheet_position()


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_on_viewport_resized)


func is_open() -> bool:
	return _open


func set_title(title: String) -> void:
	title_label.text = title
	title_plate.visible = not title.is_empty()
	title_margin.add_theme_constant_override(&"margin_top", title_space if title_plate.visible else 0)


func show_view(view: Control, title: String, view_scale: Vector2, dim: bool = true, presentation: Presentation = Presentation.MODAL, rail_focus: bool = false) -> void:
	var dim_weight: float = 1.0 if dim and _blurs(presentation) else 0.0
	if not (_open and view.get_parent() == content and view.visible):
		SFX.play(SFX.LD_OPEN)
	if _open and presentation == _presentation and rail_focus == _rail_focus:
		create_tween().tween_property(self, ^"_dim", dim_weight, LDUi.duration(SWITCH_DURATION))
		_switch(view, title, view_scale)
		return
	
	_presentation = presentation
	_rail_focus = rail_focus
	backdrop.mouse_filter = _blocking(presentation == Presentation.MODAL and not rail_focus)
	dock_backdrop.mouse_filter = _blocking(_behind_rail() and presentation != Presentation.SHEET)
	_dim = dim_weight
	_open = true
	_apply(view, title, view_scale)
	visible = true
	set_process(true)
	frame.scale = _target_scale() * START_RATIO
	frame.rotation = START_ROTATION
	fade.modulate = Color.TRANSPARENT
	_animate(_target_scale(), 0.0, Color.WHITE, 1.0 if _blurs(presentation) else 0.0)


func close() -> void:
	if not _open:
		return
	
	_open = false
	dock_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	SFX.play(SFX.LD_CLOSE)
	closing.emit()
	_animate(_target_scale() * START_RATIO, -START_ROTATION, Color.TRANSPARENT, 0.0).finished.connect(_on_closed)


func is_sheet() -> bool:
	return _open and _presentation != Presentation.MODAL


func is_bottom_sheet() -> bool:
	var screen: Vector2 = get_viewport_rect().size
	return screen.y > screen.x


func get_chrome_size() -> Vector2:
	return frame.get_theme_stylebox(&"panel").get_minimum_size() + Vector2(0.0, title_space)


func get_sheet_content_size(presentation: Presentation) -> Vector2:
	var chrome: Vector2 = frame.get_theme_stylebox(&"panel").get_minimum_size()
	return _sheet_rect(presentation).size / ui_scale - chrome - Vector2(0.0, title_space)


func adopt(view: Control) -> void:
	if view.get_parent() == content:
		return
	
	view.visible = false
	view.reparent(content, false)
	_release_scrollbars(view)


func queue_fit() -> void:
	if _open and not _fit_queued:
		_fit_queued = true
		_flush_fit.call_deferred()


func fit() -> void:
	if _presentation != Presentation.MODAL:
		var rect: Rect2 = _sheet_rect(_presentation)
		_fit = 1.0
		scroll.custom_minimum_size = Vector2(0.0, get_sheet_content_size(_presentation).y)
		frame.size = rect.size / ui_scale
		frame.pivot_offset = frame.size / 2.0
		frame.position = _sheet_position()
		if _tween == null or not _tween.is_running():
			frame.scale = _target_scale()
		return
	
	var target: float = content.get_combined_minimum_size().y
	if (
			Time.get_ticks_msec() >= _settle_at
			and LDUi.animates()
			and not is_equal_approx(target, scroll.custom_minimum_size.y)
	):
		_resize_to(target)
	else:
		_set_height(target)


func _set_height(height: float) -> void:
	if _resize_tween and _resize_tween.is_valid():
		_resize_tween.kill()
	_apply_height(height)


func _resize_to(height: float) -> void:
	if _resize_tween and _resize_tween.is_valid():
		_resize_tween.kill()
	
	_resize_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_resize_tween.tween_method(_apply_height, scroll.custom_minimum_size.y, height, RESIZE_DURATION)


func _apply_height(height: float) -> void:
	var screen: Vector2 = get_viewport_rect().size
	var available: Vector2 = screen - Vector2.ONE * screen_margin * 2.0
	scroll.custom_minimum_size.y = minf(height, available.y / ui_scale - get_chrome_size().y)
	frame.reset_size()
	_fit = minf(ui_scale, minf(available.x / frame.size.x, available.y / frame.size.y))
	frame.pivot_offset = frame.size / 2.0
	frame.position = ((screen - frame.size) / 2.0).round()
	if _tween == null or not _tween.is_running():
		frame.scale = _target_scale()


func _apply(view: Control, title: String, view_scale: Vector2) -> void:
	adopt(view)
	_release_scrollbars(view)
	
	for child: Node in content.get_children():
		(child as Control).visible = child == view
	
	set_title(title)
	_view_scale = view_scale
	_settle_at = Time.get_ticks_msec() + SETTLE_MSEC
	fit()
	fit.call_deferred()


func _switch(view: Control, title: String, view_scale: Vector2) -> void:
	if view.get_parent() == content and view.visible:
		return
	
	if not LDUi.animates():
		_apply(view, title, view_scale)
		return
	
	if _tween and _tween.is_valid():
		_tween.kill()
	
	_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(fade, ^"modulate", Color.TRANSPARENT, SWITCH_DURATION / 2.0)
	_tween.tween_callback(_apply.bind(view, title, view_scale))
	_tween.tween_property(fade, ^"modulate", Color.WHITE, SWITCH_DURATION / 2.0)


func _animate(target_scale: Vector2, target_rotation: float, target_modulate: Color, backdrop_weight: float) -> Tween:
	if _tween and _tween.is_valid():
		_tween.kill()
	
	var duration: float = LDUi.duration(ANIM_DURATION)
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(frame, ^"scale", target_scale, duration)
	_tween.tween_property(frame, ^"rotation", target_rotation, duration)
	_tween.tween_property(fade, ^"modulate", target_modulate, duration).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(self, ^"_backdrop_weight", backdrop_weight, duration * 1.5).set_trans(Tween.TRANS_CUBIC)
	return _tween


func _blurs(presentation: Presentation) -> bool:
	return presentation != Presentation.SHEET


func _sheet_rect(presentation: Presentation) -> Rect2:
	if is_bottom_sheet():
		return bottom_area.get_global_rect()
	
	return (dock_area if presentation == Presentation.DOCK else side_area).get_global_rect()


func _sheet_position() -> Vector2:
	var rect: Rect2 = _sheet_rect(_presentation)
	var corner: Vector2 = Vector2(rect.end.x - frame.size.x * ui_scale, rect.position.y)
	return corner - frame.pivot_offset * (1.0 - ui_scale)


func _set_backdrop(weight: float) -> void:
	var docked: bool = _behind_rail()
	_blur(backdrop, 0.0 if docked else weight)
	_blur(dock_backdrop, weight if docked else 0.0)


func _behind_rail() -> bool:
	return _presentation == Presentation.DOCK or _rail_focus


func _blur(rect: BlurRect, weight: float) -> void:
	rect.blur_strength = 5.0 * weight
	rect.tint = Color(backdrop_tint, backdrop_tint.a * weight)


func _blocking(blocks: bool) -> Control.MouseFilter:
	return Control.MOUSE_FILTER_STOP if blocks else Control.MOUSE_FILTER_IGNORE


func _release_scrollbars(view: Control) -> void:
	var scrolls: Array[Node] = view.find_children("*", "ScrollContainer", true, false)
	if view is ScrollContainer:
		scrolls.append(view)
	
	for found: Node in scrolls:
		var container: ScrollContainer = found as ScrollContainer
		GDSS.disable_gdss(container.get_v_scroll_bar())
		GDSS.disable_gdss(container.get_h_scroll_bar())
		_pad_scroll(container)


func _pad_scroll(container: ScrollContainer) -> void:
	var child: Control = container.get_child(0) as Control if container.get_child_count() > 0 else null
	if child == null or container.has_meta(PADDED_META):
		return
	
	container.set_meta(PADDED_META, true)
	var pad: MarginContainer = MarginContainer.new()
	pad.size_flags_horizontal = child.size_flags_horizontal
	pad.size_flags_vertical = child.size_flags_vertical
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	container.add_child(pad)
	container.move_child(pad, child.get_index())
	child.reparent(pad, false)
	var bar: VScrollBar = container.get_v_scroll_bar()
	var sync: Callable = func() -> void:
		pad.add_theme_constant_override(&"margin_right", SCROLLBAR_GAP if bar.visible else 0)
	bar.visibility_changed.connect(sync)
	sync.call()


func _target_scale() -> Vector2:
	if _presentation != Presentation.MODAL:
		return Vector2.ONE * ui_scale
	
	return _view_scale * _fit


func _flush_fit() -> void:
	_fit_queued = false
	if _open:
		fit()


func _on_viewport_resized() -> void:
	if _open:
		fit.call_deferred()


func _on_closed() -> void:
	visible = false
	set_process(false)
	closed.emit()


func _on_backdrop_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button and button.pressed:
		close()
