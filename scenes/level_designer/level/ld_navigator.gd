@abstract class_name LDNavigator
extends LDComponent

@export var previous_button: BaseButton
@export var next_button: BaseButton
@export var label: RichTextLabel


func _setup() -> void:
	label.install_effect(SlantEffect.new())
	LDUi.bind_button(previous_button, _step.bind(-1))
	LDUi.bind_button(next_button, _step.bind(1))


func _refresh() -> void:
	if not _is_ready():
		return
	
	label.text = _get_label()
	LDUi.set_disabled(previous_button, _at_start())
	LDUi.set_disabled(next_button, _at_end())


@abstract func _step(direction: int) -> void


@abstract func _is_ready() -> bool


@abstract func _get_label() -> String


@abstract func _at_start() -> bool


@abstract func _at_end() -> bool
