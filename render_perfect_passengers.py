import subprocess
from PIL import Image

# 1. Render raw 3D characters in Godot
godot_script = '''extends SceneTree
const PassengerScene = preload("res://scenes/characters/passenger_3d.tscn")
const COLORS := ["red", "blue", "yellow", "green", "purple", "orange", "pink"]

func _init() -> void:
	var subvp = SubViewport.new()
	subvp.size = Vector2i(256, 256)
	subvp.transparent_bg = true
	subvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(subvp)

	var env_node = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e2e8f0")
	env.ambient_light_energy = 0.70
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	subvp.add_child(env_node)

	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-65.0, 35.0, 0.0)
	sun.light_color = Color("fffaf0")
	sun.light_energy = 1.35
	subvp.add_child(sun)

	var cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.4
	cam.position = Vector3(0.0, 0.5, 2.0)
	cam.rotation_degrees = Vector3(-65.0, 0.0, 0.0)
	subvp.add_child(cam)

	var p = PassengerScene.instantiate()
	subvp.add_child(p)

	for col in COLORS:
		p.call("set_passenger_color", col)
		p.call("play_run")
		var ap: AnimationPlayer = p.get_node_or_null("AnimationPlayer")
		if ap: ap.seek(0.12)

		for f in 4:
			await process_frame

		var img = subvp.get_texture().get_image()
		img.save_png("raw_3d_%s.png" % col)

	quit(0)
'''

with open('render_raw.gd', 'w') as f:
    f.write(godot_script)

res = subprocess.run(['/Applications/Godot.app/Contents/MacOS/Godot', '--script', 'render_raw.gd'], capture_output=True, text=True)
print("Godot render result:", res.returncode)

# 2. Process each color into 192x192 canvas with feet at y=180, centered horizontally
colors = ["red", "blue", "yellow", "green", "purple", "orange", "pink"]
for col in colors:
    im = Image.open(f"raw_3d_{col}.png")
    bbox = im.getbbox()
    cropped = im.crop(bbox)
    
    # Target height for passenger is 120px (out of 192)
    target_h = 120
    aspect = cropped.width / cropped.height
    target_w = int(target_h * aspect)
    resized = cropped.resize((target_w, target_h), Image.Resampling.LANCZOS)
    
    canvas = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    # Place centered at x=96, feet at y=180
    paste_x = 96 - target_w // 2
    paste_y = 180 - target_h
    canvas.paste(resized, (paste_x, paste_y), resized)
    
    out_path = f"assets/sprites/passengers/passenger_{col}.png"
    canvas.save(out_path)
    print(f"Saved {out_path} with size (192, 192), bbox={canvas.getbbox()}")

print("Done processing 3D passenger figures")
