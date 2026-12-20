class_name LD
extends Node

signal resumed
signal mode_changed

const TITLE_SCREEN: String = "uid://dp3ocrpop234v"

@export var world: Node2D
@export var camera: Camera2D
@export var input_map: LDInputMap
@export_group("Handlers")
@export var history_handler: LDHistoryHandler
@export var level_handler: LDLevelHandler
@export var object_handler: LDObjectHandler
@export var tool_handler: LDToolHandler
@export var viewport_handler: LDViewportHandler
@export var file_handler: LDFileHandler
@export var playtest_handler: LDPlaytestHandler
@export var interface_handler: LDInterfaceHandler

var mode: int = LDMode.OBJECT:
	set(value):
		if mode == value:
			return
		
		mode = value
		mode_changed.emit()

var _shown: Dictionary[Node, bool] = {}


func _ready() -> void:
	input_map.apply()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for child: Node in get_children():
		if child is LDHandler:
			(child as LDHandler).setup(self)
	
	Singleton.set_discord_activity("Editing a level")


func set_suspended(suspended: bool) -> void:
	process_mode = Node.PROCESS_MODE_DISABLED if suspended else Node.PROCESS_MODE_INHERIT
	camera.enabled = not suspended
	for child: Node in get_children():
		if not (child is CanvasItem or child is CanvasLayer):
			continue
		
		if suspended:
			_shown[child] = child.get(&"visible")
			child.set(&"visible", false)
		else:
			child.set(&"visible", _shown.get(child, true))
	
	if not suspended:
		_shown.clear()
		camera.make_current()
		resumed.emit()


func accepts_shortcuts() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return not (focus is LineEdit or focus is TextEdit) and not interface_handler.settings_open


func is_shortcut(event: InputEvent, action: StringName) -> bool:
	return accepts_shortcuts() and event.is_action_pressed(action, false, true)


func run_shortcuts(event: InputEvent, shortcuts: Dictionary) -> void:
	for action: StringName in shortcuts:
		if is_shortcut(event, action):
			(shortcuts.get(action) as Callable).call()
			get_viewport().set_input_as_handled()
			return


func quit_to_title() -> void:
	var message: String = "Leave the level designer?"
	if file_handler.has_unsaved_changes():
		message += " Unsaved changes will be lost."
	file_handler.confirm("Exit to Title Screen", message, "Leave", _leave)


func _leave() -> void:
	file_handler.discard_autosave()
	Singleton.editor_session.discard()
	Singleton.editor_session.level = null
	Singleton.editor_session.progress.clear()
	Singleton.build_screen_transition().set_center().set_destination(TITLE_SCREEN).load(_dismantle).done()


func _dismantle() -> void:
	set_suspended(true)
	await level_handler.dismantle()
	await Teardown.free_descendants(self)
