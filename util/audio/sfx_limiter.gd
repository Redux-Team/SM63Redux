class_name SFXLimiter
extends Node

const BUS_LIMITS: Dictionary[StringName, int] = {
	&"SFX": 32,
	&"Player": 16,
}
const STREAM_LIMIT: int = 6
const MUTED_DB: float = -80.0
const VOLUME_META: StringName = &"sfx_limiter_volume"

var _players: Array[Node] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for node: Node in get_tree().root.find_children("*", "", true, false):
		_on_node_added(node)
	get_tree().node_added.connect(_on_node_added)


func _process(_delta: float) -> void:
	var playing: Array[Node] = []
	var tracked: Array[Node] = []
	for player: Node in _players:
		if not is_instance_valid(player):
			continue
		
		tracked.append(player)
		if player.get(&"playing") and player.get(&"stream") != null:
			playing.append(player)
		elif player.has_meta(VOLUME_META):
			_unmute(player)
	
	_players = tracked
	playing.sort_custom(
			func(a: Node, b: Node) -> bool:
				return a.call(&"get_playback_position") < b.call(&"get_playback_position")
	)
	var bus_counts: Dictionary[StringName, int] = {}
	var stream_counts: Dictionary[String, int] = {}
	for player: Node in playing:
		var bus: StringName = player.get(&"bus")
		var key: String = "%s:%d" % [bus, (player.get(&"stream") as Object).get_instance_id()]
		bus_counts[bus] = bus_counts.get(bus, 0) + 1
		stream_counts[key] = stream_counts.get(key, 0) + 1
		var over_bus: bool = bus_counts[bus] > BUS_LIMITS.get(bus, bus_counts[bus])
		if over_bus or stream_counts[key] > STREAM_LIMIT:
			_mute(player)
		elif player.has_meta(VOLUME_META):
			_unmute(player)


func _mute(player: Node) -> void:
	if not player.has_meta(VOLUME_META):
		player.set_meta(VOLUME_META, player.get(&"volume_db"))
		player.set(&"volume_db", MUTED_DB)


func _unmute(player: Node) -> void:
	player.set(&"volume_db", player.get_meta(VOLUME_META))
	player.remove_meta(VOLUME_META)


func _on_node_added(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		_players.append(node)
