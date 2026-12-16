extends OptionButton


func _ready() -> void:
	for mode: String in Singleton.InputEmulation.keys():
		add_item(mode.capitalize())
	select(Singleton.input_emulation)
	item_selected.connect(func(index: int) -> void: Singleton.set_input_emulation(index as Singleton.InputEmulation))
