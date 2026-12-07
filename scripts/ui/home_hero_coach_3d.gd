extends Node2D
class_name HomeHeroCoach3D

# A local, transparent 3D stage, in the same art coordinates as the home
# diorama. No input interception and no full-screen 3D render target.
const MODEL := preload("res://assets/models/transition_hero_bus.glb")
const VIEW_SIZE := Vector2i(720,640)
const DISPLAY_SIZE := Vector2(540,480)
var stage: SubViewport
var coach: Node3D
var body: Node3D
var camera: Camera3D
var wheels: Array[Node3D]=[]
var wheel_spins: Array[Node3D]=[]
var arms: Array[Node3D]=[]
var arm_rest: Array[Vector3]=[]
var front_flags: Array[bool]=[]
var ready_3d := false
var driver_wheel: Node3D

func build() -> void:
	stage=SubViewport.new()
	stage.name="HomeCoachViewport"
	stage.size=VIEW_SIZE
	stage.own_world_3d=true
	stage.transparent_bg=true
	stage.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	stage.msaa_3d=Viewport.MSAA_2X
	add_child(stage)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0,0,0,0)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fff3e4")
	env.ambient_light_energy=0.61
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	world.environment=env
	stage.add_child(world)
	_light(Vector3(-47,-42,0),Color("fff5e7"),0.98)
	_light(Vector3(-24,132,0),Color("d6e9ff"),0.43)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=5.75
	stage.add_child(camera)
	# A camera at +X,+Z sees the actual front and right side.
	camera.position=Vector3(6.1,7.5,10.5)
	camera.look_at_from_position(camera.position,Vector3(0,1.85,0),Vector3.UP)
	camera.current=true
	var actor:=Node3D.new()
	stage.add_child(actor)
	coach=MODEL.instantiate() as Node3D
	actor.add_child(coach)
	body=coach.find_child("Suspension_Body",true,false) as Node3D
	for wheel_name in ["LeftRear","LeftFront","RightRear","RightFront"]:
		var wheel:=coach.find_child(wheel_name,true,false) as Node3D
		if not is_instance_valid(wheel): continue
		var spin:=Node3D.new()
		spin.name="AxleSpin"
		var children:=wheel.get_children()
		wheel.add_child(spin)
		for c in children:
			c.reparent(spin,false)
		wheels.append(wheel)
		wheel_spins.append(spin)
		front_flags.append("Front" in String(wheel.name))
	for n in coach.find_children("Wave_arm*","Node3D",true,false):
		var arm:=n as Node3D
		arms.append(arm)
		arm_rest.append(arm.rotation)
	_build_driver()
	# Soft 3D road-contact shadow. Its plane sits below actual tyres.
	var shadow:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2(3.2,5.7)
	shadow.mesh=quad
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	var img:=Image.create(96,96,false,Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var r:=Vector2((x-47.5)/47.5,(y-47.5)/47.5).length()
			var a:=1.0-smoothstep(0.3,1.0,r)
			img.set_pixel(x,y,Color(0.025,0.038,0.045,a*0.44))
	mat.albedo_texture=ImageTexture.create_from_image(img)
	shadow.material_override=mat
	shadow.rotation.x=-PI/2.0
	shadow.position=Vector3(-0.08,-0.015,-0.05)
	actor.add_child(shadow)
	var display:=Sprite2D.new()
	display.name="Live3DCoach"
	display.texture=stage.get_texture()
	display.scale=DISPLAY_SIZE/Vector2(VIEW_SIZE)
	display.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(display)
	ready_3d=body!=null and wheels.size()==4
	print("HOME_3D_READY ",ready_3d," wheels=",wheels.size()," arms=",arms.size())

# Use a matching, imported character's original head/torso geometry.
# The windshield is a separate real surface, so a driver can be seated
# behind it instead of being composited over the coach.
func _build_driver()->void:
	if body==null: return
	var source:=body.find_child("Passenger_06",true,false) as Node3D
	if source==null: return
	var driver:=source.duplicate() as Node3D
	driver.name="CabinDriver"
	body.add_child(driver)
	driver.position=Vector3(0.12,1.16,2.12)
	driver.rotation=Vector3.ZERO
	driver.scale=Vector3.ONE*0.60
	for n in driver.find_children("Wave_arm*","Node3D",true,false):
		n.queue_free()
	# Open only the windshield backing, preserving the rest of each mesh.
	var opening:=Shader.new()
	opening.code="""shader_type spatial;
	uniform vec4 enamel: source_color = vec4(1.0);
	uniform float material_roughness=0.45;
	uniform float material_metallic=0.0;
	varying vec3 local_pos;
	void vertex(){local_pos=VERTEX;}
	void fragment(){
		vec2 q=abs(local_pos.xy-vec2(0.0,1.77))-vec2(0.72,0.245);
		float d=length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)-0.075;
		if(local_pos.z>1.84 && d<0.0){discard;}
		ALBEDO=enamel.rgb; ROUGHNESS=material_roughness; METALLIC=material_metallic;
	}"""
	for node in body.get_children():
		if not node is MeshInstance3D: continue
		var mi:=node as MeshInstance3D
		var m:=mi.get_active_material(0) as StandardMaterial3D
		if m==null: continue
		if m.resource_name in ["Deep grille and window seals","Warm ivory coachwork","Warm tangerine enamel"]:
			var cut:=ShaderMaterial.new()
			cut.shader=opening
			cut.set_shader_parameter("enamel",m.albedo_color)
			cut.set_shader_parameter("material_roughness",m.roughness)
			cut.set_shader_parameter("material_metallic",m.metallic)
			mi.set_surface_override_material(0,cut)
		if m.resource_name=="Curved tinted glazing with soft reflections":
			var glass:=m.duplicate() as StandardMaterial3D
			glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.albedo_color.a=0.35
			mi.set_surface_override_material(0,glass)
	# A dark recessed interior closes the window opening, with a real
	# dashboard and roof liner. No orange shell is visible through the cabin.
	var interior:=StandardMaterial3D.new()
	interior.albedo_color=Color("314653")
	interior.roughness=0.94
	_cabin_panel(Vector3(0,1.77,1.82),Vector3(1.82,0.76,0.035),interior)
	_cabin_panel(Vector3(-0.87,1.77,2.11),Vector3(0.035,0.76,0.58),interior)
	_cabin_panel(Vector3(0.87,1.77,2.11),Vector3(0.035,0.76,0.58),interior)
	_cabin_panel(Vector3(0,2.10,2.12),Vector3(1.78,0.045,0.60),interior)
	_cabin_panel(Vector3(0,1.405,2.13),Vector3(1.78,0.085,0.60),interior)
	# Real wheel and hands share a single steer pivot within the cabin.
	driver_wheel=Node3D.new()
	driver_wheel.name="SteeringAssembly"
	driver_wheel.position=Vector3(0.12,1.49,2.34)
	driver_wheel.rotation.x=deg_to_rad(-19.0)
	body.add_child(driver_wheel)
	var dark:=StandardMaterial3D.new()
	dark.albedo_color=Color("263644")
	dark.roughness=0.65
	var rim:=TorusMesh.new()
	rim.inner_radius=0.095
	rim.outer_radius=0.13
	rim.rings=24
	rim.ring_segments=10
	# Torus is Y-up. Turn into the XY plane.
	var wheel:=MeshInstance3D.new()
	wheel.mesh=rim
	wheel.rotation.x=PI/2.0
	wheel.material_override=dark
	driver_wheel.add_child(wheel)
	var spoke:=BoxMesh.new()
	spoke.size=Vector3(0.20,0.025,0.022)
	var sp:=MeshInstance3D.new()
	sp.mesh=spoke
	sp.material_override=dark
	driver_wheel.add_child(sp)
	var skin:=StandardMaterial3D.new()
	skin.albedo_color=Color("ad7950")
	skin.roughness=0.7
	for side in [-1.0,1.0]:
		var hand:=MeshInstance3D.new()
		var sphere:=SphereMesh.new()
		sphere.radius=0.044
		sphere.height=0.085
		sphere.radial_segments=12
		sphere.rings=6
		hand.mesh=sphere
		hand.material_override=skin
		hand.position=Vector3(side*0.112,0.018,0.008)
		driver_wheel.add_child(hand)
		# Connect the seated torso to the steering assembly with sleeves.
		var sleeve:=StandardMaterial3D.new()
		sleeve.albedo_color=Color("367aaa")
		var arm:=MeshInstance3D.new()
		var cap:=CapsuleMesh.new()
		cap.radius=0.037
		cap.height=0.19
		cap.radial_segments=12
		cap.rings=4
		arm.mesh=cap
		arm.material_override=sleeve
		driver_wheel.add_child(arm)
		arm.position=Vector3(side*0.123,-0.025,-0.068)
		arm.rotation.x=deg_to_rad(-65.0)

func _cabin_panel(pos:Vector3,dimensions:Vector3,material:Material)->void:
	var panel:=MeshInstance3D.new()
	var cube:=BoxMesh.new()
	cube.size=dimensions
	panel.mesh=cube
	panel.material_override=material
	panel.position=pos
	body.add_child(panel)

func _light(rot:Vector3,col:Color,energy:float)->void:
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=rot
	light.light_color=col
	light.light_energy=energy
	light.shadow_enabled=false
	stage.add_child(light)

# Project real ground and axle positions into the local display canvas.
# Alignment uses the road contact point, never the artwork rectangle.
func _project_local(point:Vector3)->Vector2:
	return (camera.unproject_position(coach.to_global(point))-Vector2(VIEW_SIZE)*0.5)*DISPLAY_SIZE/Vector2(VIEW_SIZE)

# Project the actual coach mesh bounds, excluding the separate road shadow.
# Used only once for splash composition; no GPU readback or duplicate bus.
func splash_bounds(angle:float)->Rect2:
	var bounds:=Rect2()
	var first:=true
	for node in coach.find_children("*","MeshInstance3D",true,false):
		var mesh:=node as MeshInstance3D
		if mesh.mesh==null:continue
		for i in 8:
			var point:=camera.unproject_position(mesh.global_transform*mesh.get_aabb().get_endpoint(i))
			var local:=((point-Vector2(VIEW_SIZE)*0.5)*DISPLAY_SIZE/Vector2(VIEW_SIZE)).rotated(angle)
			if first:
				bounds=Rect2(local,Vector2.ZERO)
				first=false
			else:
				bounds=bounds.expand(local)
	return bounds

func ground_anchor()->Vector2:
	return _project_local(Vector3.ZERO)

func forward_axis()->Vector2:
	return (_project_local(Vector3(0,0,1.49))-_project_local(Vector3(0,0,-1.49))).normalized()

func align_to_road(target:Vector2,tangent:Vector2,uniform_scale:float)->void:
	if not ready_3d or not camera.is_inside_tree():return
	var angle:=forward_axis().angle_to(tangent.normalized())
	# Rotate the entire render only to match the painted road heading;
	# the live model still provides actual 3D steering and suspension.
	var parent_rig:=get_parent() as Node2D
	parent_rig.rotation=angle
	parent_rig.scale=Vector2.ONE*uniform_scale
	parent_rig.position=target-(ground_anchor()*uniform_scale).rotated(angle)

func pose(t:float,spin:float,steer:float,lift:float,mix_amount:float)->void:
	if not ready_3d: return
	coach.rotation.y=deg_to_rad(steer*13.0)*mix_amount
	body.position.y=lift*0.025*mix_amount
	body.rotation.z=sin(t*3.1)*0.013*mix_amount
	# Front is +Z: negative X pitch gently raises the nose.
	# Only the sprung body tilts; wheel contact and road anchor stay unchanged.
	body.rotation.x=deg_to_rad(-2.0)+sin(t*2.4)*0.009*mix_amount
	if is_instance_valid(driver_wheel):
		driver_wheel.rotation.z=deg_to_rad(-steer*18.0)*mix_amount
	for i in wheels.size():
		wheels[i].rotation.y=deg_to_rad(steer*18.0)*mix_amount if front_flags[i] else 0.0
		wheel_spins[i].rotation.x=spin
	for i in arms.size():
		arms[i].rotation=arm_rest[i]+Vector3(0,0,sin(t*2.7+float(i)*1.9)*0.16*mix_amount)
