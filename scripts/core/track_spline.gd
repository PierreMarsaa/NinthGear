class_name TrackSpline
extends RefCounted

## Closed centripetal Catmull-Rom spline with parallel-transport frames,
## PathBuilder, and CurlSurface mapping.
## Ported from com_crabware_nitelore_galaxy_clone/js/spline.js.

const SAMPLE_STEP := 12.0


class SplineFrame extends RefCounted:
	var s: float = 0.0
	var position: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3.BACK
	var up: Vector3 = Vector3.UP
	var right: Vector3 = Vector3.LEFT
	var curvature: float = 0.0
	var roll: float = 0.0


class PathBuilder extends RefCounted:
	var points: Array[Vector3] = []
	var rolls: PackedFloat64Array = PackedFloat64Array()
	var protected_indices: Dictionary = {}
	var fixed_profile_indices: Dictionary = {}
	var start_position: Vector3 = Vector3.ZERO
	var start_heading: Vector3 = Vector3.BACK
	var position: Vector3 = Vector3.ZERO
	var heading: Vector3 = Vector3.BACK
	var roll_base: float = 0.0

	func _init(start_y: float = 2.0, start_pos: Variant = null, start_head: Variant = null) -> void:
		start_position = start_pos if start_pos != null else Vector3(0.0, start_y, 0.0)
		start_heading = NLTypes.safe_normalize(start_head, Vector3.BACK) if start_head != null else Vector3(0.0, 0.0, 1.0)
		position = start_position
		heading = start_heading
		roll_base = 0.0
		emit(position, 0.0, true, false)

	func get_right() -> Vector3:
		var h := NLTypes.safe_normalize(Vector3(heading.x, 0.0, heading.z), Vector3.BACK)
		return NLTypes.safe_normalize(h.cross(Vector3.UP), Vector3.LEFT)

	func emit(pt: Vector3, roll: float = 0.0, is_protected: bool = false, fixed_profile: bool = false) -> void:
		var idx := points.size()
		points.append(pt)
		rolls.append(roll_base + roll)
		if is_protected:
			protected_indices[idx] = true
		if fixed_profile:
			fixed_profile_indices[idx] = true

	func straight(length: float, delta_y: float = 0.0, fixed_profile: bool = false) -> PathBuilder:
		if length <= 0.0:
			return self
		var steps := maxi(2, int(floor(length / SAMPLE_STEP)))
		var base_pos := Vector3(position.x, 0.0, position.z)
		var start_y := position.y
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var p := base_pos + heading * (t * length)
			p.y = start_y + t * delta_y
			emit(p, 0.0, false, fixed_profile)
		position = points[points.size() - 1]
		return self

	func turn(radius: float, degrees: float, delta_y: float = 0.0, eased_elevation: bool = false, bank_deg: float = 0.0) -> PathBuilder:
		if absf(degrees) < 1e-4 or radius <= 0.1:
			return self
		var rad := deg_to_rad(degrees)
		var k_max := 1.0 / radius
		var ramp := 0.22
		var arc_len := absf(rad) / (k_max * (1.0 - ramp))
		var steps := maxi(8, int(floor(arc_len)))
		var emit_count := maxi(2, NLTypes.round_away_from_zero(arc_len / SAMPLE_STEP))
		var ds := arc_len / float(steps)
		var sign_val := 1.0 if rad >= 0.0 else -1.0

		var pos := position
		var start_y := pos.y
		var start_head := heading
		var yaw := 0.0
		var next_emit := 1
		var bank_rad := deg_to_rad(-bank_deg)

		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var trap := 1.0
			if t < ramp:
				trap = t / ramp
			elif t > 1.0 - ramp:
				trap = (1.0 - t) / ramp

			yaw += ds * sign_val * k_max * trap
			var dir := NLTypes.rotate_axis_angle(start_head, Vector3.UP, -yaw)
			pos += dir * ds

			var target := NLTypes.round_away_from_zero(float(steps * next_emit) / float(emit_count))
			if i == target:
				var elev_t := NLTypes.smoothstep01(t) if eased_elevation else t
				var p := Vector3(pos.x, start_y + delta_y * elev_t, pos.z)
				emit(p, bank_rad * trap, false, false)
				next_emit += 1

		heading = NLTypes.safe_normalize(NLTypes.rotate_axis_angle(start_head, Vector3.UP, -yaw), Vector3.BACK)
		position = points[points.size() - 1]
		return self

	func spiral(degrees: float, from_radius: float, to_radius: float, delta_y: float = 0.0) -> PathBuilder:
		if absf(degrees) < 1e-4:
			return self
		var rad := deg_to_rad(degrees)
		var avg_r := maxf(10.0, (from_radius + to_radius) * 0.5)
		var arc_len := absf(rad) * avg_r
		var steps := maxi(12, int(floor(arc_len)))
		var emit_count := maxi(3, NLTypes.round_away_from_zero(arc_len / SAMPLE_STEP))
		var ds := arc_len / float(steps)
		var sign_val := 1.0 if rad >= 0.0 else -1.0

		var raw_angle := 0.0
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var r := lerpf(from_radius, to_radius, t)
			raw_angle += ds / maxf(5.0, r)
		var norm := absf(rad) / maxf(1e-5, raw_angle)

		var pos := position
		var start_y := pos.y
		var start_head := heading
		var yaw := 0.0
		var next_emit := 1

		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var r := lerpf(from_radius, to_radius, t)
			yaw += sign_val * (ds / maxf(5.0, r)) * norm
			var dir := NLTypes.rotate_axis_angle(start_head, Vector3.UP, -yaw)
			pos += dir * ds

			var target := NLTypes.round_away_from_zero(float(steps * next_emit) / float(emit_count))
			if i == target:
				emit(Vector3(pos.x, start_y + delta_y * t, pos.z), 0.0, false, false)
				next_emit += 1

		heading = NLTypes.safe_normalize(NLTypes.rotate_axis_angle(start_head, Vector3.UP, -yaw), Vector3.BACK)
		position = points[points.size() - 1]
		return self

	func corkscrew(length: float, turns: float = 1.0) -> PathBuilder:
		var steps := maxi(24, int(floor(length / SAMPLE_STEP)))
		var base_pos := Vector3(position.x, 0.0, position.z)
		var start_y := position.y
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var s := NLTypes.smoothstep01(t)
			var p := base_pos + heading * (t * length)
			p.y = start_y
			emit(p, s * turns * TAU, true, false)
		roll_base += turns * TAU
		position = points[points.size() - 1]
		return self

	func loop(radius: float, drift: float = 40.0, ramp: float = 0.22) -> PathBuilder:
		var k_max := 1.0 / maxf(10.0, radius)
		var arc_len := TAU / (k_max * (1.0 - ramp))
		var steps := maxi(32, int(floor(arc_len * 2.0)))
		var emit_count := maxi(8, NLTypes.round_away_from_zero(arc_len / SAMPLE_STEP))
		var ds := arc_len / float(steps)

		var r_vec := get_right()
		var fwd := heading
		var flat_pos := Vector3(position.x, 0.0, position.z)
		var cur_y := position.y
		var pitch := 0.0
		var next_emit := 1

		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var trap := 1.0
			if t < ramp:
				trap = t / ramp
			elif t > 1.0 - ramp:
				trap = (1.0 - t) / ramp

			pitch += ds * k_max * trap
			flat_pos += fwd * (ds * cos(pitch))
			cur_y += ds * sin(pitch)

			var target := NLTypes.round_away_from_zero(float(steps * next_emit) / float(emit_count))
			if i == target:
				var lateral := drift * NLTypes.smoothstep01(t)
				var p := flat_pos + r_vec * lateral
				p.y = cur_y
				emit(p, 0.0, true, false)
				next_emit += 1

		position = points[points.size() - 1]
		return self

	func outside_loop(radius: float, drift: float = 40.0) -> PathBuilder:
		return loop(radius, drift, 0.22)

	func vertical_s(length: float, delta_y: float) -> PathBuilder:
		var steps := maxi(6, int(floor(length / SAMPLE_STEP)))
		var base_pos := Vector3(position.x, 0.0, position.z)
		var start_y := position.y
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var p := base_pos + heading * (t * length)
			p.y = start_y + delta_y * NLTypes.smoothstep01(t)
			emit(p, 0.0, true, false)
		position = points[points.size() - 1]
		return self

	func rollers(count: int, wavelength: float, height: float) -> PathBuilder:
		var total_len := float(count) * wavelength
		var steps := maxi(count * 6, int(floor(total_len / SAMPLE_STEP)))
		var base_pos := Vector3(position.x, 0.0, position.z)
		var start_y := position.y
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var p := base_pos + heading * (t * total_len)
			var wave := 0.5 - 0.5 * cos(t * float(count) * TAU)
			p.y = start_y + wave * height
			emit(p, 0.0, true, false)
		position = points[points.size() - 1]
		return self

	func lateral_shift(offset: float, min_radius: float = 60.0) -> PathBuilder:
		var sign_val := 1.0 if offset >= 0.0 else -1.0
		var deg := 35.0
		turn(min_radius, sign_val * deg, 0.0)
		turn(min_radius, -sign_val * deg, 0.0)
		return self

	func u_turn(lateral_offset: float, min_radius: float = 60.0) -> PathBuilder:
		var sign_val := 1.0 if lateral_offset >= 0.0 else -1.0
		var r := maxf(min_radius, absf(lateral_offset) * 0.5)
		turn(r, sign_val * 180.0, 0.0)
		return self

	func smooth_profile(radius: int = 4, passes: int = 3) -> void:
		var n := points.size()
		if n < 10:
			return
		var ys := PackedFloat64Array()
		ys.resize(n)
		for _pass in passes:
			for i in n:
				ys[i] = points[i].y
			for i in n:
				if protected_indices.has(i) or fixed_profile_indices.has(i):
					continue
				var sum := 0.0
				var cnt := 0
				for k in range(-radius, radius + 1):
					var idx := ((i + k) % n + n) % n
					sum += ys[idx]
					cnt += 1
				points[i].y = sum / float(cnt)

	func close(quintic: bool = false, tangent_scale: float = 1.15) -> Array[Vector3]:
		var dist := position.distance_to(start_position)
		if dist < 9.0:
			points.pop_back()
			if rolls.size() > 0:
				rolls.resize(rolls.size() - 1)
			smooth_profile(4, 3)
			return points

		var p0 := position
		var p1 := start_position
		var m0 := heading * (dist * tangent_scale)
		var m1 := start_heading * (dist * tangent_scale)
		var steps := maxi(6, int(floor(dist / SAMPLE_STEP)))

		var start_roll := roll_base
		var target_roll := float(roundi(start_roll / TAU)) * TAU

		for i in range(1, steps):
			var t := float(i) / float(steps)
			var t2 := t * t
			var t3 := t2 * t
			var h00: float
			var h10: float
			var h01: float
			var h11: float
			if quintic:
				var t4 := t3 * t
				var t5 := t4 * t
				h00 = 1.0 - 10.0 * t3 + 15.0 * t4 - 6.0 * t5
				h10 = t - 6.0 * t3 + 8.0 * t4 - 3.0 * t5
				h01 = 10.0 * t3 - 15.0 * t4 + 6.0 * t5
				h11 = -4.0 * t3 + 7.0 * t4 - 3.0 * t5
			else:
				h00 = 2.0 * t3 - 3.0 * t2 + 1.0
				h10 = t3 - 2.0 * t2 + t
				h01 = -2.0 * t3 + 3.0 * t2
				h11 = t3 - t2

			var pt := p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11
			var r_off := lerpf(0.0, target_roll - start_roll, NLTypes.smoothstep01(t))
			emit(pt, r_off, false, false)

		smooth_profile(4, 3)
		return points

	static func from_commands(commands: Array, mirrored: bool = false) -> PathBuilder:
		var start_y := 2.0
		if commands.size() > 0 and commands[0][0] == "Builder":
			start_y = float(commands[0][1])
		var b := PathBuilder.new(start_y)
		var m_sign := -1.0 if mirrored else 1.0

		for cmd in commands:
			var op: String = cmd[0]
			if op == "Builder" or op == "Track":
				continue
			elif op == "Straight":
				b.straight(float(cmd[1]), float(cmd[2]) if cmd.size() > 2 else 0.0)
			elif op == "Turn":
				var eased := bool(cmd[4]) if cmd.size() > 4 else false
				var bank := float(cmd[5]) * m_sign if cmd.size() > 5 else 0.0
				b.turn(float(cmd[1]), float(cmd[2]) * m_sign, float(cmd[3]) if cmd.size() > 3 else 0.0, eased, bank)
			elif op == "Spiral":
				b.spiral(float(cmd[1]) * m_sign, float(cmd[2]), float(cmd[3]), float(cmd[4]) if cmd.size() > 4 else 0.0)
			elif op == "Corkscrew":
				var turns := float(cmd[2]) * m_sign if cmd.size() > 2 else 1.0 * m_sign
				b.corkscrew(float(cmd[1]), turns)
			elif op == "Loop":
				var drift := float(cmd[2]) * m_sign if cmd.size() > 2 else 40.0 * m_sign
				var ramp := float(cmd[3]) if cmd.size() > 3 else 0.22
				b.loop(float(cmd[1]), drift, ramp)
			elif op == "OutsideLoop":
				var drift := float(cmd[2]) * m_sign if cmd.size() > 2 else 40.0 * m_sign
				b.outside_loop(float(cmd[1]), drift)
			elif op == "VerticalS":
				b.vertical_s(float(cmd[1]), float(cmd[2]) if cmd.size() > 2 else 0.0)
			elif op == "Rollers":
				b.rollers(int(cmd[1]) if cmd.size() > 1 else 3, float(cmd[2]) if cmd.size() > 2 else 60.0, float(cmd[3]) if cmd.size() > 3 else 8.0)
			elif op == "LateralShift":
				b.lateral_shift(float(cmd[1]) * m_sign, float(cmd[2]) if cmd.size() > 2 else 60.0)
			elif op == "UTurn":
				b.u_turn(float(cmd[1]) * m_sign, float(cmd[2]) if cmd.size() > 2 else 60.0)
			elif op == "Close":
				var quintic := bool(cmd[1]) if cmd.size() > 1 else false
				var t_scale := float(cmd[2]) if cmd.size() > 2 else 1.15
				b.close(quintic, t_scale)
		return b


var length: float = 0.0
var spacing: float = 4.0
var frames: Array[SplineFrame] = []
var curvatures: PackedFloat64Array = PackedFloat64Array()


func _init(control_points: Array[Vector3], roll_channel: PackedFloat64Array = PackedFloat64Array(), opts: Dictionary = {}) -> void:
	var samples_per_seg: int = opts.get("samples_per_segment", 10)
	var target_spacing: float = opts.get("target_spacing", 4.0)
	var bank_scale: float = opts.get("bank_scale", 14.0)
	var max_bank: float = opts.get("max_bank", 0.42)

	var n_ctrl := control_points.size()
	var rolls := roll_channel
	if rolls.size() != n_ctrl:
		rolls = PackedFloat64Array()
		rolls.resize(n_ctrl)
		rolls.fill(0.0)

	# 1. Dense centripetal Catmull-Rom evaluation around closed loop
	var dense_pts: Array[Vector3] = []
	var dense_rolls := PackedFloat64Array()
	for i in n_ctrl:
		var p0 := control_points[(i - 1 + n_ctrl) % n_ctrl]
		var p1 := control_points[i]
		var p2 := control_points[(i + 1) % n_ctrl]
		var p3 := control_points[(i + 2) % n_ctrl]
		var r1 := rolls[i]
		var r2 := rolls[(i + 1) % n_ctrl]
		if i == n_ctrl - 1:
			var diff := r2 - r1
			var turns := roundf(diff / TAU)
			r2 = r2 - turns * TAU
		for k in samples_per_seg:
			var t := float(k) / float(samples_per_seg)
			dense_pts.append(NLTypes.centripetal_catmull_rom(p0, p1, p2, p3, t))
			dense_rolls.append(lerpf(r1, r2, t))

	# 2. Cumulative arc-length table
	var dn := dense_pts.size()
	var cum_dist := PackedFloat64Array()
	cum_dist.resize(dn + 1)
	cum_dist[0] = 0.0
	for i in dn:
		var a := dense_pts[i]
		var b := dense_pts[(i + 1) % dn]
		cum_dist[i + 1] = cum_dist[i] + a.distance_to(b)
	length = cum_dist[dn]

	# 3. Resample at uniform arc-length spacing
	var count := maxi(64, int(round(length / target_spacing)))
	spacing = length / float(count)
	var positions: Array[Vector3] = []
	positions.resize(count)
	var base_rolls := PackedFloat64Array()
	base_rolls.resize(count)

	var cursor := 0
	for i in count:
		var s := float(i) * spacing
		while cursor < dn - 1 and cum_dist[cursor + 1] < s:
			cursor += 1
		var seg_len := maxf(1e-6, cum_dist[cursor + 1] - cum_dist[cursor])
		var frac := (s - cum_dist[cursor]) / seg_len
		positions[i] = dense_pts[cursor].lerp(dense_pts[(cursor + 1) % dn], frac)
		var r_a := dense_rolls[cursor]
		var r_b := dense_rolls[(cursor + 1) % dn]
		if cursor == dn - 1:
			r_b = r_b + roundf((r_a - r_b) / TAU) * TAU
		base_rolls[i] = lerpf(r_a, r_b, frac)

	# 4. Tangents & UprightNormal with parallel transport through vertical loops
	var forwards: Array[Vector3] = []
	forwards.resize(count)
	for i in count:
		var prev := positions[(i - 1 + count) % count]
		var next := positions[(i + 1) % count]
		forwards[i] = NLTypes.safe_normalize(next - prev, Vector3.BACK)

	var pt_ups: Array[Vector3] = []
	pt_ups.resize(count)
	var up0 := Vector3.UP - forwards[0] * forwards[0].y
	pt_ups[0] = NLTypes.safe_normalize(up0, Vector3.UP) if up0.length_squared() > 1e-6 else Vector3.UP

	var carried := 0.0
	for i in range(1, count):
		var f_prev := forwards[i - 1]
		var f_cur := forwards[i]

		var upright := Vector3.UP - f_cur * f_cur.y
		var has_upright := upright.length_squared() > 1e-6
		if has_upright:
			upright = upright.normalized()
		else:
			upright = pt_ups[i - 1]

		var axis := f_prev.cross(f_cur)
		var sin_a := axis.length()
		var cos_a := clampf(f_prev.dot(f_cur), -1.0, 1.0)
		var u_trans := pt_ups[i - 1]
		if sin_a > 1e-6:
			u_trans = NLTypes.rotate_axis_angle(u_trans, axis / sin_a, atan2(sin_a, cos_a))
		u_trans = NLTypes.safe_normalize(u_trans - f_cur * u_trans.dot(f_cur), pt_ups[i - 1])

		var steep_raw := clampf((absf(f_cur.y) - 0.55) / 0.15, 0.0, 1.0)
		var steep := steep_raw * steep_raw * (3.0 - 2.0 * steep_raw)
		var upright_align := u_trans.dot(upright) if has_upright else 0.0
		if steep > 0.0 or upright_align < 0.78:
			carried = maxf(carried, 1.0 if upright_align < 0.78 else steep)
		else:
			carried = maxf(0.0, carried - spacing / 60.0)

		if carried <= 0.0 and has_upright:
			pt_ups[i] = upright
		else:
			var blended := upright.lerp(u_trans, carried)
			var ortho := blended - f_cur * blended.dot(f_cur)
			pt_ups[i] = ortho.normalized() if ortho.length_squared() > 1e-6 else u_trans

	# Seam twist unwind
	var f_last := forwards[count - 1]
	var f_first := forwards[0]
	var close_axis := f_last.cross(f_first)
	var close_sin := close_axis.length()
	var close_cos := clampf(f_last.dot(f_first), -1.0, 1.0)
	var u_end := pt_ups[count - 1]
	if close_sin > 1e-6:
		u_end = NLTypes.rotate_axis_angle(u_end, close_axis / close_sin, atan2(close_sin, close_cos))
	u_end = NLTypes.safe_normalize(u_end - f_first * u_end.dot(f_first), pt_ups[0])
	var right0 := f_first.cross(pt_ups[0])
	var twist_err := atan2(u_end.dot(right0), u_end.dot(pt_ups[0]))

	# 5. Lateral curvature & auto-banking
	var raw_curv := PackedFloat64Array()
	raw_curv.resize(count)
	for i in count:
		if absf(twist_err) > 1e-5:
			pt_ups[i] = NLTypes.safe_normalize(NLTypes.rotate_axis_angle(pt_ups[i], forwards[i], -twist_err * (float(i) / float(count))), pt_ups[i])
		var f_prev := forwards[(i - 1 + count) % count]
		var f_next := forwards[(i + 1) % count]
		var df := (f_next - f_prev) * (0.5 / spacing)
		var r_vec := NLTypes.safe_normalize(forwards[i].cross(pt_ups[i]), Vector3.LEFT)
		raw_curv[i] = df.dot(r_vec)

	var smooth_curv := NLTypes.circular_box_blur(raw_curv, 6)
	var bank_angles := PackedFloat64Array()
	bank_angles.resize(count)
	for i in count:
		bank_angles[i] = clampf(smooth_curv[i] * bank_scale, -max_bank, max_bank)
	var smooth_bank := NLTypes.circular_box_blur(bank_angles, 4)

	# 6. Final frames
	frames.resize(count)
	curvatures = smooth_curv
	for i in count:
		var fwd := forwards[i]
		var total_roll := base_rolls[i] + smooth_bank[i]
		var up := NLTypes.safe_normalize(NLTypes.rotate_axis_angle(pt_ups[i], fwd, total_roll), pt_ups[i])
		var right := NLTypes.safe_normalize(fwd.cross(up), Vector3.LEFT)
		var fr := SplineFrame.new()
		fr.s = float(i) * spacing
		fr.position = positions[i]
		fr.forward = fwd
		fr.up = up
		fr.right = right
		fr.curvature = smooth_curv[i]
		fr.roll = total_roll
		frames[i] = fr


func wrap_s(s: float) -> float:
	return NLTypes.pos_mod(s, length)


func frame_at(s: float) -> SplineFrame:
	var ws := wrap_s(s)
	var f_idx := ws / spacing
	var n := frames.size()
	var i0 := int(floor(f_idx)) % n
	var i1 := (i0 + 1) % n
	var t: float = f_idx - floor(f_idx)
	var a := frames[i0]
	var b := frames[i1]

	var position := a.position.lerp(b.position, t)
	var forward := NLTypes.safe_normalize(a.forward.lerp(b.forward, t), a.forward)
	var up := a.up.lerp(b.up, t)
	up = NLTypes.safe_normalize(up - forward * up.dot(forward), a.up)
	var right := NLTypes.safe_normalize(forward.cross(up), a.right)

	var fr := SplineFrame.new()
	fr.s = ws
	fr.position = position
	fr.forward = forward
	fr.up = up
	fr.right = right
	fr.curvature = lerpf(a.curvature, b.curvature, t)
	return fr


func lateral_curvature_at(s: float) -> float:
	var ws := wrap_s(s)
	var f_idx := ws / spacing
	var n := curvatures.size()
	var i0 := int(floor(f_idx)) % n
	var i1 := (i0 + 1) % n
	var t: float = f_idx - floor(f_idx)
	return lerpf(curvatures[i0], curvatures[i1], t)


func road_position(s: float, lateral: float, height: float = 0.0) -> Vector3:
	var f := frame_at(s)
	return f.position + f.right * lateral + f.up * height


## CurlSurface: maps flat track into concave half-pipe or 360° cyber-tube
static func curl_map(u: float, curl: float, half_width: float) -> Dictionary:
	if curl <= 0.002:
		return {"lat": u, "height": 0.0, "angle": 0.0}
	var span := lerpf(half_width * 2.0, half_width * 0.6 * TAU, curl)
	var total_angle := curl * TAU
	var radius := span / total_angle
	var theta := u / radius
	return {
		"lat": radius * sin(theta),
		"height": radius * (1.0 - cos(theta)),
		"angle": theta,
	}


static func surface_frame(frame: SplineFrame, u: float, curl: float, half_width: float, lift: float = 0.0) -> Dictionary:
	var m := curl_map(u, curl, half_width)
	var c := cos(m.angle)
	var s := sin(m.angle)
	var up := NLTypes.safe_normalize(frame.up * c - frame.right * s, frame.up)
	var right := NLTypes.safe_normalize(frame.forward.cross(up), frame.right)
	var position: Vector3 = frame.position + frame.right * float(m.lat) + frame.up * float(m.height) + up * lift
	return {
		"position": position,
		"forward": frame.forward,
		"up": up,
		"right": right,
		"angle": float(m.angle),
	}
