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

## Fading trail of recent positions so fast shots read as fast. Off under reduce-motion.
@export var trail_enabled: bool = false
const TRAIL_LENGTH := 6
var _trail: Array[Vector2] = []

## Football: a real 3D truncated-icosahedron (12 black pentagons on a white sphere), projected
## orthographically so the pentagons foreshorten toward the rim like a real ball. Its orientation
## is a 3D rotation that changes with distance travelled, so the ball visibly rolls.
const FOOTBALL_PENTAGON_ANGULAR_RADIUS := 0.42
var _football_centers: Array[Vector3] = []
var _football_vertices: Array = [] # per pentagon: 5 unit-sphere points, in the ball's local frame
var _orientation := Basis(Vector3.UP, 1.9) * Basis(Vector3.RIGHT, -0.3) # the pose the user picked
var _prev_position: Vector2
var _has_prev_position: bool = false

func _ready() -> void:
	queue_redraw()

func _build_football_geometry() -> void:
	var phi := (1.0 + sqrt(5.0)) / 2.0
	var raw := [
		Vector3(0, 1, phi), Vector3(0, -1, phi), Vector3(0, 1, -phi), Vector3(0, -1, -phi),
		Vector3(1, phi, 0), Vector3(-1, phi, 0), Vector3(1, -phi, 0), Vector3(-1, -phi, 0),
		Vector3(phi, 0, 1), Vector3(-phi, 0, 1), Vector3(phi, 0, -1), Vector3(-phi, 0, -1),
	]
	_football_centers.clear()
	_football_vertices.clear()
	for v in raw:
		var center: Vector3 = v.normalized()
		_football_centers.append(center)
		_football_vertices.append(_pentagon_on_sphere(center))

func _pentagon_on_sphere(center: Vector3) -> Array[Vector3]:
	var helper := Vector3.UP if absf(center.y) < 0.9 else Vector3.RIGHT
	var u := center.cross(helper).normalized()
	var w := center.cross(u).normalized()
	var pts: Array[Vector3] = []
	for k in range(5):
		var angle := TAU * k / 5.0 + PI / 2.0
		var dir := u * cos(angle) + w * sin(angle)
		pts.append((center * cos(FOOTBALL_PENTAGON_ANGULAR_RADIUS) + dir * sin(FOOTBALL_PENTAGON_ANGULAR_RADIUS)).normalized())
	return pts

## Rolls the ball around the axis perpendicular to its motion, by distance / radius.
func _roll_by(delta_pos: Vector2) -> void:
	var dist := delta_pos.length()
	if dist <= 0.0 or radius <= 0.0:
		return
	var dir := delta_pos / dist
	var axis := Vector3(-dir.y, dir.x, 0.0)
	_orientation = Basis(axis, dist / radius) * _orientation

func _process(_delta: float) -> void:
	if trail_enabled:
		_trail.push_front(position)
		if _trail.size() > TRAIL_LENGTH:
			_trail.pop_back()
	elif not _trail.is_empty():
		_trail.clear()
	if style == BallStyle.FOOTBALL:
		if _has_prev_position:
			_roll_by(position - _prev_position)
		_prev_position = position
		_has_prev_position = true
	queue_redraw()

func _draw() -> void:
	for i in range(_trail.size()):
		var fade := 1.0 - float(i + 1) / (TRAIL_LENGTH + 1)
		var local := _trail[i] - position
		draw_circle(local, radius * (0.4 + 0.6 * fade), Color(fill_color.r, fill_color.g, fill_color.b, 0.25 * fade))

	match style:
		BallStyle.WOOD_SILVER:
			draw_circle(Vector2(radius * 0.2, radius * 0.28), radius, shadow_color)
			draw_circle(Vector2.ZERO, radius, fill_color)
			draw_circle(Vector2(-radius * 0.32, -radius * 0.32), radius * 0.38, highlight_color)
		BallStyle.FOOTBALL:
			_draw_football()
		_:
			draw_circle(Vector2(radius * 0.14, radius * 0.2), radius, shadow_color)
			draw_circle(Vector2.ZERO, radius, fill_color)

func _draw_football() -> void:
	# Built lazily: the match sets this ball's style after the ball's own _ready has run.
	if _football_centers.is_empty():
		_build_football_geometry()
	draw_circle(Vector2.ZERO, radius, fill_color)
	for i in range(_football_centers.size()):
		var center_rotated := _orientation * _football_centers[i]
		if center_rotated.z <= 0.05:
			continue # back of the ball, not visible
		var points := PackedVector2Array()
		for v in _football_vertices[i]:
			var p: Vector3 = _orientation * v
			points.append(Vector2(p.x, p.y) * radius)
		draw_colored_polygon(points, pattern_color)
	draw_arc(Vector2.ZERO, radius - 0.75, 0.0, TAU, 48, pattern_color, 1.5, true)
