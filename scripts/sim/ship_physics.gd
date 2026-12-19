class_name ShipPhysics
extends RefCounted

## Exact 120Hz anti-gravity hovercraft physics ported from js/physics.js.

const STEP_SIZE := NLTypes.STEP_SIZE
const GRAVITY := 9.81
const AERO_BRAKE_DRAG := 0.48
const AIRBRAKE_ATTACK := 18.0
const AIRBRAKE_RELEASE := 11.0
const STEER_DAMP := 12.0
const OVERSPEED_DECAY := 2.6
const SHIP_HALF_WIDTH := 1.65


static func step(ship: ShipState, input: Dictionary, track: TrackRuntime, race_time: float, dt: float = STEP_SIZE, events: Dictionary = {}) -> void:
	var tuning: Dictionary = ship.spec["tuning"]
	var style: Dictionary = ship.spec["style"]
	var league_scale := NLTypes.speed_scale(ship.league)
	var thrust := float(tuning["thrust"])
	var drag := float(tuning["drag"])
	var lateral_accel := float(tuning["lateral_accel"])
	var boost_accel := float(tuning["boost_accel"])
	var boost_duration := float(tuning["boost_duration"])
	var boost_cost := float(tuning["boost_cost"])
	var wall_dmg_scale := float(tuning["wall_damage_scale"])
	var drift_slip := float(style["drift_slip"])
	var turn_grip := float(style["turn_grip"])
	var airbrake_strength := float(style["airbrake_strength"])
	var hull_armor := float(style["hull_armor"])

	var cruise := (thrust * league_scale) / drag
	var ceiling := float(tuning["boost_ceiling"]) * league_scale

	if ship.shield_timer > 0.0:
		ship.shield_timer = maxf(0.0, ship.shield_timer - dt)
	if ship.hit_flash_timer > 0.0:
		ship.hit_flash_timer = maxf(0.0, ship.hit_flash_timer - dt)
	if ship.contact_cooldown > 0.0:
		ship.contact_cooldown = maxf(0.0, ship.contact_cooldown - dt)
	if ship.wall_hit_cooldown > 0.0:
		ship.wall_hit_cooldown = maxf(0.0, ship.wall_hit_cooldown - dt)
	if ship.boost_cooldown > 0.0:
		ship.boost_cooldown = maxf(0.0, ship.boost_cooldown - dt)

	# Wreck respawn countdown
	if ship.wreck_timer > 0.0:
		ship.wreck_timer -= dt
		ship.speed *= exp(-3.0 * dt)
		ship.lateral_vel *= exp(-4.0 * dt)
		if ship.wreck_timer <= 0.0:
			ship.wreck_timer = 0.0
			ship.energy = 0.65
			ship.lateral = 0.0
			ship.lateral_vel = 0.0
			ship.speed = cruise * 0.45
			ship.shield_timer = 2.0
			ship.spinout_timer = 0.0
			if events.has("on_respawn"):
				events["on_respawn"].call(ship)
		update_world_transform(ship, track, race_time, dt)
		return

	if ship.eliminated:
		ship.speed *= exp(-2.2 * dt)
		update_world_transform(ship, track, race_time, dt)
		return

	# Spinout handling
	var control_auth := 1.0
	if ship.spinout_timer > 0.0:
		ship.spinout_timer = maxf(0.0, ship.spinout_timer - dt)
		ship.spinout_angle += dt * 11.5
		control_auth = 0.25
		ship.speed *= exp(-0.55 * dt)
	else:
		ship.spinout_angle *= exp(-10.0 * dt)

	# 1. Airbrakes
	var target_ab_l := 1.0 if bool(input.get("airbrake_left", false)) else 0.0
	var target_ab_r := 1.0 if bool(input.get("airbrake_right", false)) else 0.0
	ship.airbrake_left += (target_ab_l - ship.airbrake_left) * NLTypes.damp(AIRBRAKE_ATTACK if target_ab_l > ship.airbrake_left else AIRBRAKE_RELEASE, dt)
	ship.airbrake_right += (target_ab_r - ship.airbrake_right) * NLTypes.damp(AIRBRAKE_ATTACK if target_ab_r > ship.airbrake_right else AIRBRAKE_RELEASE, dt)
	var ab_net := ship.airbrake_right - ship.airbrake_left
	var both_airbrakes := ship.airbrake_left > 0.5 and ship.airbrake_right > 0.5

	# 2. Steering smoothing
	var raw_steer := clampf(float(input.get("steer", 0.0)), -1.0, 1.0) * control_auth
	ship.steer_smoothed += (raw_steer - ship.steer_smoothed) * NLTypes.damp(STEER_DAMP, dt)

	# 3. Manual Turbo Boost trigger
	if bool(input.get("boost", false)) and ship.boost_timer <= 0.0 and ship.boost_cooldown <= 0.0 and ship.spinout_timer <= 0.0:
		if ship.boost_meter >= 0.20:
			ship.boost_timer = boost_duration * minf(1.0, ship.boost_meter / 0.45)
			ship.boost_meter = maxf(0.0, ship.boost_meter - 0.42)
			ship.boost_cooldown = 0.35
			if events.has("on_boost_start"):
				events["on_boost_start"].call(ship, false)
		elif ship.energy > 0.28 and ship.is_player:
			ship.energy = maxf(0.10, ship.energy - boost_cost * 0.01)
			ship.boost_timer = boost_duration * 0.85
			ship.boost_cooldown = 0.55
			if events.has("on_boost_start"):
				events["on_boost_start"].call(ship, true)

	var boosting := ship.boost_timer > 0.0
	if boosting:
		ship.boost_timer = maxf(0.0, ship.boost_timer - dt)
	else:
		ship.boost_meter = minf(1.0, ship.boost_meter + (0.065 + ship.draft_level * 0.22) * dt)

	# 4. Longitudinal Acceleration
	var frame := track.spline.frame_at(ship.s)
	var throttle := 0.55 if ship.finished else clampf(float(input.get("throttle", 1.0)), 0.0, 1.0)
	var brake := 1.0 if (bool(input.get("brake", false)) or both_airbrakes) else 0.0

	var accel := throttle * thrust * league_scale - drag * ship.speed
	if ship.speed < cruise * 0.55 and throttle > 0.1:
		accel += thrust * league_scale * 0.65 * (1.0 - ship.speed / (cruise * 0.55))
	if brake > 0.0:
		accel -= (AERO_BRAKE_DRAG * ship.speed + 22.0) * brake
	if not both_airbrakes and absf(ab_net) > 0.05:
		accel -= absf(ab_net) * 0.14 * ship.speed
	accel -= GRAVITY * frame.forward.y * 1.35
	if ship.draft_level > 0.02:
		accel += ship.draft_level * 16.0 * league_scale
	if boosting:
		accel += boost_accel * league_scale

	ship.speed += accel * dt

	var max_allowed := ceiling if boosting else cruise + ship.draft_level * 12.0
	if not boosting and not ship.on_boost_pad and ship.speed > max_allowed:
		ship.speed -= OVERSPEED_DECAY * (ship.speed - max_allowed) * dt
	if boosting and ship.speed > ceiling:
		ship.speed -= OVERSPEED_DECAY * 2.2 * (ship.speed - ceiling) * dt
	ship.speed = clampf(ship.speed, 0.0, ceiling * 1.08)

	# 5. Lateral Movement & Cornering Centrifugal Drift
	var speed_steer_factor := 0.5 + 0.5 * minf(1.0, ship.speed / maxf(10.0, cruise))
	var steer_force := ship.steer_smoothed * lateral_accel * turn_grip * speed_steer_factor
	var airbrake_force := ab_net * 36.0 * airbrake_strength * speed_steer_factor
	var centrifugal := -frame.curvature * ship.speed * ship.speed * 0.11 * drift_slip

	var lat_damp := (4.6 * turn_grip) / maxf(0.65, drift_slip) * (0.35 if ship.airborne else 1.0)
	var lat_accel := (steer_force + airbrake_force + centrifugal) * (0.45 if ship.airborne else 1.0) - ship.lateral_vel * lat_damp
	ship.lateral_vel += lat_accel * dt
	ship.lateral += ship.lateral_vel * dt

	# 6. Track Boundary Wall Clamping & Bounce Damage
	var max_lat := track.half_width - SHIP_HALF_WIDTH
	ship.wall_scraping = false
	if absf(ship.lateral) > max_lat:
		var sign_val := 1.0 if ship.lateral > 0.0 else -1.0
		var impact_vel := absf(ship.lateral_vel)
		ship.lateral = sign_val * max_lat
		ship.lateral_vel = -sign_val * minf(11.0, maxf(1.8, impact_vel * 0.34))
		ship.speed *= exp(-0.42 * dt)
		ship.wall_scraping = true

		if ship.wall_hit_cooldown <= 0.0:
			ship.wall_hit_cooldown = 0.28
			if impact_vel > 4.0:
				ship.speed *= 0.95
			var dmg := 0.0 if ship.shield_timer > 0.0 else clampf((0.015 + impact_vel * 0.0042) * (wall_dmg_scale / hull_armor), 0.012, 0.13)
			if dmg > 0.0:
				apply_damage(ship, dmg, "wall", events)
			if events.has("on_wall_hit"):
				events["on_wall_hit"].call(ship, sign_val, impact_vel)

	# 7. Advance Distance Along Closed Track Spline + Lap Detection
	var ds := ship.speed * dt
	var prev_total := ship.total_distance
	ship.total_distance += ds
	ship.s = track.spline.wrap_s(ship.s + ds)
	if ship.speed > ship.max_speed_reached:
		ship.max_speed_reached = ship.speed

	var prev_lap_idx := int(floor(prev_total / track.length))
	var new_lap_idx := int(floor(ship.total_distance / track.length))
	if new_lap_idx > prev_lap_idx and not ship.finished and prev_total > 20.0:
		var lap_time := maxf(1.0, race_time - ship.lap_start_time)
		ship.last_lap_time = lap_time
		ship.lap_times.append(lap_time)
		if lap_time < ship.best_lap_time:
			ship.best_lap_time = lap_time
		ship.lap_start_time = race_time
		ship.lap = new_lap_idx + 1
		if events.has("on_lap_complete"):
			events["on_lap_complete"].call(ship, new_lap_idx, lap_time)

	# 8. Track Features
	ship.on_boost_pad = false
	ship.on_energy_strip = false

	if not ship.airborne:
		var hit_pad := false
		for pad in track.boost_pads:
			var d_s := NLTypes.wrapped_delta(float(pad.s), ship.s, track.length)
			if absf(d_s) <= float(pad.length) * 0.5 and absf(ship.lateral - float(pad.lateral)) <= float(pad.half_width) + 1.0:
				hit_pad = true
				ship.on_boost_pad = true
				ship.speed = minf(ceiling * 1.08, ship.speed + 280.0 * dt)
				ship.boost_meter = minf(1.0, ship.boost_meter + 0.60 * dt)
				break
		if hit_pad and not ship.boost_pad_latched:
			ship.boost_pad_latched = true
			ship.boost_pads_hit += 1
			if events.has("on_boost_pad"):
				events["on_boost_pad"].call(ship)
		elif not hit_pad:
			ship.boost_pad_latched = false

		for st in track.energy_strips:
			var d_s := NLTypes.pos_mod(ship.s - float(st.s_start), track.length)
			if d_s <= float(st.length) and absf(ship.lateral - float(st.lateral)) <= float(st.half_width) + 0.8:
				ship.on_energy_strip = true
				ship.energy = minf(1.0, ship.energy + 0.40 * dt)
				ship.boost_meter = minf(1.0, ship.boost_meter + 0.25 * dt)
				break

		var active_gap: Variant = track.contains_gap(ship.s)
		if active_gap != null:
			ship.airborne = true
			ship.airborne_time = 0.0
			ship.height = maxf(ship.height, float(active_gap.ramp_height))
			ship.height_vel = clampf(ship.speed * 0.088, 10.6, 15.0)
			if events.has("on_jump"):
				events["on_jump"].call(ship)

		if ship.held_item == NLTypes.ItemKind.NONE and events.has("on_item_pad"):
			for ip in track.item_pads:
				var d_s := NLTypes.wrapped_delta(float(ip.s), ship.s, track.length)
				if absf(d_s) <= float(ip.length) * 0.55 and absf(ship.lateral - float(ip.lateral)) <= float(ip.half_width) + 1.0:
					events["on_item_pad"].call(ship, ip)
					break

	# Coins
	if ship.is_player and ship.height < 5.5:
		for c in track.coins:
			if bool(c.collected):
				continue
			var d_s := NLTypes.wrapped_delta(float(c.s), ship.s, track.length)
			if absf(d_s) <= 4.2 and absf(ship.lateral - float(c.lateral)) <= 3.6:
				c["collected"] = true
				ship.coins_collected += 1
				if events.has("on_coin"):
					events["on_coin"].call(ship, c)

	# 9. Airborne Vertical Physics & Hover Cushion Suspension
	if ship.airborne:
		ship.airborne_time += dt
		var over_gap: Variant = track.contains_gap(ship.s)
		var air_grav := 46.0 * pow(league_scale, 1.35)
		if over_gap == null:
			air_grav += 18.0
		if brake > 0.0:
			air_grav += 12.0
		ship.height_vel -= air_grav * dt
		ship.height += ship.height_vel * dt

		if over_gap != null:
			if ship.height < -10.0:
				ship.s = track.spline.wrap_s(float(over_gap.s) + float(over_gap.length) + 6.0)
				ship.total_distance += float(over_gap.length) * 0.5
				ship.lateral *= 0.4
				ship.lateral_vel = 0.0
				ship.height = 0.0
				ship.height_vel = 0.0
				ship.landing_dip = -0.25
				ship.airborne = false
				ship.speed = maxf(ship.speed, cruise * 0.6)
				apply_damage(ship, 0.12, "gap", events)
				ship.shield_timer = maxf(ship.shield_timer, 1.5)
		else:
			var deck_lift := track.max_ramp_lift(ship.s)
			if ship.height <= deck_lift:
				var impact_down := absf(ship.height_vel)
				ship.height = deck_lift
				ship.height_vel = 0.0
				ship.landing_dip = -clampf(impact_down * 0.015, 0.08, 0.28)
				ship.airborne = false
				if events.has("on_land"):
					events["on_land"].call(ship)
	else:
		ship.height = track.max_ramp_lift(ship.s)
		if ship.landing_dip != 0.0:
			ship.landing_dip += (0.0 - ship.landing_dip) * NLTypes.damp(12.0, dt)
			if absf(ship.landing_dip) < 0.002:
				ship.landing_dip = 0.0

	# 10. Visual Attitude & Boost Intensity Smoothing
	var target_boost_vis := 1.0 if (boosting or ship.on_boost_pad) else 0.0
	ship.boost_intensity += (target_boost_vis - ship.boost_intensity) * NLTypes.damp(8.0, dt)

	var target_roll := clampf(ship.steer_smoothed * 0.42 + ab_net * 0.28, -0.68, 0.68)
	ship.visual_roll += (target_roll - ship.visual_roll) * NLTypes.damp(10.0, dt)

	var target_yaw := clampf(ship.steer_smoothed * 0.14 + ab_net * 0.20, -0.35, 0.35)
	ship.visual_yaw += (target_yaw - ship.visual_yaw) * NLTypes.damp(9.0, dt)

	var slope_pitch := track.ramp_slope_at(ship.s)
	var target_pitch := 0.0
	if ship.airborne:
		target_pitch = clampf(ship.height_vel * 0.011, -0.14, 0.16)
	elif slope_pitch > 0.005:
		target_pitch = slope_pitch * 0.9
	elif boosting:
		target_pitch = 0.04
	ship.visual_pitch += (target_pitch - ship.visual_pitch) * NLTypes.damp(9.0, dt)

	update_world_transform(ship, track, race_time, dt)


static func apply_damage(ship: ShipState, amount: float, source: String, events: Dictionary = {}) -> bool:
	if ship.shield_timer > 0.0 or ship.wreck_timer > 0.0 or ship.eliminated or ship.finished:
		return false
	ship.energy = maxf(0.0, ship.energy - amount)
	ship.hit_flash_timer = 0.25
	if ship.energy <= 0.0:
		ship.wreck_timer = 1.15
		ship.boost_timer = 0.0
		ship.pulse_timer = 0.0
		if events.has("on_wreck"):
			events["on_wreck"].call(ship, source)
		return true
	return false


static func update_world_transform(ship: ShipState, track: TrackRuntime, race_time: float, dt: float) -> void:
	var bob := 0.0 if ship.airborne else sin(race_time * NLTypes.HOVER_BOB_RATE + ship.hover_phase) * NLTypes.HOVER_BOB_AMP
	var base_h := NLTypes.HOVER_HEIGHT + bob + ship.landing_dip

	var fwd: Vector3
	var up: Vector3
	var right: Vector3
	var curl := track.curl_at(ship.s)
	if curl > 0.002 and not ship.airborne:
		var sf := track.surface_frame_at(ship.s, ship.lateral, base_h)
		ship.world_pos = sf["position"]
		fwd = sf["forward"]
		up = sf["up"]
		right = sf["right"]
	else:
		var f := track.spline.frame_at(ship.s)
		var total_h := base_h + ship.height
		ship.world_pos = f.position + f.right * ship.lateral + f.up * total_h
		fwd = f.forward
		up = f.up
		right = f.right

	var total_yaw := ship.visual_yaw + ship.spinout_angle
	if absf(total_yaw) > 1e-4:
		fwd = NLTypes.rotate_axis_angle(fwd, up, -total_yaw)
		right = NLTypes.safe_normalize(fwd.cross(up), right)
	if absf(ship.visual_pitch) > 1e-4:
		fwd = NLTypes.rotate_axis_angle(fwd, right, ship.visual_pitch)
		up = NLTypes.safe_normalize(right.cross(fwd), up)
	if absf(ship.visual_roll) > 1e-4:
		up = NLTypes.rotate_axis_angle(up, fwd, ship.visual_roll)
		right = NLTypes.safe_normalize(fwd.cross(up), right)

	ship.world_forward = NLTypes.safe_normalize(fwd, Vector3.BACK)
	ship.world_up = NLTypes.safe_normalize(up, Vector3.UP)
	ship.world_right = NLTypes.safe_normalize(right, Vector3.LEFT)

	if dt > 0.0 and ship.speed > 15.0 and ship.wreck_timer <= 0.0:
		var need_point := ship.trail_points.is_empty()
		if not need_point:
			var last_center: Vector3 = ship.trail_points[ship.trail_points.size() - 1]["center"]
			need_point = last_center.distance_to(ship.world_pos) > 3.2
		if need_point:
			var span := 2.0
			var tail := ship.world_pos - ship.world_forward * 2.2
			ship.trail_points.append({
				"center": tail,
				"left": tail - ship.world_right * span,
				"right": tail + ship.world_right * span,
				"boost": ship.boost_intensity,
			})
			if ship.trail_points.size() > 24:
				ship.trail_points.pop_front()
