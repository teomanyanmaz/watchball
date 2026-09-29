class_name BallView
extends Node2D

## Draws the ball at local origin. Position is driven externally from the sim each physics
## tick; Godot's physics interpolation smooths the visible motion between ticks.

enum BallStyle { MINIMAL, FOOTBALL, WOOD_SILVER }

@export var radius: float = 14.0
@export var style: BallStyle = BallStyle.MINIMAL
@export var fill_color: Color = Color(0.2, 0.55, 0.95)
@export var pattern_color: Color = Color(0.08, 0.08, 0.08, 1)
@export var shadow_color: Color = Color(0, 0, 0, 0.25)
@export var highlight_color: Color = Color(1, 1, 1, 0.55)

var _prev_position: Vector2
var _spin_angle: float = 0.0
var _has_prev_position: bool = false

func _ready() -> void:
	queue_redraw()

## FOOTBALL is the only style with a directional pattern, so it's the only one that needs a
## "rolling" illusion — rotating proportional to distance travelled / radius. The sim has no
## rotational physics at all (the ball is a point with no spin state); this is purely visual,
## computed from how far the ball has actually moved on screen each frame.
func _process(_delta: float) -> void:
	if style == BallStyle.FOOTBALL:
		if _has_prev_position and radius > 0.0:
			_spin_angle += position.distance_to(_prev_position) / radius
			rotation = _spin_angle
		_prev_position = position
		_has_prev_position = true
	queue_redraw()

func _draw() -> void:
	match style:
		BallStyle.WOOD_SILVER:
			draw_circle(Vector2(radius * 0.2, radius * 0.28), radius, shadow_color)
			draw_circle(Vector2.ZERO, radius, fill_color)
			draw_circle(Vector2(-radius * 0.32, -radius * 0.32), radius * 0.38, highlight_color)
		BallStyle.FOOTBALL:
			# Simplest version wins here: a thin outline plus ONE pentagon offset toward the
			# top. Tried a center pentagon with radiating spokes (read as a fan/gear logo, not
			# a ball) and a version with 2-3 visible pentagons (looked convincing at a large
			# test size, but at this ball's real on-screen radius — ~14px — the extra shapes
			# blur into noise; less detail actually reads better at this scale). Compared all
			# three side by side at true size before picking this one.
			draw_circle(Vector2.ZERO, radius, fill_color)
			draw_arc(Vector2.ZERO, radius - 1.5, 0.0, TAU, 32, pattern_color, radius * 0.14)
			var pentagon_center := Vector2(0, -radius * 0.22)
			var pentagon_r := radius * 0.36
			var pentagon_points := PackedVector2Array()
			for i in range(5):
				var a := TAU / 5.0 * i - PI / 2.0
				pentagon_points.append(pentagon_center + Vector2(cos(a), sin(a)) * pentagon_r)
			draw_colored_polygon(pentagon_points, pattern_color)
		_:
			draw_circle(Vector2(radius * 0.14, radius * 0.2), radius, shadow_color)
			draw_circle(Vector2.ZERO, radius, fill_color)
