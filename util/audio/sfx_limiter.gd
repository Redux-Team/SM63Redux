class_name SFXLimiter
extends Node

const BUS_LIMITS: Dictionary[StringName, int] = {
	&"SFX": 32,
	&"Player": 16,
}
const STREAM_LIMIT: int = 6
const MUTED_DB: float = -80.0

var _known: Dictionary[Node, bool] = {}
var _players: Array[AudioStreamPlayer] = []
var _players_2d: Array[AudioStreamPlayer2D] = []
var _playing: Array[Node] = []
var _positions: Dictionary[Node, float] = {}
var _muted: Dictionary[int, float] = {}
var _dirty: bool = false


static func _is_audible(player: Node) -> bool:
	return player.get(&"playing") and player.get(&"stream") != null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for node: Node in get_tree().root.find_children("*", "", true, false):
		_on_node_added(node)
	get_tree().node_added.connect(_on_node_added)


func _process(_delta: float) -> void:
	if _dirty:
		_rebuild()
	_playing.clear()
	_positions.clear()
	for player: AudioStreamPlayer in _players:
		if player.playing and player.stream != null:
			_playing.append(player)
			_positions.set(player, player.get_playback_position())
	for player: AudioStreamPlayer2D in _players_2d:
		if player.playing and player.stream != null:
			_playing.append(player)
			_positions.set(player, player.get_playback_position())
	if _playing.is_empty() and _muted.is_empty():
		return
	
	_playing.sort_custom(func(a: Node, b: Node) -> bool: return _positions.get(a) < _positions.get(b))
	var bus_counts: Dictionary[StringName, int] = {}
	var stream_counts: Dictionary[String, int] = {}
	for player: Node in _playing:
		var bus: StringName = player.get(&"bus")
		var key: String = "%s:%d" % [bus, (player.get(&"stream") as Object).get_instance_id()]
		var on_bus: int = bus_counts.get(bus, 0) + 1
		var on_stream: int = stream_counts.get(key, 0) + 1
		bus_counts.set(bus, on_bus)
		stream_counts.set(key, on_stream)
		if on_bus > BUS_LIMITS.get(bus, on_bus) or on_stream > STREAM_LIMIT:
			_mute(player)
		elif _muted.has(player.get_instance_id()):
			_unmute(player)
	for id: int in _muted.keys():
		var player: Node = instance_from_id(id) as Node
		if player and not _is_audible(player):
			_unmute(player)


func _mute(player: Node) -> void:
	if not _muted.has(player.get_instance_id()):
		_muted.set(player.get_instance_id(), player.get(&"volume_db"))
		player.set(&"volume_db", MUTED_DB)


func _unmute(player: Node) -> void:
	player.set(&"volume_db", _muted.get(player.get_instance_id()))
	_muted.erase(player.get_instance_id())


func _rebuild() -> void:
	_dirty = false
	_players.clear()
	_players_2d.clear()
	for node: Node in _known:
		if node is AudioStreamPlayer2D:
			_players_2d.append(node)
		else:
			_players.append(node)
	var muted: Dictionary[int, float] = {}
	for id: int in _muted.keys():
		var node: Node = instance_from_id(id) as Node
		if node and _known.has(node):
			muted.set(id, _muted.get(id))
		elif node:
			node.set(&"volume_db", _muted.get(id))
	_muted = muted


func _on_node_added(node: Node) -> void:
	if _known.has(node) or not (node is AudioStreamPlayer or node is AudioStreamPlayer2D):
		return
	
	_known.set(node, true)
	node.tree_exited.connect(_forget.bind(node), CONNECT_ONE_SHOT)
	if _dirty:
		return
	if node is AudioStreamPlayer2D:
		_players_2d.append(node)
	else:
		_players.append(node)


func _forget(node: Node) -> void:
	_known.erase(node)
	_dirty = true
