class_name LevelMusic
extends Node

enum Toggle {
	AREA,
	ON,
	OFF,
}

enum Transition {
	FADE,
	CROSSFADE,
	CUT,
}

const REGION_ID: StringName = &"music_region"
const LAYER_REGION_ID: StringName = &"music_layer_region"
const SILENT_DB: float = -80.0
const OVERRIDE_GROUP: StringName = &"music_override"
const MIN_PITCH: float = 0.01

@export var bus: StringName = &"Music"
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var fade_time: float = 1.0
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var return_time: float = 0.4
@export_custom(PROPERTY_HINT_NONE, "suffix:Hz") var muffle_hz: float = 2500.0
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var brake_time: float = 0.6
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var spin_up_time: float = 0.3

var _area: LevelArea
var _player: Player
var _regions: Array[GameObject] = []
var _layer_regions: Array[GameObject] = []
var _layers: Array[MusicTrack] = []
var _levels: Dictionary[MusicTrack, float] = {}
var _layer_times: Dictionary[MusicTrack, float] = {}
var _water_track: MusicTrack
var _deck: Deck
var _outgoing: Array[Deck] = []
var _source: GameObject
var _positions: Dictionary[MusicTrack, float] = {}
var _volume: float = 1.0
var _filter: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
var _spin: float = 1.0
var _spin_usec: int = 0


func start(area: LevelArea, player: Player) -> void:
	end()
	_area = area
	_player = player
	_regions = _sorted_regions(area)
	_layer_regions.assign(area.regions.get_objects().filter(
			func(object: GameObject) -> bool:
				return object.id == LAYER_REGION_ID
	))
	_layers.clear()
	_add_layer(area.music_underwater_layer)
	for region: GameObject in _regions:
		_add_layer(StringName(region.get_value(&"underwater_layer")))
	for region: GameObject in _layer_regions:
		_add_layer(StringName(region.get_value(&"track")))
	_volume = 1.0
	_set_spin(1.0)
	_set_cap_music(area.music_cap)
	_source = _get_source(_get_inside(_regions))
	var track: MusicTrack = _get_track(_source)
	if track:
		_deck = Deck.new(self, track, _layers)
		_deck.gain = 1.0
		_deck.start()
	_apply()


func end() -> void:
	_area = null
	_set_muffled(false)
	for deck: Deck in _get_decks():
		deck.release()
	_deck = null
	_outgoing.clear()
	_levels.clear()
	_layer_times.clear()
	_positions.clear()
	_water_track = null
	_source = null


func _exit_tree() -> void:
	_set_muffled(false)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var elapsed: float = (now - _spin_usec) / 1_000_000.0 if _spin_usec > 0 else 0.0
	_spin_usec = now
	var paused: bool = PauseScreen.is_paused()
	var duration: float = brake_time if paused else spin_up_time
	_set_spin(move_toward(_spin, 0.0 if paused else 1.0, elapsed / duration if duration > 0.0 else 1.0))


func _physics_process(delta: float) -> void:
	if _area == null:
		return
	
	var inside: Array[GameObject] = _get_inside(_regions)
	var source: GameObject = _get_source(inside)
	var wanted: MusicTrack = _get_track(source)
	if wanted != (_deck.track if _deck else null):
		_switch(wanted, source)
	_source = source
	_step_decks(delta)
	_step_layers(delta, inside)
	_set_cap_music(_get_toggle(inside, &"cap_music", _area.music_cap))
	_volume = 0.0 if _is_overridden() else move_toward(_volume, 1.0, delta / return_time)
	var submerged: bool = _player != null and _player.is_in_water()
	_set_muffled(submerged and _get_toggle(inside, &"muffle", _area.music_muffle))
	_apply()


func _switch(wanted: MusicTrack, source: GameObject) -> void:
	var rules: GameObject = source if source else _source
	var style: Transition = int(rules.get_value(&"transition")) as Transition if rules else Transition.FADE
	var time: float = maxf(float(rules.get_value(&"fade_time")), 0.01) if rules else fade_time
	var keep: bool = rules != null and bool(rules.get_value(&"keep_position"))
	var resume: bool = rules != null and bool(rules.get_value(&"resume"))
	var position: float = 0.0
	var waiting: bool = false
	if _deck:
		var current: float = _deck.get_position()
		_positions.set(_deck.track, current)
		waiting = style == Transition.FADE and _deck.is_started()
		position = current + (time if waiting else 0.0)
		_retire(_deck, style, time)
	
	if not keep:
		position = _positions.get(wanted, 0.0) if resume else 0.0
	_deck = null
	if wanted == null:
		return
	
	_deck = Deck.new(self, wanted, _layers)
	_deck.gain = 1.0 if style == Transition.CUT else 0.0
	_deck.rate = 1.0 / time
	_deck.start_at = position
	_deck.delay = time if waiting else 0.0
	_deck.player.pitch_scale = maxf(_spin, MIN_PITCH)
	if not waiting:
		_deck.start()


func _retire(deck: Deck, style: Transition, time: float) -> void:
	if style == Transition.CUT or not deck.is_started():
		deck.release()
		return
	
	deck.target = 0.0
	deck.rate = 1.0 / time
	_outgoing.append(deck)


func _step_decks(delta: float) -> void:
	for deck: Deck in _get_decks():
		if deck.delay > 0.0:
			deck.delay -= delta
			if deck.delay <= 0.0:
				deck.start()
			continue
		deck.gain = move_toward(deck.gain, deck.target, deck.rate * delta)
	
	for deck: Deck in _outgoing.duplicate():
		if is_zero_approx(deck.gain):
			deck.release()
			_outgoing.erase(deck)


func _step_layers(delta: float, inside: Array[GameObject]) -> void:
	var targets: Dictionary[MusicTrack, bool] = {}
	var submerged: bool = _player != null and _player.is_in_water()
	var water: MusicTrack = _get_water_layer(inside) if submerged else null
	if water:
		_water_track = water
		targets.set(water, true)
		_layer_times.set(water, fade_time)
	for region: GameObject in _get_inside(_layer_regions):
		var layer: MusicTrack = MusicDB.get_track(StringName(region.get_value(&"track")))
		if layer:
			targets.set(layer, true)
			_layer_times.set(layer, maxf(float(region.get_value(&"fade_time")), 0.01))
	
	for layer: MusicTrack in _layers:
		var time: float = _layer_times.get(layer, fade_time)
		_levels.set(layer, move_toward(_levels.get(layer, 0.0), 1.0 if targets.has(layer) else 0.0, delta / time))


func _apply() -> void:
	var water: float = _levels.get(_water_track, 0.0) if _water_track else 0.0
	for deck: Deck in _get_decks():
		var gain: float = deck.gain * _volume
		deck.mix.set_sync_stream_volume(0, _to_db(gain * cos(water * PI * 0.5)))
		for i: int in _layers.size():
			var layer: MusicTrack = _layers.get(i)
			var level: float = _levels.get(layer, 0.0)
			var amount: float = sin(level * PI * 0.5) if layer == _water_track else level
			deck.mix.set_sync_stream_volume(i + 1, _to_db(gain * amount))


func _set_spin(spin: float) -> void:
	_spin = spin
	for deck: Deck in _get_decks():
		deck.player.pitch_scale = maxf(spin, MIN_PITCH)
		if deck.is_started():
			deck.player.stream_paused = spin <= 0.0


func _set_muffled(muffled: bool) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	var effect: int = -1
	for i: int in AudioServer.get_bus_effect_count(index):
		if AudioServer.get_bus_effect(index, i) == _filter:
			effect = i
	
	if muffled and effect < 0:
		_filter.cutoff_hz = muffle_hz
		AudioServer.add_bus_effect(index, _filter)
	elif not muffled and effect >= 0:
		AudioServer.remove_bus_effect(index, effect)


func _to_db(gain: float) -> float:
	return maxf(linear_to_db(gain), SILENT_DB)


func _get_decks() -> Array[Deck]:
	var decks: Array[Deck] = _outgoing.duplicate()
	if _deck:
		decks.append(_deck)
	return decks


func _add_layer(id: StringName) -> void:
	var track: MusicTrack = MusicDB.get_track(id)
	if track and not _layers.has(track):
		_layers.append(track)


func _sorted_regions(area: LevelArea) -> Array[GameObject]:
	var regions: Array[GameObject] = []
	var order: Dictionary[GameObject, int] = {}
	for object: GameObject in area.regions.get_objects():
		if object.id == REGION_ID:
			order.set(object, regions.size())
			regions.append(object)
	regions.sort_custom(
			func(a: GameObject, b: GameObject) -> bool:
				var priority_a: int = int(a.get_value(&"priority"))
				var priority_b: int = int(b.get_value(&"priority"))
				if priority_a != priority_b:
					return priority_a > priority_b
				return order.get(a) > order.get(b)
	)
	return regions


func _get_inside(regions: Array[GameObject]) -> Array[GameObject]:
	var inside: Array[GameObject] = []
	if _player:
		for region: GameObject in regions:
			if region.shape.contains_point(region.shape.to_local(_player.global_position)):
				inside.append(region)
	
	return inside


func _get_source(inside: Array[GameObject]) -> GameObject:
	for region: GameObject in inside:
		if not String(region.get_value(&"track")).is_empty():
			return region
	
	return null


func _get_track(source: GameObject) -> MusicTrack:
	if source == null:
		return MusicDB.get_track(_area.music)
	
	var id: StringName = StringName(source.get_value(&"track"))
	return null if id == MusicDB.NONE else MusicDB.get_track(id)


func _get_water_layer(inside: Array[GameObject]) -> MusicTrack:
	for region: GameObject in inside:
		var id: StringName = StringName(region.get_value(&"underwater_layer"))
		if id == MusicDB.NONE:
			return null
		if not id.is_empty():
			return MusicDB.get_track(id)
	
	return MusicDB.get_track(_area.music_underwater_layer)


func _get_toggle(inside: Array[GameObject], key: StringName, fallback: bool) -> bool:
	for region: GameObject in inside:
		match int(region.get_value(key)):
			Toggle.ON:
				return true
			Toggle.OFF:
				return false
	
	return fallback


func _is_overridden() -> bool:
	if _player and _player.is_dead():
		return true
	
	for node: Node in get_tree().get_nodes_in_group(OVERRIDE_GROUP):
		if (node as AudioStreamPlayer).playing:
			return true
	
	return false


func _set_cap_music(enabled: bool) -> void:
	for node: Node in get_tree().get_nodes_in_group(OVERRIDE_GROUP):
		if node is CapMusic:
			(node as CapMusic).enabled = enabled


class Deck:
	var track: MusicTrack
	var player: AudioStreamPlayer
	var mix: AudioStreamSynchronized
	var gain: float = 0.0
	var target: float = 1.0
	var rate: float = 1.0
	var delay: float = 0.0
	var start_at: float = 0.0
	
	
	func _init(owner: LevelMusic, deck_track: MusicTrack, layers: Array[MusicTrack]) -> void:
		track = deck_track
		mix = AudioStreamSynchronized.new()
		mix.stream_count = 1 + layers.size()
		mix.set_sync_stream(0, track.get_looped_stream())
		for i: int in layers.size():
			mix.set_sync_stream(i + 1, layers.get(i).get_looped_stream())
		player = AudioStreamPlayer.new()
		player.bus = owner.bus
		player.stream = mix
		owner.add_child(player)
	
	
	func start() -> void:
		delay = 0.0
		var length: float = mix.get_sync_stream(0).get_length()
		player.play(fmod(start_at, length) if length > 0.0 else 0.0)
	
	
	func is_started() -> bool:
		return player.playing or player.stream_paused
	
	
	func get_position() -> float:
		return player.get_playback_position() if is_started() else start_at
	
	
	func release() -> void:
		player.stop()
		player.queue_free()
