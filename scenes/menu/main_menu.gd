extends Control

## Play / Settings only — no exit/quit button. Mobile platforms (iOS/Android) handle app
## lifecycle through system gestures (home, app switcher, swipe-away); Apple's guidelines
## explicitly discourage an in-app quit action, and Android treats "back" from the root as the
## equivalent already. Adding one here would just be dead weight on the platforms this ships for.
##
## Play no longer jumps straight into a match — it opens mode select (vs AI / Local 1v1 /
## eventually Online), since "what am I playing" is a real choice now, not a single default.

@onready var play_button: Button = $PlayButton
@onready var settings_button: Button = $SettingsButton

func _ready() -> void:
	theme = UIStyle.theme()
	play_button.pressed.connect(_on_play_pressed)
	settings_button.pressed.connect(_on_settings_pressed)

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu/mode_select.tscn")

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu/settings_menu.tscn")
