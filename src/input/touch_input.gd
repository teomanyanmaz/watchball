class_name TouchInput
extends RefCounted

## Turns a pointer position into a target bar angle: the bar points from its pivot toward the
## pointer. Godot emulates mouse position from touch by default, so this same call works for
## both mouse (editor/desktop testing) and a finger on a real device.

static func get_target_angle(pointer_pos: Vector2, pivot: Vector2) -> float:
	return (pointer_pos - pivot).angle()
