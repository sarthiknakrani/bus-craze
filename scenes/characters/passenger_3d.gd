extends Node3D
class_name Passenger3D

## 3D Chibi Passenger Character for Bus Party
## Cute miniature glossy toy humanoid with rounded head, capsule body, short arms and tiny legs.

const MATERIAL_PATHS := {
	"red": "res://materials/passenger_red.tres",
	"blue": "res://materials/passenger_blue.tres",
	"yellow": "res://materials/passenger_yellow.tres",
	"green": "res://materials/passenger_green.tres",
	"purple": "res://materials/passenger_purple.tres",
	"orange": "res://materials/passenger_orange.tres",
	"pink": "res://materials/passenger_pink.tres",
	"brown": "res://materials/passenger_brown.tres",
}

static var _cached_materials: Dictionary = {}

var _color_id: String = "red"

@export var color_id: String:
	get:
		return _color_id
	set(val):
		set_passenger_color(val)

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var visual: Node3D = $Visual
@onready var head: MeshInstance3D = $Visual/Head
@onready var body: MeshInstance3D = $Visual/Body
@onready var left_arm: MeshInstance3D = $Visual/LeftArmPivot/LeftArm
@onready var right_arm: MeshInstance3D = $Visual/RightArmPivot/RightArm
@onready var left_leg: MeshInstance3D = $Visual/LeftLegPivot/LeftLeg
@onready var right_leg: MeshInstance3D = $Visual/RightLegPivot/RightLeg

func _ready() -> void:
	set_passenger_color(color_id)
	if animation_player and not animation_player.is_playing():
		play_idle()

static func get_material_for_color(p_color_id: String) -> Material:
	var col_key := p_color_id.to_lower()
	if _cached_materials.has(col_key):
		return _cached_materials[col_key]

	var mat_path = MATERIAL_PATHS.get(col_key, "")
	var mat: Material = null
	if not mat_path.is_empty() and ResourceLoader.exists(mat_path):
		mat = load(mat_path)

	if mat == null:
		# Fallback to red
		if ResourceLoader.exists("res://materials/passenger_red.tres"):
			mat = load("res://materials/passenger_red.tres")

	if mat != null:
		_cached_materials[col_key] = mat
	return mat

func set_passenger_color(p_color_id: String) -> void:
	_color_id = p_color_id.to_lower()
	var mat := get_material_for_color(_color_id)
	if mat == null:
		return

	# Cache nodes if set before _ready
	var h: MeshInstance3D = head if head != null else get_node_or_null("Visual/Head") as MeshInstance3D
	var b: MeshInstance3D = body if body != null else get_node_or_null("Visual/Body") as MeshInstance3D
	var la: MeshInstance3D = left_arm if left_arm != null else get_node_or_null("Visual/LeftArmPivot/LeftArm") as MeshInstance3D
	var ra: MeshInstance3D = right_arm if right_arm != null else get_node_or_null("Visual/RightArmPivot/RightArm") as MeshInstance3D
	var ll: MeshInstance3D = left_leg if left_leg != null else get_node_or_null("Visual/LeftLegPivot/LeftLeg") as MeshInstance3D
	var rl: MeshInstance3D = right_leg if right_leg != null else get_node_or_null("Visual/RightLegPivot/RightLeg") as MeshInstance3D

	if h: h.material_override = mat
	if b: b.material_override = mat
	if la: la.material_override = mat
	if ra: ra.material_override = mat
	if ll: ll.material_override = mat
	if rl: rl.material_override = mat

func play_idle() -> void:
	var ap: AnimationPlayer = animation_player if animation_player != null else get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap and ap.has_animation("Idle"):
		ap.play("Idle")

func play_run() -> void:
	var ap: AnimationPlayer = animation_player if animation_player != null else get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap and ap.has_animation("Run"):
		ap.play("Run")

func play_board() -> void:
	var ap: AnimationPlayer = animation_player if animation_player != null else get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap and ap.has_animation("Board"):
		ap.play("Board")
