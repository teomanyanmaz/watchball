class_name Sim
extends RefCounted

## The whole simulation as a pure function: (state, inputs, config) -> next_state.
## Substeps the ball/bar interaction within one physics tick so a fast-swinging bar can't
## tunnel through the ball, and so bar rotation during the tick is captured smoothly.
## Two bars (bottom, top) are checked against the ball every substep — either can score a hit.

static func step(state: SimState, dt: float, bottom_target_angle: float, top_target_angle: float, config: SimConfig, arena_size: Vector2) -> SimState:
	var next := state.duplicated()

	var bottom_result := Bar.step_angle(state.bottom_angle, bottom_target_angle, config.bar_max_angular_speed, dt)
	var top_result := Bar.step_angle(state.top_angle, top_target_angle, config.top_max_angular_speed, dt)
	var a0_bottom: float = state.bottom_angle
	var a1_bottom: float = bottom_result["angle"]
	var a0_top: float = state.top_angle
	var a1_top: float = top_result["angle"]
	next.bottom_angle = a1_bottom
	next.bottom_angular_vel = bottom_result["angular_vel"]
	next.top_angle = a1_top
	next.top_angular_vel = top_result["angular_vel"]

	var combined_radius := config.ball_radius + config.bar_thickness * 0.5
	var substeps: int = maxi(config.substeps, 1)
	var sub_dt := dt / substeps

	for i in range(substeps):
		var t1 := float(i + 1) / substeps
		var a_bottom_next := lerp_angle(a0_bottom, a1_bottom, t1)
		var a_top_next := lerp_angle(a0_top, a1_top, t1)

		next.ball_vel = Ball.apply_drag(next.ball_vel, config.ball_drag_per_sec, sub_dt)

		var prev_pos := next.ball_pos
		var tentative_pos := prev_pos + next.ball_vel * sub_dt

		var bars := [
			{"pivot": config.bottom_pivot, "angle": a_bottom_next, "angular_vel": next.bottom_angular_vel},
			{"pivot": config.top_pivot, "angle": a_top_next, "angular_vel": next.top_angular_vel},
		]
		for bar in bars:
			var seg := Bar.get_segment(bar["pivot"], bar["angle"], config.bar_length, config.bar_pivot_offset)
			var hit := Collision.ball_path_vs_segment(prev_pos, tentative_pos, seg["a"], seg["b"], combined_radius)

			if hit["hit"]:
				var contact: Vector2 = hit["contact_point"]
				var r: Vector2 = contact - bar["pivot"]
				# Surface velocity at the contact point from the bar's rotation (v = w x r, in 2D).
				# Farther from the pivot -> faster surface -> more momentum imparted on the ball.
				var surface_vel: Vector2 = bar["angular_vel"] * Vector2(-r.y, r.x)
				var normal: Vector2 = tentative_pos - contact
				if normal.length() < 0.0001:
					normal = Vector2(-sin(bar["angle"]), cos(bar["angle"]))
				normal = normal.normalized()
				var rel_vel := next.ball_vel - surface_vel
				# Only reflect if the ball is actually moving into the bar — otherwise a ball
				# that's already correctly bouncing away gets re-reflected and feels "stuck".
				if rel_vel.dot(normal) < 0.0:
					var reflected := rel_vel - 2.0 * rel_vel.dot(normal) * normal
					next.ball_vel = surface_vel + reflected
				var penetration: float = combined_radius - hit["distance"]
				tentative_pos += normal * maxf(penetration, 0.0)

		var wall_result := Ball.resolve_walls(tentative_pos, next.ball_vel, config.ball_radius, arena_size, config.goal_half_width)
		next.ball_pos = wall_result["pos"]
		next.ball_vel = Ball.clamp_speed(wall_result["vel"], config.ball_speed_cap, config.ball_min_speed)

	return next
