extends SceneTree

const Curtain := preload("res://scripts/ui/transition/transition_curtain.gd")
const BG := "res://assets/ui/premium_3d/transition_diorama_bg.png"

const W := 390.0
const H := 844.0

func _init() -> void:
	var img := (load(BG) as Texture2D).get_image()
	var sc := maxf(W / 768.0, H / 1376.0)
	var ox := (W - 768.0 * sc) * 0.5
	var oy := (H - 1376.0 * sc) * 0.5

	var samples: Array = []
	var rejected := 0
	var used := 0

	for i in range(121):
		var u := float(i) / 120.0
		var p := Curtain.eval_road_point(u, W, H)
		var p2 := Curtain.eval_road_point(minf(1.0, u + 0.005), W, H)
		var p1 := Curtain.eval_road_point(maxf(0.0, u - 0.005), W, H)
		var tang := (p2 - p1).normalized()
		if tang.length() < 0.1:
			continue
		var nrm := Vector2(-tang.y, tang.x)
		# Scan perpendicular for the painted white lane dash
		var best_off := 0.0
		var best_lum := -1.0
		var hits := 0
		var off := -110.0
		while off <= 110.0:
			var q := p + nrm * off
			var c := _sample(img, q, ox, oy, sc)
			if c.a > 0.0:
				var lum := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
				var mx := maxf(c.r, maxf(c.g, c.b))
				var mn := minf(c.r, minf(c.g, c.b))
				var sat := 0.0 if mx <= 0.001 else (mx - mn) / mx
				if lum > 0.80 and sat < 0.13:
					hits += 1
					if lum > best_lum:
						best_lum = lum
						best_off = off
			off += 1.0
		if hits < 2 or best_lum < 0.0:
			rejected += 1
			continue
		used += 1
		var q := p + nrm * best_off
		var bx := (q.x - ox) / sc
		var by := (q.y - oy) / sc
		var xf := bx / 768.0
		var y_norm := by / 1376.0
		samples.append(Vector2(xf, y_norm))

	print("used=%d rejected=%d" % [used, rejected])
	if samples.size() < 8:
		print("NOT ENOUGH SAMPLES")
		quit(1)
		return

	# Least-squares cubic fit: y = a*x^3 + b*x^2 + c*x + d
	var ata := [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
	var atv := [0.0, 0.0, 0.0, 0.0]
	for s in samples:
		var x: float = s.x
		var y: float = s.y
		var basis := [x * x * x, x * x, x, 1.0]
		for r in range(4):
			for c in range(4):
				ata[r][c] += basis[r] * basis[c]
			atv[r] += basis[r] * y
	var coef := _solve4(ata, atv)
	print("NEW CUBIC: a=%.6f b=%.6f c=%.6f d=%.6f" % [coef[0], coef[1], coef[2], coef[3]])
	print("OLD CUBIC: a=0.292260 b=-0.567560 c=0.077010 d=0.588920")

	# Verify: re-derive the road point from the new cubic and compare
	var max_err := 0.0
	for s in samples:
		var x: float = s.x
		var y: float = s.y
		var pred: float = coef[0] * x * x * x + coef[1] * x * x + coef[2] * x + coef[3]
		max_err = maxf(max_err, absf(pred - y) * 1376.0)
	print("MAX RESIDUAL (bg px): %.2f" % max_err)
	quit(0)


func _sample(img: Image, screen_p: Vector2, ox: float, oy: float, sc: float) -> Color:
	var bx := int((screen_p.x - ox) / sc)
	var by := int((screen_p.y - oy) / sc)
	if bx < 0 or by < 0 or bx >= img.get_width() or by >= img.get_height():
		return Color(0, 0, 0, 0)
	return img.get_pixel(bx, by)


func _solve4(a: Array, b: Array) -> Array:
	var m := a.duplicate(true)
	var v := b.duplicate()
	for i in range(4):
		var piv := i
		for r in range(i + 1, 4):
			if absf(m[r][i]) > absf(m[piv][i]):
				piv = r
		if piv != i:
			var t: Array = m[i]; m[i] = m[piv]; m[piv] = t
			var tv: float = v[i]; v[i] = v[piv]; v[piv] = tv
		if absf(m[i][i]) < 1e-12:
			continue
		for r in range(i + 1, 4):
			var f: float = m[r][i] / m[i][i]
			for c in range(i, 4):
				m[r][c] -= f * m[i][c]
			v[r] -= f * v[i]
	var out := [0.0, 0.0, 0.0, 0.0]
	for i in range(4, -1, -1):
		var s: float = v[i]
		for c in range(i + 1, 4):
			s -= m[i][c] * out[c]
		out[i] = s / m[i][i]
	return out
