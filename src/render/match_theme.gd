class_name MatchTheme
extends RefCounted

## Visual preset for a match: background/wall/goal colors, bar/pivot/ball styling. Purely
## presentation data — the sim itself has no concept of themes, only Node-level render code
## (match_view.gd, ball_view.gd, bar_view.gd, pivot_marker.gd) reads this.

var background_color: Color
var border_color: Color
var goal_color: Color
var line_marking_color: Color = Color(0, 0, 0, 0) # alpha 0 = no marking drawn
var bar_color: Color
var pivot_color: Color
var ball_style: int = BallView.BallStyle.MINIMAL
var ball_fill_color: Color
var ball_pattern_color: Color = Color.BLACK
var debug_text_color: Color = Color(0.42, 0.42, 0.48, 1) # only the small perf/debug line — must
# stay legible against whatever background_color the theme picks, unlike score/status text
# which each theme was already checked against for contrast

## Cream paper background, muted pastel bars, a simple ball with a soft drop shadow. The
## lowest-contrast, lowest-effort-to-read option of the three — a safe default.
static func minimal() -> MatchTheme:
	var t := MatchTheme.new()
	t.background_color = Color(0.98, 0.96, 0.92, 1)
	t.border_color = Color(0.55, 0.52, 0.48, 1)
	t.goal_color = Color(0.92, 0.55, 0.6, 1)
	t.bar_color = Color(0.45, 0.58, 0.58, 1)
	t.pivot_color = Color(0.75, 0.35, 0.35, 1)
	t.ball_style = BallView.BallStyle.MINIMAL
	t.ball_fill_color = Color(0.3, 0.32, 0.38, 1)
	return t

## Flat muted pitch green — deliberately NOT a mowed-stripe gradient, which creates visual
## noise as the ball/bars sweep over it. Line markings are low-alpha, decorative rather than
## literal. Ball rolls (see BallView) so the pentagon pattern doesn't look painted-on while
## flying at speed.
static func football() -> MatchTheme:
	var t := MatchTheme.new()
	t.background_color = Color(0.22, 0.45, 0.28, 1)
	t.border_color = Color(0.92, 0.94, 0.9, 1)
	t.goal_color = Color(0.95, 0.75, 0.35, 1)
	t.line_marking_color = Color(0.92, 0.94, 0.9, 0.35)
	t.bar_color = Color(0.95, 0.95, 0.9, 1)
	t.pivot_color = Color(0.85, 0.2, 0.2, 1)
	t.ball_style = BallView.BallStyle.FOOTBALL
	t.ball_fill_color = Color(0.96, 0.96, 0.94, 1)
	t.ball_pattern_color = Color(0.1, 0.1, 0.1, 1)
	t.debug_text_color = Color(0.85, 0.9, 0.85, 1)
	return t

## Warm wood tones (foosball-table feel), dark walnut bars for contrast against the lighter
## table, brass-toned goal slots and pivots, and a "shadowed silver" ball bearing (drop shadow
## + offset specular highlight, no pattern).
static func wood() -> MatchTheme:
	var t := MatchTheme.new()
	t.background_color = Color(0.72, 0.55, 0.38, 1)
	t.border_color = Color(0.35, 0.22, 0.12, 1)
	t.goal_color = Color(0.85, 0.65, 0.25, 1)
	t.bar_color = Color(0.18, 0.11, 0.06, 1)
	t.pivot_color = Color(0.8, 0.65, 0.3, 1)
	t.ball_style = BallView.BallStyle.WOOD_SILVER
	t.ball_fill_color = Color(0.82, 0.84, 0.86, 1)
	t.debug_text_color = Color(0.95, 0.9, 0.8, 1)
	return t
