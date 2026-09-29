class_name Collision
extends RefCounted

## Closest-distance-between-two-segments (Ericson, Real-Time Collision Detection), used to check
## the ball's swept path against the bar's swept segment each substep — this is how we avoid the
## ball tunneling through a fast-spinning bar without needing full analytic sweep-vs-arc math.
static func closest_points_segment_segment(p1: Vector2, q1: Vector2, p2: Vector2, q2: Vector2) -> Dictionary:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s: float = 0.0
	var t: float = 0.0
	const EPS := 1e-8

	if a <= EPS and e <= EPS:
		s = 0.0
		t = 0.0
	elif a <= EPS:
		s = 0.0
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= EPS:
			t = 0.0
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom != 0.0 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)

	var c1 := p1 + d1 * s
	var c2 := p2 + d2 * t
	return {"point_a": c1, "point_b": c2, "distance": c1.distance_to(c2)}

## Does the ball's path this substep (prev->next) come within combined_radius of the bar
## segment? Returns the contact point on the bar for momentum-transfer resolution.
static func ball_path_vs_segment(prev: Vector2, next: Vector2, seg_a: Vector2, seg_b: Vector2, combined_radius: float) -> Dictionary:
	var result := closest_points_segment_segment(prev, next, seg_a, seg_b)
	var hit: bool = result["distance"] <= combined_radius
	return {
		"hit": hit,
		"distance": result["distance"],
		"contact_point": result["point_b"],
	}
