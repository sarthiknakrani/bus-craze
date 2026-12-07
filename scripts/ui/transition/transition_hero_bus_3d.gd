class_name TransitionHeroBus3D
extends Control

## The real 3D hero coach driving along the painted loading-screen road.
##
## The Meshy "Joyride Friends" coach is a single merged mesh with baked PBR textures
## (~442k triangles). The GLB is instanced untouched - same geometry, same materials,
## same UVs, no mesh surgery - and driven by [TransitionRoadPath] along a world-space
## curve derived from the painted road centreline, so the coach really travels on the
## road instead of being slid across the picture.
##
## Because the coach is one combined mesh with no embedded animation, its wheels are
## not separable and are not spun separately; the body carries the steering, cornering
## and suspension motion instead.
##
## The 3D world lives in a transparent [SubViewport] that is composited over the 2D
## diorama. The camera is an orthographic one calibrated so that every screen point
## of the painted road maps back onto the driving plane - the coach therefore lands
## exactly on the artwork's road, at every viewport size.

const MODEL_PATH := "res://assets/models/meshy_joyride_friends_bus.glb"
const RoadPathScript := preload("res://scripts/ui/transition/transition_road_path.gd")

## Camera tilt below horizontal. This is the elevation the diorama is painted from,
## so it decides how much of the coach's roof and flanks are visible.
const CAM_ELEVATION_DEG := 30.0
## Horizontal direction the camera looks. Rotating it swings the view around the coach.
const CAM_AZIMUTH_DEG := 38.0
## Camera height above the driving plane. Only offsets the mapped road in world space.
const CAM_HEIGHT := 9.0
## World units per screen pixel. Sets how big the coach reads on the painted road.
const WORLD_PER_PIXEL := 0.0198
## Scale applied to the imported model.
const BUS_WORLD_SCALE := 1.5

## The Meshy coach is authored Y-up with its length along X and its nose towards -X.
## -90 degrees about Y puts that nose on Godot's -Z forward axis.
const MODEL_YAW_DEG := -90.0

## Height of the body roll pivot above the road, in model units.
const ROLL_CENTRE_Y := 0.30
## Contact shadow size relative to the coach's footprint. Kept tight to the body so
## the blob never washes over the coach's lower panels from the overlay camera.
const SHADOW_LENGTH_RATIO := 0.74
const SHADOW_WIDTH_RATIO := 0.50
## Horizontal direction the contact shadow falls, matching the fixed key light.
const SHADOW_FALL_DIR := Vector3(0.616, 0.0, -0.788)
## How far the blob sits from the coach's contact point.
const SHADOW_FALL_DISTANCE := 0.055

var _viewport: SubViewport
var _screen: TextureRect
var _camera: Camera3D
var _driver: RoadPathScript
var _bus_frame: Node3D
var _body_pivot: Node3D
var _body_mesh: MeshInstance3D
var _shadow: MeshInstance3D
var _model_scale: float = BUS_WORLD_SCALE
var _model_length: float = 1.898
var _model_width: float = 1.056
var _model_ground_y: float = -0.636
var _ready_for_drive: bool = false


## Warms the imported coach resource so the first transition does not pay for
## loading the GLB.
static func warm_parts() -> void:
	if ResourceLoader.exists(MODEL_PATH):
		load(MODEL_PATH)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_viewport()
	_build_screen()
	_build_model()


# ------------------------------------------------------------------ construction

func _build_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "HeroBusViewport"
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_viewport)

	var world_env := WorldEnvironment.new()
	world_env.name = "HeroBusEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("FFF6E6")
	env.ambient_light_energy = 0.34
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	world_env.environment = env
	_viewport.add_child(world_env)

	# Warm key light from the upper left, matching the sunny diorama.
	# The road is painted artwork, not geometry, so nothing can receive a real
	# shadow pass - the soft contact blob does that job. Leaving the shadow
	# caster off halves the geometry the 440k-triangle coach submits per frame.
	var key := DirectionalLight3D.new()
	key.name = "HeroBusKeyLight"
	key.light_color = Color("FFF8EC")
	key.light_energy = 0.95
	key.rotation_degrees = Vector3(-42.0, -38.0, 0.0)
	key.shadow_enabled = false
	_viewport.add_child(key)

	# Cool bounce so the shaded flank never flattens out.
	var fill := DirectionalLight3D.new()
	fill.name = "HeroBusFillLight"
	fill.light_color = Color("DCECFF")
	fill.light_energy = 0.22
	fill.rotation_degrees = Vector3(-14.0, 148.0, 0.0)
	fill.shadow_enabled = false
	_viewport.add_child(fill)

	_camera = Camera3D.new()
	_camera.name = "HeroBusCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.near = 0.05
	_camera.far = 400.0
	_viewport.add_child(_camera)
	_setup_camera()


## Places and aims the orthographic camera so that the screen centre maps onto the
## origin of the driving plane.
func _setup_camera() -> void:
	var elev := deg_to_rad(CAM_ELEVATION_DEG)
	var azim := deg_to_rad(CAM_AZIMUTH_DEG)
	var horizontal := Vector3(sin(azim), 0.0, -cos(azim))
	var fwd := horizontal * cos(elev) + Vector3.DOWN * sin(elev)
	var cam_pos := Vector3(0.0, CAM_HEIGHT, 0.0) - horizontal * (CAM_HEIGHT / tan(elev))
	var focus := cam_pos + fwd * (CAM_HEIGHT / sin(elev))
	_camera.position = cam_pos
	_camera.look_at(focus, Vector3.UP)
	var vp_size := Vector2(_viewport.size)
	# Godot 4: for an orthographic camera `size` is the vertical world extent
	# when keep_aspect is KEEP_HEIGHT.
	_camera.size = WORLD_PER_PIXEL * maxf(vp_size.y, 1.0)


func _build_screen() -> void:
	_screen = TextureRect.new()
	_screen.name = "HeroBusScreen"
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture = _viewport.get_texture()
	add_child(_screen)


func _build_model() -> void:
	if not ResourceLoader.exists(MODEL_PATH):
		push_error("[TransitionHeroBus3D] model missing: %s" % MODEL_PATH)
		return
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("[TransitionHeroBus3D] model could not be loaded: %s" % MODEL_PATH)
		return

	# The GLB is instanced as authored - one merged mesh, original materials and UVs.
	var instance := packed.instantiate()
	var mesh_node: MeshInstance3D = null
	for node in instance.find_children("*", "MeshInstance3D", true, false):
		mesh_node = node
		break
	if mesh_node == null:
		instance.free()
		push_error("[TransitionHeroBus3D] model has no MeshInstance3D: %s" % MODEL_PATH)
		return

	# Ground contact and shadow size come from the model's own bounds.
	var aabb := mesh_node.mesh.get_aabb()
	_model_length = aabb.size.x
	_model_width = aabb.size.z
	_model_ground_y = aabb.position.y

	_driver = RoadPathScript.new()
	_driver.name = "RoadDriver"
	_viewport.add_child(_driver)

	_bus_frame = Node3D.new()
	_bus_frame.name = "CoachFrame"
	_bus_frame.rotation.y = deg_to_rad(MODEL_YAW_DEG)
	_bus_frame.scale = Vector3.ONE * _model_scale
	# Lift so the tyres sit exactly on y = 0 of the driving plane.
	_bus_frame.position.y = -_model_ground_y * _model_scale
	_driver.add_child(_bus_frame)

	# The body rides on its own pivot so it can lean and pitch while the wheels
	# stay planted on the asphalt.
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position.y = ROLL_CENTRE_Y
	_bus_frame.add_child(_body_pivot)

	# Keep the GLB's own hierarchy and just offset it inside the roll pivot, so
	# the coach's pivot sits at its roll centre while the body stays where the
	# artist authored it.
	_body_mesh = mesh_node
	_body_mesh.position.y -= ROLL_CENTRE_Y
	_body_pivot.add_child(instance)

	_build_contact_shadow()


## A soft blob under the coach keeps it visually planted on the painted asphalt.
func _build_contact_shadow() -> void:
	var tex := _make_blob_texture()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.06, 0.10, 0.07, 0.24)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	mat.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2(
		_model_length * _model_scale * SHADOW_LENGTH_RATIO,
		_model_width * _model_scale * SHADOW_WIDTH_RATIO
	)
	quad.material = mat
	_shadow = MeshInstance3D.new()
	_shadow.name = "ContactShadow"
	_shadow.mesh = quad
	# Lay the blob flat on the road. Its offset is refreshed every frame in world
	# space so it keeps falling away from the (fixed) key light whatever way the
	# coach is driving.
	_shadow.rotation.x = -PI * 0.5
	_shadow.position = Vector3(0.0, 0.004, 0.0)
	_driver.add_child(_shadow)


static var _blob_tex: Texture2D = null


static func _make_blob_texture() -> Texture2D:
	if _blob_tex != null:
		return _blob_tex
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c + 0.5, float(y) - c + 0.5).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a))
	_blob_tex = ImageTexture.create_from_image(img)
	return _blob_tex


# ------------------------------------------------------------------ public API

## Builds the driving plane from the painted road centreline and starts the coach.
## `screen_points` are screen pixels in the same space the diorama is drawn in.
func setup(screen_points: PackedVector2Array, screen_size: Vector2) -> void:
	if _driver == null or _camera == null or screen_points.size() < 2:
		return
	_viewport.size = Vector2i(int(screen_size.x), int(screen_size.y))
	_setup_camera()
	_screen.size = screen_size
	_screen.position = Vector2.ZERO
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var world_points := PackedVector3Array()
	for p in screen_points:
		world_points.append(_screen_to_ground(p.x, p.y))
	_driver.set_points(world_points)
	_driver.reset()
	_ready_for_drive = true


## Starts or stops the driving animation.
func set_driving(on: bool) -> void:
	if _driver == null:
		return
	_driver.running = on
	if not on:
		_driver.speed = 0.0


func _process(delta: float) -> void:
	if not _ready_for_drive or _driver == null:
		return
	_driver.advance(delta)
	if _body_pivot != null and is_instance_valid(_body_pivot):
		_body_pivot.rotation.x = _driver.body_roll
		_body_pivot.rotation.z = _driver.body_pitch
	if _shadow != null and is_instance_valid(_shadow):
		# The blob is a world-space offset, so it does not rotate with the coach.
		var fall := SHADOW_FALL_DIR * SHADOW_FALL_DISTANCE
		var local_fall := _driver.global_transform.basis.inverse() * fall
		_shadow.position = Vector3(local_fall.x, 0.004, local_fall.z)


## Projects a screen point onto the driving plane through the orthographic camera.
func _screen_to_ground(px: float, py: float) -> Vector3:
	var vp_size := Vector2(_viewport.size)
	var basis := _camera.global_transform.basis
	var fwd := -basis.z
	var right := basis.x
	var up := basis.y
	var origin := _camera.global_position
	var u := (px - vp_size.x * 0.5) * WORLD_PER_PIXEL
	var v := -(py - vp_size.y * 0.5) * WORLD_PER_PIXEL
	var p := origin + right * u + up * v
	if absf(fwd.y) < 0.00001:
		return p
	var t := -p.y / fwd.y
	return p + fwd * t
