class_name LDMusicHandler
extends LDHandler

signal preview_changed

const SLIDE_TIME: float = 0.2
const REVEAL_TIME: float = 0.35
const HOLD_TIME: float = 3.8
const BAR_CLEARANCE: float = 8.0
const TRACK_WIDGET: String = "res://scenes/level_designer/panels/music/ld_track_widget.tscn"

@export var player: AudioStreamPlayer
@export var preview_player: AudioStreamPlayer
@export_group("Song Island")
@export var song_panel: PanelContainer
@export var song_row: HBoxContainer
@export var song_icon: TextureRect
@export var song_clip: Control
@export var song_text: Control
@export var song_label: Label
@export var song_author: Label
@export var anchor_bar: Control

var _track: MusicTrack
var _tween: Tween
var _preview: MusicTrack


func _enter_tree() -> void:
	LDTrackWidget.music = self
	PropertyWidget.register(&"track", load(TRACK_WIDGET) as PackedScene)


func _setup() -> void:
	song_panel.hide()
	player.finished.connect(_next_track)
	preview_player.finished.connect(stop_preview)
	Settings.level_designer.music_changed.connect(_refresh)
	_next_track()


func get_preview() -> MusicTrack:
	return _preview


func preview(track: MusicTrack) -> void:
	_preview = track
	preview_player.stop()
	player.stream_paused = track != null
	if track:
		preview_player.stream = track.get_stream()
		preview_player.play()
	preview_changed.emit()


func stop_preview() -> void:
	if _preview:
		preview(null)


func _refresh() -> void:
	if _track == null or not Settings.level_designer.get_editor_tracks().has(_track):
		_next_track()
		return
	
	var at: float = player.get_playback_position()
	player.stream = _stream_for(_track)
	player.play(at)


func _next_track() -> void:
	var pool: Array[MusicTrack] = Settings.level_designer.get_editor_tracks()
	if pool.size() > 1:
		pool.erase(_track)
	if pool.is_empty():
		_track = null
		player.stop()
		if _tween:
			_tween.kill()
		song_panel.hide()
		return
	
	_track = pool.pick_random()
	player.stream = _stream_for(_track)
	player.play()
	_announce()


func _stream_for(track: MusicTrack) -> AudioStream:
	return track.get_looped_stream() if Settings.level_designer.loop_music.current_value else track.get_stream()


func _announce() -> void:
	song_label.text = _track.display_name
	song_author.text = "(%s)" % _track.author
	song_author.visible = not _track.author.is_empty()
	song_text.size = song_text.get_combined_minimum_size()
	if _tween:
		_tween.kill()
	
	song_panel.show()
	_set_reveal(0.0)
	var anchor: Rect2 = _anchor_rect()
	var shown: float = anchor.position.y - BAR_CLEARANCE - song_panel.size.y
	var hidden: float = anchor.position.y + (anchor.size.y - song_panel.size.y) * 0.5
	_tween = create_tween()
	if not LDUi.animates():
		_set_reveal(1.0)
		song_panel.position.y = shown
		_tween.tween_interval(REVEAL_TIME + HOLD_TIME + SLIDE_TIME * 3.0)
		_tween.tween_callback(song_panel.hide)
		return
	
	song_panel.position.y = hidden
	_tween.tween_property(
			song_panel, ^"position:y", shown, SLIDE_TIME
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_reveal, 0.0, 1.0, REVEAL_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(HOLD_TIME)
	_tween.tween_method(_set_reveal, 1.0, 0.0, SLIDE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(
			song_panel, ^"position:y", hidden, SLIDE_TIME
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(song_panel.hide)


func _set_reveal(amount: float) -> void:
	var line: float = maxf(song_text.size.y, song_icon.custom_minimum_size.y)
	var chrome: Vector2 = (
			song_panel.get_theme_stylebox(&"panel").get_minimum_size()
			+ Vector2(song_icon.custom_minimum_size.x, line)
	)
	var anchor: Rect2 = _anchor_rect()
	var start: float = anchor.position.x
	var room: float = anchor.size.x
	var reveal: float = clampf(
			amount * song_text.size.x, 0.0, maxf((room - chrome.x - song_row.get_theme_constant(&"separation")), 0.0)
	)
	song_clip.visible = reveal > 0.0
	song_clip.custom_minimum_size = Vector2(reveal, line)
	var width: float = chrome.x + (reveal + song_row.get_theme_constant(&"separation") if song_clip.visible else 0.0)
	song_panel.size = Vector2(width, chrome.y)
	song_panel.position.x = start


func _anchor_rect() -> Rect2:
	var parent: Control = song_panel.get_parent() as Control
	return parent.get_global_transform().affine_inverse() * anchor_bar.get_global_rect()
