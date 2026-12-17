@tool
class_name SettingsCategoryEditorInput
extends SettingsCategory

const OTHER_GROUP: String = "Other"
const GROUPS: Dictionary[String, PackedStringArray] = {
	"File": ["ld_new", "ld_open", "ld_save", "ld_save_as", "ld_playtest", "ld_back"],
	"Edit": [
		"ld_undo",
		"ld_redo",
		"ld_cut",
		"ld_copy",
		"ld_paste",
		"ld_duplicate",
		"ld_delete",
		"ld_select_all",
		"ld_move_to_layer_front",
		"ld_move_to_layer_back",
		"ld_nudge_left",
		"ld_nudge_right",
		"ld_nudge_up",
		"ld_nudge_down",
	],
	"Tools": [
		"ld_tool_select",
		"ld_tool_move",
		"ld_tool_place",
		"ld_tool_brush",
		"ld_tool_rotate",
		"ld_tool_scale",
		"ld_tool_next",
		"ld_tool_previous",
		"ld_snap_bypass",
	],
	"Hotbar": [
		"ld_hotbar_1",
		"ld_hotbar_2",
		"ld_hotbar_3",
		"ld_hotbar_4",
		"ld_hotbar_5",
		"ld_hotbar_6",
		"ld_hotbar_7",
		"ld_hotbar_8",
		"ld_hotbar_9",
		"ld_hotbar_10",
		"ld_hotbar_next",
		"ld_hotbar_previous",
	],
	"Panels & Layers": ["ld_panel_objects", "ld_panel_properties", "ld_panel_layers", "ld_layer_up", "ld_layer_down"],
	"Camera": [
		"ld_camera_reset",
		"ld_zoom_in",
		"ld_zoom_out",
		"ld_zoom_in_axis",
		"ld_zoom_out_axis",
		"ld_pan",
		"ld_pan_hold",
		"ld_pan_left",
		"ld_pan_right",
		"ld_pan_up",
		"ld_pan_down",
	],
	"Cursor": ["ld_click", "ld_confirm", "ld_cursor_left", "ld_cursor_right", "ld_cursor_up", "ld_cursor_down"],
}
const LABELS: Dictionary[String, String] = {
	"ld_save_as": "Save As",
	"ld_back": "Back",
	"ld_select_all": "Select All",
	"ld_move_to_layer_front": "To Front Layer",
	"ld_move_to_layer_back": "To Back Layer",
	"ld_tool_next": "Next Tool",
	"ld_tool_previous": "Previous Tool",
	"ld_snap_bypass": "Bypass Snap",
	"ld_hotbar_next": "Next Slot",
	"ld_hotbar_previous": "Previous Slot",
	"ld_panel_objects": "Objects Panel",
	"ld_panel_properties": "Properties Panel",
	"ld_panel_layers": "Layers Panel",
	"ld_camera_reset": "Reset Camera",
	"ld_zoom_in_axis": "Zoom In (Axis)",
	"ld_zoom_out_axis": "Zoom Out (Axis)",
	"ld_pan_hold": "Hold to Pan",
}

@export var input_map: LDInputMap


func _ready() -> void:
	if Engine.is_editor_hint() or input_map == null:
		return
	
	for shortcut: LDShortcut in input_map.shortcuts:
		var setting: SettingsTypeInput = SettingsTypeInput.new()
		setting.name = label_for(shortcut.action)
		setting.setting_key = shortcut.action
		setting.default_value = shortcut.events.duplicate()
		add_child(setting)


func groups() -> Dictionary[String, Array]:
	var grouped: Dictionary[String, Array] = {}
	for setting: SettingsType in settings():
		var group: String = OTHER_GROUP
		for title: String in GROUPS:
			if GROUPS.get(title).has(setting.setting_key):
				group = title
		if not grouped.has(group):
			grouped.set(group, [])
		grouped.get(group).append(setting)
	
	var ordered: Dictionary[String, Array] = {}
	for title: String in GROUPS.keys() + [OTHER_GROUP]:
		if grouped.has(title):
			ordered.set(title, grouped.get(title))
	return ordered


func rebind(setting: SettingsTypeInput, events: Array[InputEvent]) -> void:
	setting.current_value = events


static func label_for(action: StringName) -> String:
	var key: String = String(action)
	if LABELS.has(key):
		return LABELS.get(key)
	
	if key.begins_with("ld_hotbar_") and key.trim_prefix("ld_hotbar_").is_valid_int():
		return "Slot %s" % key.trim_prefix("ld_hotbar_")
	
	return key.trim_prefix("ld_").trim_prefix("tool_").capitalize()
