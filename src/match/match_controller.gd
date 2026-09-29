class_name MatchController
extends RefCounted

## Orchestrates match flow around the pure physics sim: goal detection, scoring, serve/reset,
## and win condition. Sim itself stays unaware of "whose goal is whose" — it just lets the ball
## pass through the goal gap; this layer interprets which edge it crossed and reacts.

const WIN_SCORE := 7
const SERVE_DELAY := 0.75 # seconds the ball stays parked after a goal before play resumes
const STUCK_SPEED := 25.0 # below this, the ball counts as "not really moving"
const STUCK_TIMEOUT := 3.0 # seconds of sustained low speed before it's re-served
const SERVE_BIAS_FRACTION := 0.05

## Safety net: the paddles' reach is deliberately shy of the side walls (so a wall-hugging
## shot can slip past) and, as a geometric consequence, of the arena's corners too — a ball
## that comes to rest in a corner via drag from a series of weak bounces can be genuinely out
## of reach for BOTH paddles, forever, regardless of how smart the AI's decision-making is.
## Rather than compromise the reach/hitting mechanics to cover every corner, a ball that stays
## essentially motionless for a few seconds is simply re-served — no score change, just "this
## point is dead, restart it" — same idea as a stall/shot-clock rule in real sports.

## Ball parked off the pivots' straight resting line (so it doesn't start overlapping either
## bar), with both bars in a neutral pose facing the play area. `bias_toward` ("bottom" |
## "top" | "") shifts the serve position toward that side — used to give the side that just
## conceded first touch on the restart, same fairness convention as many real sports (the team
## that got scored on gets the ball back, rather than the scorer keeping relentless pressure).
## Stuck-ball resets pass "" (neutral, dead center) since nobody scored in that case.
static func make_serve_state(_config: SimConfig, arena_size: Vector2, bias_toward: String = "") -> SimState:
	var y := arena_size.y * 0.5
	if bias_toward == "bottom":
		y += arena_size.y * SERVE_BIAS_FRACTION
	elif bias_toward == "top":
		y -= arena_size.y * SERVE_BIAS_FRACTION
	var ball_start := Vector2(arena_size.x * 0.5 + 60.0, y)
	return SimState.new(ball_start, -PI / 2.0, PI / 2.0)

static func make_initial(config: SimConfig, arena_size: Vector2) -> MatchState:
	var m := MatchState.new(make_serve_state(config, arena_size))
	m.serve_timer = SERVE_DELAY
	m.last_reset_reason = "start" # distinct from "goal"/"stuck" — a fresh match, not a reset
	return m

static func step(match_state: MatchState, dt: float, bottom_target_angle: float, top_target_angle: float, config: SimConfig, arena_size: Vector2) -> MatchState:
	var next := MatchState.new(match_state.sim)
	next.bottom_score = match_state.bottom_score
	next.top_score = match_state.top_score
	next.winner = match_state.winner
	next.serve_timer = match_state.serve_timer
	next.slow_ball_timer = match_state.slow_ball_timer
	next.last_reset_reason = match_state.last_reset_reason

	if next.winner != "":
		return next # game over — frozen until an explicit restart

	if next.serve_timer > 0.0:
		next.serve_timer = maxf(next.serve_timer - dt, 0.0)
		next.slow_ball_timer = 0.0
		# Bars freeze right alongside the ball during the pause. Letting them keep responding
		# here used to let the AI's dead-ball retrieval sweep fully play out against a ball that
		# was pinned in place and couldn't actually be hit — visibly passing through it for
		# nothing, then arriving with nothing left to do once play resumed (current_angle never
		# moves during the freeze now, so the AI's commit doesn't fire until the ball is
		# genuinely live). Freezing both keeps the pause what it looks like: nothing on screen is
		# interactable yet.
		next.sim = match_state.sim
		return next

	var stepped := Sim.step(match_state.sim, dt, bottom_target_angle, top_target_angle, config, arena_size)

	# Check for a goal BEFORE the stuck-ball timeout, not after — a ball can legitimately
	# cross the goal line while moving slower than STUCK_SPEED (a weak, trickling shot), and
	# checking stuck-first would silently swallow that goal as a no-score "stuck" reset instead
	# of awarding it, in the exact tick it should have counted.
	var scored: bool = stepped.ball_pos.y < 0.0 or stepped.ball_pos.y > arena_size.y

	if not scored:
		if stepped.ball_vel.length() < STUCK_SPEED:
			next.slow_ball_timer = match_state.slow_ball_timer + dt
		else:
			next.slow_ball_timer = 0.0

		if next.slow_ball_timer >= STUCK_TIMEOUT:
			next.sim = make_serve_state(config, arena_size)
			next.serve_timer = SERVE_DELAY
			next.slow_ball_timer = 0.0
			next.last_reset_reason = "stuck"
			return next

		next.sim = stepped
		return next

	var conceding_side: String
	if stepped.ball_pos.y < 0.0:
		next.bottom_score += 1
		conceding_side = "top" # top's goal was breached, top concedes
	else:
		next.top_score += 1
		conceding_side = "bottom"

	if next.bottom_score >= WIN_SCORE:
		next.winner = "bottom"
	elif next.top_score >= WIN_SCORE:
		next.winner = "top"

	next.sim = make_serve_state(config, arena_size, conceding_side)
	next.serve_timer = SERVE_DELAY
	next.slow_ball_timer = 0.0
	next.last_reset_reason = "goal"
	return next
