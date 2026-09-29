extends Node2D

## Static visual marker for the bar's pivot point (the reference art's red circle). Never
## moves, so it needs no physics interpolation.

@export var radius: float = 8.0
@export var color: Color = Color(0.9, 0.15, 0.2)

func _ready() -> void:
	queue_redraw()

func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, color)
