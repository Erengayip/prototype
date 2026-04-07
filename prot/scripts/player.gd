# =============================================================================
# player.gd
# Attached to: Player (CharacterBody2D)
#
# THESIS NOTE:
#   This script implements the "Actor" in the Command Pattern. It exposes a
#   clean async API (move_forward, turn_left, turn_right) that the Interpreter
#   calls sequentially. The use of `await` on every tween guarantees the
#   animation completes before the next command executes, making the execution
#   model deterministic and visually traceable — essential for a teaching tool.
# =============================================================================

extends CharacterBody2D

# ── Constants ────────────────────────────────────────────────────────────────

## Size of one grid cell in world pixels. Must match TileMapLayer tile size.
const TILE_SIZE: int = 16

## Seconds to move/rotate per command. Lower = faster, higher = easier to read.
const MOVE_DURATION: float = 0.25
const TURN_DURATION: float = 0.15

# ── Internal state ────────────────────────────────────────────────────────────

## Whether a tween animation is currently running.
## The interpreter checks this to avoid double-queuing (defensive guard).
var _is_animating: bool = false

# ── Node references (set in _ready) ──────────────────────────────────────────

@onready var _ray: RayCast2D = $RayCast2D


# =============================================================================
# LIFECYCLE
# =============================================================================

func _ready() -> void:
	# Snap the player to the nearest grid cell on startup.
	# This prevents floating-point drift if the player is placed slightly
	# off-grid in the editor.
	position = position.snapped(Vector2(TILE_SIZE, TILE_SIZE))

	# The RayCast2D is configured in the editor:
	#   - Target Position: Vector2(TILE_SIZE, 0)  ← always points "forward"
	#   - Collision Mask: layer containing walls
	# Because we rotate the whole CharacterBody2D, the ray automatically
	# rotates with the node, always probing one tile ahead in the facing dir.
	_ray.enabled = true


# =============================================================================
# PUBLIC ASYNC COMMANDS — called by main.gd with `await`
# =============================================================================

## Move one tile forward in the direction the player is currently facing.
## Returns immediately if a wall is detected by RayCast2D.
func move_forward() -> void:
	# Force the physics engine to update the ray before we read it.
	# Without this, the ray result could be one frame stale.
	_ray.force_raycast_update()

	if _ray.is_colliding():
		# Wall detected — play a small "bump" feedback and bail out.
		await _play_bump_feedback()
		return

	# Calculate the target grid position.
	# `transform.x` is the local X axis rotated by our current rotation,
	# which always points "forward" regardless of which way we face.
	var target_pos: Vector2 = position + transform.x * TILE_SIZE

	await _smooth_move(target_pos)


## Rotate 90° counter-clockwise (turn left relative to the player's facing).
func turn_left() -> void:
	var target_angle: float = rotation - deg_to_rad(90.0)
	await _smooth_rotate(target_angle)


## Rotate 90° clockwise (turn right relative to the player's facing).
func turn_right() -> void:
	var target_angle: float = rotation + deg_to_rad(90.0)
	await _smooth_rotate(target_angle)


# =============================================================================
# PRIVATE ANIMATION HELPERS
# =============================================================================

## Smoothly interpolates `position` to `target` over MOVE_DURATION seconds.
## `await`-able: the caller resumes only after the tween finishes.
func _smooth_move(target: Vector2) -> void:
	_is_animating = true

	# create_tween() creates a new Tween owned by this node.
	# Using tween_property() is safer than manual _process() deltas because
	# Godot handles pausing, scene changes, and node deletion automatically.
	var tween: Tween = create_tween()
	tween.tween_property(self, "position", target, MOVE_DURATION)\
		 .set_trans(Tween.TRANS_SINE)\
		 .set_ease(Tween.EASE_IN_OUT)

	# `await tween.finished` suspends this coroutine until the signal fires.
	# The interpreter's `await player.move_forward()` then resumes as well,
	# because GDScript propagates the suspension up the call chain.
	await tween.finished

	# Snap to exact grid position to prevent floating-point accumulation.
	position = position.snapped(Vector2(TILE_SIZE, TILE_SIZE))
	_is_animating = false


## Smoothly interpolates `rotation` to `target_angle` over TURN_DURATION.
func _smooth_rotate(target_angle: float) -> void:
	_is_animating = true

	var tween: Tween = create_tween()
	tween.tween_property(self, "rotation", target_angle, TURN_DURATION)\
		 .set_trans(Tween.TRANS_CUBIC)\
		 .set_ease(Tween.EASE_OUT)

	await tween.finished
	_is_animating = false


## Tiny scale-bounce to give visual feedback when hitting a wall.
func _play_bump_feedback() -> void:
	_is_animating = true

	var tween: Tween = create_tween()
	# Squish slightly toward the wall, then spring back.
	tween.tween_property(self, "scale", Vector2(0.85, 1.15), 0.08)\
		 .set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.12)\
		 .set_trans(Tween.TRANS_SPRING)

	await tween.finished
	_is_animating = false
