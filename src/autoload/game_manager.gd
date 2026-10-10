extends Node

## Persists the player's chosen difficulty across the menu -> match scene change — a Godot
## scene switch tears down and recreates every node in the tree, so anything that needs to
## survive it (a menu selection, eventually things like settings/sound) has to live in an
## autoload instead of on either scene's own nodes.

enum Difficulty { EASY, MEDIUM, HARD }

## The ONE knob difficulty controls: how fast the AI's own paddle can rotate (radians/sec).
## Reaction delay and aim error (see AiController) stay fixed at their already-tuned baseline
## regardless of difficulty — a deliberate single-axis choice, not a placeholder for more axes.
const AI_TURN_SPEED := {
	Difficulty.EASY: 18.0,
	Difficulty.MEDIUM: 34.0, # matches the player's own cap — the tuned baseline from Phase 2a
	Difficulty.HARD: 50.0,
}

## Named VisualTheme, not Theme — "Theme" is Godot's own built-in UI theming class, and an
## enum of that name silently confuses the type resolver (arithmetic/casts against it fail
## with "invalid operands"/"invalid cast" errors that make it look unrelated to the name clash).
enum VisualTheme { MINIMAL, FOOTBALL, WOOD }

## Chosen fresh at mode select every time, not a persisted setting like the fields below —
## there's no "last mode" to remember, since starting a match always goes through that screen.
enum GameMode { VS_AI, LOCAL_1V1 }

var difficulty: Difficulty = Difficulty.MEDIUM
var master_volume: float = 1.0 # 0.0..1.0 linear; applied to the Master audio bus
var theme: VisualTheme = VisualTheme.MINIMAL
var reduce_motion: bool = false # turns off screen shake, goal flash and ball trail
var haptics_on: bool = true
var hint_seen: bool = false # the first-match "drag to aim" hint, shown once
var game_mode: GameMode = GameMode.VS_AI

## Industry-standard scope for a settings file: a small local config, no account/cloud sync —
## that's for progress/purchases in bigger games, not a difficulty/volume/theme pick. user://
## is Godot's own cross-platform mapping to the correct sandboxed persistent-storage location
## per OS; on iOS/Android that's the app's own persistent storage (survives app restarts, not
## an uninstall — exactly what players expect, nothing more).
const SETTINGS_PATH := "user://settings.cfg"

func ai_turn_speed() -> float:
	return AI_TURN_SPEED[difficulty]

func difficulty_name() -> String:
	match difficulty:
		Difficulty.EASY:
			return "Easy"
		Difficulty.MEDIUM:
			return "Medium"
		Difficulty.HARD:
			return "Hard"
	return "?"

func cycle_difficulty(step: int) -> void:
	var count := Difficulty.size()
	var next: int = ((difficulty + step) % count + count) % count
	difficulty = next as Difficulty
	save_settings()

func theme_name() -> String:
	match theme:
		VisualTheme.MINIMAL:
			return "Minimal"
		VisualTheme.FOOTBALL:
			return "Football"
		VisualTheme.WOOD:
			return "Wood"
	return "?"

func cycle_theme(step: int) -> void:
	var count := VisualTheme.size()
	var next: int = ((theme + step) % count + count) % count
	theme = next as VisualTheme
	save_settings()

func match_theme() -> MatchTheme:
	match theme:
		VisualTheme.FOOTBALL:
			return MatchTheme.football()
		VisualTheme.WOOD:
			return MatchTheme.wood()
	return MatchTheme.minimal()

func set_master_volume(linear_volume: float) -> void:
	master_volume = clampf(linear_volume, 0.0, 1.0)
	var bus_index := AudioServer.get_bus_index("Master")
	# 0 maps to silence (mute), not to linear_to_db(0) which is -inf anyway, but Godot already
	# handles that; the explicit floor just avoids relying on that edge case.
	AudioServer.set_bus_mute(bus_index, master_volume <= 0.0)
	if master_volume > 0.0:
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(master_volume))
	save_settings()

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("settings", "difficulty", difficulty)
	config.set_value("settings", "master_volume", master_volume)
	config.set_value("settings", "theme", theme)
	config.set_value("settings", "reduce_motion", reduce_motion)
	config.set_value("settings", "haptics_on", haptics_on)
	config.set_value("settings", "hint_seen", hint_seen)
	config.save(SETTINGS_PATH)

## Missing file / unreadable / corrupt all fall through to the compiled-in defaults above —
## a fresh install (or a settings file from an older version with fields this version doesn't
## expect) should never crash or block startup, just start from defaults.
func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	difficulty = clampi(config.get_value("settings", "difficulty", difficulty), 0, Difficulty.size() - 1) as Difficulty
	master_volume = clampf(config.get_value("settings", "master_volume", master_volume), 0.0, 1.0)
	theme = clampi(config.get_value("settings", "theme", theme), 0, VisualTheme.size() - 1) as VisualTheme
	reduce_motion = config.get_value("settings", "reduce_motion", reduce_motion)
	haptics_on = config.get_value("settings", "haptics_on", haptics_on)
	hint_seen = config.get_value("settings", "hint_seen", hint_seen)

func _ready() -> void:
	load_settings()
	set_master_volume(master_volume) # also re-saves, harmlessly — applies the loaded value to the audio bus
