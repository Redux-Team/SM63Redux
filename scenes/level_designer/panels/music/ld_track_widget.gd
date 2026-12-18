class_name LDTrackWidget
extends PropertyWidget

const LIST_SCENE: String = "res://scenes/level_designer/panels/music/ld_track_list.tscn"
const LIST_SIZE: Vector2 = Vector2(320.0, 0.0)

static var music: LDMusicHandler

@export var label: Label
@export var button: Button

var _options: Array[PickerOption] = []
var _source: Variant = []
var _title: String = ""
var _current: String = ""


func _ready() -> void:
	button.pressed.connect(_open)


func _name(widget_name: String) -> void:
	label.text = widget_name
	_title = widget_name


func _info(widget_info: Dictionary) -> void:
	_source = widget_info.get("options", [])
	_load_options()


func _load_options() -> void:
	_options.clear()
	var source: Variant = (_source as Callable).call() if _source is Callable else _source
	for option: Variant in source:
		if option is PickerOption:
			_options.append(option)


func _value(widget_value: Variant) -> void:
	_load_options()
	_current = str(widget_value) if widget_value != null else ""
	var found: PickerOption = null
	for option: PickerOption in _options:
		if str(option.value) == _current:
			found = option
	
	button.text = found.label if found else "None"
	button.icon = found.texture if found else null
	Tooltip.set_text(button, button.text)


func _open() -> void:
	_load_options()
	var list: LDTrackList = (load(LIST_SCENE) as PackedScene).instantiate() as LDTrackList
	list.custom_minimum_size = LIST_SIZE
	var picker: UIPicker = UIPicker.open_custom(button, _title, list)
	list.setup(music, _options)
	list.select(_current)
	list.reset()
	list.search.grab_focus.call_deferred()
	list.picked.connect(
			func(value: String) -> void:
				SFX.play(SFX.LD_CONFIRM)
				_commit(value)
				picker.close()
	)
	picker.closed.connect(music.stop_preview)
