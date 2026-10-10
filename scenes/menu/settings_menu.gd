extends Control

## Difficulty is an arrow-cycled label rather than a row of buttons (main_menu.gd's old
## approach) — one clear "current value" instead of three competing targets, standard mobile
## settings-screen pattern. Volume is a straightforward slider applied live to the Master bus
## so the player hears the effect immediately rather than only after leaving the screen.

@onready var difficulty_label: Label = $DifficultyLabel
@onready var difficulty_left_button: Button = $DifficultyLeftButton
@onready var difficulty_right_button: Button = $DifficultyRightButton
@onready var volume_slider: HSlider = $VolumeSlider
@onready var theme_label: Label = $ThemeLabel
@onready var theme_left_button: Button = $ThemeLeftButton
@onready var theme_right_button: Button = $ThemeRightButton
@onready var back_button: Button = $BackButton
@onready var reduce_motion_button: Button = $ReduceMotionButton
@onready var haptics_button: Button = $HapticsButton

func _ready() -> void:
	theme = UIStyle.theme()
	difficulty_left_button.pressed.connect(_on_difficulty_step.bind(-1))
	difficulty_right_button.pressed.connect(_on_difficulty_step.bind(1))
	volume_slider.value_changed.connect(_on_volume_changed)
	theme_left_button.pressed.connect(_on_theme_step.bind(-1))
	theme_right_button.pressed.connect(_on_theme_step.bind(1))
	back_button.pressed.connect(_on_back_pressed)
	reduce_motion_button.pressed.connect(_on_reduce_motion_pressed)
	haptics_button.pressed.connect(_on_haptics_pressed)

	volume_slider.value = GameManager.master_volume
	_refresh_difficulty_label()
	_refresh_theme_label()
	_refresh_toggles()

func _on_reduce_motion_pressed() -> void:
	GameManager.reduce_motion = not GameManager.reduce_motion
	GameManager.save_settings()
	_refresh_toggles()

func _on_haptics_pressed() -> void:
	GameManager.haptics_on = not GameManager.haptics_on
	GameManager.save_settings()
	_refresh_toggles()

func _refresh_toggles() -> void:
	reduce_motion_button.text = "Reduce motion: %s" % ("On" if GameManager.reduce_motion else "Off")
	haptics_button.text = "Haptics: %s" % ("On" if GameManager.haptics_on else "Off")

func _on_difficulty_step(step: int) -> void:
	GameManager.cycle_difficulty(step)
	_refresh_difficulty_label()

func _refresh_difficulty_label() -> void:
	difficulty_label.text = GameManager.difficulty_name()

func _on_theme_step(step: int) -> void:
	GameManager.cycle_theme(step)
	_refresh_theme_label()

func _refresh_theme_label() -> void:
	theme_label.text = GameManager.theme_name()

func _on_volume_changed(value: float) -> void:
	GameManager.set_master_volume(value)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
