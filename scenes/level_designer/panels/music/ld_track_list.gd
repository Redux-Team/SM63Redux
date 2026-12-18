class_name LDTrackList
extends PanelContainer

signal picked(value: String)
signal removed(value: String)

const ROW_HEIGHT: float = 32.0
const AUTHOR_ROW_HEIGHT: float = 44.0
const ROW_PADDING: float = 6.0
const PLAY_SIZE: Vector2 = Vector2(22.0, 22.0)

@export var search: LineEdit
@export var list_scroll: ScrollContainer
@export var row_container: VBoxContainer
@export var play_icon: Texture2D
@export var stop_icon: Texture2D
@export var remove_icon: Texture2D

var removable: bool = false

var _music: LDMusicHandler
var _rows: Array[Button] = []
var _values: PackedStringArray = []
var _names: PackedStringArray = []
var _play_buttons: Array[Button] = []
var _group: ButtonGroup = ButtonGroup.new()


func _ready() -> void:
	search.text_changed.connect(_filter)


func setup(music: LDMusicHandler, options: Array[PickerOption]) -> void:
	_music = music
	_music.preview_changed.connect(_refresh_preview)
	set_options(options)


func set_options(options: Array[PickerOption]) -> void:
	LDUi.clear(row_container)
	_rows.clear()
	_values.clear()
	_names.clear()
	_play_buttons.clear()
	for option: PickerOption in options:
		row_container.add_child(_track_row(option))
	_refresh_preview()


func select(value: Variant) -> void:
	var index: int = _values.find(str(value))
	for i: int in _rows.size():
		_rows.get(i).set_pressed_no_signal(i == index)


func reset() -> void:
	search.clear()
	_filter("")
	await get_tree().process_frame
	var current: BaseButton = _group.get_pressed_button()
	if current:
		list_scroll.ensure_control_visible(current as Control)


func _refresh_preview() -> void:
	var playing: MusicTrack = _music.get_preview()
	for i: int in _rows.size():
		var play: Button = _play_buttons.get(i)
		if play:
			var active: bool = playing != null and playing == MusicDB.get_track(StringName(_values.get(i)))
			play.icon = stop_icon if active else play_icon
			Tooltip.set_text(play, "Stop" if active else "Preview")


func _filter(query: String) -> void:
	var order: Array[int] = []
	if query.strip_edges().is_empty():
		order.assign(range(_rows.size()))
	else:
		for found: FuzzySearchMatch in Fuzzy.rank(query.strip_edges(), _names):
			order.append(found.original_index)
	
	for i: int in _rows.size():
		_rows.get(i).visible = order.has(i)
	for i: int in order.size():
		row_container.move_child(_rows.get(order.get(i)), i)
	list_scroll.scroll_vertical = 0


func _pick(value: String) -> void:
	select(value)
	picked.emit(value)


func _toggle_preview(track: MusicTrack) -> void:
	_music.preview(null if _music.get_preview() == track else track)


func _track_row(option: PickerOption) -> Button:
	var value: String = str(option.value)
	var track: MusicTrack = MusicDB.get_track(StringName(value))
	var row: Button = LDUi.list_row(false, _pick.bind(value), _group)
	row.custom_minimum_size.y = ROW_HEIGHT
	var body: HBoxContainer = HBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = ROW_PADDING
	body.offset_right = -ROW_PADDING
	body.add_theme_constant_override(&"separation", 6)
	var play: Button = _play_button(track) if track else null
	if play:
		body.add_child(play)
	else:
		var gap: Control = Control.new()
		gap.custom_minimum_size = PLAY_SIZE
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(gap)
	
	var text: VBoxContainer = VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", 0)
	text.add_child(_row_label(option.label, LDStyle.FIELD_VALUE))
	var author: String = track.author if track else ""
	if not author.is_empty():
		row.custom_minimum_size.y = AUTHOR_ROW_HEIGHT
		text.add_child(_row_label(author, LDStyle.MUTE))
	body.add_child(text)
	if removable and track and track.category == MusicTrack.Category.CUSTOM:
		var remove: Button = _icon_button(remove_icon, "Remove Song")
		remove.pressed.connect(removed.emit.bind(value))
		body.add_child(remove)
	row.add_child(body)
	_rows.append(row)
	_values.append(value)
	_names.append(option.label if author.is_empty() else "%s %s" % [option.label, author])
	_play_buttons.append(play)
	return row


func _play_button(track: MusicTrack) -> Button:
	var play: Button = _icon_button(play_icon, "Preview")
	play.pressed.connect(_toggle_preview.bind(track))
	return play


func _icon_button(texture: Texture2D, tooltip: String) -> Button:
	var button: Button = Button.new()
	button.custom_minimum_size = PLAY_SIZE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.expand_icon = true
	button.icon = texture
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Tooltip.set_text(button, tooltip)
	GDSS.set_classes(button, PackedStringArray([LDStyle.MINI_ICON]))
	return button


func _row_label(text: String, gdss_class: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GDSS.set_classes(label, PackedStringArray([gdss_class]))
	return label
