class_name TouchLayoutEditor
extends CanvasLayer

const LAYER: int = 100
const BACKDROP: Color = Color(0.08, 0.08, 0.1, 0.85)
const BACKDROP_BLUR: float = 6.0
const PANEL_WIDTH: float = 300.0
const DRAG_ALPHA: float = 0.2
const FADE_SPEED: float = 8.0
const DRAWER_TIME: float = 0.18
const DIVIDER: Color = Color(1.0, 1.0, 1.0, 0.16)
const ARROW: Texture2D = preload("res://assets/textures/gui/dropdown_arrow.png")
const NO_SELECTION: String = "Select a Button"
const ALL_BUTTONS: String = "All Buttons"
const SCALE_INFO: Dictionary = {
	"type": TYPE_FLOAT,
	"hint": PROPERTY_HINT_RANGE,
	"hint_string": "50,200,10",
	"format": "%d%%",
}

static var _arrow_up: Texture2D

var _controls: TouchControls
var _card: Control
var _scale: PropertyWidget
var _drawer: Control
var _drawer_content: Control
var _tab: Button
var _expanded: bool = false
var _tween: Tween
var _last_tick: int = 0
var _bindings: Array[PropertyBinding] = []
var _originals: Dictionary[SettingsType, Variant] = {}


static func open(tree: SceneTree) -> TouchLayoutEditor:
	var editor: TouchLayoutEditor = TouchLayoutEditor.new()
	tree.root.add_child(editor)
	return editor


func _ready() -> void:
	layer = LAYER
	for setting: SettingsType in _settings():
		_originals.set(setting, setting.value())
	var backdrop: BlurRect = BlurRect.new()
	backdrop.blur_strength = BACKDROP_BLUR
	backdrop.tint = BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_controls = TouchControls.new()
	_controls.editing = true
	_controls.set_anchors_preset(Control.PRESET_FULL_RECT)
	_controls.selection_changed.connect(_refresh)
	add_child(_controls)
	_card = _build_card()
	add_child(_card)
	_last_tick = Time.get_ticks_msec()
	_refresh()


func _process(_delta: float) -> void:
	var tick: int = Time.get_ticks_msec()
	var step: float = (tick - _last_tick) / 1000.0 * FADE_SPEED
	_last_tick = tick
	_card.modulate.a = move_toward(_card.modulate.a, DRAG_ALPHA if _controls.is_dragging() else 1.0, step)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_cancel()


func _settings() -> Array[SettingsType]:
	return [Settings.touch.button_size, Settings.touch.opacity, Settings.touch.snapping]


func _build_card() -> Control:
	var card: PanelContainer = PanelContainer.new()
	GDSS.set_gdss_mode(card, GDSS.GdssMode.ENABLE)
	GDSS.add_class(card, "SettingsCard")
	card.custom_minimum_size.x = PANEL_WIDTH
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 8)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	card.add_child(rows)
	_scale = PropertyWidget.create(_scale_binding())
	rows.add_child(_scale)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	rows.add_child(buttons)
	buttons.add_child(_make_button("Reset", _reset))
	buttons.add_child(_make_button("Cancel", _cancel))
	buttons.add_child(_make_button("Done", _done))
	var foot: VBoxContainer = VBoxContainer.new()
	foot.add_theme_constant_override("separation", 0)
	rows.add_child(foot)
	foot.add_child(_build_drawer())
	_tab = Button.new()
	_tab.text = ALL_BUTTONS
	_tab.icon = ARROW
	_tab.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tab.focus_mode = Control.FOCUS_NONE
	_tab.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_tab.pressed.connect(_toggle)
	GDSS.add_class(_tab, "SidebarButton")
	foot.add_child(_tab)
	return card


func _build_drawer() -> Control:
	_drawer = Control.new()
	_drawer.clip_contents = true
	_drawer_content = VBoxContainer.new()
	_drawer_content.add_theme_constant_override("separation", 8)
	_drawer_content.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_drawer.add_child(_drawer_content)
	var line: ColorRect = ColorRect.new()
	line.color = DIVIDER
	line.custom_minimum_size.y = 1.0
	_drawer_content.add_child(line)
	for setting: SettingsType in _settings():
		var binding: PropertyBinding = setting.binding()
		_bindings.append(binding)
		_drawer_content.add_child(PropertyWidget.create(binding))
	_drawer_content.add_child(Control.new())
	_drawer_content.minimum_size_changed.connect(_fit_drawer_width)
	return _drawer


func _fit_drawer_width() -> void:
	_drawer.custom_minimum_size.x = _drawer_content.get_combined_minimum_size().x


func _scale_binding() -> PropertyBinding:
	var id: StringName = _controls.selected
	var getter: Callable = func() -> float:
		return roundf(_controls.scale_of(id) * 100.0) if not id.is_empty() else 100.0
	var setter: Callable = func(value: Variant) -> void:
		_controls.set_scale_of(id, float(value) / 100.0)
	var title: String = NO_SELECTION if id.is_empty() else _controls.display_name(id)
	return PropertyBinding.new(getter, setter, title, SCALE_INFO)


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(on_pressed)
	GDSS.add_class(button, "GenericButton")
	return button


func _toggle() -> void:
	_expanded = not _expanded
	if _arrow_up == null:
		var image: Image = ARROW.get_image()
		if image.is_compressed():
			image.decompress()
		image.flip_y()
		_arrow_up = ImageTexture.create_from_image(image)
	_tab.icon = _arrow_up if _expanded else ARROW
	if _tween != null:
		_tween.kill()
	var height: float = _drawer_content.get_combined_minimum_size().y if _expanded else 0.0
	_tween = create_tween().set_ignore_time_scale().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_drawer_height, _drawer.custom_minimum_size.y, height, DRAWER_TIME)
	if not _expanded:
		_tween.tween_callback(_card.reset_size)


func _set_drawer_height(height: float) -> void:
	_drawer.custom_minimum_size.y = height
	_card.reset_size()


func _refresh() -> void:
	_scale.binding = _scale_binding()
	_scale.set_editable(not _controls.selected.is_empty())


func _reset() -> void:
	for setting: SettingsType in _settings():
		setting._restore_default()
		setting.apply()
	for binding: PropertyBinding in _bindings:
		binding.refresh()
	_controls.reset()
	_controls.select(&"")


func _cancel() -> void:
	for setting: SettingsType in _originals:
		setting.set(&"current_value", _originals.get(setting))
	queue_free()


func _done() -> void:
	Settings.touch.layout.current_value = _controls.layout.duplicate(true)
	queue_free()
