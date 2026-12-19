class_name TrackMeshBuilder
extends RefCounted

## Exact 1-to-1 port of _buildTrackMesh & _buildSceneryMeshes from js/renderer3d.js.
## Builds dark synthwave ribbed track ribbons, white center dashes, dual neon rails,
## razor-thin white gates, JumpRims, CurlSurface half-pipes, BoostPads, EnergyStrips,
## ItemPads, horizon grid, window-grid skyscrapers, twilight mountains, mist & sky beams.


static func build_all(track: TrackRuntime) -> Dictionary:
	var track_mesh := _build_track_mesh(track)
	var scenery := _build_scenery_meshes(track)
	return {
		"track_mesh": track_mesh,
		"solid_scenery_mesh": scenery["solid"],
		"mist_mesh": scenery["mist"],
		"beams_mesh": scenery["beams"],
		"air_traffic": scenery["air_traffic"],
	}


static func _surf_pt(track: TrackRuntime, f: TrackSpline.SplineFrame, lat: float, lift: float, curl: float, r_lift: float) -> Dictionary:
	if curl > 0.002:
		return TrackSpline.surface_frame(f, lat, curl, track.half_width, lift + r_lift)
	return {
		"position": f.position + f.right * lat + f.up * (lift + r_lift),
		"up": f.up,
		"right": f.right,
		"forward": f.forward,
	}


static func _pt(f: TrackSpline.SplineFrame, lat: float, h: float, r_lift: float = 0.0) -> Vector3:
	return f.position + f.right * lat + f.up * (h + r_lift)


static func _quad_out(g: GeoBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Vector3, emissive: float, hint_out: Vector3) -> void:
	var n := NLTypes.safe_normalize((b - a).cross(c - a), hint_out)
	if n.dot(hint_out) < 0.0:
		n = -n
	g.quad(a, b, c, d, color, emissive, n)


static func _tri_out(g: GeoBuilder, a: Vector3, b: Vector3, c: Vector3, color: Vector3, emissive: float, hint_out: Vector3) -> void:
	var n := NLTypes.safe_normalize((b - a).cross(c - a), hint_out)
	if n.dot(hint_out) < 0.0:
		n = -n
	g.tri(a, b, c, color, emissive, n)


static func _build_track_mesh(track: TrackRuntime) -> ArrayMesh:
	var g := GeoBuilder.new()
	var sp := track.spline
	var frames := sp.frames
	var n := frames.size()
	var hw := track.half_width
	var theme := track.theme

	var wall_h := 0.88
	var cap_h := 0.16
	var wall_thick := 0.32
	var deck_thick := 1.60
	var wall_dark := Vector3(0.028, 0.032, 0.062)
	var dark_under := Vector3(0.016, 0.018, 0.036)
	var white_glow := Vector3(0.98, 0.99, 1.0)
	var jump_rim_col := Vector3(1.0, 0.35, 0.12)

	var deck_col: Vector3 = theme["deck"]
	var seam_col: Vector3 = theme["seam"]
	var rail_left: Vector3 = theme["rail_left"]
	var rail_right: Vector3 = theme["rail_right"]

	# 1. Road Surface Ribbon (Flat + JumpGap Ramps + Open Gap Voids + CurlSurface Half-Pipes)
	for i in n:
		var f0 := frames[i]
		var f1 := frames[(i + 1) % n]
		var s0 := f0.s
		var s1 := f1.s
		var s_mid := sp.wrap_s(s0 + sp.spacing * 0.5)

		if track.contains_gap(s_mid) != null:
			continue

		var r_lift0 := track.max_ramp_lift(s0 + 0.01)
		var r_lift1 := track.max_ramp_lift(s1 - 0.01)
		var curl0 := track.curl_at(s0)
		var curl1 := track.curl_at(s1)
		var is_curled := curl0 > 0.002 or curl1 > 0.002

		if is_curled:
			var slices := 16
			for k in slices:
				var u0 := -hw + (float(k) / float(slices)) * (hw * 2.0)
				var u1 := -hw + (float(k + 1) / float(slices)) * (hw * 2.0)
				var a0 := _surf_pt(track, f0, u0, 0.0, curl0, r_lift0)
				var b0 := _surf_pt(track, f0, u1, 0.0, curl0, r_lift0)
				var b1 := _surf_pt(track, f1, u1, 0.0, curl1, r_lift1)
				var a1 := _surf_pt(track, f1, u0, 0.0, curl1, r_lift1)
				g.quad(a0["position"], b0["position"], b1["position"], a1["position"], deck_col, 0.0, a0["up"])

				# Curved underside dark shell
				var ua0 := _surf_pt(track, f0, u0, -0.75, curl0, r_lift0)
				var ub0 := _surf_pt(track, f0, u1, -0.75, curl0, r_lift0)
				var ub1 := _surf_pt(track, f1, u1, -0.75, curl1, r_lift1)
				var ua1 := _surf_pt(track, f1, u0, -0.75, curl1, r_lift1)
				g.quad(ub0["position"], ua0["position"], ua1["position"], ub1["position"], dark_under, 0.0, -Vector3(ua0["up"]))

				if i % 2 == 0:
					var f_rib := sp.frame_at(s0 + 1.1)
					var c_rib := track.curl_at(s0 + 1.1)
					var ra0 := _surf_pt(track, f0, u0, 0.03, curl0, r_lift0)
					var rb0 := _surf_pt(track, f0, u1, 0.03, curl0, r_lift0)
					var rb1 := _surf_pt(track, f_rib, u1, 0.03, c_rib, r_lift0)
					var ra1 := _surf_pt(track, f_rib, u0, 0.03, c_rib, r_lift0)
					g.quad(ra0["position"], rb0["position"], rb1["position"], ra1["position"], seam_col, 0.24, ra0["up"])

			# Glowing neon curled lip rails along left & right edges (u = +-hw)
			for side_u: float in [-hw, hw]:
				var inner_u: float = side_u - 0.55 if side_u > 0.0 else side_u + 0.55
				var u_min := minf(side_u, inner_u)
				var u_max := maxf(side_u, inner_u)
				var p_a0 := _surf_pt(track, f0, u_min, 0.05, curl0, r_lift0)
				var p_b0 := _surf_pt(track, f0, u_max, 0.05, curl0, r_lift0)
				var p_b1 := _surf_pt(track, f1, u_max, 0.05, curl1, r_lift1)
				var p_a1 := _surf_pt(track, f1, u_min, 0.05, curl1, r_lift1)
				var col := rail_left if side_u < 0.0 else rail_right
				g.quad(p_a0["position"], p_b0["position"], p_b1["position"], p_a1["position"], col, 1.0, p_a0["up"])

			# Center glowing white dash along bottom of curl trough
			if i % 3 == 0:
				var f_dash := sp.frame_at(s0 + 3.2)
				var c_dash := track.curl_at(s0 + 3.2)
				var d0 := _surf_pt(track, f0, -0.30, 0.05, curl0, r_lift0)
				var d1 := _surf_pt(track, f0, 0.30, 0.05, curl0, r_lift0)
				var d2 := _surf_pt(track, f_dash, 0.30, 0.05, c_dash, r_lift0)
				var d3 := _surf_pt(track, f_dash, -0.30, 0.05, c_dash, r_lift0)
				g.quad(d0["position"], d1["position"], d2["position"], d3["position"], white_glow, 1.0, d0["up"])
			continue

		# Standard Flat / Integrated JumpGap-Ramped Track Segment
		var l0 := _pt(f0, -hw, 0.0, r_lift0)
		var r0 := _pt(f0, hw, 0.0, r_lift0)
		var r1 := _pt(f1, hw, 0.0, r_lift1)
		var l1 := _pt(f1, -hw, 0.0, r_lift1)
		g.quad(l0, r0, r1, l1, deck_col, 0.0, f0.up)

		# Transverse Cross-Ribs every 2nd segment (~8m pitch, 1.15m wide bar)
		if i % 2 == 0:
			var f_rib := sp.frame_at(s0 + 1.15)
			var r_lift_rib := track.max_ramp_lift(s0 + 1.15)
			g.quad(
				_pt(f0, -hw + 0.35, 0.025, r_lift0),
				_pt(f0, hw - 0.35, 0.025, r_lift0),
				_pt(f_rib, hw - 0.35, 0.025, r_lift_rib),
				_pt(f_rib, -hw + 0.35, 0.025, r_lift_rib),
				seam_col,
				0.22,
				f0.up
			)

		# Glowing pure-white rectangular center lane dashes
		if i % 3 == 0:
			var f_dash := sp.frame_at(s0 + 3.2)
			var r_lift_d := track.max_ramp_lift(s0 + 3.2)
			g.quad(
				_pt(f0, -0.30, 0.045, r_lift0),
				_pt(f0, 0.30, 0.045, r_lift0),
				_pt(f_dash, 0.30, 0.045, r_lift_d),
				_pt(f_dash, -0.30, 0.045, r_lift_d),
				white_glow,
				1.0,
				f0.up
			)

		# Start/Finish glowing checkered line at s=0
		if i < 2:
			var cols := 12
			for c in cols:
				var x0 := -hw + (float(c) / float(cols)) * hw * 2.0
				var x1 := -hw + (float(c + 1) / float(cols)) * hw * 2.0
				var is_w := (c + i) % 2 == 0
				g.quad(
					_pt(f0, x0, 0.055),
					_pt(f0, x1, 0.055),
					_pt(f1, x1, 0.055),
					_pt(f1, x0, 0.055),
					white_glow if is_w else Vector3(0.02, 0.02, 0.04),
					1.0 if is_w else 0.0,
					f0.up
				)

		# Thin luminous inner road-edge gutter trim lines
		g.quad(_pt(f0, -hw + 0.05, 0.04, r_lift0), _pt(f0, -hw + 0.40, 0.04, r_lift0), _pt(f1, -hw + 0.40, 0.04, r_lift1), _pt(f1, -hw + 0.05, 0.04, r_lift1), rail_left, 1.0, f0.up)
		g.quad(_pt(f0, hw - 0.40, 0.04, r_lift0), _pt(f0, hw - 0.05, 0.04, r_lift0), _pt(f1, hw - 0.05, 0.04, r_lift1), _pt(f1, hw - 0.40, 0.04, r_lift1), rail_right, 1.0, f0.up)

		# Under-deck beveled hull skirt (outward CW normals guaranteed)
		var ul0 := _pt(f0, -hw * 0.74, -deck_thick, r_lift0)
		var ur0 := _pt(f0, hw * 0.74, -deck_thick, r_lift0)
		var ur1 := _pt(f1, hw * 0.74, -deck_thick, r_lift1)
		var ul1 := _pt(f1, -hw * 0.74, -deck_thick, r_lift1)
		_quad_out(g, r0, ur0, ur1, r1, wall_dark, 0.0, f0.right - f0.up)
		_quad_out(g, l1, ul1, ul0, l0, wall_dark, 0.0, -f0.right - f0.up)
		_quad_out(g, ur0, ul0, ul1, ur1, dark_under, 0.0, -f0.up)

		# Dual-tier Side Guardrails (dark barrier + bright neon top tube)
		var l_wall0 := _pt(f0, -hw, wall_h, r_lift0)
		var l_wall1 := _pt(f1, -hw, wall_h, r_lift1)
		var l_cap_in0 := _pt(f0, -hw, wall_h + cap_h, r_lift0)
		var l_cap_in1 := _pt(f1, -hw, wall_h + cap_h, r_lift1)
		var l_cap_out0 := _pt(f0, -hw - wall_thick, wall_h + cap_h, r_lift0)
		var l_cap_out1 := _pt(f1, -hw - wall_thick, wall_h + cap_h, r_lift1)
		var l_out_bot0 := _pt(f0, -hw - wall_thick, -0.35, r_lift0)
		var l_out_bot1 := _pt(f1, -hw - wall_thick, -0.35, r_lift1)
		_quad_out(g, l0, l1, l_wall1, l_wall0, wall_dark, 0.0, f0.right)
		_quad_out(g, l_wall0, l_wall1, l_cap_in1, l_cap_in0, rail_left, 1.0, f0.right)
		_quad_out(g, l_cap_out0, l_cap_in0, l_cap_in1, l_cap_out1, rail_left, 1.0, f0.up)
		_quad_out(g, l_out_bot0, l_cap_out0, l_cap_out1, l_out_bot1, dark_under, 0.0, -f0.right)

		var r_wall0 := _pt(f0, hw, wall_h, r_lift0)
		var r_wall1 := _pt(f1, hw, wall_h, r_lift1)
		var r_cap_in0 := _pt(f0, hw, wall_h + cap_h, r_lift0)
		var r_cap_in1 := _pt(f1, hw, wall_h + cap_h, r_lift1)
		var r_cap_out0 := _pt(f0, hw + wall_thick, wall_h + cap_h, r_lift0)
		var r_cap_out1 := _pt(f1, hw + wall_thick, wall_h + cap_h, r_lift1)
		var r_out_bot0 := _pt(f0, hw + wall_thick, -0.35, r_lift0)
		var r_out_bot1 := _pt(f1, hw + wall_thick, -0.35, r_lift1)
		_quad_out(g, r1, r0, r_wall0, r_wall1, wall_dark, 0.0, -f0.right)
		_quad_out(g, r_wall1, r_wall0, r_cap_in0, r_cap_in1, rail_right, 1.0, -f0.right)
		_quad_out(g, r_cap_in0, r_cap_out0, r_cap_out1, r_cap_in1, rail_right, 1.0, f0.up)
		_quad_out(g, r_cap_out0, r_out_bot0, r_out_bot1, r_cap_out1, dark_under, 0.0, f0.right)

		# Slender vertical neon marker sticks along rails
		if i % 16 == 8:
			var f_post := sp.frame_at(s0 + 0.18)
			for stick_side: int in [-1, 1]:
				var lat := -hw - 0.14 if stick_side < 0 else hw + 0.14
				var col := rail_left if stick_side < 0 else rail_right
				var p_a := _pt(f0, lat, wall_h + cap_h, r_lift0)
				var p_b := _pt(f_post, lat, wall_h + cap_h, r_lift0)
				var p_c := _pt(f_post, lat, wall_h + cap_h + 1.5, r_lift0)
				var p_d := _pt(f0, lat, wall_h + cap_h + 1.5, r_lift0)
				_quad_out(g, p_a, p_b, p_c, p_d, col, 1.0, f0.right)
				_quad_out(g, p_b, p_a, p_d, p_c, col, 1.0, -f0.right)

		# Razor-thin pure-white glowing portal frames (skip on ramps)
		if (i == 0 or i % 56 == 0) and r_lift0 < 0.05:
			var is_start := i == 0
			var arch_h := 7.2 if is_start else 6.2
			var post_w := 0.42 if is_start else 0.28
			var beam_h := 0.54 if is_start else 0.38
			var f_back := sp.frame_at(s0 + (0.45 if is_start else 0.32))
			var bars := [
				[-hw - 0.25, -hw - 0.25 - post_w, 0.0, arch_h],
				[hw + 0.25, hw + 0.25 + post_w, 0.0, arch_h],
				[-hw - 0.25 - post_w, hw + 0.25 + post_w, arch_h, arch_h + beam_h],
			]
			for bar in bars:
				var lat_a: float = minf(bar[0], bar[1])
				var lat_b: float = maxf(bar[0], bar[1])
				var h_bot: float = bar[2]
				var h_top: float = bar[3]
				var a0 := _pt(f0, lat_a, h_bot)
				var b0 := _pt(f0, lat_b, h_bot)
				var c0 := _pt(f0, lat_b, h_top)
				var d0 := _pt(f0, lat_a, h_top)
				var a1 := _pt(f_back, lat_a, h_bot)
				var b1 := _pt(f_back, lat_b, h_bot)
				var c1 := _pt(f_back, lat_b, h_top)
				var d1 := _pt(f_back, lat_a, h_top)
				_quad_out(g, a0, b0, c0, d0, white_glow, 1.0, -f0.forward)
				_quad_out(g, a1, d1, c1, b1, white_glow, 1.0, f0.forward)
				_quad_out(g, a0, a1, d1, d0, white_glow, 1.0, -f0.right)
				_quad_out(g, b0, c0, c1, b1, white_glow, 1.0, f0.right)
				_quad_out(g, a0, b0, b1, a1, white_glow, 1.0, -f0.up)
				_quad_out(g, d0, d1, c1, c0, white_glow, 1.0, f0.up)

	# 2. Glowing JumpRim Takeoff & Landing Edges + Gap Beacons
	for jp in track.jumps:
		var jp_s := float(jp["s"])
		var jp_len := float(jp["length"])
		var lh := float(jp["ramp_height"])
		var f_take := sp.frame_at(jp_s)
		var f_take_back := sp.frame_at(jp_s - 2.2)
		var f_land := sp.frame_at(jp_s + jp_len)
		var f_land_fwd := sp.frame_at(jp_s + jp_len + 2.2)
		var lh_back := track.max_ramp_lift(jp_s - 2.2)

		g.quad(_pt(f_take_back, -hw, 0.08, lh_back), _pt(f_take_back, hw, 0.08, lh_back), _pt(f_take, hw, 0.08, lh), _pt(f_take, -hw, 0.08, lh), jump_rim_col, 1.0, f_take.up)
		_quad_out(g, _pt(f_take, hw, -deck_thick, lh), _pt(f_take, -hw, -deck_thick, lh), _pt(f_take, -hw, 0.08, lh), _pt(f_take, hw, 0.08, lh), wall_dark, 0.0, f_take.forward)
		_quad_out(g, _pt(f_take, hw, -0.35, lh), _pt(f_take, -hw, -0.35, lh), _pt(f_take, -hw, 0.08, lh), _pt(f_take, hw, 0.08, lh), jump_rim_col, 1.0, f_take.forward)

		g.quad(_pt(f_land, -hw, 0.08), _pt(f_land, hw, 0.08), _pt(f_land_fwd, hw, 0.08), _pt(f_land_fwd, -hw, 0.08), rail_left, 1.0, f_land.up)
		_quad_out(g, _pt(f_land, -hw, -deck_thick), _pt(f_land, hw, -deck_thick), _pt(f_land, hw, 0.08), _pt(f_land, -hw, 0.08), wall_dark, 0.0, -f_land.forward)
		_quad_out(g, _pt(f_land, -hw, -0.45), _pt(f_land, hw, -0.45), _pt(f_land, hw, 0.08), _pt(f_land, -hw, 0.08), rail_left, 1.0, -f_land.forward)

		for b in range(1, 4):
			var frac := float(b) / 4.0
			var fb := sp.frame_at(jp_s + jp_len * frac)
			var fbf := sp.frame_at(jp_s + jp_len * frac + 2.8)
			var arc_h := lh * (1.0 - frac) + sin(frac * PI) * 1.8
			for side: float in [-1.0, 1.0]:
				var col := rail_left if side < 0.0 else rail_right
				var lat_l := -(hw + 1.05) if side < 0.0 else (hw + 0.45)
				var lat_r := -(hw + 0.45) if side < 0.0 else (hw + 1.05)
				g.quad(_pt(fb, lat_l, arc_h + 0.25), _pt(fb, lat_r, arc_h + 0.25), _pt(fbf, lat_r, arc_h + 0.25), _pt(fbf, lat_l, arc_h + 0.25), col, 1.0, fb.up)
				_quad_out(g, _pt(fb, lat_l, arc_h - 0.35), _pt(fb, lat_r, arc_h - 0.35), _pt(fb, lat_r, arc_h + 0.25), _pt(fb, lat_l, arc_h + 0.25), col, 1.0, -fb.forward)

	var add_surface_patch := func(s_start: float, s_len: float, lat: float, patch_hw: float, color: Vector3, emi: float, elev: float, steps: int) -> void:
		for k in steps:
			var sa := sp.wrap_s(s_start + (float(k) / float(steps)) * s_len)
			var sb := sp.wrap_s(s_start + (float(k + 1) / float(steps)) * s_len)
			var fa0 := track.surface_frame_at(sa, lat - patch_hw, elev)
			var fa1 := track.surface_frame_at(sa, lat + patch_hw, elev)
			var fb1 := track.surface_frame_at(sb, lat + patch_hw, elev)
			var fb0 := track.surface_frame_at(sb, lat - patch_hw, elev)
			g.quad(fa0["position"], fa1["position"], fb1["position"], fb0["position"], color, emi, fa0["up"])

	# 3. Boost Pads
	for pad in track.boost_pads:
		var pad_s := float(pad["s"])
		var pad_len := float(pad["length"])
		var pad_lat := float(pad["lateral"])
		var pad_hw := float(pad["half_width"])
		var s0 := pad_s - pad_len * 0.5
		add_surface_patch.call(s0, pad_len, pad_lat, pad_hw, Vector3(0.14, 0.045, 0.015), 0.18, 0.055, 2)
		for c in 2:
			var cs := s0 + 0.5 + float(c) * 2.7
			var w := pad_hw * 0.82
			var col := Vector3(1.0, 0.78, 0.22) if c == 1 else Vector3(1.0, 0.45, 0.10)
			var p_bl := track.surface_frame_at(cs, pad_lat - w, 0.085)
			var p_br := track.surface_frame_at(cs, pad_lat + w, 0.085)
			var p_ml := track.surface_frame_at(cs + 1.1, pad_lat - w, 0.085)
			var p_mr := track.surface_frame_at(cs + 1.1, pad_lat + w, 0.085)
			var p_mc := track.surface_frame_at(cs + 1.2, pad_lat, 0.085)
			var p_tip := track.surface_frame_at(cs + 2.4, pad_lat, 0.085)
			g.quad(p_bl["position"], p_mc["position"], p_tip["position"], p_ml["position"], col, 1.0, p_mc["up"])
			g.quad(p_mc["position"], p_br["position"], p_mr["position"], p_tip["position"], col, 1.0, p_mc["up"])

	# 4. Emerald Energy Repair Strips
	for st in track.energy_strips:
		var st_start := float(st["s_start"])
		var st_len := float(st["length"])
		var st_lat := float(st["lateral"])
		var st_hw := float(st["half_width"])
		var steps := maxi(8, roundi(st_len / 8.0))
		add_surface_patch.call(st_start, st_len, st_lat, st_hw, Vector3(0.03, 0.22, 0.12), 0.28, 0.055, steps)
		for k in range(0, steps, 2):
			add_surface_patch.call(st_start + (float(k) / float(steps)) * st_len, (st_len / float(steps)) * 0.58, st_lat, st_hw * 0.68, Vector3(0.25, 1.0, 0.50), 0.92, 0.075, 1)

	# 5. Compact Sky-Blue Diamond Item Pads
	for ip in track.item_pads:
		var ip_s := float(ip["s"])
		var ip_lat := float(ip["lateral"])
		var half_l := float(ip["length"]) * 0.5
		var half_w := float(ip["half_width"]) * 0.86
		var p_b := track.surface_frame_at(ip_s - half_l, ip_lat, 0.085)
		var p_f := track.surface_frame_at(ip_s + half_l, ip_lat, 0.085)
		var p_l := track.surface_frame_at(ip_s, ip_lat - half_w, 0.085)
		var p_r := track.surface_frame_at(ip_s, ip_lat + half_w, 0.085)
		g.quad(p_b["position"], p_r["position"], p_f["position"], p_l["position"], Vector3(0.32, 0.58, 1.0), 0.85, p_l["up"])

		var p_bi := track.surface_frame_at(ip_s - half_l * 0.48, ip_lat, 0.11)
		var p_fi := track.surface_frame_at(ip_s + half_l * 0.48, ip_lat, 0.11)
		var p_li := track.surface_frame_at(ip_s, ip_lat - half_w * 0.48, 0.11)
		var p_ri := track.surface_frame_at(ip_s, ip_lat + half_w * 0.48, 0.11)
		g.quad(p_bi["position"], p_ri["position"], p_fi["position"], p_li["position"], Vector3(0.58, 0.88, 1.0), 0.95, p_li["up"])

	return g.to_mesh()


static func _build_scenery_meshes(track: TrackRuntime) -> Dictionary:
	var solid := GeoBuilder.new()
	var mist := GeoBuilder.new()
	var beams := GeoBuilder.new()
	var air_traffic: Array[Dictionary] = []

	var sp := track.spline
	var frames := sp.frames
	var theme := track.theme

	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var min_z := INF
	var max_z := -INF
	for f in frames:
		if f.position.x < min_x:
			min_x = f.position.x
		if f.position.x > max_x:
			max_x = f.position.x
		if f.position.y < min_y:
			min_y = f.position.y
		if f.position.z < min_z:
			min_z = f.position.z
		if f.position.z > max_z:
			max_z = f.position.z

	var floor_y := min_y - 40.0
	var cx := (min_x + max_x) * 0.5
	var cz := (min_z + max_z) * 0.5
	var reach := maxf(max_x - min_x, max_z - min_z) * 0.55
	var span := reach + 620.0

	# 1. Deep Atmospheric Valley Floor + Horizon Grid
	var sky_col: Vector3 = theme["sky"]
	var floor_col := Vector3(sky_col.x * 0.7 + 0.01, sky_col.y * 0.7 + 0.01, sky_col.z * 0.7 + 0.025)
	solid.quad(
		Vector3(cx - span, floor_y, cz - span),
		Vector3(cx - span, floor_y, cz + span),
		Vector3(cx + span, floor_y, cz + span),
		Vector3(cx + span, floor_y, cz - span),
		floor_col,
		0.0,
		Vector3.UP
	)

	var grid_col: Vector3 = theme["grid"]
	var grid_step := 80.0
	var line_w := 0.40
	var g_count := mini(24, floori((span * 2.0) / grid_step))
	var g_half := (float(g_count) * grid_step) * 0.5
	var half_cnt := floori(float(g_count) * 0.5)
	for i in range(-half_cnt, half_cnt + 1):
		var off := float(i) * grid_step
		solid.quad(
			Vector3(cx - g_half, floor_y + 0.2, cz + off - line_w),
			Vector3(cx - g_half, floor_y + 0.2, cz + off + line_w),
			Vector3(cx + g_half, floor_y + 0.2, cz + off + line_w),
			Vector3(cx + g_half, floor_y + 0.2, cz + off - line_w),
			grid_col,
			0.32,
			Vector3.UP
		)
		solid.quad(
			Vector3(cx + off - line_w, floor_y + 0.2, cz - g_half),
			Vector3(cx + off - line_w, floor_y + 0.2, cz + g_half),
			Vector3(cx + off + line_w, floor_y + 0.2, cz + g_half),
			Vector3(cx + off + line_w, floor_y + 0.2, cz - g_half),
			grid_col,
			0.32,
			Vector3.UP
		)

	var rng := NLTypes.Mulberry32.new(NLTypes.js_scenery_hash(String(track.def["id"])))

	var clear_of_track := func(x: float, z: float, own_radius: float) -> bool:
		var min_clear := track.half_width + own_radius + 24.0
		var min_clear_sq := min_clear * min_clear
		for j in range(0, frames.size(), 3):
			var p := frames[j].position
			var dx := p.x - x
			var dz := p.z - z
			if dx * dx + dz * dz < min_clear_sq:
				return false
		return true

	# 2. Zone-Typed Side Architecture / Mountains (zero track clipping)
	var style := String(theme["style"])
	var tower_dark: Vector3 = theme["tower_dark"]
	var mountain_col: Vector3 = theme["mountain"]
	var win_a: Vector3 = theme["win_a"]
	var win_b: Vector3 = theme["win_b"]
	var win_c: Vector3 = theme["win_c"]

	var tower_step := maxi(7, floori(float(frames.size()) / 72.0))
	for i in range(0, frames.size(), tower_step):
		var f := frames[i]
		var rx := f.right.x
		var rz := f.right.z
		var r_len := sqrt(rx * rx + rz * rz)
		if r_len < 0.2:
			continue
		rx /= r_len
		rz /= r_len

		for side: float in [-1.0, 1.0]:
			if style == "city":
				var w1 := 9.0 + rng.next() * 14.0
				var d1 := 9.0 + rng.next() * 14.0
				var own_rad := sqrt(w1 * w1 + d1 * d1)
				var dist := track.half_width + own_rad + 34.0 + rng.next() * 145.0
				var bx := f.position.x + rx * side * dist
				var bz := f.position.z + rz * side * dist
				if not clear_of_track.call(bx, bz, own_rad):
					continue

				var h1 := 55.0 + rng.next() * 135.0
				var trim_pick := win_a if rng.next() > 0.5 else win_b
				solid.tower_box(bx, floor_y, floor_y + h1, bz, w1, d1, tower_dark, trim_pick)

				if rng.next() > 0.35:
					var h2 := h1 + 25.0 + rng.next() * 55.0
					solid.tower_box(bx, floor_y + h1, floor_y + h2, bz, w1 * 0.65, d1 * 0.65, tower_dark, win_c if rng.next() > 0.5 else trim_pick)
					if rng.next() > 0.5:
						solid.box(bx, floor_y + h2 + 14.0, bz, 0.5, 14.0, 0.5, Vector3(0.10, 0.12, 0.20), 0.0)
						solid.box(bx, floor_y + h2 + 29.0, bz, 1.0, 1.0, 1.0, Vector3(1.0, 0.24, 0.24) if rng.next() > 0.4 else win_a, 1.0)
			elif style == "atlas":
				var r_base := 28.0 + rng.next() * 44.0
				var dist := track.half_width + r_base + 32.0 + rng.next() * 130.0
				var bx := f.position.x + rx * side * dist
				var bz := f.position.z + rz * side * dist
				if not clear_of_track.call(bx, bz, r_base):
					continue

				var peak_h := 50.0 + rng.next() * 88.0
				var peak := Vector3(bx, floor_y + peak_h, bz)
				var sides := 6
				var m_col := Vector3(
					mountain_col.x * (0.85 + rng.next() * 0.3),
					mountain_col.y * (0.85 + rng.next() * 0.3),
					mountain_col.z * (0.85 + rng.next() * 0.3)
				)
				for s in sides:
					var a0 := (float(s) / float(sides)) * TAU
					var a1 := (float(s + 1) / float(sides)) * TAU
					var am := (a0 + a1) * 0.5
					var hint := Vector3(cos(am), 0.45, sin(am))
					_tri_out(
						solid,
						Vector3(bx + cos(a0) * r_base, floor_y, bz + sin(a0) * r_base),
						Vector3(bx + cos(a1) * r_base, floor_y, bz + sin(a1) * r_base),
						peak,
						m_col,
						0.0,
						hint
					)
				if rng.next() > 0.72:
					solid.tower_box(bx, floor_y + peak_h * 0.4, floor_y + peak_h + 32.0, bz, 9.0, 9.0, tower_dark, win_b)
			else:
				var r_base := 18.0 + rng.next() * 30.0
				var dist := track.half_width + r_base + 32.0 + rng.next() * 135.0
				var bx := f.position.x + rx * side * dist
				var bz := f.position.z + rz * side * dist
				if not clear_of_track.call(bx, bz, r_base):
					continue

				var peak_h := 55.0 + rng.next() * 105.0
				var lean_x := (rng.next() - 0.5) * 12.0
				var lean_z := (rng.next() - 0.5) * 12.0
				var peak := Vector3(bx + lean_x, floor_y + peak_h, bz + lean_z)
				var sides := 5
				var col := Vector3(
					mountain_col.x * (0.8 + rng.next() * 0.4),
					mountain_col.y * (0.8 + rng.next() * 0.4),
					mountain_col.z * (0.8 + rng.next() * 0.4)
				)
				for s in sides:
					var a0 := (float(s) / float(sides)) * TAU
					var a1 := (float(s + 1) / float(sides)) * TAU
					var am := (a0 + a1) * 0.5
					var hint := Vector3(cos(am), 0.45, sin(am))
					_tri_out(
						solid,
						Vector3(bx + cos(a0) * r_base, floor_y, bz + sin(a0) * r_base),
						Vector3(bx + cos(a1) * r_base, floor_y, bz + sin(a1) * r_base),
						peak,
						col,
						0.0,
						hint
					)
				solid.box(peak.x, peak.y + 1.0, peak.z, 1.0, 1.6, 1.0, win_a, 0.90)

	# 3. Layered Soft Low-Poly Twilight Mountain Ring Around Distant Horizon
	var m_layers := [
		{
			"rad": reach + 360.0,
			"count": 34,
			"base_h": 95.0,
			"var_h": 95.0,
			"col": mountain_col,
		},
		{
			"rad": reach + 540.0,
			"count": 40,
			"base_h": 155.0,
			"var_h": 130.0,
			"col": Vector3(mountain_col.x * 0.85, mountain_col.y * 0.85, mountain_col.z * 1.1),
		},
	]
	for layer in m_layers:
		var rad := float(layer["rad"])
		var cnt := int(layer["count"])
		var base_h := float(layer["base_h"])
		var var_h := float(layer["var_h"])
		var col: Vector3 = layer["col"]
		for i in cnt:
			var a0 := (float(i) / float(cnt)) * TAU
			var a1 := (float(i + 1) / float(cnt)) * TAU
			var am := (a0 + a1) * 0.5
			var mh := base_h + rng.next() * var_h
			var p0 := Vector3(cx + cos(a0) * rad, floor_y, cz + sin(a0) * rad)
			var p1 := Vector3(cx + cos(a1) * rad, floor_y, cz + sin(a1) * rad)
			var pm := Vector3(cx + cos(am) * (rad - 45.0), floor_y + mh, cz + sin(am) * (rad - 45.0))
			var hint := Vector3(cx - pm.x, 35.0, cz - pm.z)
			_tri_out(solid, p0, pm, p1, col, 0.0, hint)

	# 4. Translucent Volumetric Valley Cloud / Mist Layers
	var mist_col: Vector3 = theme["mist"]
	var mist_heights := [floor_y + 14.0, floor_y + 25.0]
	for m in mist_heights.size():
		var my: float = mist_heights[m]
		var m_span := span * (0.95 - float(m) * 0.15)
		mist.quad(
			Vector3(cx - m_span, my, cz - m_span),
			Vector3(cx - m_span, my, cz + m_span),
			Vector3(cx + m_span, my, cz + m_span),
			Vector3(cx + m_span, my, cz - m_span),
			mist_col,
			0.35,
			Vector3.UP
		)

	# 5. Tall Translucent Vertical Neon Sky Beacon Shafts (two crossed double-sided planes)
	var beam_count := 6 if style == "city" else 3
	for b in beam_count:
		var ang := (float(b) / float(beam_count)) * TAU + rng.next() * 0.4
		var dist := reach * 0.65 + 95.0 + rng.next() * 160.0
		var bx := cx + cos(ang) * dist
		var bz := cz + sin(ang) * dist
		if not clear_of_track.call(bx, bz, 35.0):
			continue
		var col := win_a if b % 2 == 0 else win_b
		var bw := 2.2
		var bh := 420.0
		beams.quad(Vector3(bx - bw, floor_y, bz), Vector3(bx + bw, floor_y, bz), Vector3(bx + bw * 0.4, floor_y + bh, bz), Vector3(bx - bw * 0.4, floor_y + bh, bz), col, 1.0)
		beams.quad(Vector3(bx, floor_y, bz - bw), Vector3(bx, floor_y, bz + bw), Vector3(bx, floor_y + bh, bz + bw * 0.4), Vector3(bx, floor_y + bh, bz - bw * 0.4), col, 1.0)

	# 6. Elevated Flying Neon Sky-Traffic Lanes (CityAirLane)
	var traffic_count := 22 if style == "city" else 10
	for i in traffic_count:
		var ang := rng.next() * TAU
		var rad := reach * (0.45 + rng.next() * 0.75)
		var spd := (1.0 if rng.next() > 0.5 else -1.0) * (0.045 + rng.next() * 0.05)
		var col: Vector3 = win_a if i % 3 == 0 else (win_b if i % 3 == 1 else win_c)
		air_traffic.append({
			"cx": cx,
			"cz": cz,
			"rad": rad,
			"angle": ang,
			"ang_speed": spd,
			"y": min_y + 46.0 + rng.next() * 75.0,
			"color": col,
		})

	return {
		"solid": solid.to_mesh(),
		"mist": mist.to_mesh(),
		"beams": beams.to_mesh(),
		"air_traffic": air_traffic,
	}
