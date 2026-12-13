extends RefCounted
## Measures a flat-background or transparent character drawing.
##
## analyze(image) returns {} for blank images, otherwise:
##   bbox   : Rect2i               foreground bounds in source-pixel coordinates
##   widths : PackedFloat32Array   64 values, bottom -> top, silhouette width
##                                 (foreground pixel count per row, averaged over
##                                 the rows of each band) divided by bbox height
##   colors : PackedColorArray     64 per-band median foreground colors, bottom -> top
##
## Pipeline: RGBA8 copy -> downsample (longest side <= MAX_DIM) -> background model
## (alpha, or border-mode color with adaptive tolerance) -> foreground mask ->
## connected-component noise trim -> bbox -> 64 bands -> interpolate empty bands.

const ROWS := 64
const MAX_DIM := 256
const ALPHA_FG := 0.5            # alpha >= this counts as foreground (transparent mode)
const MIN_TOL := 0.10            # min RGB distance (0..1 Euclidean) from background
const MAX_TOL := 0.25
const MIN_COMPONENT_FRAC := 0.004  # components smaller than this fraction of the largest are noise
const MIN_FG_PIXELS := 4


@warning_ignore("integer_division")
static func analyze(image: Image) -> Dictionary:
	if image == null or image.is_empty():
		return {}
	var src_w := image.get_width()
	var src_h := image.get_height()

	# --- Working copy: RGBA8, bounded size ---------------------------------
	var img: Image = image.duplicate()
	if img.is_compressed():
		if img.decompress() != OK:
			return {}
	img.convert(Image.FORMAT_RGBA8)
	if maxi(src_w, src_h) > MAX_DIM:
		var s := float(MAX_DIM) / float(maxi(src_w, src_h))
		img.resize(maxi(1, roundi(src_w * s)), maxi(1, roundi(src_h * s)), Image.INTERPOLATE_TRILINEAR)
	var w := img.get_width()
	var h := img.get_height()
	if w < 1 or h < 1:
		return {}
	var data: PackedByteArray = img.get_data()
	var n := w * h

	# --- Border ring ---------------------------------------------------------
	var border := PackedInt32Array()
	for x in w:
		border.append(x)
		if h > 1:
			border.append((h - 1) * w + x)
	for y in range(1, h - 1):
		border.append(y * w)
		if w > 1:
			border.append(y * w + w - 1)

	var transparent := 0
	for idx in border:
		if data[idx * 4 + 3] < 26:
			transparent += 1
	var alpha_mode := transparent * 2 >= border.size()
	var bg := PackedFloat32Array()
	if not alpha_mode:
		bg = _estimate_background(data, border)
		if bg.is_empty():
			alpha_mode = true

	# --- Foreground mask -------------------------------------------------------
	var mask := PackedByteArray()
	mask.resize(n)
	if alpha_mode:
		var thr := int(ceil(ALPHA_FG * 255.0))
		for i in n:
			if data[i * 4 + 3] >= thr:
				mask[i] = 1
	else:
		var tol2: float = bg[3] * bg[3]
		for i in n:
			var o := i * 4
			var a := data[o + 3] / 255.0
			var dr: float = (data[o] / 255.0 - bg[0]) * a
			var dg: float = (data[o + 1] / 255.0 - bg[1]) * a
			var db: float = (data[o + 2] / 255.0 - bg[2]) * a
			if dr * dr + dg * dg + db * db > tol2:
				mask[i] = 1

	# --- Connected components (8-neighbour), drop speckle noise ----------------
	var labels := PackedInt32Array()
	labels.resize(n)
	var areas := PackedInt32Array()
	areas.append(0)
	var stack := PackedInt32Array()
	stack.resize(n)
	var largest := 0
	for start in n:
		if mask[start] == 0 or labels[start] != 0:
			continue
		var id := areas.size()
		var area := 0
		var sp := 0
		labels[start] = id
		stack[sp] = start
		sp += 1
		while sp > 0:
			sp -= 1
			var p := stack[sp]
			area += 1
			var px := p % w
			var py := p / w
			for dy in range(-1, 2):
				var ny := py + dy
				if ny < 0 or ny >= h:
					continue
				for dx in range(-1, 2):
					var nx := px + dx
					if nx < 0 or nx >= w or (dx == 0 and dy == 0):
						continue
					var q := ny * w + nx
					if mask[q] != 0 and labels[q] == 0:
						labels[q] = id
						stack[sp] = q
						sp += 1
		areas.append(area)
		largest = maxi(largest, area)
	if largest == 0:
		return {}
	var min_area := maxi(2, int(largest * MIN_COMPONENT_FRAC))

	var keep := PackedByteArray()
	keep.resize(n)
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	var fg_count := 0
	for i in n:
		var l := labels[i]
		if l > 0 and areas[l] >= min_area:
			keep[i] = 1
			fg_count += 1
			var px := i % w
			var py := i / w
			x0 = mini(x0, px)
			x1 = maxi(x1, px)
			y0 = mini(y0, py)
			y1 = maxi(y1, py)
	if fg_count < MIN_FG_PIXELS or x1 < x0:
		return {}

	# --- Bounding box in source coordinates -------------------------------------
	var sx := float(src_w) / float(w)
	var sy := float(src_h) / float(h)
	var bx0 := clampi(floori(x0 * sx), 0, src_w - 1)
	var by0 := clampi(floori(y0 * sy), 0, src_h - 1)
	var bx1 := clampi(ceili((x1 + 1) * sx), bx0 + 1, src_w)
	var by1 := clampi(ceili((y1 + 1) * sy), by0 + 1, src_h)
	var bbox := Rect2i(bx0, by0, bx1 - bx0, by1 - by0)

	# --- Per-band measurements ---------------------------------------------------
	var bh := y1 - y0 + 1
	var aspect := sx / sy
	var widths := PackedFloat32Array()
	widths.resize(ROWS)
	var colors := PackedColorArray()
	colors.resize(ROWS)
	var width_ok := PackedByteArray()
	width_ok.resize(ROWS)
	var color_ok := PackedByteArray()
	color_ok.resize(ROWS)

	for i in ROWS:
		# Band i counts from the bottom; it owns rows whose centres fall inside it.
		var lo := float(y1 + 1) - float(i + 1) * bh / ROWS
		var hi := float(y1 + 1) - float(i) * bh / ROWS
		var r0 := maxi(y0, ceili(lo - 0.5))
		var r1 := mini(y1, ceili(hi - 0.5) - 1)
		if r1 < r0:
			continue
		var total := 0
		var rs := PackedFloat32Array()
		var gs := PackedFloat32Array()
		var bs := PackedFloat32Array()
		var all_r := PackedFloat32Array()
		var all_g := PackedFloat32Array()
		var all_b := PackedFloat32Array()
		for y in range(r0, r1 + 1):
			for x in range(x0, x1 + 1):
				var p := y * w + x
				if keep[p] == 0:
					continue
				total += 1
				var o := p * 4
				all_r.append(data[o])
				all_g.append(data[o + 1])
				all_b.append(data[o + 2])
				# Core pixels (all 4 neighbours foreground) avoid antialiased edge blends.
				if x > 0 and x < w - 1 and y > 0 and y < h - 1 \
						and keep[p - 1] != 0 and keep[p + 1] != 0 \
						and keep[p - w] != 0 and keep[p + w] != 0:
					rs.append(data[o])
					gs.append(data[o + 1])
					bs.append(data[o + 2])
		var rows_in_band := r1 - r0 + 1
		widths[i] = (float(total) / rows_in_band) * aspect / float(bh)
		width_ok[i] = int(total > 0)
		if rs.is_empty():
			rs = all_r
			gs = all_g
			bs = all_b
		if not rs.is_empty():
			colors[i] = Color(_median(rs) / 255.0, _median(gs) / 255.0, _median(bs) / 255.0, 1.0)
			color_ok[i] = 1

	# --- Interpolate bands that had no samples -------------------------------------
	for i in ROWS:
		if width_ok[i] == 0:
			var g := _gap_info(width_ok, i)
			var p := int(g.x)
			var q := int(g.y)
			if p < 0 and q < 0:
				widths[i] = 0.0
			elif p < 0:
				widths[i] = widths[q]
			elif q < 0:
				widths[i] = widths[p]
			else:
				widths[i] = lerpf(widths[p], widths[q], g.z)
	var fallback := Color(0.5, 0.5, 0.5, 1.0)
	for i in ROWS:
		if color_ok[i] == 0:
			var g := _gap_info(color_ok, i)
			var p := int(g.x)
			var q := int(g.y)
			if p < 0 and q < 0:
				colors[i] = fallback
			elif p < 0:
				colors[i] = colors[q]
			elif q < 0:
				colors[i] = colors[p]
			else:
				colors[i] = colors[p].lerp(colors[q], g.z)
	# Interpolating in order is safe: the gap lookup only uses originally valid entries.

	return {"bbox": bbox, "widths": widths, "colors": colors}


## Returns [r, g, b, tolerance] (colors 0..1) of the dominant opaque border color,
## or an empty array if the border has no opaque pixels.
static func _estimate_background(data: PackedByteArray, border: PackedInt32Array) -> PackedFloat32Array:
	var counts := {}
	var best_key := -1
	var best_count := 0
	for idx in border:
		var o := idx * 4
		if data[o + 3] < 128:
			continue
		var key := ((data[o] >> 3) << 10) | ((data[o + 1] >> 3) << 5) | (data[o + 2] >> 3)
		var c: int = int(counts.get(key, 0)) + 1
		counts[key] = c
		if c > best_count:
			best_count = c
			best_key = key
	if best_key < 0:
		return PackedFloat32Array()

	var rs := PackedFloat32Array()
	var gs := PackedFloat32Array()
	var bs := PackedFloat32Array()
	for idx in border:
		var o := idx * 4
		if data[o + 3] < 128:
			continue
		var key := ((data[o] >> 3) << 10) | ((data[o + 1] >> 3) << 5) | (data[o + 2] >> 3)
		if key == best_key:
			rs.append(data[o])
			gs.append(data[o + 1])
			bs.append(data[o + 2])
	var br := _median(rs) / 255.0
	var bg_ := _median(gs) / 255.0
	var bb := _median(bs) / 255.0

	# Background noise (JPEG, gradients) widens the tolerance.
	var dev_sum := 0.0
	var dev_n := 0
	for idx in border:
		var o := idx * 4
		if data[o + 3] < 128:
			continue
		var dr: float = data[o] / 255.0 - br
		var dg: float = data[o + 1] / 255.0 - bg_
		var db: float = data[o + 2] / 255.0 - bb
		var d := sqrt(dr * dr + dg * dg + db * db)
		if d < 0.15:
			dev_sum += d
			dev_n += 1
	var noise := dev_sum / float(maxi(1, dev_n))
	var tol := clampf(MIN_TOL + 2.0 * noise, MIN_TOL, MAX_TOL)
	return PackedFloat32Array([br, bg_, bb, tol])


static func _median(vals: PackedFloat32Array) -> float:
	var c := vals.size()
	if c == 0:
		return 0.0
	vals.sort()
	if c % 2 == 1:
		return vals[c >> 1]
	return 0.5 * (vals[(c >> 1) - 1] + vals[c >> 1])


## For an invalid index i, returns Vector3(prev_valid, next_valid, t); -1 when absent.
static func _gap_info(valid: PackedByteArray, i: int) -> Vector3:
	var p := i - 1
	while p >= 0 and valid[p] == 0:
		p -= 1
	var q := i + 1
	while q < valid.size() and valid[q] == 0:
		q += 1
	if q >= valid.size():
		q = -1
	var t := 0.0
	if p >= 0 and q >= 0:
		t = float(i - p) / float(q - p)
	return Vector3(p, q, t)
