class_name SlantEffect
extends RichTextEffect

var bbcode: String = "slant"


func _process_custom_fx(char_fx: CharFXTransform) -> bool:
	var amount: float = char_fx.env.get("amount", 0.25)
	char_fx.transform = char_fx.transform * Transform2D(Vector2.RIGHT, Vector2(-amount, 1.0), Vector2.ZERO)
	return true
