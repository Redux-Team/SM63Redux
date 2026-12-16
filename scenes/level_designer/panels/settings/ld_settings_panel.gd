class_name LDSettingsPanel
extends LDPanel

const FADE_TIME: float = 0.12
const CONTENT_TIME: float = 0.16
const CONTENT_DELAY: float = 0.03
const SLIDE: float = 16.0

@export var screen: SettingsScreen
@export var backdrop: Panel

var _shown: bool = false
var _resolved: bool = false
var _tween: Tween


func _setup() -> void:
	view.visible = false
	LDUi.bind_button(toggle_button, toggle)
	screen.closed.connect(_on_screen_closed)


func fit_view() -> void:
	pass


func open() -> void:
	if _shown:
		return
	
	editor.interface_handler.hide_panel()
	_set_shown(true)
	_resolved = false
	SFX.play(SFX.LD_OPEN)
	Singleton.set_discord_activity("Configuring settings...")
	var hidden: bool = not view.visible
	if hidden:
		backdrop.modulate.a = 0.0
		screen.modulate.a = 0.0
		screen.position.y = SLIDE
		view.visible = true
	screen.open()
	if hidden:
		await get_tree().process_frame
		await get_tree().process_frame
	if _shown:
		_animate(true)


func close() -> void:
	if not _shown:
		return
	
	_set_shown(false)
	SFX.play(SFX.LD_CLOSE)
	Singleton.set_discord_activity("Editing a level")
	if not _resolved:
		_resolved = true
		screen.cancel()
	_animate(false).chain().tween_callback(view.hide)


func toggle() -> void:
	if _shown:
		close()
	else:
		open()


func is_open() -> bool:
	return _shown


func _set_shown(shown: bool) -> void:
	_shown = shown
	editor.interface_handler.settings_open = shown
	LDUi.set_active(toggle_button, shown)


func _animate(shown: bool) -> Tween:
	if _tween and _tween.is_valid():
		_tween.kill()
	
	var scale: float = LDUi.duration(1.0)
	var alpha: float = 1.0 if shown else 0.0
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(backdrop, ^"modulate:a", alpha, FADE_TIME * scale)
	var delay: float = CONTENT_DELAY * scale if shown else 0.0
	_tween.tween_property(screen, ^"modulate:a", alpha, CONTENT_TIME * scale).set_delay(delay)
	_tween.tween_property(screen, ^"position:y", 0.0 if shown else SLIDE, CONTENT_TIME * scale).set_delay(delay)
	return _tween


func _on_screen_closed() -> void:
	_resolved = true
	close()
