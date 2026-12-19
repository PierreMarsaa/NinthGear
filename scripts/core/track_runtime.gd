class_name TrackRuntime
extends RefCounted

## Runtime track representation: spline, features (boost pads, energy strips,
## item pads, jumps, curl spans, coins), minimap projection, and surface queries.
## Ported from com_crabware_nitelore_galaxy_clone/js/tracks.js.

var def: Dictionary
var theme: Dictionary
var mirrored: bool
var spline: TrackSpline
var half_width: float
var length: float
var laps: int

var boost_pads: Array[Dictionary] = []
var energy_strips: Array[Dictionary] = []
var item_pads: Array[Dictionary] = []
var jumps: Array[Dictionary] = []
var curl_spans: Array[Dictionary] = []
var coins: Array[Dictionary] = []

var minimap_pts: Array[Dictionary] = []
var minimap_cx: float = 0.0
var minimap_cz: float = 0.0
var minimap_span: float = 1.0


func _init(p_def: Dictionary, p_theme: Dictionary, p_mirrored: bool, p_spline: TrackSpline, curl_cfg: Variant = null) -> void:
	def = p_def
	theme = p_theme
	mirrored = p_mirrored
	spline = p_spline
	half_width = float(def.width) * 0.5
	length = spline.length
	laps = int(def.laps)

	_generate_features(curl_cfg)
	_build_minimap()


func reset_coins() -> void:
	for c in coins:
		c["collected"] = false


func _is_level_at(s: float) -> bool:
	var f := spline.frame_at(s)
	return f.up.y > 0.90 and absf(f.forward.y) < 0.14 and absf(f.curvature) < 0.008


func _near_gap(s: float, margin: float = 55.0) -> bool:
	for jp in jumps:
		var d := NLTypes.pos_mod(s - (float(jp.s) - float(jp.ramp_length) - margin), length)
		if d < float(jp.ramp_length) + float(jp.length) + margin * 2.0:
			return true
	return false


func _generate_features(curl_cfg: Variant) -> void:
	var hw := half_width
	var m_sign := -1.0 if mirrored else 1.0

	var rng := NLTypes.Mulberry32.new(NLTypes.js_track_hash(String(def.id)))

	# 1. Open Jump Gaps
	var jump_target := 2 if length > 3600.0 else 1
	var placed_jumps := 0
	for attempt in 64:
		if placed_jumps >= jump_target:
			break
		var raw_s := NLTypes.pos_mod((0.16 + float(attempt) * 0.071) * length, length)
		var seg_idx := roundi(raw_s / spline.spacing)
		var s := float(seg_idx) * spline.spacing
		var gap_segs := maxi(9, roundi(44.0 / spline.spacing))
		var gap_len := float(gap_segs) * spline.spacing
		if s < 150.0 or s > length - 190.0:
			continue
		if not _is_level_at(s - 36.0) or not _is_level_at(s - 10.0) or not _is_level_at(s + gap_len * 0.5) or not _is_level_at(s + gap_len + 24.0):
			continue
		var too_close := false
		for j in jumps:
			if absf(NLTypes.wrapped_delta(float(j.s), s, length)) < 480.0:
				too_close = true
				break
		if too_close:
			continue
		var ramp_length := 35.0
		var lip_slope := 0.11
		var ramp_height := (lip_slope * ramp_length) / 3.0
		jumps.append({
			"s": s,
			"length": gap_len,
			"ramp_length": ramp_length,
			"lip_slope": lip_slope,
			"ramp_height": ramp_height,
			"half_width": hw,
		})
		placed_jumps += 1

	# 2. Half-Pipe / Cyber-Tube Curl Spans
	if curl_cfg != null:
		var span_len := minf(340.0, length * 0.12)
		for attempt in 40:
			var s_start := NLTypes.pos_mod((0.24 + float(attempt) * 0.067) * length, length)
			if s_start < 140.0 or s_start + span_len > length - 140.0:
				continue
			var ok := true
			for k in 7:
				var st := s_start + (float(k) / 6.0) * span_len
				var f := spline.frame_at(st)
				if f.up.y < 0.85 or _near_gap(st, 45.0):
					ok = false
					break
			if ok:
				curl_spans.append({
					"s_start": s_start,
					"length": span_len,
					"ramp": 48.0,
					"max_curl": float(curl_cfg.max_curl),
					"glass": bool(curl_cfg.glass),
				})
				break

	# 3. Boost Pads
	var boost_count := maxi(7, roundi(length / 260.0))
	for i in boost_count:
		var s := NLTypes.pos_mod(((float(i) + 0.30) / float(boost_count)) * length, length)
		if s < 70.0 or s > length - 60.0 or _near_gap(s, 36.0):
			continue
		var lane_pick := (i % 3) - 1
		var lat := float(lane_pick) * minf(hw - 4.2, hw * 0.44) * m_sign
		boost_pads.append({
			"s": s,
			"lateral": lat,
			"half_width": 2.4,
			"length": 6.4,
		})
	for jp in jumps:
		boost_pads.append({
			"s": NLTypes.pos_mod(float(jp.s) - float(jp.ramp_length) - 12.0, length),
			"lateral": 0.0,
			"half_width": 2.4,
			"length": 6.4,
		})

	# 4. Emerald Energy Repair Strips
	var strip_count := 3 if length > 4200.0 else 2
	for i in strip_count:
		var s_start := NLTypes.pos_mod(((float(i) + 0.58) / float(strip_count)) * length, length)
		var strip_len := 88.0
		if _near_gap(s_start, 20.0) or _near_gap(s_start + strip_len, 20.0):
			s_start = NLTypes.pos_mod(s_start + 140.0, length)
		var side := (1.0 if i % 2 == 0 else -1.0) * m_sign
		energy_strips.append({
			"s_start": s_start,
			"length": strip_len,
			"lateral": side * (hw - 3.8),
			"half_width": 2.2,
		})

	# 5. Sky-Blue Diamond Item Pads
	var item_clusters := maxi(4, roundi(length / 520.0))
	for i in item_clusters:
		var s := NLTypes.pos_mod(((float(i) + 0.48) / float(item_clusters)) * length, length)
		if s < 95.0 or s > length - 75.0 or _near_gap(s, 40.0):
			continue
		var offset := minf(hw - 4.2, 4.4)
		item_pads.append({
			"id": i * 2,
			"s": s,
			"lateral": -offset * m_sign,
			"half_width": 2.2,
			"length": 5.2,
		})
		item_pads.append({
			"id": i * 2 + 1,
			"s": s,
			"lateral": offset * m_sign,
			"half_width": 2.2,
			"length": 5.2,
		})

	# 6. Collectible Synth Credits
	var coin_clusters := maxi(4, roundi(length / 520.0))
	var coin_id := 0
	for i in coin_clusters:
		var base_s := NLTypes.pos_mod(((float(i) + 0.20) / float(coin_clusters)) * length, length)
		if base_s < 80.0 or base_s > length - 80.0 or _near_gap(base_s, 30.0):
			continue
		var lane := (rng.next() * 2.0 - 1.0) * (hw - 4.5) * m_sign
		for k in 4:
			var cs := NLTypes.pos_mod(base_s + float(k) * 14.0, length)
			if _near_gap(cs, 10.0):
				continue
			coins.append({
				"id": coin_id,
				"s": cs,
				"lateral": lane,
				"collected": false,
			})
			coin_id += 1


func _build_minimap() -> void:
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	var step := maxi(1, int(floor(float(spline.frames.size()) / 180.0)))
	var raw_pts: Array[Dictionary] = []
	var i := 0
	while i < spline.frames.size():
		var p := spline.frames[i].position
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
		raw_pts.append({"x": p.x, "z": p.z, "s": spline.frames[i].s})
		i += step
	minimap_span = maxf(1.0, maxf(max_x - min_x, max_z - min_z))
	minimap_cx = (min_x + max_x) * 0.5
	minimap_cz = (min_z + max_z) * 0.5
	for p in raw_pts:
		minimap_pts.append({
			"u": 0.5 + (float(p.x) - minimap_cx) / minimap_span,
			"v": 0.5 - (float(p.z) - minimap_cz) / minimap_span,
			"s": float(p.s),
		})


func project_to_minimap(world_pos: Vector3) -> Vector2:
	return Vector2(
		0.5 + (world_pos.x - minimap_cx) / minimap_span,
		0.5 - (world_pos.z - minimap_cz) / minimap_span
	)


func contains_gap(s: float) -> Variant:
	var ws := NLTypes.pos_mod(s, length)
	for jp in jumps:
		var d := NLTypes.pos_mod(ws - float(jp.s), length)
		if d < float(jp.length):
			return jp
	return null


func max_ramp_lift(s: float) -> float:
	var ws := NLTypes.pos_mod(s, length)
	var best := 0.0
	for jp in jumps:
		var ramp_start := NLTypes.pos_mod(float(jp.s) - float(jp.ramp_length), length)
		var d := NLTypes.pos_mod(ws - ramp_start, length)
		if d >= 0.0 and d <= float(jp.ramp_length):
			var t := d / float(jp.ramp_length)
			var lift := float(jp.ramp_height) * t * t * t
			if lift > best:
				best = lift
	return best


func ramp_slope_at(s: float) -> float:
	var ws := NLTypes.pos_mod(s, length)
	for jp in jumps:
		var ramp_start := NLTypes.pos_mod(float(jp.s) - float(jp.ramp_length), length)
		var d := NLTypes.pos_mod(ws - ramp_start, length)
		if d >= 0.0 and d <= float(jp.ramp_length):
			var t := d / float(jp.ramp_length)
			return float(jp.lip_slope) * t * t
	return 0.0


func curl_at(s: float) -> float:
	var ws := NLTypes.pos_mod(s, length)
	var best := 0.0
	for cs in curl_spans:
		var d := NLTypes.pos_mod(ws - float(cs.s_start), length)
		if d < float(cs.length):
			var env := 1.0
			var ramp := float(cs.ramp)
			if d < ramp:
				env = NLTypes.smoothstep01(d / ramp)
			elif d > float(cs.length) - ramp:
				env = NLTypes.smoothstep01((float(cs.length) - d) / ramp)
			var c := float(cs.max_curl) * env
			if c > best:
				best = c
	return best


func surface_frame_at(s: float, lateral: float = 0.0, lift: float = 0.0) -> Dictionary:
	var f := spline.frame_at(s)
	var curl := curl_at(s)
	var r_lift := max_ramp_lift(s)
	if curl > 0.002:
		return TrackSpline.surface_frame(f, lateral, curl, half_width, lift + r_lift)
	return {
		"position": f.position + f.right * lateral + f.up * (lift + r_lift),
		"forward": f.forward,
		"up": f.up,
		"right": f.right,
		"angle": 0.0,
	}
