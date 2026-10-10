extends Control

@onready var vs_ai_button: Button = $VsAiButton
@onready var local_1v1_button: Button = $Local1v1Button
@onready var back_button: Button = $BackButton

func _ready() -> void:
	theme = UIStyle.theme()
	vs_ai_button.pressed.connect(_on_vs_ai_pressed)
	local_1v1_button.pressed.connect(_on_local_1v1_pressed)
	back_button.pressed.connect(_on_back_pressed)

func _on_vs_ai_pressed() -> void:
	GameManager.game_mode = GameManager.GameMode.VS_AI
	get_tree().change_scene_to_file("res://scenes/match/match.tscn")

func _on_local_1v1_pressed() -> void:
	GameManager.game_mode = GameManager.GameMode.LOCAL_1V1
	get_tree().change_scene_to_file("res://scenes/match/match.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
