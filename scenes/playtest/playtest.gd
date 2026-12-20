extends Node

const LEVEL_DESIGNER: String = "uid://b6ofp5p155oy2"
const KICKOUT_DELAY: float = 0.5
const RELEASE_DELAY: float = 0.08
const LAUNCHED_STATE: String = "launched"

@export var level: Level
@export var return_button: BaseButton

static var _cached_scene: PackedScene

var _returning: bool = false


func _ready() -> void:
	_cached_scene = load(scene_file_path)
	level.context = Level.Context.PLAYTEST
	level.kickout_requested.connect(_on_kickout)
	level.retry_requested.connect(retry)
	level.exit_requested.connect(return_to_editor)
	var session: EditorSession = Singleton.editor_session
	if session.level:
		level.spawn_override = session.spawn_uuid
		level.progress = session.progress
		level.mission = session.mission
		level.mission_chosen.connect(func() -> void: session.mission = level.mission)
		level.load_data(session.level, session.area_uuid)


func return_to_editor() -> void:
	if _returning or Singleton.is_transitioning():
		return
	
	_returning = true
	if return_button:
		GDSS.set_state(return_button, LAUNCHED_STATE)
		await get_tree().create_timer(RELEASE_DELAY).timeout
	(
			Singleton.build_screen_transition()
			.set_center()
			.set_loading_delay(0.0)
			.load(level.dismantle)
			.set_swap(Singleton.editor_session.resume_or_open.bind(get_tree(), LEVEL_DESIGNER))
			.done()
	)


func retry(_clean: bool = false) -> void:
	if _returning or Singleton.is_transitioning():
		return
	
	_returning = true
	(
			Singleton.build_screen_transition()
			.set_center()
			.set_loading_delay(0.0)
			.load(level.dismantle)
			.set_destination(scene_file_path)
			.done()
	)


func _on_kickout() -> void:
	await get_tree().create_timer(KICKOUT_DELAY).timeout
	return_to_editor()
