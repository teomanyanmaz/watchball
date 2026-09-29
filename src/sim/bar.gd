class_name Bar
extends RefCounted

## Pure helpers for a pivoting bar: angle smoothing and segment geometry. No Node dependency.

## Rotates current_angle toward target_angle at most max_angular_speed * dt this step.
## Smooth-follow, never a teleport — this is also what gives the bar its swing speed.
static func step_angle(current_angle: float, target_angle: float, max_angular_speed: float, dt: float) -> Dictionary:
	var diff := wrapf(target_angle - current_angle, -PI, PI)
	var max_delta := max_angular_speed * dt
	var delta := clampf(diff, -max_delta, max_delta)
	var angular_vel := (delta / dt) if dt > 0.0 else 0.0
	return {"angle": current_angle + delta, "angular_vel": angular_vel}

## The bar as a line segment: mostly extending outward from the pivot, with a small stub
## behind it (pivot_offset fraction), matching the reference art.
static func get_segment(pivot: Vector2, angle: float, length: float, pivot_offset: float) -> Dictionary:
	var dir := Vector2(cos(angle), sin(angle))
	var a := pivot - dir * length * pivot_offset
	var b := pivot + dir * length * (1.0 - pivot_offset)
	return {"a": a, "b": b}
