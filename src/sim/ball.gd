class_name Ball
extends RefCounted

## Pure helpers for ball motion: drag, speed limiting, wall bounce. No Node dependency.

static func apply_drag(vel: Vector2, drag_per_sec: float, dt: float) -> Vector2:
	var factor := pow(clampf(1.0 - drag_per_sec, 0.0, 1.0), dt)
	return vel * factor

static func clamp_speed(vel: Vector2, speed_cap: float, min_speed: float) -> Vector2:
	if vel.length() < min_speed:
		return Vector2.ZERO
	return vel.limit_length(speed_cap)

## Boundary clamp against the four arena walls. No sweep needed here — walls are half-plane
## bounds, not thin geometry, so there's no tunneling risk regardless of ball speed.
## The top/bottom edges have a goal-width gap centered horizontally: within that gap the ball
## is let through (no clamp/bounce) rather than treated as a wall, so it can score.
static func resolve_walls(pos: Vector2, vel: Vector2, radius: float, arena_size: Vector2, goal_half_width: float) -> Dictionary:
	var p := pos
	var v := vel
	if p.x - radius < 0.0:
		p.x = radius
		v.x = absf(v.x)
	elif p.x + radius > arena_size.x:
		p.x = arena_size.x - radius
		v.x = -absf(v.x)

	var goal_center := arena_size.x * 0.5
	var within_goal_x: bool = absf(p.x - goal_center) < goal_half_width
	if not within_goal_x:
		if p.y - radius < 0.0:
			p.y = radius
			v.y = absf(v.y)
		elif p.y + radius > arena_size.y:
			p.y = arena_size.y - radius
			v.y = -absf(v.y)
	return {"pos": p, "vel": v}
