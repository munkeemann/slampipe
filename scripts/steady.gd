class_name Steady
extends RefCounted
## Keeps Godot's shader compiler from crashing the game on Windows (native/steady_locale.c tells the story). The helper is
## loaded by hand because other systems neither have nor need it.

const HELPER := "res://native/steady_locale.gdextension"

static func begin() -> bool:
	if OS.get_name() != "Windows" or not FileAccess.file_exists(HELPER):
		return false
	if GDExtensionManager.is_extension_loaded(HELPER):
		return true
	return GDExtensionManager.load_extension(HELPER) == GDExtensionManager.LOAD_STATUS_OK
