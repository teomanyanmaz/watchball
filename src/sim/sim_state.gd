class_name SimState
extends RefCounted

var ball_pos: Vector2
var ball_vel: Vector2 = Vector2.ZERO
var bottom_angle: float
var bottom_angular_vel: float = 0.0
var top_angle: float
var top_angular_vel: float = 0.0

func _init(p_ball_pos: Vector2 = Vector2.ZERO, p_bottom_angle: float = 0.0, p_top_angle: float = 0.0) -> void:
	ball_pos = p_ball_pos
	bottom_angle = p_bottom_angle
	top_angle = p_top_angle

func duplicated() -> SimState:
	var s := SimState.new(ball_pos, bottom_angle, top_angle)
	s.ball_vel = ball_vel
	s.bottom_angular_vel = bottom_angular_vel
	s.top_angular_vel = top_angular_vel
	return s
