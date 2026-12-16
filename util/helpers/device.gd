## Helper class to easily distinguish which device the current instance
## is running on.
class_name Device


static func is_mobile() -> bool:
	match Singleton.input_emulation:
		Singleton.InputEmulation.TOUCH:
			return true
		Singleton.InputEmulation.KEYBOARD, Singleton.InputEmulation.CONTROLLER:
			return false
	
	if OS.has_feature("mobile"):
		return true
	elif OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	
	return false


static func is_desktop() -> bool:
	if OS.has_feature("windows") or OS.has_feature("linuxbsd") or OS.has_feature("macos"):
		return true
	elif OS.has_feature("web_windows") or OS.has_feature("web_linuxbsd") or OS.has_feature("web_macos"):
		return true
	
	return false
