extends Node3D

## Passenger Preview Scene Controller
## Previews Red, Blue, and Yellow 3D passenger characters running side-by-side
## with studio lighting, camera controls, and animation testing.

@onready var p_red: Node3D = $PassengerRed
@onready var p_blue: Node3D = $PassengerBlue
@onready var p_yellow: Node3D = $PassengerYellow
@onready var camera: Camera3D = $Camera3D

var _camera_pivot_angle: float = 0.0
var _orbit_camera: bool = false

func _ready() -> void:
	play_all_run()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1:
				play_all_run()
			KEY_2:
				play_all_idle()
			KEY_3:
				play_all_board()
			KEY_SPACE:
				_orbit_camera = not _orbit_camera

func _process(delta: float) -> void:
	if _orbit_camera and camera:
		_camera_pivot_angle += delta * 0.5
		var r: float = 2.8
		camera.position.x = sin(_camera_pivot_angle) * r
		camera.position.z = cos(_camera_pivot_angle) * r
		camera.position.y = 1.5
		camera.look_at(Vector3(0, 0.7, 0), Vector3.UP)

func play_all_run() -> void:
	if p_red:
		p_red.call("set_passenger_color", "red")
		p_red.call("play_run")
		var ap: AnimationPlayer = p_red.get_node_or_null("AnimationPlayer")
		if ap: ap.seek(0.0)
	if p_blue:
		p_blue.call("set_passenger_color", "blue")
		p_blue.call("play_run")
		var ap: AnimationPlayer = p_blue.get_node_or_null("AnimationPlayer")
		if ap: ap.seek(0.2)
	if p_yellow:
		p_yellow.call("set_passenger_color", "yellow")
		p_yellow.call("play_run")
		var ap: AnimationPlayer = p_yellow.get_node_or_null("AnimationPlayer")
		if ap: ap.seek(0.4)

func play_all_idle() -> void:
	if p_red: p_red.play_idle()
	if p_blue: p_blue.play_idle()
	if p_yellow: p_yellow.play_idle()

func play_all_board() -> void:
	if p_red: p_red.play_board()
	if p_blue: p_blue.play_board()
	if p_yellow: p_yellow.play_board()
