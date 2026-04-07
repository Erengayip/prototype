# =============================================================================
# main.gd
# Attached to: Main (Node2D) — the root scene node
#
# THESIS NOTE:
#   This script implements the "Interpreter" layer of the system. It performs
#   three classical compiler/interpreter stages on the user's text input:
#
#     1. LEXING   — split raw text into a flat list of token strings
#     2. PARSING  — validate and categorise each token (no syntax tree needed
#                   at this level; commands are single-word, no arguments)
#     3. EXECUTION — dispatch each validated command to the Player actor using
#                   `await`, enforcing strictly sequential execution.
#
#   The async execution model is the pedagogical centrepiece: students can see
#   each command animate to completion before the next one begins, making the
#   step-by-step nature of algorithms tangible.
# =============================================================================

extends Node2D

# ── Node references ───────────────────────────────────────────────────────────

## The CharacterBody2D that acts on commands.
@onready var _player: CharacterBody2D = $Player

## The Area2D the player must reach to win.
@onready var _goal_area: Area2D = $GoalArea

## CanvasLayer holding all UI elements.
@onready var _ui_layer: CanvasLayer = $UILayer

## The text editor where the user writes their program.
@onready var _code_edit: CodeEdit = $UILayer/PanelContainer/VBoxContainer/CodeEdit

## The button that triggers script execution.
@onready var _run_button: Button = $UILayer/RunButton

## The label shown when the player wins.
@onready var _win_label: Label = $UILayer/WinLabel

# ── Internal state ────────────────────────────────────────────────────────────

## Tracks whether a script is currently running, to prevent re-entrant runs.
var _is_running: bool = false

## Set to true when the player body enters the GoalArea.
## Checked after the script finishes executing.
var _player_reached_goal: bool = false


# =============================================================================
# LIFECYCLE
# =============================================================================

func _ready() -> void:
	# Hide the win label at startup.
	_win_label.visible = false

	# ── SIGNAL CONNECTIONS ──────────────────────────────────────────────────
	#
	# Connect the Run button's `pressed` signal to our handler.
	# Using Callable avoids needing the editor's "Node" dock for this demo,
	# making the wiring explicit and readable for thesis documentation.
	#
	_run_button.pressed.connect(_on_run_pressed)

	# Connect the GoalArea's body_entered signal to detect the player.
	# `body_entered` fires whenever a PhysicsBody2D enters the Area2D.
	# We only act on the Player node specifically (checked inside the handler).
	_goal_area.body_entered.connect(_on_goal_body_entered)


# =============================================================================
# SIGNAL HANDLERS
# =============================================================================

## Called when the player presses the "Run Script" button.
## This is the entry point for the entire interpreter pipeline.
func _on_run_pressed() -> void:
	if _is_running:
		# Guard: do not allow double-execution.
		return

	# Reset goal detection before each run so the student can retry.
	_player_reached_goal = false
	_win_label.visible   = false

	# Disable the button while running to give clear UX feedback.
	_run_button.disabled = true
	_is_running          = true

	# Run the interpreter. `await` here pauses _on_run_pressed until
	# execute_script() finishes — including all inner awaits on the player.
	await execute_script(_code_edit.text)

	# Re-enable the button after execution completes.
	_run_button.disabled = false
	_is_running          = false

	# ── WIN CONDITION CHECK ─────────────────────────────────────────────────
	# We check AFTER the script finishes, not mid-execution.
	# This mirrors how real programs have observable end-states.
	if _player_reached_goal:
		_show_win_screen()


## Called by GoalArea when any PhysicsBody2D enters its collision shape.
func _on_goal_body_entered(body: Node2D) -> void:
	# Filter: only react to the player, not other potential bodies.
	if body == _player:
		_player_reached_goal = true


# =============================================================================
# INTERPRETER PIPELINE
# =============================================================================

## Main interpreter coroutine.
## Takes the full text from CodeEdit and executes it line by line.
##
## THESIS — PARSING ALGORITHM:
##   Step 1 (Lexing):   Split on newline → Array of raw line strings
##   Step 2 (Cleaning): strip_edges() removes leading/trailing whitespace
##   Step 3 (Filtering):Skip empty lines and comment lines (start with '#')
##   Step 4 (Dispatch): match statement maps token → async player method
##
func execute_script(source_code: String) -> void:
	# ── STEP 1: LEXING ──────────────────────────────────────────────────────
	# Split the entire text on newline characters to produce a flat list of
	# line strings. This is the simplest possible lexer for a line-oriented
	# language. In a more advanced version, this could tokenise by whitespace
	# to support arguments like `move(3)`.
	var lines: Array = source_code.split("\n")

	# ── STEP 2–4: CLEAN, FILTER, DISPATCH ───────────────────────────────────
	for line in lines:
		# STEP 2: Remove leading/trailing whitespace so indentation is ignored.
		# This lets students indent code for readability without breaking parsing.
		var command: String = line.strip_edges()

		# STEP 3: Skip blank lines and comment lines.
		if command.is_empty() or command.begins_with("#"):
			continue

		# STEP 4: Dispatch — match the cleaned token to a known command.
		# `match` in GDScript is a pattern-matching construct (like switch/case
		# in other languages). Each branch awaits the player's async method,
		# so execution of the NEXT line only begins after the animation ends.
		match command:
			"move()":
				# await suspends execute_script here until move_forward()
				# returns. move_forward() itself awaits a Tween. The chain:
				#   execute_script awaits move_forward()
				#     move_forward()   awaits tween.finished
				#       (tween plays the slide animation in real time)
				#     tween.finished fires → move_forward() returns
				#   execute_script resumes → moves to the next line
				await _player.move_forward()

			"turn_left()":
				await _player.turn_left()

			"turn_right()":
				await _player.turn_right()

			_:
				# Unknown command — print an error to the Output panel and
				# continue (lenient interpreter). A stricter version could
				# halt execution and highlight the offending line in CodeEdit.
				push_error("Unknown command: '%s'" % command)


# =============================================================================
# WIN SCREEN
# =============================================================================

## Shows the "Level Complete!" overlay with a simple fade-in tween.
func _show_win_screen() -> void:
	_win_label.modulate.a = 0.0
	_win_label.visible    = true

	var tween: Tween = create_tween()
	tween.tween_property(_win_label, "modulate:a", 1.0, 0.5)\
		 .set_trans(Tween.TRANS_SINE)
