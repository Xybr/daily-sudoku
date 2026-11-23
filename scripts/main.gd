extends Control
## Main scene. Stage 2: generates today's Medium puzzle (on the main thread for
## now; Stage 4 moves generation to a thread behind a "Preparing puzzle" state)
## and shows the game screen. Later stages turn this into the screen switcher
## (Title, Game, Results, Leaderboard).

const GameScene: PackedScene = preload("res://scenes/game.tscn")

var game_screen: GameScreen
var game_state: GameState


func _ready() -> void:
	var puzzle: Puzzle = SudokuGenerator.generate_daily(Daily.today_string(), Daily.Difficulty.MEDIUM)
	game_state = GameState.new(puzzle)
	game_screen = GameScene.instantiate()
	add_child(game_screen)
	game_screen.bind(game_state)
