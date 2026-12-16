extends RichTextLabel

const TEXT: String = """[b]profile[/b]
fps: %s
process: %.4fms
physics: %.4fms
draw calls: %d

memory: %s - %s
vram: %s

objects: %d
nodes: %d
orphans: %d
"""
const REFRESH_MSEC: int = 250

var _last_msec: int = -REFRESH_MSEC


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - _last_msec < REFRESH_MSEC:
		return
	
	_last_msec = Time.get_ticks_msec()
	@warning_ignore("narrowing_conversion")
	text = TEXT % [
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		
		String.humanize_size(Performance.get_monitor(Performance.MEMORY_STATIC)),
		String.humanize_size(OS.get_memory_info().available),
		String.humanize_size(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		
		Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
	]
