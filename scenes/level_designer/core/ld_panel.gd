@abstract class_name LDPanel
extends LDComponent

@export var view: Control
@export var title: String
@export var toggle_button: BaseButton
@export var action: StringName
@export var window_scale: Vector2 = Vector2.ONE
@export var dim_backdrop: bool = true
@export var screen_margin: Vector2 = Vector2(160, 96)
@export var shrink_vertically: bool = false
@export var max_size: Vector2 = Vector2.INF
@export var presentation: LDWindow.Presentation = LDWindow.Presentation.MODAL
@export var rail_focus: bool = false
@export var columns: BoxContainer
@export var stacked_list: Control
@export var stacked_list_height: float = 84.0

var _base_size: Vector2
var _column_widths: Dictionary[Control, float] = {}
var _column_flags: Dictionary[Control, int] = {}
var _list_height: float = 0.0


func _enter_tree() -> void:
	get_viewport().size_changed.connect(fit_view)
	if is_node_ready():
		fit_view()


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(fit_view)


func _unhandled_input(event: InputEvent) -> void:
	if not action.is_empty() and editor.is_shortcut(event, action):
		toggle()
		get_viewport().set_input_as_handled()


func _setup() -> void:
	editor.interface_handler.window.adopt(view)
	_base_size = view.custom_minimum_size
	if stacked_list:
		_list_height = stacked_list.custom_minimum_size.y
	
	if columns:
		for child: Node in columns.get_children():
			if child is Control:
				_column_widths.set(child, (child as Control).custom_minimum_size.x)
				_column_flags.set(child, (child as Control).size_flags_vertical)
	
	LDUi.bind_button(toggle_button, toggle)
	editor.interface_handler.panel_changed.connect(
			func(panel: LDPanel) -> void:
				LDUi.set_active(toggle_button, panel == self)
	)


func open() -> void:
	editor.interface_handler.show_panel(self)


func close() -> void:
	if is_open():
		editor.interface_handler.hide_panel()


func toggle() -> void:
	editor.interface_handler.toggle_panel(self)


func is_open() -> bool:
	return editor.interface_handler.current_panel == self


func fit_view() -> void:
	if presentation != LDWindow.Presentation.MODAL and handler:
		_fit_sheet(editor.interface_handler.window.get_sheet_content_size(presentation))
		return
	
	_stack_columns(false)
	var screen: Vector2 = view.get_viewport_rect().size
	if handler:
		var window: LDWindow = editor.interface_handler.window
		screen = screen / editor.interface_handler.get_ui_scale() - window.get_chrome_size()
	var fitted: Vector2 = (screen - screen_margin).min(max_size).max(_base_size)
	if shrink_vertically:
		fitted.y = _base_size.y
	view.custom_minimum_size = fitted


func refit() -> void:
	if is_open():
		editor.interface_handler.window.queue_fit()


func get_title() -> String:
	return title


func _fit_sheet(available: Vector2) -> void:
	_stack_columns(available.x < _base_size.x)
	view.custom_minimum_size = Vector2(0.0, available.y)


func _stack_columns(stacked: bool) -> void:
	if columns == null:
		return
	
	columns.vertical = stacked
	if stacked_list:
		stacked_list.custom_minimum_size.y = stacked_list_height if stacked else _list_height
	
	for child: Control in _column_widths:
		child.custom_minimum_size.x = 0.0 if stacked else _column_widths.get(child)
		var fills: bool = stacked and child.size_flags_horizontal & Control.SIZE_EXPAND != 0
		child.size_flags_vertical = Control.SIZE_EXPAND_FILL if fills else _column_flags.get(child)


func _on_open() -> void:
	pass


func _on_close() -> void:
	pass
