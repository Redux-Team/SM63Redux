class_name Level
extends Node2D

signal loaded
signal coins_changed(kind: StringName, count: int, total: int)
signal shine_collected(uuid: StringName)
signal star_coin_collected(uuid: StringName)
signal mission_chosen
signal kickout_requested
signal retry_requested(clean: bool)
signal exit_requested

enum Context {
	CAMPAIGN,
	PLAYTEST,
}

const ATTACH_BUDGET_USEC: int = 6000
const DEBUG_SPAWN_ID: StringName = &"debug_spawn"
const CAMERA_FLOOR_MARGIN: float = 32.0
const FALL_OUT_MARGIN: float = 64.0

@export var world: Node2D
@export var culler: LevelCuller
@export var camera: LevelCamera
@export var hud: PlayerHUD
@export var dialog: DialogBox
@export var silhouette_source: SilhouetteSource
@export var silhouette_material: Material
@export var background: LevelBackground
@export var music: LevelMusic
@export var death_plane: DeathPlane
@export var mission_select: MissionSelect
@export var context: Context = Context.CAMPAIGN

var spawn_override: StringName = &""
var progress: LevelProgress = LevelProgress.new()
var mission: StringName = &""
var pause_locked: bool = false
var _data: LevelData
var _area: LevelArea
var _area_data: AreaData
var _player: Player
var _time: float = 0.0
var _coins: Dictionary[StringName, Dictionary] = {}
var _pending: Array[GameObject] = []
var _pending_layers: Array[LevelLayer] = []
var _world_frozen: bool = false
var _soft_paused: bool = false
var _debug_spawns: Dictionary[StringName, Vector2] = {}
var _last_shine: StringName = &""
var _goals: Dictionary[LevelGoals.Kind, Array] = {}


static func of(node: Node) -> Level:
	var current: Node = node
	while current and not current is Level:
		current = current.get_parent()
	
	return current as Level


func _enter_tree() -> void:
	add_to_group(&"level")


func _physics_process(delta: float) -> void:
	if not is_time_stopped():
		_time += delta
	if _player and _player.global_position.y > death_plane.line + FALL_OUT_MARGIN:
		fall_out()


func get_time() -> float:
	return _time


func register_coin(kind: StringName, group: StringName = &"default") -> void:
	var counter: Vector2i = _get_counter(kind, group)
	_set_counter(kind, group, counter + Vector2i(0, 1))


func collect_coin(kind: StringName, amount: int = 1, group: StringName = &"default") -> int:
	var counter: Vector2i = _get_counter(kind, group) + Vector2i(amount, 0)
	_set_counter(kind, group, counter)
	return counter.x


func get_coin_counter(kind: StringName, group: StringName = &"default") -> Vector2i:
	return _get_counter(kind, group)


func collect_shine(uuid: StringName) -> void:
	progress.add(uuid)
	_last_shine = uuid
	shine_collected.emit(uuid)


func collect_star_coin(uuid: StringName) -> void:
	progress.add(uuid)
	star_coin_collected.emit(uuid)


func request_kickout() -> bool:
	if not kickout_requested.get_connections().is_empty():
		kickout_requested.emit()
		return true
	if can_exit():
		request_exit()
		return true
	return false


func can_retry() -> bool:
	return not retry_requested.get_connections().is_empty()


func request_retry(clean: bool = false) -> void:
	retry_requested.emit(clean)


func can_exit() -> bool:
	return not exit_requested.get_connections().is_empty()


func request_exit() -> void:
	exit_requested.emit()


func set_world_frozen(frozen: bool) -> void:
	_world_frozen = frozen
	if _pending.is_empty():
		_apply_world_frozen()


func set_soft_paused(paused: bool) -> void:
	_soft_paused = paused
	if _pending.is_empty():
		_apply_world_frozen()


func is_soft_paused() -> bool:
	return _soft_paused


func is_world_frozen() -> bool:
	return _world_frozen


func is_time_stopped() -> bool:
	return _world_frozen or _soft_paused


func load_data(data: LevelData, area_uuid: StringName = &"") -> void:
	if not Threaded.defer(prepare.bind(data, area_uuid), attach, get_tree()):
		prepare(data, area_uuid)
		attach(0)


func prepare(data: LevelData, area_uuid: StringName = &"") -> void:
	_data = data
	for kind: LevelGoals.Kind in [LevelGoals.Kind.SHINE, LevelGoals.Kind.STAR_COIN]:
		_goals.set(kind, LevelGoals.from_data(data, kind))
	MusicDB.set_custom(data.custom_music)
	_area_data = data.find_area(area_uuid)
	if _area_data == null:
		_area_data = data.areas.front()
	_area = LevelArea.build(_area_data, GameObject.Context.GAME)
	_pending.clear()
	_pending_layers.clear()
	_debug_spawns.clear()
	for layer: LevelLayer in _area.get_layers():
		for object: GameObject in layer.get_objects():
			if object.id == DEBUG_SPAWN_ID:
				_debug_spawns[object.uuid] = object.position
				layer.remove_object(object)
				object.free()
				continue
			
			layer.get_objects_root().remove_child(object)
			_pending.append(object)
			_pending_layers.append(layer)


func attach(budget_usec: int = ATTACH_BUDGET_USEC) -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(_area)
	background.apply_data(_area_data.background)
	var start: int = Time.get_ticks_usec()
	for i: int in _pending.size():
		var layer: LevelLayer = _pending_layers.get(i)
		layer.get_objects_root().add_child(_pending.get(i))
		if budget_usec > 0 and Time.get_ticks_usec() - start > budget_usec:
			await get_tree().process_frame
			start = Time.get_ticks_usec()
	
	_pending.clear()
	_pending_layers.clear()
	_apply_world_frozen()
	death_plane.area = _area
	camera.lowest_center = death_plane.get_content_bottom() + CAMERA_FLOOR_MARGIN
	culler.floor_line = death_plane.get_content_bottom()
	culler.kill_line = death_plane.line
	for object: GameObject in _area.get_all_objects():
		if object.game_root is Player:
			_player = object.game_root
		else:
			_track(object)
	culler.refresh()
	
	if _player:
		_apply_spawn_override()
		_keep_behind_player()
		_bind_player()
	music.start(_area, _player)
	
	loaded.emit()
	if needs_mission():
		pause_locked = true
		set_world_frozen(true)
		mission_select.open(self)


func respawn(old: GameObject, data: ObjectData, drops_rewards: bool = false) -> void:
	var layer: LevelLayer = _area.get_layer_of(old)
	var object: GameObject = ObjectRegistry.spawn(data, GameObject.Context.GAME) if layer else null
	if object == null:
		return
	
	var entity: Entity = object.game_root as Entity
	if entity:
		entity.drops_rewards = drops_rewards
	var at: int = layer.remove_object(old)
	old.queue_free()
	layer.add_object(object, at)
	_track(object)
	if _player and _renders_silhouette(layer) and _is_in_front(object):
		_attach_silhouette(object)


func dismantle() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	music.end()
	var objects: Array[GameObject] = []
	if _area:
		objects = _area.get_all_objects()
	objects.reverse()
	await Teardown.free_nodes(objects, get_tree())


func track_spawned(entity: Entity) -> void:
	if not entity.cull_when_offscreen or _area == null:
		return
	
	var layer: LevelLayer = _area.get_layer_of(entity)
	if layer and layer.is_effective_decoration():
		return
	
	culler.track(entity)


func fall_out() -> void:
	if not _player or not _can_fall_out():
		return
	
	_player.hide()
	var health: HealthComponent = _player.get_component(HealthComponent)
	health.damage(health.get_hp(), HitBox.DamageType.GENERIC)


func get_level_name() -> String:
	return _data.level_name if _data and not _data.level_name.is_empty() else "Untitled Level"


func get_scenario_name() -> String:
	return _entry_title(LevelGoals.Kind.SHINE, mission) if is_kickout() and not mission.is_empty() else get_level_name()


func get_scenario_description() -> String:
	var entry: Dictionary = _find_entry(LevelGoals.Kind.SHINE, mission) if is_kickout() else {}
	return entry.get("description", "") if not entry.is_empty() else _data.description if _data else ""


func get_shine_title(uuid: StringName) -> String:
	return _entry_title(LevelGoals.Kind.SHINE, uuid) if not uuid.is_empty() else get_level_name()


func get_last_shine() -> StringName:
	return _last_shine


func get_shines() -> Array[Dictionary]:
	return _entries_for(LevelGoals.Kind.SHINE)


func get_current_shine() -> int:
	return LevelGoals.find_index(_goal_list(LevelGoals.Kind.SHINE), mission) if is_kickout() else -1


func get_star_coins() -> Array[Dictionary]:
	return _entries_for(LevelGoals.Kind.STAR_COIN)


func is_kickout() -> bool:
	return _data != null and _data.kickout


func obfuscates_shines() -> bool:
	return _data != null and _data.obfuscate_shines


func needs_mission() -> bool:
	return is_kickout() and mission.is_empty() and not _goal_list(LevelGoals.Kind.SHINE).is_empty()


func is_collected(uuid: StringName) -> bool:
	return progress.has(uuid)


func choose_mission(uuid: StringName) -> void:
	mission = uuid
	mission_select.close()
	pause_locked = false
	set_world_frozen(false)
	mission_chosen.emit()


func get_area() -> LevelArea:
	return _area


func get_player() -> Player:
	return _player


func _goal_list(kind: LevelGoals.Kind) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	entries.assign(_goals.get(kind, []))
	return entries


func _find_entry(kind: LevelGoals.Kind, uuid: StringName) -> Dictionary:
	var entries: Array[Dictionary] = _goal_list(kind)
	var index: int = LevelGoals.find_index(entries, uuid)
	return entries.get(index) if index >= 0 else {}


func _entry_title(kind: LevelGoals.Kind, uuid: StringName) -> String:
	var entry: Dictionary = _find_entry(kind, uuid)
	return LevelGoals.title_of(kind, entry) if not entry.is_empty() else get_level_name()


func _entries_for(kind: LevelGoals.Kind) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry: Dictionary in _goal_list(kind):
		entries.append({
			"uuid": entry.get("uuid"),
			"number": entry.get("number"),
			"name": LevelGoals.title_of(kind, entry),
			"description": entry.get("description", ""),
			"collected": progress.has(entry.get("uuid")),
		})
	return entries


func _apply_world_frozen() -> void:
	var frozen: bool = _world_frozen or _soft_paused
	world.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	camera.frozen = frozen
	if _player:
		_player.object.process_mode = (
				Node.PROCESS_MODE_ALWAYS
				if _soft_paused and not _world_frozen
				else Node.PROCESS_MODE_INHERIT
		)


func _get_counter(kind: StringName, group: StringName) -> Vector2i:
	return _coins.get_or_add(kind, {}).get(group, Vector2i.ZERO)


func _set_counter(kind: StringName, group: StringName, counter: Vector2i) -> void:
	_coins.get_or_add(kind, {}).set(group, counter)
	_emit_counter(kind)


func _emit_counter(kind: StringName) -> void:
	var total: Vector2i = Vector2i.ZERO
	for each: Vector2i in _coins[kind].values():
		total += each
	coins_changed.emit(kind, total.x, total.y)


func _track(object: GameObject) -> void:
	if not object.cullable:
		return
	
	culler.track_visuals(object)
	var entity: Entity = object.game_root as Entity
	if entity and not entity.cull_when_offscreen:
		return
	
	var layer: LevelLayer = _area.get_layer_of(object)
	if layer and layer.is_effective_decoration():
		return
	
	if object.game_root is Node2D:
		culler.track(object.game_root, object)


func _can_fall_out() -> bool:
	return not _player.is_dead() and not _player.machine.is_active(&"ShineGet")


func _apply_spawn_override() -> void:
	if _debug_spawns.has(spawn_override):
		_player.object.position = _debug_spawns[spawn_override]


func _keep_behind_player() -> void:
	var layer: LevelLayer = _area.get_layer_of(_player.object)
	for object: GameObject in layer.get_objects():
		if object.behind_player and object.get_index() > _player.object.get_index():
			layer.get_objects_root().move_child(object, _player.object.get_index())


func _bind_player() -> void:
	camera.follow(_player)
	hud.bind(_player)
	if not coins_changed.is_connected(hud.set_coins):
		coins_changed.connect(hud.set_coins)
	for kind: StringName in _coins:
		_emit_counter(kind)
	silhouette_source.anchor = _player
	silhouette_source.targets = _player.silhouette_targets
	silhouette_source.reset_anchor()
	_attach_silhouettes()


func _attach_silhouettes() -> void:
	var in_front: bool = false
	for object: GameObject in _area.get_all_objects():
		if in_front and _renders_silhouette(_area.get_layer_of(object)):
			_attach_silhouette(object)
		in_front = in_front or object == _player.object


func _is_in_front(object: GameObject) -> bool:
	var layer: LevelLayer = _area.get_layer_of(object)
	var player_layer: LevelLayer = _area.get_layer_of(_player.object)
	if layer != player_layer:
		return layer.get_index() > player_layer.get_index()
	return object.get_index() > _player.object.get_index()


func _renders_silhouette(layer: LevelLayer) -> bool:
	return layer == null or not layer.is_effective_decoration() or layer.silhouette


func _attach_silhouette(object: GameObject) -> void:
	if Settings.graphics.effects() == SettingsCategoryGraphics.Effects.MINIMAL:
		return
	for occluder: CanvasItem in object.get_occluders():
		var view: SilhouetteView = SilhouetteView.new()
		view.source = silhouette_source
		view.material = silhouette_material
		occluder.add_child(view)
