extends SceneTree

const Curtain := preload("res://scripts/ui/transition/transition_curtain.gd")
const BG := "res://assets/ui/premium_3d/transition_diorama_bg.png"

func _init() -> void:
	var tex := load(BG) as Texture2D
	var img := tex.get_image()
	img = img.duplicate()
	var W := 390.0
	var H := 844.0
	var sc := maxf(W / 768.0, H / 1376.0)
	var ox := (W - dw_of(sc)) * 0.5
	var oy := (H - 1376.0 * sc) * 0.5

	# Draw the road centreline in magenta and perpendicular ticks every 20px
	var pts := PackedVector2Array()
	for i in range(101):
		var u := float(i) / 100.0
		var p := Curtain.eval_road_point(u, W, H)
		pts.append(_to_bg(p, ox, oy, sc))
	for i in range(pts.size() - 1):
		_img_line(img, pts[i], pts[i + 1], Color(1.0, 0.0, 1.0, 1.0))

	for i in range(0, 21):
		var u := float(i) / 20.0
		var p := Curtain.eval_road_point(u, W, H)
		var p2 := Curtain.eval_road_point(minf(1.0, u + 0.01), W, H)
		var p1 := Curtain.eval_road_point(maxf(0.0, u - 0.01), W, H)
		var tang := (p2 - p1).normalized()
		var nrm := Vector2(-tang.y, tang.x)
		for k in range(-6, 7):
			var q := p + nrm * (float(k) * 10.0)
			var qb := _to_bg(q, ox, oy, sc)
			_img_dot(img, qb, Color(0.0, 1.0, 1.0, 1.0) if k == 0 else Color(1.0, 1.0, 0.0, 0.9))

	img.save_png("build/_tmp_road_overlay.png")
	print("Saved build/_tmp_road_overlay.png")
	quit(0)


func dw_of(sc: float) -> float:
	return 768.0 * sc


func _to_bg(p: Vector2, ox: float, oy: float, sc: float) -> Vector2:
	return Vector2((p.x - ox) / sc, (p.y - oy) / sc)


func _img_dot(img: Image, p: Vector2, c: Color) -> void:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			_img_px(img, p.x + dx, p.y + dy, c)


func _img_line(img: Image, a: Vector2, b: Vector2, c: Color) -> void:
	var steps := int(maxf(1.0, a.distance_to(b)))
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		_img_dot(img, p, c)


func _img_px(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, c)
