extends Node2D

## Phase 2a: two pivoting bars (player bottom, AI top), goals, scoring, serve/reset, win
## condition. Owns the match state and steps it every fixed physics tick (60 Hz). Visual child
## nodes get their transform set here; Godot's physics interpolation smooths the render
## between ticks so motion looks right at whatever refresh rate the display runs.

@onready var ball_view: Node2D = $Ball
@onready var bottom_bar_view: Node2D = $BottomBar
@onready var top_bar_view: Node2D = $TopBar
@onready var bottom_pivot_marker: Node2D = $BottomPivotMarker
@onready var top_pivot_marker: Node2D = $TopPivotMarker
@onready var debug_label: Label = $DebugLabel
@onready var score_label: Label = $ScoreLabel
@onready var status_background: Panel = $StatusBackground
@onready var status_label: Label = $StatusLabel
@onready var sub_status_label: Label = $SubStatusLabel
@onready var pause_button: Button = $PauseButton
@onready var rematch_button: Button = $RematchButton
@onready var menu_button: Button = $MenuButton
@onready var pause_overlay: Control = $PauseOverlay
@onready var resume_button: Button = $PauseOverlay/ResumeButton
@onready var quit_button: Button = $PauseOverlay/QuitButton

## Pausing only makes sense here because this scene is exclusively local match state (vs AI,
## and later local 1v1) — nothing else needs to stay in sync. An online match wouldn't get this
## for free: unilaterally freezing your own client is either unfair or needs a handshake with
## the opponent, which is a different feature, not a variant of this one.
var is_paused: bool = false

var config: SimConfig
var theme: MatchTheme
var match_state: MatchState
var arena_size: Vector2
var bottom_pivot: Vector2
var top_pivot: Vector2
var bar_reach: float
var ai_effective_reach: float
var ai := AiController.new()
var _was_serve_paused := true # matches make_initial's starting state; avoids a spurious reset

# Local 1v1: each half of the screen is its own touch zone, tracked by finger (touch index) so
# a drag that crosses the halfway line mid-swipe doesn't suddenly hand control to the other
# bar, and so a second finger touching the wrong half can't steal a bar that's already claimed.
# A bar with no active touch just holds wherever it currently is (same "idle" convention as the
# AI) rather than snapping to a neutral pose the instant a finger lifts.
var _bottom_touch_index: int = -1
var _top_touch_index: int = -1
var _bottom_touch_pos: Vector2
var _top_touch_pos: Vector2

# Goal feedback state (see _on_goal_scored). Decays per rendered frame, not per sim tick.
var _last_scores := Vector2i.ZERO
var _shake_strength: float = 0.0
var _flash_alpha: float = 0.0
var _flash_on_bottom: bool = false

func _process(delta: float) -> void:
	if _shake_strength > 0.05:
		var dir := 1.0 if randf() < 0.5 else -1.0
		position = Vector2(randf_range(-1.0, 1.0) * _shake_strength * 0.25, dir * _shake_strength)
		_shake_strength = move_toward(_shake_strength, 0.0, delta * 60.0)
	else:
		position = Vector2.ZERO
		_shake_strength = 0.0
	if _flash_alpha > 0.0:
		_flash_alpha = move_toward(_flash_alpha, 0.0, delta * 2.5)
	queue_redraw()

# The AI's OWN reaction-timing math (see AiController.get_target_angle) always plans against
# this fixed baseline speed, regardless of difficulty — difficulty only scales the real bar
# clamp (config.top_max_angular_speed, used by Sim.step). Keeping these separate is what makes
# a slower difficulty actually feel slower instead of the AI just starting to react earlier to
# compensate.
const AI_PLANNING_ANGULAR_SPEED := 34.0

func _ready() -> void:
	arena_size = get_viewport_rect().size
	config = SimConfig.new()

	# Bar reach falls just short of the side walls, on purpose: a ball hugging the wall in a
	# perfectly straight line can slip past, but anything with a more central trajectory gets
	# blocked. Derived from geometry rather than a fixed magic number.
	var half_width := arena_size.x * 0.5
	var margin := config.bar_thickness * 0.5 + 8.0
	var forward_reach := half_width - config.ball_radius - margin
	config.bar_length = forward_reach / (1.0 - config.bar_pivot_offset)
	bar_reach = forward_reach

	# Pivots placed so each bar's reach falls a small amount SHORT of the arena's vertical
	# center — a real gap, not an overlap. This was harder to get right than it looks: a
	# per-tick exhaustive check (300 simulated seconds, checking actual segment distance every
	# tick, not just a static "both pointing at center" pose) showed the drawn bars actually
	# touch/cross on ~88% of ticks during real dynamic play even with only a small deliberate
	# overlap — swinging bars cross paths far more than a static worst-case pose suggests.
	# A small GAP instead relies on the ball's own collision radius (ball_radius +
	# bar_thickness/2, ~20px) to still cover the center for hit purposes, even though the drawn
	# segments themselves don't reach it. The safe gap size was found empirically, not by
	# formula: 0-14px gap measured 0% touching AND 0 stuck-ball resets; 16px+ measured 0%
	# touching but ~99% stuck resets (the gap exceeded the collision radius's real coverage,
	# reopening a dead zone). 12px keeps a safety buffer below that cliff.
	const PADDLE_GAP := 12.0 # px each paddle's reach falls short of the exact center
	var pivot_fraction: float = clampf(0.5 + (bar_reach + PADDLE_GAP) / arena_size.y, 0.55, 0.85)
	bottom_pivot = Vector2(arena_size.x * 0.5, arena_size.y * pivot_fraction)
	top_pivot = Vector2(arena_size.x * 0.5, arena_size.y * (1.0 - pivot_fraction))
	config.bottom_pivot = bottom_pivot
	config.top_pivot = top_pivot

	# The AI's own "is this ball in reach" decision logic must account for the same
	# collision-radius bonus that bridges the gap above, or it goes blind to balls sitting in
	# that gap: it would see them as "not in reach" and never react, even though the physics
	# would still let it hit them. This directly explained a huge, otherwise-mysterious swing
	# in a stress-test batch (AI win rate 55% -> 18%) the first time the gap was introduced
	# without this fix.
	ai_effective_reach = bar_reach + config.ball_radius + config.bar_thickness * 0.5

	# Difficulty only scales the AI's own paddle turn speed (see GameManager) — reaction delay
	# and aim error stay at AiController's tuned default regardless of which difficulty is
	# picked at the menu.
	config.top_max_angular_speed = GameManager.ai_turn_speed()

	match_state = MatchController.make_initial(config, arena_size)

	bottom_bar_view.position = bottom_pivot
	top_bar_view.position = top_pivot
	bottom_pivot_marker.position = bottom_pivot
	top_pivot_marker.position = top_pivot

	# Keep the drawn bars in lockstep with the sim's collision geometry.
	for bv in [bottom_bar_view, top_bar_view]:
		bv.length = config.bar_length
		bv.thickness = config.bar_thickness
		bv.pivot_offset = config.bar_pivot_offset
	ball_view.radius = config.ball_radius

	theme = GameManager.match_theme()
	for bv in [bottom_bar_view, top_bar_view]:
		bv.color = theme.bar_color
	for pm in [bottom_pivot_marker, top_pivot_marker]:
		pm.color = theme.pivot_color
	ball_view.style = theme.ball_style
	ball_view.fill_color = theme.ball_fill_color
	ball_view.pattern_color = theme.ball_pattern_color
	debug_label.add_theme_color_override("font_color", theme.debug_text_color)
	for ui_node in [debug_label, score_label, status_label, sub_status_label, status_background, pause_button, rematch_button, menu_button, pause_overlay]:
		ui_node.theme = UIStyle.theme()
	ball_view.trail_enabled = not GameManager.reduce_motion

	# HUD sits below the notch / Dynamic Island on phones. The safe area is reported in window
	# pixels, so scale it into the 720-wide arena coordinates the HUD is laid out in.
	var window_w := float(DisplayServer.window_get_size().x)
	var top_inset := 0.0
	if window_w > 0.0:
		top_inset = DisplayServer.get_display_safe_area().position.y * arena_size.x / window_w
	for hud_node in [debug_label, score_label, pause_button]:
		hud_node.position.y += top_inset

	resume_button.pressed.connect(_on_resume_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	pause_button.pressed.connect(_on_pause_button_pressed)
	rematch_button.pressed.connect(_on_rematch_pressed)
	menu_button.pressed.connect(_on_menu_pressed)

	queue_redraw()

## Only relevant in LOCAL_1V1 (vs AI's bottom bar still just reads the mouse/touch position
## directly every frame in _physics_process — it never needed per-finger tracking since there's
## only ever one input source to worry about).
func _input(event: InputEvent) -> void:
	# In vs AI the paddle follows the cursor, so simply moving the mouse counts as aiming.
	if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed) or event is InputEventMouseMotion or event is InputEventScreenDrag:
		_dismiss_hint()

	if GameManager.game_mode != GameManager.GameMode.LOCAL_1V1:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			var is_top_half: bool = event.position.y < arena_size.y * 0.5
			if is_top_half and _top_touch_index == -1:
				_top_touch_index = event.index
				_top_touch_pos = event.position
			elif not is_top_half and _bottom_touch_index == -1:
				_bottom_touch_index = event.index
				_bottom_touch_pos = event.position
		else:
			if event.index == _top_touch_index:
				_top_touch_index = -1
			elif event.index == _bottom_touch_index:
				_bottom_touch_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _top_touch_index:
			_top_touch_pos = event.position
		elif event.index == _bottom_touch_index:
			_bottom_touch_pos = event.position

func _toggle_pause() -> void:
	is_paused = not is_paused
	pause_overlay.visible = is_paused
	if is_paused:
		# Whatever status text/panel was showing the instant we paused (e.g. "Get
		# ready!") would otherwise sit frozen and visible underneath the pause menu,
		# overlapping its buttons — hide it while paused; the normal per-frame logic
		# below already recomputes it correctly the moment play resumes.
		status_background.visible = false
		status_label.text = ""
		sub_status_label.text = ""

func _restart_match() -> void:
	match_state = MatchController.make_initial(config, arena_size)
	ai = AiController.new() # fresh match, fresh commitment state — same difficulty
	_was_serve_paused = true

func _on_pause_button_pressed() -> void:
	if match_state.winner == "":
		_toggle_pause()

func _on_rematch_pressed() -> void:
	_restart_match()

func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")

func _on_resume_pressed() -> void:
	is_paused = false
	pause_overlay.visible = false

## Goal feedback: a short directional shake and a flash on the goal that was just scored into.
## Both are skipped under reduce-motion (see GameManager.reduce_motion).
func _on_goal_scored(bottom_goal_lit: bool) -> void:
	_dismiss_hint() # a finished rally means the player has seen how aiming works
	_flash_on_bottom = bottom_goal_lit
	if GameManager.reduce_motion:
		return
	_shake_strength = 14.0
	_flash_alpha = 0.7

func _hint_visible() -> bool:
	return not GameManager.hint_seen and match_state.winner == "" and match_state.serve_timer <= 0.0 and not is_paused

func _dismiss_hint() -> void:
	if not GameManager.hint_seen:
		GameManager.hint_seen = true
		GameManager.save_settings()

func _on_quit_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		if match_state.winner != "":
			# Nothing to pause once the match is already over — Esc here means "leave."
			get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
		else:
			_toggle_pause()
		return

	if is_paused:
		return

	if match_state.winner != "" and Input.is_action_just_pressed("ui_accept"):
		_restart_match()
	else:
		var bottom_target_angle: float
		var top_target_angle: float

		if GameManager.game_mode == GameManager.GameMode.LOCAL_1V1:
			bottom_target_angle = TouchInput.get_target_angle(_bottom_touch_pos, bottom_pivot) if _bottom_touch_index != -1 else match_state.sim.bottom_angle
			top_target_angle = TouchInput.get_target_angle(_top_touch_pos, top_pivot) if _top_touch_index != -1 else match_state.sim.top_angle
		else:
			var pointer_pos: Vector2 = get_viewport().get_mouse_position()
			bottom_target_angle = TouchInput.get_target_angle(pointer_pos, bottom_pivot)
			top_target_angle = ai.get_target_angle(match_state.sim.ball_pos, match_state.sim.ball_vel, top_pivot, arena_size, config.ball_radius, ai_effective_reach, AI_PLANNING_ANGULAR_SPEED, match_state.sim.top_angle)

		match_state = MatchController.step(match_state, delta, bottom_target_angle, top_target_angle, config, arena_size)

		var is_serve_paused := match_state.serve_timer > 0.0
		if is_serve_paused and not _was_serve_paused and GameManager.game_mode != GameManager.GameMode.LOCAL_1V1:
			# A new point just started — see AiController.reset_commitment for why a stale
			# commitment from the point that just ended can't be trusted for the fresh serve.
			# Only the AI has commitment state to reset; local 1v1 has no AI instance at all.
			ai.reset_commitment()
		_was_serve_paused = is_serve_paused

	var sim := match_state.sim
	ball_view.position = sim.ball_pos
	bottom_bar_view.rotation = sim.bottom_angle
	top_bar_view.rotation = sim.top_angle

	score_label.text = "%d  :  %d" % [match_state.top_score, match_state.bottom_score]

	# The background panel exists to keep status text legible over whatever's behind it — it
	# has no reason to still be on screen once there's no status text to back, so it tracks
	# the same condition rather than being always-visible (which left a gray box floating over
	# live play once the "Get ready!"/goal/stuck message cleared).
	var scored_top := match_state.top_score > _last_scores.x
	var scored_bottom := match_state.bottom_score > _last_scores.y
	if scored_top or scored_bottom:
		_on_goal_scored(scored_top) # scored_top: the TOP player scored, so the BOTTOM goal lit up
	_last_scores = Vector2i(match_state.top_score, match_state.bottom_score)

	var show_hint: bool = _hint_visible()
	var showing_status: bool = match_state.winner != "" or match_state.serve_timer > 0.0 or show_hint
	status_background.visible = showing_status

	var game_over: bool = match_state.winner != ""
	pause_button.visible = not game_over
	rematch_button.visible = game_over
	menu_button.visible = game_over

	if match_state.winner == "" and match_state.serve_timer <= 0.0 and show_hint:
		status_label.text = "Drag your half to aim your paddle"
		sub_status_label.text = ""
	elif match_state.winner != "":
		# Headline and instructions are separate labels, stacked, instead of one long crammed
		# line — the two read as unrelated fragments jammed together at that length rather
		# than a headline with a caption under it.
		var winner_name := "YOU" if match_state.winner == "bottom" else "AI"
		status_label.text = "%s WIN!" % winner_name
		sub_status_label.text = "Enter: Restart      Esc: Menu"
	elif match_state.serve_timer > 0.0:
		# Three distinct reasons a serve pause is happening — a binary check here previously
		# mislabeled every fresh match/restart as "Ball reset — stuck!" during its first serve,
		# since "start" (the default) isn't "goal" and fell through to the "else" case.
		match match_state.last_reset_reason:
			"goal":
				status_label.text = "GOAL!"
			"stuck":
				status_label.text = "Ball reset — stuck!"
			_:
				status_label.text = "Get ready!"
		sub_status_label.text = ""
	else:
		status_label.text = ""
		sub_status_label.text = ""

	var mode_info := ("AI: %s" % GameManager.difficulty_name()) if GameManager.game_mode == GameManager.GameMode.VS_AI else "Local 1v1"
	debug_label.text = "speed: %.0f   fps: %d   %s" % [sim.ball_vel.length(), Engine.get_frames_per_second(), mode_info]

func _draw() -> void:
	var t: MatchTheme = theme if theme != null else MatchTheme.minimal()
	draw_rect(Rect2(Vector2.ZERO, arena_size), t.background_color, true)

	# Decorative line markings (halfway line + center circle) — low-alpha by design, meant to
	# be felt more than seen. Themes that don't set line_marking_color (alpha 0) skip this
	# entirely rather than drawing an invisible line for no reason.
	if t.line_marking_color.a > 0.0:
		var mid_y := arena_size.y * 0.5
		draw_line(Vector2(0, mid_y), Vector2(arena_size.x, mid_y), t.line_marking_color, 2.0)
		draw_arc(Vector2(arena_size.x * 0.5, mid_y), arena_size.x * 0.18, 0.0, TAU, 32, t.line_marking_color, 2.0)

	var goal_half := config.goal_half_width if config != null else 90.0
	var goal_left := arena_size.x * 0.5 - goal_half
	var goal_right := arena_size.x * 0.5 + goal_half
	var border_color := t.border_color
	var goal_color := t.goal_color
	const T := 3.0

	# Side walls, full height.
	draw_line(Vector2(0, 0), Vector2(0, arena_size.y), border_color, T)
	draw_line(Vector2(arena_size.x, 0), Vector2(arena_size.x, arena_size.y), border_color, T)

	# Top/bottom walls, split around the goal gap; the gap itself gets a goal marker.
	draw_line(Vector2(0, 0), Vector2(goal_left, 0), border_color, T)
	draw_line(Vector2(goal_right, 0), Vector2(arena_size.x, 0), border_color, T)
	draw_line(Vector2(goal_left, 0), Vector2(goal_right, 0), goal_color, T * 2.0)

	draw_line(Vector2(0, arena_size.y), Vector2(goal_left, arena_size.y), border_color, T)
	draw_line(Vector2(goal_right, arena_size.y), Vector2(arena_size.x, arena_size.y), border_color, T)
	draw_line(Vector2(goal_left, arena_size.y), Vector2(goal_right, arena_size.y), goal_color, T * 2.0)

	if _flash_alpha > 0.0:
		var flash_y := arena_size.y - 60.0 if _flash_on_bottom else 0.0
		draw_rect(Rect2(0, flash_y, arena_size.x, 60.0), Color(goal_color.r, goal_color.g, goal_color.b, _flash_alpha * 0.35), true)
