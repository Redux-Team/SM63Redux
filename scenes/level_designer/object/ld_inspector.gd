class_name LDInspector
extends LDPanel

const HIDDEN_GROUP: StringName = &"Style"
const RESET_SIZE: float = 20.0
const RESET_CLASS: String = "MiniIcon"

static var _collapsed: Dictionary[String, bool] = {}

@export var container: VBoxContainer
@export var empty_label: Label
@export var section_scene: PackedScene
@export var reset_icon: Texture2D

var _bindings: Array[PropertyBinding] = []
var _objects: Array[GameObject] = []
var _signature: Array = []
var _section: Control


static func make_row(binding: PropertyBinding, default: Variant, icon: Texture2D) -> Control:
	var widget: PropertyWidget = PropertyWidget.create(binding)
	if widget == null:
		return widget
	
	LDForm.compact(widget)
	var row: HBoxContainer = HBoxContainer.new()
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(widget)
	if default == null:
		var slot: Control = Control.new()
		slot.custom_minimum_size = Vector2(RESET_SIZE, RESET_SIZE)
		row.add_child(slot)
		return row
	
	var reset: Button = Button.new()
	reset.icon = icon
	reset.expand_icon = true
	reset.custom_minimum_size = Vector2(RESET_SIZE, RESET_SIZE)
	GDSS.add_class(reset, RESET_CLASS)
	reset.focus_mode = Control.FOCUS_NONE
	reset.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(binding.set_value.bind(default))
	Tooltip.set_text(reset, "Reset to Default", Tooltip.Placement.ABOVE)
	row.add_child(reset)
	var sync: Callable = func(value: Variant) -> void:
		reset.modulate.a = 0.0 if value == default else 1.0
		reset.mouse_filter = \
				Control.MOUSE_FILTER_IGNORE if value == default else Control.MOUSE_FILTER_STOP
	binding.changed.connect(sync)
	sync.call(binding.get_value())
	return row


static func is_editable(property: ObjectProperty) -> bool:
	return (
			not property.hidden
			and property.type != ObjectProperty.Type.PACKED_VECTOR2
			and property.group != HIDDEN_GROUP
	)


static func get_shared_properties(objects: Array[GameObject]) -> Array[ObjectProperty]:
	var shared: Array[ObjectProperty] = []
	if objects.is_empty():
		return shared
	
	var order: Array[StringName] = [&""]
	for property: ObjectProperty in (objects.front() as GameObject).properties:
		if not is_editable(property):
			continue
		
		if objects.all(
				func(object: GameObject) -> bool:
					return object.get_object_property(property.key) != null
		):
			shared.append(property)
			if not order.has(property.group):
				order.append(property.group)
	
	var sorted: Array[ObjectProperty] = []
	for group: StringName in order:
		sorted.append_array(
				shared.filter(
						func(property: ObjectProperty) -> bool: return (property.group == group)
				)
		)
	return sorted


func _setup() -> void:
	super()
	editor.object_handler.selection.changed.connect(_on_selection_changed)
	editor.object_handler.objects_changed.connect(_refresh)
	_on_selection_changed()


func get_title() -> String:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	if objects.size() == 1:
		return "Properties - %s" % objects.front().display_name
	return "Properties - %d objects" % objects.size()


func _on_open() -> void:
	_rebuild()


func _on_selection_changed() -> void:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	var empty: bool = get_shared_properties(objects).is_empty()
	LD.set_disabled(toggle_button, empty)
	if empty:
		close()
	elif is_open():
		_rebuild()
		editor.interface_handler.window.set_title(get_title())


func _rebuild() -> void:
	var objects: Array[GameObject] = []
	objects.assign(editor.object_handler.selection.get_objects().filter(_is_alive))
	var signature: Array = _signature_of(objects)
	_objects = objects
	if signature == _signature and not _bindings.is_empty():
		_refresh()
		return
	
	_signature = signature
	LD.clear(container)
	_section = null
	_bindings.clear()
	var properties: Array[ObjectProperty] = get_shared_properties(objects)
	empty_label.visible = properties.is_empty()
	empty_label.text = "Nothing selected" if objects.is_empty() else "Nothing to edit"
	if properties.is_empty():
		refit()
		return
	
	refit()
	var section: Variant = null
	var added: Dictionary[StringName, PropertyBinding] = {}
	var rows: Dictionary[StringName, Control] = {}
	for property: ObjectProperty in properties:
		if property.group != section:
			section = property.group
			_add_section(String(section) if not section.is_empty() else "Properties")
		
		var key: StringName = property.key
		var getter: Callable = func() -> Variant:
			return _objects.front().get_value(key)
		var setter: Callable = func(value: Variant) -> void:
			editor.object_handler.set_values(_objects, key, value)
		var binding: PropertyBinding = PropertyBinding.new(
				getter,
				setter,
				property.get_label(),
				property.to_info(objects.front().icon),
		)
		rows[key] = _add(binding, property.coerce(null))
		added[key] = binding
	
	for property: ObjectProperty in properties:
		if added.has(property.disabled_by) and rows[property.key]:
			_link(rows[property.key], added[property.disabled_by])


func _refresh() -> void:
	if not _objects.all(_is_alive):
		_rebuild()
		return
	for binding: PropertyBinding in _bindings:
		binding.refresh()


func _add(binding: PropertyBinding, default: Variant = null) -> Control:
	var row: Control = make_row(binding, default, reset_icon)
	if row:
		_bindings.append(binding)
		(_section if _section else container).add_child(row)
	return row


func _link(row: Control, control: PropertyBinding) -> void:
	var widget: PropertyWidget = row.get_child(0) as PropertyWidget
	var sync: Callable = func(value: Variant) -> void:
		widget.set_editable(value != true)
	control.changed.connect(sync)
	sync.call(control.get_value())


func _add_section(text: String) -> void:
	var section: LDFoldSection = section_scene.instantiate() as LDFoldSection
	container.add_child(section)
	section.setup(text, not _collapsed.has(text))
	section.toggled.connect(
			func(expanded: bool) -> void:
				if expanded:
					_collapsed.erase(text)
				else:
					_collapsed[text] = true
	)
	_section = section.content


func _signature_of(objects: Array[GameObject]) -> Array:
	if objects.is_empty():
		return []
	
	var signature: Array = [objects.size()]
	for property: ObjectProperty in get_shared_properties(objects):
		signature.append_array([
			property.key,
			property.to_info(objects.front().icon),
			property.coerce(null),
		])
	
	return signature


func _is_alive(object: GameObject) -> bool:
	return (
			is_instance_valid(object)
			and object.is_inside_tree()
			and not object.is_queued_for_deletion()
	)
