extends PlayerState

## Hurtbox removed when the player dies.
@export var hurt_box: HurtBox
@export var cap_music: CapMusic
## Roots whose areas stop detecting and being detected once the player dies.
@export var area_roots: Array[Node] = []
## Draw order given to the player so the death plays above the level.
@export var z_index: int = RenderingServer.CANVAS_ITEM_Z_MAX
## Time frozen on the hit before falling.
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var fall_delay: float = 1.0


func _enter() -> void:
	player.collision_mask = 0
	player.collision_layer = 0
	for root: Node in area_roots:
		for area: Node in root.find_children("*", "Area2D", true, false):
			area.set_deferred(&"monitoring", false)
			area.set_deferred(&"monitorable", false)
	player.z_index = z_index
	player.z_as_relative = false
	player.disable()
	hurt_box.stop_blink()
	hurt_box.queue_free()
	cap_music.process_mode = Node.PROCESS_MODE_DISABLED
	cap_music.stop()
	var cam: LevelCamera = Level.of(player).camera
	cam.lock()
	cam._target_zoom = 2.5
	cam.shake(2, 0.2)


func _next() -> StringName:
	return &"DeathFall" if time >= fall_delay else &""
