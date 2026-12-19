class_name AIDriver
extends RefCounted

## Competitive AI pilot profiles & steering/combat controller.
## Ported verbatim from com_crabware_nitelore_galaxy_clone/js/combat.js.

const AI_PILOT_PROFILES := [
	{"name": "VEX",     "skill": 1.005, "aggression": 0.78, "preferred_lane": -0.35},
	{"name": "KAIROS",  "skill": 0.985, "aggression": 0.65, "preferred_lane":  0.30},
	{"name": "NYX",     "skill": 0.965, "aggression": 0.85, "preferred_lane": -0.15},
	{"name": "ORION",   "skill": 0.945, "aggression": 0.55, "preferred_lane":  0.42},
	{"name": "SOLARIS", "skill": 0.925, "aggression": 0.70, "preferred_lane":  0.00},
]


static func compute_input(ship: ShipState, player_ship: ShipState, all_ships: Array[ShipState], track: TrackRuntime, combat: RaceCombat, race_time: float) -> Dictionary:
	var idx := maxi(0, ship.ai_index) % AI_PILOT_PROFILES.size()
	var profile: Dictionary = AI_PILOT_PROFILES[idx]
	var hw := track.half_width - 2.6
	var len := track.length

	# 1. Anticipate curvature ahead
	var k_near := track.spline.lateral_curvature_at(ship.s + 32.0)
	var k_far := track.spline.lateral_curvature_at(ship.s + 78.0)
	var avg_k := k_near * 0.6 + k_far * 0.4
	var target_lat := clampf(avg_k * 360.0 + float(profile["preferred_lane"]) * hw * 0.35, -hw * 0.82, hw * 0.82)

	# 2. Hunt Emerald Energy Strip if hull is low (< 58%)
	if ship.energy < 0.58:
		for st in track.energy_strips:
			var d_s := NLTypes.pos_mod(float(st.s_start) - ship.s, len)
			if d_s < 130.0 or NLTypes.pos_mod(ship.s - float(st.s_start), len) < float(st.length):
				target_lat = float(st.lateral)
				break
	else:
		var best_pad_dist := 115.0
		for pad in track.boost_pads:
			var d_s := NLTypes.pos_mod(float(pad.s) - ship.s, len)
			if d_s > 12.0 and d_s < best_pad_dist:
				best_pad_dist = d_s
				target_lat = float(pad.lateral)
		if ship.held_item == NLTypes.ItemKind.NONE and best_pad_dist > 75.0:
			for ip in track.item_pads:
				var d_s := NLTypes.pos_mod(float(ip.s) - ship.s, len)
				if d_s > 10.0 and d_s < 85.0:
					target_lat = float(ip.lateral)
					break

	# 3. Dodge deployed Mines & Oil Slicks
	for haz in combat.mines:
		var d_s := NLTypes.pos_mod(float(haz["s"]) - ship.s, len)
		var hlat := float(haz["lateral"])
		if d_s > 4.0 and d_s < 65.0 and absf(hlat - target_lat) < 4.2:
			target_lat = maxf(-hw * 0.78, hlat - 6.0) if hlat > 0.0 else minf(hw * 0.78, hlat + 6.0)
	for haz in combat.oils:
		var d_s := NLTypes.pos_mod(float(haz["s"]) - ship.s, len)
		var hlat := float(haz["lateral"])
		if d_s > 4.0 and d_s < 65.0 and absf(hlat - target_lat) < 4.2:
			target_lat = maxf(-hw * 0.78, hlat - 6.0) if hlat > 0.0 else minf(hw * 0.78, hlat + 6.0)

	# 4. Overtaking
	for other in all_ships:
		if other == ship or other.eliminated:
			continue
		var d_s := NLTypes.pos_mod(other.s - ship.s, len)
		if d_s > 3.0 and d_s < 32.0 and absf(other.lateral - ship.lateral) < 3.6:
			var pass_dir := -1.0 if other.lateral > 0.0 else 1.0
			target_lat = clampf(other.lateral + pass_dir * 5.2, -hw * 0.85, hw * 0.85)

	# 5. PD steering & airbrakes
	var lat_err := target_lat - ship.lateral
	var steer := clampf(lat_err * 0.24 - ship.lateral_vel * 0.055, -1.0, 1.0)
	var airbrake_left := steer < -0.72 and absf(k_near) > 0.009
	var airbrake_right := steer > 0.72 and absf(k_near) > 0.009

	# 6. Rubber-banding & League Ace Bonus
	var throttle := float(profile["skill"]) + NLTypes.rival_ace_bonus(ship.league)
	if player_ship != null and not player_ship.eliminated and not ship.finished:
		var dist_gap := ship.total_distance - player_ship.total_distance
		var lo := NLTypes.rubber_band_lo(ship.league)
		var hi := NLTypes.rubber_band_hi(ship.league)
		if dist_gap > 65.0:
			var factor := clampf((dist_gap - 65.0) / 260.0, 0.0, 1.0)
			throttle = lerpf(throttle, lo, factor)
		elif dist_gap < -55.0:
			var factor := clampf((-dist_gap - 55.0) / 240.0, 0.0, 1.0)
			throttle = lerpf(throttle, hi, factor)
	throttle = clampf(throttle + sin(race_time * 0.65 + float(ship.ai_index) * 1.9) * 0.025, 0.84, 1.08)

	# 7. Tactical Boost
	var ahead_ok := (ship.total_distance - player_ship.total_distance < 120.0) if player_ship != null else true
	var boost := (
		ship.boost_meter > 0.62
		and absf(k_near) < 0.007
		and absf(k_far) < 0.009
		and race_time > 2.5
		and ahead_ok
	)

	# 8. Tactical Weapon Usage
	var use_item := false
	var agg := float(profile["aggression"])
	if ship.held_item != NLTypes.ItemKind.NONE and race_time > 4.0:
		if ship.held_item == NLTypes.ItemKind.SHIELD and (ship.energy < 0.65 or randf() < 0.01):
			use_item = true
		elif ship.held_item == NLTypes.ItemKind.MISSILE or ship.held_item == NLTypes.ItemKind.PULSE_CANNON:
			for other in all_ships:
				if other == ship or other.eliminated:
					continue
				var d_s := NLTypes.pos_mod(other.s - ship.s, len)
				if d_s > 14.0 and d_s < 165.0 and absf(other.lateral - ship.lateral) < 6.0:
					use_item = randf() < 0.04 * agg
					break
		elif ship.held_item == NLTypes.ItemKind.MINE or ship.held_item == NLTypes.ItemKind.OIL_SLICK:
			for other in all_ships:
				if other == ship or other.eliminated:
					continue
				var d_s := NLTypes.pos_mod(ship.s - other.s, len)
				if d_s > 10.0 and d_s < 65.0 and absf(other.lateral - ship.lateral) < 5.5:
					use_item = randf() < 0.05 * agg
					break

	return {
		"throttle": minf(1.0, throttle),
		"brake": false,
		"steer": steer,
		"airbrake_left": airbrake_left,
		"airbrake_right": airbrake_right,
		"boost": boost,
		"use_item": use_item,
	}
