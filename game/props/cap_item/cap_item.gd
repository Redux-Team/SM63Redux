class_name CapItem
extends Entity

const PICKUP_SFX_DB: float = -10.0

@export var cap: StringName = &""
@export var collect_sfx: AudioStream
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var duration: float = 0.0
@export var infinite: bool = false
@export var clear_powerups: bool = false:
	set(c):
		clear_powerups = c
		if outline:
			outline.shown = c
@export var outline: SpriteOutline


func _on_entity_check_area_player_entered(player: Player) -> void:
	if clear_powerups:
		player.caps.stop()
	player.caps.end(cap)
	player.caps.start(cap, infinite)
	var mode: CapMode = player.caps.get_mode(cap) as CapMode
	if mode and duration > 0.0:
		mode.limit = duration
	#if collect_sfx:
		#SFX.build(collect_sfx).set_db(PICKUP_SFX_DB).play()
	queue_free()
