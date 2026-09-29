class_name SimConfig
extends RefCounted

## Tunable constants for the deterministic sim. First-pass values — tune by feel.

var bottom_pivot: Vector2 = Vector2.ZERO
var top_pivot: Vector2 = Vector2.ZERO
var ball_radius: float = 14.0
var bar_length: float = 420.0
var bar_thickness: float = 12.0
var bar_pivot_offset: float = 0.12 # fraction of bar_length behind the pivot (small stub)
var ball_speed_cap: float = 2000.0
var ball_drag_per_sec: float = 0.12
var ball_min_speed: float = 4.0
var bar_max_angular_speed: float = 34.0 # radians/sec — the bottom (player) bar's cap
var top_max_angular_speed: float = 34.0 # radians/sec — the top (AI) bar's own cap, separately
# tunable so difficulty can slow down/speed up just the AI's paddle without touching the
# player's; defaults equal to bar_max_angular_speed so anything that never sets this explicitly
# (existing tests, tools) behaves exactly as it did when there was only one shared cap.
var substeps: int = 8
var goal_half_width: float = 90.0
