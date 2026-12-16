class_name FpsCounter
extends PanelContainer

const REFRESH_MSEC: int = 250

var _label: Label = Label.new()
var _last_msec: int = 0


func _init() -> void:
	set_meta(GDSS.MODE_META, GDSS.GdssMode.ENABLE)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GDSS.add_class(self, "FpsCounter")
	GDSS.add_class(_label, "FpsText")
	add_child(_label)
	_refresh()


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - _last_msec >= REFRESH_MSEC:
		_refresh()


func _refresh() -> void:
	_last_msec = Time.get_ticks_msec()
	_label.text = "%d FPS" % Engine.get_frames_per_second()
