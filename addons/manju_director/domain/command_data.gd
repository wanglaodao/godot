class_name CommandData
extends Resource

const TYPE_WAIT := "wait"
const TYPE_MOVE_TO := "move_to"
const TYPE_FACE := "face"
const TYPE_PLAY_ANIMATION := "play_animation"
const TYPE_SAY := "say"
const TYPE_ATTACK := "attack"
const TYPE_TAKE_HIT := "take_hit"
const TYPE_CAMERA_SHAKE := "camera_shake"
const TYPE_PLAY_SOUND := "play_sound"

@export var start_time: float = 0.0
@export var duration: float = 0.0
@export var actor_id: String = ""
@export var command_type: String = ""
@export var target_position: Vector2 = Vector2.ZERO
@export var flip_h: bool = false
@export var animation_name: String = ""
@export var creation_index: int = 0
@export var text: String = ""
@export var knockback: float = 60.0
@export var intensity: float = 12.0
@export var sound_name: String = ""
@export var sound_path: String = ""
