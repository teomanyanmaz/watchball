class_name MatchState
extends RefCounted

var sim: SimState
var bottom_score: int = 0
var top_score: int = 0
var winner: String = "" # "" | "bottom" | "top"
var serve_timer: float = 0.0 # seconds remaining before a served ball goes live
var slow_ball_timer: float = 0.0 # seconds the ball has been below the stuck-speed threshold
var last_reset_reason: String = "" # "" | "start" | "goal" | "stuck" — what triggered the current serve

func _init(p_sim: SimState) -> void:
	sim = p_sim
