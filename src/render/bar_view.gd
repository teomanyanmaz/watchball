extends Node2D

## Draws the bar as a thick line in local space, matching Bar.get_segment's geometry. Rotation
## is driven externally from the sim each physics tick; physics interpolation smooths it.

@export var length: float = 260.0
@export var thickness: float = 12.0
@export var pivot_offset: float = 0.12
@export var color: Color = Color(0.15, 0.75, 0.35)

func _ready() -> void:
	queue_redraw()

func _draw() -> void:
	var a := Vector2(-length * pivot_offset, 0.0)
	var b := Vector2(length * (1.0 - pivot_offset), 0.0)
	# Capsule: rounded ends, so the drawn paddle matches its real hit zone (the sim's collision
	# is this same segment with thickness/2 around it, so the round caps show what can be hit).
	draw_line(a, b, color, thickness, true)
	draw_circle(a, thickness * 0.5, color)
	draw_circle(b, thickness * 0.5, color)
