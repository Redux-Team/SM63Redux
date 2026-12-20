class_name MissionSelect
extends CanvasLayer

const SHINE_ICON: Texture2D = preload("uid://6x6lxccsh6al")
const ROW_CLASSES: PackedStringArray = ["Primary"]

@export var root: Control
@export var title_label: Label
@export var list: VBoxContainer
@export var description_label: Label
@export var icon_size: float = 20.0
@export var missing_tint: Color = Color(0.0, 0.0, 0.0, 0.45)

var _level: Level


func _ready() -> void:
	UIScaleFit.attach(self, root)
	hide()


func open(level: Level) -> void:
	_level = level
	title_label.text = level.get_level_name()
	for child: Node in list.get_children():
		child.free()
	
	var shines: Array[Dictionary] = level.get_shines()
	var first: Button
	for entry: Dictionary in shines:
		var button: Button = _add_row(entry)
		if first == null:
			first = button
	
	description_label.text = ""
	show()
	if first:
		first.grab_focus.call_deferred()


func close() -> void:
	hide()
	for child: Node in list.get_children():
		child.queue_free()


func _add_row(entry: Dictionary) -> Button:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var icon: TextureRect = TextureRect.new()
	icon.texture = SHINE_ICON
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * icon_size
	icon.self_modulate = Color.WHITE if entry.get("collected", false) else missing_tint
	row.add_child(icon)
	var button: Button = Button.new()
	button.text = "%d. %s" % [entry.get("number", 1), entry.get("name", "")]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GDSS.set_classes(button, ROW_CLASSES)
	button.mouse_entered.connect(_describe.bind(entry))
	button.focus_entered.connect(_describe.bind(entry))
	button.pressed.connect(_choose.bind(entry.get("uuid", &"")))
	row.add_child(button)
	list.add_child(row)
	return button


func _describe(entry: Dictionary) -> void:
	description_label.text = entry.get("description", "")


func _choose(uuid: StringName) -> void:
	if _level == null or not visible:
		return
	
	SFX.play(SFX.UI_START)
	_level.choose_mission(uuid)
