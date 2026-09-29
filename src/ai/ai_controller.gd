class_name AiController
extends RefCounted

## Reactive AI for the top bar: reacts based on TIME until the ball is within striking range,
## not raw distance — giving itself enough lead time to complete whatever rotation is needed
## (a small nudge or a full swing to the other side) before the ball arrives.
##
## Once it decides to react, it COMMITS to a single target angle and swings toward it without
## changing its mind, until the ball is no longer closing (hit, missed, or moved away) — it does
## NOT recompute a fresh prediction every tick while "reacting". That distinction matters: a
## per-tick recomputation smoothly servo-tracks the ball's every fluctuation, which reads as
## passively following the ball rather than deciding on a shot and swinging through it. This is
## stateful (needs an instance, not static calls) precisely so it can hold that commitment
## across ticks. When idle, it holds wherever it currently is — including right where it just
## hit the ball — rather than snapping back to a fixed pose. Feeds the exact same Bar.step_angle
## angular-speed cap as touch input — no cheating, no teleporting.
##
## Difficulty: a "perfect" reactive AI (zero reaction delay, zero aim error) is unbeatable even
## against a competent human, because real people have both — this isn't a nerf, it's giving the
## AI the SAME human-realistic constraints a player has, rather than a separate arbitrary
## handicap. Measured via automated match simulation against a scripted player proxy (150ms
## reaction delay + ~0.12 rad aim error): a "perfect" AI won every match, average score 3.9-0.7,
## most matches timing out at 60s without either side reaching 7 goals (the AI was too good to
## ever let the ball become scorable).
##
## First tuning pass matched the AI to the player's own 150ms/0.12rad — but that pass had a
## real bug: aim error was re-applied every single tick, including idle ticks with nothing to
## react to, so the target angle jittered randomly the whole time and the paddle visibly
## "flew around" even at rest. Fixed by baking the noise in ONCE at the moment of commit
## instead (see the commit branch below) — a real decision's imprecision, not idle static.
##
## A second bug of the exact same shape: the dead-ball retrieval overshoot (below) was ALSO
## recomputed every tick from the current angle, which flips the "which side to overshoot"
## sign right as the bar crosses the ball's bearing mid-sweep — snapping the target between
## +0.4 and -0.4 rad at the worst possible moment and making the bar oscillate instead of
## connecting. Fixed the same way: locked once per retrieval, held until resolved.
##
## Each fix made the AI noticeably STRONGER (both bugs had accidentally been holding it back —
## idle jitter gave it incidental defensive coverage, and the failed dead-ball retrieval meant
## it sometimes never converted a loose ball at all), so difficulty needed re-tuning from
## scratch each time. A later pivot-placement change (see match_view.gd — fixing the "paddles
## overlap" complaint by using a small GAP instead of a small overlap) pushed both pivots
## further apart, weakening the AI again beyond just the center — re-tuned once more. Current
## setting: 6 ticks (~100ms delay) / 0.09 rad aim error. 50-match validation: 46% player win
## rate, average score 5.1-5.6, ~47s matches, 16% timeouts (elevated from the ~6% pre-gap
## baseline — an accepted tradeoff for eliminating the visible overlap; the stuck-ball safety
## net means a timeout is just a slightly-longer match, never a broken one). Defaults below are
## that tuned setting; different values are how future difficulty tiers would be implemented,
## without changing this class.

const SAFETY_FACTOR := 2.5 # multiplies the time needed for a worst-case 180 deg turn
const MAX_LOOKAHEAD := 0.6 # cap on how far ahead to predict, however slow the closing speed
const DEAD_BALL_SPEED := 40.0 # below this, treat the ball as "at rest" for retrieval purposes
const DEAD_BALL_SWEEP := 0.4 # radians the bar aims PAST a dead ball, so it sweeps through it

var _committed: bool = false
var _committed_target: float = 0.0

var _reaction_delay_ticks: int
var _aim_error: float
var _perception_history: Array = []

## reaction_delay_ticks: how many physics ticks "stale" the AI's perception of the ball is
## (6 ticks = ~100ms at 60Hz). aim_error: radians of random noise baked into a commit
## decision ONCE when it's made (not every tick — that caused constant idle jitter),
## approximating imprecise execution of an actual aim.
func _init(reaction_delay_ticks: int = 6, aim_error: float = 0.09) -> void:
	_reaction_delay_ticks = reaction_delay_ticks
	_aim_error = aim_error

## `max_angular_speed` here is ONLY used for this class's own "how early do I need to start
## reacting" planning (see turn_time_budget below) — it does NOT clamp how fast the bar
## actually turns; that clamp lives entirely in Sim.step via SimConfig.top_max_angular_speed,
## which the caller is free to set independently (e.g. for difficulty). Passing that SAME
## difficulty-scaled value in here too was a real bug: a slower cap made the AI plan further
## ahead in direct proportion, so it started reacting earlier and often still arrived in time —
## silently canceling out most of the intended slowdown (measured: AI win rate vs. turn speed
## wasn't even monotonic). Callers should always pass the tuned baseline speed here, regardless
## of what the bar's real cap is set to, so a slower bar actually shows up as a slower bar.
func get_target_angle(ball_pos: Vector2, ball_vel: Vector2, pivot: Vector2, arena_size: Vector2, ball_radius: float, reach: float, max_angular_speed: float, current_angle: float) -> float:
	var observed := _observe(ball_pos, ball_vel)
	return _decide(observed["pos"], observed["vel"], pivot, arena_size, ball_radius, reach, max_angular_speed, current_angle)

## Call whenever a new point starts (a goal or a stuck-ball reset). A commitment made against
## the PREVIOUS point's ball can otherwise survive into the new serve: e.g. a goal-line save
## attempt that fails (the ball scores while still "heading to our own goal") never hits the
## condition that would normally release it, so it stays committed to a now-meaningless target
## angle forever — nothing else ever clears it once the ball itself has been reset out from
## under it. The caller owns match-flow state, not this class, so it has to tell us.
func reset_commitment() -> void:
	_committed = false
	_perception_history.clear()

## Buffers the ball's true state and returns what the AI "sees" — a version from
## reaction_delay_ticks ago, not the live value. Only the ball is delayed; the AI's own paddle
## angle (current_angle, passed separately) is always known exactly — you always know where
## your own hand is, delay only affects perceiving the outside world.
func _observe(ball_pos: Vector2, ball_vel: Vector2) -> Dictionary:
	_perception_history.append({"pos": ball_pos, "vel": ball_vel})
	if _perception_history.size() > _reaction_delay_ticks + 1:
		_perception_history.pop_front()
	return _perception_history[0]

func _decide(ball_pos: Vector2, ball_vel: Vector2, pivot: Vector2, arena_size: Vector2, ball_radius: float, reach: float, max_angular_speed: float, current_angle: float) -> float:
	var to_ball := ball_pos - pivot
	var distance := to_ball.length()
	if distance < 0.0001:
		_committed = false
		return current_angle

	if distance <= reach:
		# Already within striking distance right now — deal with it directly instead of the
		# incoming-shot logic below, which only ever fires for a ball that's actively closing
		# distance. Without this branch, a ball that comes to rest while already in reach (e.g.
		# after a series of weak corner bounces draining it via drag) has closing_speed == 0
		# forever and becomes permanently invisible to the AI — a real soft-lock, not just a
		# feel issue: nothing would ever touch that ball again.
		if ball_vel.length() < DEAD_BALL_SPEED:
			# Aim PAST the ball, not exactly at it, so the bar sweeps through it with real
			# angular velocity instead of settling aligned with zero relative motion at
			# contact — aiming exactly at a resting ball just stares at it forever too.
			# LOCK the overshoot target once, on first entering this state, and hold it —
			# recomputing every tick was the bug: as current_angle crosses the ball's bearing
			# mid-swing, the "which side to overshoot on" sign flips, snapping the target from
			# +0.4 to -0.4 rad right as it's passing the ball, so it never connects cleanly and
			# instead oscillates back and forth — visible as constant flickering.
			if not _committed:
				var bearing := to_ball.angle()
				var rotation_diff := wrapf(bearing - current_angle, -PI, PI)
				var sweep_sign := 1.0 if rotation_diff >= 0.0 else -1.0
				var noise := randf_range(-_aim_error, _aim_error) if _aim_error > 0.0 else 0.0
				_committed_target = bearing + sweep_sign * DEAD_BALL_SWEEP + noise
				_committed = true
			return _committed_target
		# Ball's moving at real speed and already inside our own reach — the most urgent case:
		# it may already be past where the paddle currently is and running for our own goal.
		# Pivot-relative "closing speed" (used below for the outer incoming-shot branch) is
		# the wrong signal to gate this on: a shot that's snuck past the paddle has usually
		# already passed its closest approach to the pivot, so it reads as "receding" even
		# while it's still bearing down on the goal line behind us. Check heading toward our
		# OWN goal line instead, and if so, predict where it crosses that line and commit to
		# intercepting there — chasing its current bearing (the old behavior here) always lags
		# a fast ball and just watches it go in.
		var own_goal_y: float = 0.0 if pivot.y < arena_size.y * 0.5 else arena_size.y
		var goal_sign: float = -1.0 if own_goal_y == 0.0 else 1.0
		var heading_to_own_goal: bool = ball_vel.y * goal_sign > 0.0

		if heading_to_own_goal:
			if not _committed:
				var lookahead: float = clampf(absf(ball_pos.y - own_goal_y) / maxf(absf(ball_vel.y), 1.0), 0.0, MAX_LOOKAHEAD)
				var predicted := predict_ball_position(ball_pos, ball_vel, arena_size, ball_radius, lookahead)
				var noise := randf_range(-_aim_error, _aim_error) if _aim_error > 0.0 else 0.0
				_committed_target = (predicted - pivot).angle() + noise
				_committed = true
			return _committed_target

		# Not heading toward our goal (e.g. just been struck and moving back out into open
		# play) — no save needed, track its current position directly.
		_committed = false
		return to_ball.angle()

	# Positive when the ball is closing the distance to the pivot; negative/zero when receding.
	var closing_speed: float = -to_ball.normalized().dot(ball_vel)

	if _committed:
		if closing_speed <= 0.0:
			_committed = false # contact happened, or it missed and the ball's moving away
			return current_angle
		return _committed_target # hold the decision, don't re-aim mid-swing

	if closing_speed <= 0.0:
		return current_angle

	# How long until the ball crosses into mechanical reach, at its current closing speed.
	var time_to_reach: float = (distance - reach) / closing_speed
	# Enough time to complete a worst-case 180 degree turn, with margin — this is what actually
	# fixes "still rotating when the ball arrives": react early enough for ANY required turn,
	# not just ones that happen to be small, so it's aligned and waiting, not chasing.
	var turn_time_budget: float = (PI / max_angular_speed) * SAFETY_FACTOR

	if time_to_reach > turn_time_budget:
		return current_angle # plenty of time left — no need to move yet

	var lookahead: float = clampf(time_to_reach, 0.0, MAX_LOOKAHEAD)
	var predicted := predict_ball_position(ball_pos, ball_vel, arena_size, ball_radius, lookahead)
	_committed = true
	# Aim error applied ONCE, right here, at the moment of deciding — not every tick. It
	# represents imprecise execution of an actual aim decision, baked into the committed
	# target and held steady along with it. Applying it every tick (even while idle/holding)
	# was the previous bug: the target angle jittered randomly every frame regardless of
	# whether the AI was reacting to anything, which looked like the paddle "flying around".
	var noise := randf_range(-_aim_error, _aim_error) if _aim_error > 0.0 else 0.0
	_committed_target = (predicted - pivot).angle() + noise
	return _committed_target

## Predicts the ball's position after `lookahead` seconds, reflecting off the left/right walls
## (the standard "unfold" trick for a bouncing 1D coordinate) instead of a naive straight-line
## extrapolation — which was pointing the AI at a spot the ball was about to bounce away from
## right as it approached a side wall, reading as the AI dodging its own incoming shot.
static func predict_ball_position(ball_pos: Vector2, ball_vel: Vector2, arena_size: Vector2, ball_radius: float, lookahead: float) -> Vector2:
	var min_x := ball_radius
	var max_x := arena_size.x - ball_radius
	var range_x := max_x - min_x
	var predicted_y := ball_pos.y + ball_vel.y * lookahead
	if range_x <= 0.0:
		return Vector2(ball_pos.x, predicted_y)

	var raw_x := ball_pos.x + ball_vel.x * lookahead
	var rel := raw_x - min_x
	var period := range_x * 2.0
	var m := fmod(rel, period)
	if m < 0.0:
		m += period
	var reflected_x: float = (min_x + m) if m <= range_x else (min_x + (period - m))
	return Vector2(reflected_x, predicted_y)
