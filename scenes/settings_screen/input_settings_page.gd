class_name InputSettingsPage
extends VBoxContainer

const SLOTS_PER_DEVICE: int = 2
const SLOT_SIZE: Vector2 = Vector2(64.0, 40.0)
const EDITOR_SLOT_SIZE: Vector2 = Vector2(112.0, 40.0)
const EDITOR_SECTION: String = "Level Designer"
const MODIFIER_KEYS: Array[Key] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
const ICON_SIZE: float = 30.0
const SEGMENT_CLASSES: PackedStringArray = ["EditorButton", "ListRow"]
const MODE_SECTION: String = "Input Mode"
const GROUPS: Dictionary[String, PackedStringArray] = {
	"Movement": ["move_left", "move_right", "move_up", "move_down", "jump", "crouch", "dive", "ground_pound", "spin"],
	"FLUDD": ["use_fludd", "switch_nozzle"],
	"Dialogue": ["interact", "skip_dialogue"],
}
const LABELS: Dictionary[String, String] = {
	"move_left": "Left",
	"move_right": "Right",
	"move_up": "Up",
	"move_down": "Down",
	"jump": "Jump",
	"crouch": "Crouch",
	"dive": "Dive",
	"ground_pound": "Pound",
	"spin": "Spin",
	"use_fludd": "Spray",
	"switch_nozzle": "Nozzle",
	"interact": "Talk",
	"skip_dialogue": "Skip",
}
const AXIS_DEADZONE: float = 0.6

var _category: SettingsCategoryInput
var _listening: Button
var _listen_setting: SettingsTypeInput
var _listen_controller: bool = false
var _listen_index: int = 0
var _pending_modifier: InputEventKey
var _rebuild_queued: bool = false
var _stale: bool = false
var _icons: Dictionary[Button, TextureRect] = {}


func _ready() -> void:
	_category = Settings.input
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_category.presets_changed.connect(_queue_rebuild)
	_category.device_changed.connect(_queue_rebuild)
	Singleton.input_emulation_changed.connect(_queue_rebuild)
	_rebuild()


func _exit_tree() -> void:
	if _category == null:
		return
	if _category.presets_changed.is_connected(_queue_rebuild):
		_category.presets_changed.disconnect(_queue_rebuild)
	if _category.device_changed.is_connected(_queue_rebuild):
		_category.device_changed.disconnect(_queue_rebuild)
	if Singleton.input_emulation_changed.is_connected(_queue_rebuild):
		Singleton.input_emulation_changed.disconnect(_queue_rebuild)


func _input(event: InputEvent) -> void:
	if _listening == null:
		return
	
	if _is_editor(_listen_setting):
		_on_editor_input(event)
		return
	
	if not event.is_pressed() or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey:
		_on_key(event as InputEventKey)
	elif event is InputEventJoypadButton:
		if _listen_controller:
			var button: InputEventJoypadButton = InputEventJoypadButton.new()
			button.button_index = (event as InputEventJoypadButton).button_index
			button.pressed = true
			_finish(button)
		else:
			_stop_listening()
	elif event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		if not _listen_controller or absf(motion.axis_value) < AXIS_DEADZONE:
			return
		var axis: InputEventJoypadMotion = InputEventJoypadMotion.new()
		axis.axis = motion.axis
		axis.axis_value = signf(motion.axis_value)
		_finish(axis)
	elif event is InputEventMouseButton:
		_stop_listening()


func _on_key(event: InputEventKey) -> void:
	var physical: Key = event.physical_keycode
	if physical == KEY_NONE:
		physical = event.keycode
	if physical == KEY_ESCAPE:
		_stop_listening()
	elif physical == KEY_BACKSPACE or physical == KEY_DELETE:
		_finish(null)
	elif not _listen_controller:
		var key: InputEventKey = InputEventKey.new()
		key.physical_keycode = physical
		_finish(key)


func _on_editor_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if key == null and mouse == null:
		return
	
	get_viewport().set_input_as_handled()
	if key and not key.pressed:
		if _pending_modifier and key.keycode == _pending_modifier.keycode:
			_finish(_pending_modifier)
		return
	
	if key and key.is_echo():
		return
	
	if key and MODIFIER_KEYS.has(key.keycode):
		_pending_modifier = InputEventKey.new()
		_pending_modifier.keycode = key.keycode
		return
	
	if mouse and (not mouse.pressed or mouse.button_index == MOUSE_BUTTON_LEFT):
		if mouse.pressed:
			_stop_listening()
		return
	
	var bound: InputEventWithModifiers = InputEventKey.new() if key else InputEventMouseButton.new()
	if key:
		(bound as InputEventKey).keycode = key.keycode
	else:
		(bound as InputEventMouseButton).button_index = mouse.button_index
	var source: InputEventWithModifiers = event as InputEventWithModifiers
	bound.shift_pressed = source.shift_pressed
	bound.alt_pressed = source.alt_pressed
	if source.is_command_or_control_pressed():
		bound.command_or_control_autoremap = true
	else:
		bound.ctrl_pressed = source.ctrl_pressed
		bound.meta_pressed = source.meta_pressed
	_finish(bound)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _stale and is_visible_in_tree():
		_rebuild()


func _queue_rebuild() -> void:
	if not is_visible_in_tree():
		_stale = true
	elif not _rebuild_queued:
		_rebuild_queued = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	_stale = false
	_listening = null
	_icons.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	SettingsScreen.make_header(self, MODE_SECTION)
	_build_segments(self, ["Classic", "Modern"], int(_category.mode()), _set_mode)
	if _category.using_controller or not Settings.touch.is_relevant():
		for group: String in GROUPS:
			_build_group(group, GROUPS.get(group))
	if _category.using_controller or not Settings.touch.is_relevant():
		_build_editor()
	if _category.using_controller:
		var deadzone: PropertyWidget = PropertyWidget.create(_category.stick_deadzone.binding())
		if deadzone != null:
			SettingsScreen.make_section(self, "Stick").add_child(deadzone)
	_build_touch()


func _build_segments(parent: Control, names: PackedStringArray, selected: int, on_pick: Callable) -> void:
	var track: PanelContainer = PanelContainer.new()
	GDSS.add_class(track, "Inset")
	parent.add_child(track)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	track.add_child(row)
	var group: ButtonGroup = ButtonGroup.new()
	for index: int in names.size():
		var button: Button = Button.new()
		button.text = names.get(index)
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.set_pressed_no_signal(index == selected)
		button.pressed.connect(on_pick.bind(index))
		GDSS.set_classes(button, SEGMENT_CLASSES)
		row.add_child(button)


func _build_touch() -> void:
	var rows: VBoxContainer = SettingsScreen.make_section(self, Settings.touch.section_title())
	if not Device.is_mobile():
		rows.add_child(PropertyWidget.create(Settings.touch.visibility.binding()))
	var edit: Button = Button.new()
	edit.text = "Edit Layout"
	edit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	edit.pressed.connect(TouchLayoutEditor.open.bind(get_tree()))
	GDSS.add_class(edit, "GenericButton")
	GDSS.add_class(edit, "SteadyButton")
	rows.add_child(edit)


func _build_group(title: String, keys: PackedStringArray) -> void:
	var shown: Array[SettingsTypeInput] = []
	for setting: SettingsType in _category.visible_settings():
		if setting is SettingsTypeInput and keys.has(setting.setting_key):
			shown.append(setting as SettingsTypeInput)
	if shown.is_empty():
		return
	var rows: VBoxContainer = SettingsScreen.make_section(self, title)
	for setting: SettingsTypeInput in shown:
		rows.add_child(_build_row(setting))


func _build_editor() -> void:
	var groups: Dictionary[String, Array] = Settings.editor_input.groups()
	if groups.is_empty():
		return
	
	SettingsScreen.make_header(self, EDITOR_SECTION)
	for title: String in groups:
		var rows: VBoxContainer = SettingsScreen.make_section(self, title)
		for setting: SettingsTypeInput in groups.get(title):
			rows.add_child(_build_row(setting, EDITOR_SLOT_SIZE))


func _build_row(setting: SettingsTypeInput, slot_size: Vector2 = SLOT_SIZE) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var title: Label = _make_label(LABELS.get(setting.setting_key, setting.display_name()), "BindingName")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	row.add_child(title)
	var controller: bool = _category.using_controller
	var events: Array[InputEvent] = _device_events(setting, controller)
	for index: int in SLOTS_PER_DEVICE:
		row.add_child(_build_slot(setting, controller, index, events, slot_size))
	return row


func _build_slot(setting: SettingsTypeInput, controller: bool, index: int, events: Array[InputEvent], slot_size: Vector2) -> Button:
	var slot: Button = Button.new()
	slot.custom_minimum_size = slot_size
	slot.clip_text = true
	var icon: TextureRect = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_preset(Control.PRESET_CENTER)
	icon.offset_left = -ICON_SIZE / 2.0
	icon.offset_top = -ICON_SIZE / 2.0
	icon.offset_right = ICON_SIZE / 2.0
	icon.offset_bottom = ICON_SIZE / 2.0
	slot.add_child(icon)
	_icons.set(slot, icon)
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	GDSS.add_class(slot, "BindingSlot")
	_show_event(slot, events.get(index) if index < events.size() else null)
	slot.pressed.connect(_listen.bind(slot, setting, controller, index))
	slot.gui_input.connect(_on_slot_input.bind(setting, controller, index))
	return slot


func _show_event(slot: Button, event: InputEvent) -> void:
	var icon: Texture2D = InputUtil.controller_icon(event)
	_icons.get(slot).texture = icon
	slot.text = "+" if event == null else ("" if icon != null else InputUtil.display_name(event))
	if event == null:
		GDSS.set_state(slot, "empty")
	else:
		GDSS.clear_state(slot)


func _set_mode(index: int) -> void:
	var picked: SettingsPreset.ControlMode = index as SettingsPreset.ControlMode
	if _category.is_builtin(_category.active_preset):
		_category.select(_category.builtin_for(picked))
	else:
		_category.set_mode(picked)


func _start_listening(slot: Button, setting: SettingsTypeInput, controller: bool, index: int) -> void:
	if not is_instance_valid(slot):
		return
	_listening = slot
	_listen_setting = setting
	_listen_controller = controller
	_listen_index = index
	_pending_modifier = null
	_icons.get(slot).texture = null
	slot.text = "..."
	GDSS.set_state(slot, "listening")


func _stop_listening() -> void:
	if _listening == null:
		return
	var slot: Button = _listening
	_listening = null
	if not is_instance_valid(slot):
		return
	var events: Array[InputEvent] = _device_events(_listen_setting, _listen_controller)
	_show_event(slot, events.get(_listen_index) if _listen_index < events.size() else null)


func _on_slot_input(event: InputEvent, setting: SettingsTypeInput, controller: bool, index: int) -> void:
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
		_assign(setting, controller, index, null)


func _listen(slot: Button, setting: SettingsTypeInput, controller: bool, index: int) -> void:
	_stop_listening()
	_start_listening.call_deferred(slot, setting, controller, index)


func _finish(event: InputEvent) -> void:
	var setting: SettingsTypeInput = _listen_setting
	_listening = null
	_assign(setting, _listen_controller, _listen_index, event)


func _assign(setting: SettingsTypeInput, controller: bool, index: int, event: InputEvent) -> void:
	var edited: Array[InputEvent] = _device_events(setting, controller)
	if event == null:
		if index >= edited.size():
			_rebuild()
			return
		edited.remove_at(index)
	elif index < edited.size():
		edited.set(index, event)
	else:
		edited.append(event)
	var unique: Array[InputEvent] = []
	var key: String = InputUtil.event_to_string(event) if event != null else ""
	for other: InputEvent in edited:
		if other == event or InputUtil.event_to_string(other) != key:
			unique.append(other)
	var combined: Array[InputEvent] = []
	if controller:
		combined.append_array(_device_events(setting, false))
		combined.append_array(unique)
	else:
		combined.append_array(unique)
		combined.append_array(_device_events(setting, true))
	if _is_editor(setting):
		Settings.editor_input.rebind(setting, combined)
		_queue_rebuild()
	else:
		_category.rebind(setting, combined)


func _device_events(setting: SettingsTypeInput, controller: bool) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	for event: InputEvent in setting.current_value:
		if event != null and InputUtil.is_controller_event(event) == controller:
			events.append(event)
	return events


func _is_editor(setting: SettingsTypeInput) -> bool:
	return setting != null and setting.get_parent() == Settings.editor_input


func _make_label(text: String, gdss_class: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	GDSS.add_class(label, gdss_class)
	return label
