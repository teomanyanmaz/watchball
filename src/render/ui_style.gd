class_name UIStyle
extends RefCounted

## Single shared UI theme for menus and the match HUD. Built in code so every Control can reuse
## it (assign `control.theme = UIStyle.theme()`), and so colors live in one place.
##
## Direction: warm paper background, ink text, one coral accent. Buttons are solid ink with
## rounded corners; panels are soft white cards. Anything not listed here inherits Godot defaults.

const PAPER := Color(0.957, 0.945, 0.918)
const INK := Color(0.118, 0.137, 0.188)
const MUTED := Color(0.42, 0.44, 0.50)
const ACCENT := Color(1.0, 0.36, 0.48)
const CARD := Color(1.0, 1.0, 1.0, 0.92)
const CARD_EDGE := Color(0.118, 0.137, 0.188, 0.08)

const FONT_PATH := "res://assets/fonts/Inter.ttf"
const RADIUS := 14

static var _cached: Theme

static func theme() -> Theme:
	if _cached != null:
		return _cached

	var t := Theme.new()
	var font := load(FONT_PATH) as FontFile
	if font != null:
		t.default_font = font
	t.default_font_size = 22

	t.set_color("font_color", "Label", INK)
	t.set_type_variation("Headline", "Label")
	t.set_color("font_color", "Headline", ACCENT)
	t.set_font_size("font_size", "Headline", 44)
	t.set_type_variation("Caption", "Label")
	t.set_color("font_color", "Caption", MUTED)
	t.set_font_size("font_size", "Caption", 20)

	t.set_color("font_color", "Button", PAPER)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", PAPER)
	t.set_color("font_disabled_color", "Button", Color(PAPER.r, PAPER.g, PAPER.b, 0.45))
	t.set_font_size("font_size", "Button", 26)
	t.set_stylebox("normal", "Button", _box(INK))
	t.set_stylebox("hover", "Button", _box(INK.lightened(0.12)))
	t.set_stylebox("pressed", "Button", _box(INK.darkened(0.2)))
	t.set_stylebox("disabled", "Button", _box(INK.lerp(PAPER, 0.6)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())

	t.set_type_variation("GhostButton", "Button")
	t.set_color("font_color", "GhostButton", INK)
	t.set_color("font_hover_color", "GhostButton", ACCENT)
	t.set_color("font_pressed_color", "GhostButton", INK)
	t.set_stylebox("normal", "GhostButton", _outline_box())
	t.set_stylebox("hover", "GhostButton", _outline_box())
	t.set_stylebox("pressed", "GhostButton", _outline_box())

	t.set_type_variation("Card", "Panel")
	t.set_stylebox("panel", "Card", _card_box())

	_cached = t
	return _cached

static func _box(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(RADIUS)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	return sb

static func _outline_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(RADIUS)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	return sb

static func _card_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD
	sb.border_color = CARD_EDGE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(RADIUS + 4)
	sb.shadow_color = Color(0, 0, 0, 0.08)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb
