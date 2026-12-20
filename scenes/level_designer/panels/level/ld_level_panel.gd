class_name LDLevelPanel
extends LDPanel

@export var info_container: VBoxContainer
@export var reset_button: BaseButton

var _bindings: Array[PropertyBinding] = []
var _mission_widget: PropertyWidget


func _setup() -> void:
	super()
	var level: LDLevelHandler = editor.level_handler
	level.level_opened.connect(_refresh)
	level.info_changed.connect(_refresh)
	editor.object_handler.objects_changed.connect(_refresh)
	reset_button.pressed.connect(_on_reset)
	_add_widget(PropertyBinding.new(
			func() -> Variant: return level.level_name,
			func(value: Variant) -> void: level.set_level_name(str(value)),
			"Name", { "type": TYPE_STRING }
	))
	_add_widget(PropertyBinding.new(
			func() -> Variant: return level.description,
			func(value: Variant) -> void: level.set_description(str(value)),
			"Description", { "type": TYPE_STRING, "widget": &"text" }
	))
	_add_widget(PropertyBinding.new(
			func() -> Variant: return level.kickout,
			func(value: Variant) -> void: level.set_kickout(bool(value)),
			"Shine Kickout", { "type": TYPE_BOOL }
	))
	_add_widget(PropertyBinding.new(
			func() -> Variant: return level.obfuscate_shines,
			func(value: Variant) -> void: level.set_obfuscate_shines(bool(value)),
			"Obfuscate Shine Data", { "type": TYPE_BOOL }
	))
	_mission_widget = _add_widget(PropertyBinding.new(
			func() -> Variant: return String(level.get_test_mission()),
			func(value: Variant) -> void: level.set_test_mission(StringName(str(value))),
			"Test Mission", {
				"type": TYPE_STRING,
				"widget": &"picker",
				"picker_title": "Test Mission",
				"options": _mission_options,
			}
	))
	info_container.move_child(reset_button, -1)


func _on_open() -> void:
	_refresh()


func _add_widget(binding: PropertyBinding) -> PropertyWidget:
	var widget: PropertyWidget = PropertyWidget.create(binding)
	LDForm.compact(widget)
	info_container.add_child(widget)
	_bindings.append(binding)
	return widget


func _refresh() -> void:
	if not is_open():
		return
	
	_mission_widget.visible = editor.level_handler.kickout
	LDUi.set_disabled(reset_button, Singleton.editor_session.progress.is_empty())
	for binding: PropertyBinding in _bindings:
		binding.refresh()


func _mission_options() -> Array[PickerOption]:
	return LevelGoals.options(LevelGoals.Kind.SHINE, editor.level_handler.get_shines(), "Choose")


func _on_reset() -> void:
	Singleton.editor_session.progress.clear()
	_refresh()
