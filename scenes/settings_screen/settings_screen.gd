@tool
class_name SettingsScreen
extends UICanvasGroup

signal closed

const HOLD_TIME: float = 1.0
const GENERAL_SECTION: String = "General"
const HOLD_GRACE: float = 0.15
const KIND_RANKS: Dictionary[StringName, int] = {
	&"segmented": 0,
	&"stepper": 0,
	&"enum": 0,
	&"enum_slider": 1,
	&"range": 1,
	&"bool": 2,
}

@export var category_container: VBoxContainer
@export var category_label: Label
@export var widget_container: VBoxContainer
@export var restore_button: Button

var _category_group: ButtonGroup = ButtonGroup.new()
var _pages: Dictionary[String, Array] = {}
var _page_nodes: Dictionary[String, VBoxContainer] = {}
var _page: String = ""
var _snapshot: Dictionary[SettingsType, String] = {}
var _snapshot_preset: String = ""
var _snapshot_custom_presets: Array = []
var _held: float = -1.0
var _preset: PropertyBinding


static func make_header(parent: Node, title: String) -> void:
	var header: Label = Label.new()
	header.text = title
	header.custom_minimum_size.y = 30.0
	header.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	GDSS.add_class(header, "SettingsSection")
	parent.add_child(header)


static func make_section(parent: Node, title: String) -> VBoxContainer:
	if not title.is_empty():
		make_header(parent, title)
	var card: PanelContainer = PanelContainer.new()
	GDSS.add_class(card, "SettingsCard")
	parent.add_child(card)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	card.add_child(rows)
	return rows


func _exit_tree() -> void:
	if _preset != null and Settings.graphics.effects_changed.is_connected(_preset.refresh):
		Settings.graphics.effects_changed.disconnect(_preset.refresh)


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for category: SettingsCategory in _categories():
		if category.visible_settings().is_empty():
			continue
		var page: String = category.page_name()
		if not _pages.has(page):
			_pages.set(page, [])
			var button: Button = Button.new()
			button.text = page.to_lower()
			button.toggle_mode = true
			button.button_group = _category_group
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			GDSS.add_class(button, "SidebarButton")
			button.toggled.connect(_on_page_toggled.bind(page))
			category_container.add_child(button)
		_pages.get(page).append(category)
	for page: String in _pages:
		_page_nodes.set(page, _build_page(page))
	restore_button.pressed.connect(_on_restore_pressed)
	restore_button.button_down.connect(_on_restore_down)
	restore_button.button_up.connect(_on_restore_up)
	Tooltip.set_text(restore_button, "Hold to restore every page", Tooltip.Placement.ABOVE)


func _process(delta: float) -> void:
	if _held < 0.0 or _held >= HOLD_TIME:
		return
	var draw_mode: BaseButton.DrawMode = restore_button.get_draw_mode()
	var holding: bool = draw_mode == BaseButton.DRAW_PRESSED or draw_mode == BaseButton.DRAW_HOVER_PRESSED
	_held = _held + delta if holding else 0.0
	_set_hold_fill((_held - HOLD_GRACE) / (HOLD_TIME - HOLD_GRACE))
	if _held >= HOLD_TIME:
		Settings.restore_defaults()
		_show_page(_page)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_cancel_button_pressed()


func open() -> void:
	_snapshot.clear()
	for category: SettingsCategory in _categories():
		for setting: SettingsType in category.settings():
			_snapshot[setting] = setting._serialize()
	_snapshot_preset = Settings.input.active_preset.preset_name
	_snapshot_custom_presets = Settings.input.export_presets()
	if not _page.is_empty():
		_show_page(_page)
	elif category_container.get_child_count() > 0:
		(category_container.get_child(0) as Button).button_pressed = true


func cancel() -> void:
	_on_cancel_button_pressed()


func _categories() -> Array[SettingsCategory]:
	var categories: Array[SettingsCategory] = []
	for child: Node in Settings.get_children():
		if child is SettingsCategory:
			categories.append(child)
	return categories


func _show_page(page: String) -> void:
	_page = page
	category_label.text = page
	for shown: String in _page_nodes:
		_page_nodes.get(shown).visible = shown == page
	var holder: VBoxContainer = _page_nodes.get(page)
	if holder:
		for node: Node in holder.find_children("*", "", true, false):
			if node is PropertyWidget:
				(node as PropertyWidget).binding.refresh()


func _build_page(page: String) -> VBoxContainer:
	var holder: VBoxContainer = VBoxContainer.new()
	holder.visible = false
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override(&"separation", widget_container.get_theme_constant(&"separation"))
	widget_container.add_child(holder)
	var categories: Array = _pages.get(page, [])
	for category: SettingsCategory in categories:
		if category is SettingsCategoryInput:
			holder.add_child(InputSettingsPage.new())
			continue
		if category is SettingsCategoryTouch or category is SettingsCategoryEditorInput:
			continue
		var title: String = category.section_title() if categories.size() > 1 else GENERAL_SECTION
		var rows: VBoxContainer = make_section(holder, title)
		var bindings: Array[PropertyBinding] = []
		if category is SettingsCategoryGraphics:
			bindings.append(_preset_binding())
		for setting: SettingsType in category.visible_settings():
			bindings.append(setting.binding())
		for binding: PropertyBinding in _sorted_by_kind(bindings):
			var widget: PropertyWidget = PropertyWidget.create(binding)
			if widget != null:
				rows.add_child(widget)
	return holder


func _preset_binding() -> PropertyBinding:
	if _preset == null:
		var info: Dictionary = {
			"type": TYPE_INT,
			"hint": PROPERTY_HINT_ENUM,
			"hint_string": "Low,Medium,High,Custom",
			"widget": &"segmented",
		}
		_preset = PropertyBinding.new(Settings.graphics.preset, _apply_preset, "Quality Preset", info)
	if not Settings.graphics.effects_changed.is_connected(_preset.refresh):
		Settings.graphics.effects_changed.connect(_preset.refresh)
	return _preset


func _apply_preset(picked: int) -> void:
	Settings.graphics.apply_preset(picked as SettingsCategoryGraphics.Preset)
	_show_page(_page)


func _sorted_by_kind(bindings: Array[PropertyBinding]) -> Array[PropertyBinding]:
	var sorted: Array[PropertyBinding] = []
	for rank: int in KIND_RANKS.size() + 1:
		for binding: PropertyBinding in bindings:
			if KIND_RANKS.get(binding.kind(), KIND_RANKS.size()) == rank:
				sorted.append(binding)
	return sorted


func _on_page_toggled(toggled_on: bool, page: String) -> void:
	if toggled_on:
		_show_page(page)


func _on_restore_pressed() -> void:
	if _held < HOLD_GRACE:
		for category: SettingsCategory in _pages.get(_page, []):
			category.restore_defaults()
		_show_page(_page)


func _on_restore_down() -> void:
	_held = 0.0


func _on_restore_up() -> void:
	_set_hold_fill(0.0)
	_end_hold.call_deferred()


func _end_hold() -> void:
	_held = -1.0


func _set_hold_fill(amount: float) -> void:
	GDSS.set_instance_var(restore_button, "hold_fill", clampf(amount, 0.0, 1.0))


func _on_cancel_button_pressed() -> void:
	for setting: SettingsType in _snapshot:
		if setting._serialize() != _snapshot[setting]:
			setting._deserialize(_snapshot[setting])
	Settings.input.import_presets(_snapshot_custom_presets)
	var preset: SettingsPreset = Settings.input.find_preset(_snapshot_preset)
	if preset == null:
		Settings.input.select_default()
	else:
		Settings.input.select(preset)
	Settings.save()
	closed.emit()


func _on_apply_button_pressed() -> void:
	Settings.save()
	closed.emit()
