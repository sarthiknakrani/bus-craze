extends SceneTree

const Curtain := preload("res://scripts/ui/transition/transition_curtain.gd")
const BG := "res://assets/ui/premium_3d/transition_diorama_bg.png"

func _init() -> void:
	var tex := load(BG) as Texture2D
	var img := tex.get_image()
	print("BG SIZE: ", img.get_size())

	var W := 390.0
	var H := 844.0
	# Reproduce the curtain's aspect-cover mapping
	var sc := maxf(W / 768.0, H / 1376.0)
	var dw := 768.0 * sc
	var dh := 1376.0 * sc
	var ox := (W - dw) * 0.5
	var oy := (H - dh) * 0.5
	print("COVER: sc=%.4f dw=%.1f dh=%.1f offset=(%.2f, %.2f)" % [sc, dw, dh, ox, oy])

	print("--- sampling road centerline in the BACKGROUND TEXTURE ---")
	for i in range(11):
		var u := float(i) / 10.0
		var p := Curtain.eval_road_point(u, W, H)
		# screen px -> bg px
		var bx := (p.x - ox) / sc
		var by := (p.y - oy) / sc
		var c := Color.BLACK
		var inside := false
		if bx >= 0 and bx < img.get_width() and by >= 0 and by < img.get_height():
			inside = true
			c = img.get_pixel(int(bx), int(by))
		# sample perpendicular offsets to find road edges
		var p2 := Curtain.eval_road_point(minf(1.0, u + 0.01), W, H)
		var p1 := Curtain.eval_road_point(maxf(0.0, u - 0.01), W, H)
		var tang := (p2 - p1).normalized()
		var nrm := Vector2(-tang.y, tang.x)
		var s_l := _sample(img, p + nrm * 48.0, ox, oy, sc)
		var s_r := _sample(img, p - nrm * 48.0, ox, oy, sc)
		var s_c := _sample(img, p, ox, oy, sc)
		print("u=%.1f screen=(%.0f, %.0f) bg=(%.0f, %.0f) center=%s  +48=%s  -48=%s  tangent=(%.2f,%.2f)" % [
			u, p.x, p.y, bx, by, s_c, s_l, s_r, tang.x, tang.y])
	quit(0)


func _sample(img: Image, screen_p: Vector2, ox: float, oy: float, sc: float) -> String:
	var bx := int((screen_p.x - ox) / sc)
	var by := int((screen_p.y - oy) / sc)
	if bx < 0 or bx >= img.get_width() or by < 0 or by >= img.get_height():
		return "OOB"
	var c := img.get_pixel(bx, by)
	return "#%s" % c.to_html(false)
