class_name RaceCombat
extends RefCounted

## Weapon projectiles, hazards, ship contact, drafting, and particle system.
## Ported verbatim from com_crabware_nitelore_galaxy_clone/js/combat.js.

const MISSILE_MIN_SPEED := 175.0
const MISSILE_SPEED_MULT := 1.35
const MISSILE_HOMING_DAMP := 4.0
const MISSILE_MAX_AGE := 4.5
const MISSILE_HIT_S := 3.5
const MISSILE_HIT_LAT := 2.4
const MISSILE_DMG := 0.25
const MISSILE_SPIN := 1.2

const PULSE_DURATION := 4.25
const PULSE_RATE := 8.0
const PULSE_MIN_SPEED := 300.0
const PULSE_ADD_SPEED := 210.0
const PULSE_LIFE := 1.35
const PULSE_HIT_RAD := 2.4
const PULSE_DMG := 0.025

const MINE_BACK_OFFSET := 7.0
const MINE_LIFE := 60.0
const MINE_HIT_S := 3.0
const MINE_HIT_LAT := 2.6
const MINE_DMG := 0.20
const MINE_SPIN := 1.05

const SHIELD_DURATION := 6.0

const OIL_BACK_OFFSET := 6.5
const OIL_LIFE := 45.0
const OIL_HIT_S := 3.4
const OIL_HIT_LAT := 2.4
const OIL_SPIN := 1.15
const OIL_SPEED_MULT := 0.80

const CONTACT_S := 5.0
const CONTACT_LAT := 2.8
const CONTACT_SHOVE := 5.5
const CONTACT_SCRUB_A := 0.988
const CONTACT_SCRUB_B := 0.996
const CONTACT_DMG := 0.02
const CONTACT_COOLDOWN := 0.6


class ParticleSystem extends RefCounted:
	var particles: Array[Dictionary] = []

	func clear() -> void:
		particles.clear()

	func spawn_burst(pos: Vector3, color: Vector3, count: int = 18, speed: float = 22.0, life: float = 0.55, size: float = 0.65) -> void:
		for i in count:
			if particles.size() > 360:
				particles.pop_front()
			var th := randf() * TAU
			var ph := (randf() - 0.3) * PI
			var sp := speed * (0.35 + randf() * 0.85)
			particles.append({
				"pos": pos,
				"vel": Vector3(cos(th) * cos(ph) * sp, sin(ph) * sp + 4.0, sin(th) * cos(ph) * sp),
				"color": color,
				"life": life,
				"max_life": life * (0.7 + randf() * 0.5),
				"size": size * (0.65 + randf() * 0.7),
			})

	func update(dt: float) -> void:
		for i in range(particles.size() - 1, -1, -1):
			var p := particles[i]
			var life := float(p["life"]) - dt
			if life <= 0.0:
				particles.remove_at(i)
				continue
			p["life"] = life
			var vel: Vector3 = p["vel"]
			p["pos"] = p["pos"] + vel * dt
			vel.y -= 18.0 * dt
			var damp_xz := exp(-1.5 * dt)
			vel.x *= damp_xz
			vel.z *= damp_xz
			p["vel"] = vel


var missiles: Array[Dictionary] = []
var bolts: Array[Dictionary] = []
var mines: Array[Dictionary] = []
var oils: Array[Dictionary] = []
var particles: ParticleSystem = ParticleSystem.new()
var next_id: int = 1


func reset() -> void:
	missiles.clear()
	bolts.clear()
	mines.clear()
	oils.clear()
	particles.clear()


func roll_item(rank: int, total_ships: int = 6) -> int:
	var r := randf()
	if rank <= 1:
		if r < 0.34:
			return NLTypes.ItemKind.SHIELD
		if r < 0.67:
			return NLTypes.ItemKind.MINE
		return NLTypes.ItemKind.OIL_SLICK
	if rank >= total_ships - 1:
		if r < 0.45:
			return NLTypes.ItemKind.MISSILE
		if r < 0.80:
			return NLTypes.ItemKind.PULSE_CANNON
		return NLTypes.ItemKind.SHIELD
	if r < 0.28:
		return NLTypes.ItemKind.MISSILE
	if r < 0.52:
		return NLTypes.ItemKind.PULSE_CANNON
	if r < 0.70:
		return NLTypes.ItemKind.SHIELD
	if r < 0.86:
		return NLTypes.ItemKind.MINE
	return NLTypes.ItemKind.OIL_SLICK


func use_item(ship: ShipState, ships: Array[ShipState], track: TrackRuntime, events: Dictionary = {}) -> bool:
	if ship.held_item == NLTypes.ItemKind.NONE or ship.wreck_timer > 0.0 or ship.eliminated:
		return false
	var kind := ship.held_item
	ship.held_item = NLTypes.ItemKind.NONE

	if kind == NLTypes.ItemKind.SHIELD:
		ship.shield_timer = SHIELD_DURATION
		particles.spawn_burst(ship.world_pos, Vector3(0.22, 1.0, 0.56), 16, 16.0, 0.45, 0.7)
		if events.has("on_weapon_fire"):
			events["on_weapon_fire"].call(ship, kind, null)
		return true

	if kind == NLTypes.ItemKind.PULSE_CANNON:
		ship.pulse_timer = PULSE_DURATION
		ship.pulse_fire_cooldown = 0.0
		if events.has("on_weapon_fire"):
			events["on_weapon_fire"].call(ship, kind, null)
		return true

	if kind == NLTypes.ItemKind.MISSILE:
		var best_target: ShipState = null
		var best_dist := 340.0
		for other in ships:
			if other == ship or other.eliminated or other.wreck_timer > 0.0:
				continue
			var d_s := NLTypes.pos_mod(other.s - ship.s, track.length)
			if d_s > 4.0 and d_s < best_dist:
				best_dist = d_s
				best_target = other
		var m_speed := maxf(MISSILE_MIN_SPEED, ship.speed * MISSILE_SPEED_MULT)
		missiles.append({
			"id": next_id,
			"owner": ship,
			"target": best_target,
			"s": track.spline.wrap_s(ship.s + 4.5),
			"lateral": ship.lateral,
			"speed": m_speed,
			"age": 0.0,
			"world_pos": ship.world_pos,
		})
		next_id += 1
		particles.spawn_burst(ship.world_pos, Vector3(1.0, 0.35, 0.20), 10, 14.0, 0.35, 0.55)
		if events.has("on_weapon_fire"):
			events["on_weapon_fire"].call(ship, kind, best_target)
		return true

	if kind == NLTypes.ItemKind.MINE:
		var drop_s := track.spline.wrap_s(ship.s - MINE_BACK_OFFSET)
		mines.append({
			"id": next_id,
			"owner": ship,
			"s": drop_s,
			"lateral": ship.lateral,
			"age": 0.0,
			"arm_timer": 0.35,
			"world_pos": track.spline.road_position(drop_s, ship.lateral, 0.9),
		})
		next_id += 1
		if events.has("on_weapon_fire"):
			events["on_weapon_fire"].call(ship, kind, null)
		return true

	if kind == NLTypes.ItemKind.OIL_SLICK:
		var drop_s := track.spline.wrap_s(ship.s - OIL_BACK_OFFSET)
		oils.append({
			"id": next_id,
			"owner": ship,
			"s": drop_s,
			"lateral": ship.lateral,
			"age": 0.0,
			"arm_timer": 0.35,
			"world_pos": track.spline.road_position(drop_s, ship.lateral, 0.12),
		})
		next_id += 1
		if events.has("on_weapon_fire"):
			events["on_weapon_fire"].call(ship, kind, null)
		return true

	return false


func step(ships: Array[ShipState], track: TrackRuntime, dt: float, events: Dictionary = {}) -> void:
	var len := track.length

	# 1. Active Pulse Cannon bursts (8 rps)
	for ship in ships:
		if ship.pulse_timer > 0.0 and ship.wreck_timer <= 0.0 and not ship.eliminated:
			ship.pulse_timer = maxf(0.0, ship.pulse_timer - dt)
			ship.pulse_fire_cooldown -= dt
			if ship.pulse_fire_cooldown <= 0.0:
				ship.pulse_fire_cooldown = 1.0 / PULSE_RATE
				var b_speed := maxf(PULSE_MIN_SPEED, ship.speed + PULSE_ADD_SPEED)
				var side := -0.9 if (int(floor(ship.pulse_timer * 16.0)) % 2 == 0) else 0.9
				var spawn_s := track.spline.wrap_s(ship.s + 3.8)
				var lat := ship.lateral + side
				bolts.append({
					"owner": ship,
					"s": spawn_s,
					"lateral": lat,
					"speed": b_speed,
					"age": 0.0,
					"world_pos": track.spline.road_position(spawn_s, lat, 1.15),
				})
				if events.has("on_pulse_shot") and ship.is_player:
					events["on_pulse_shot"].call(ship)

	# 2. Homing Missiles
	for i in range(missiles.size() - 1, -1, -1):
		var m := missiles[i]
		m["age"] = float(m["age"]) + dt
		if float(m["age"]) >= MISSILE_MAX_AGE:
			particles.spawn_burst(m["world_pos"], Vector3(1.0, 0.5, 0.15), 10, 14.0, 0.35, 0.5)
			missiles.remove_at(i)
			continue
		var ms := track.spline.wrap_s(float(m["s"]) + float(m["speed"]) * dt)
		m["s"] = ms
		var target: ShipState = m["target"]
		var lat := float(m["lateral"])
		if target != null and not target.eliminated and target.wreck_timer <= 0.0:
			lat += (target.lateral - lat) * NLTypes.damp(MISSILE_HOMING_DAMP, dt)
			m["lateral"] = lat
		m["world_pos"] = track.spline.road_position(ms, lat, 1.25)

		var hit := false
		for s in ships:
			if s == m["owner"] or s.eliminated or s.wreck_timer > 0.0:
				continue
			var d_s := absf(NLTypes.wrapped_delta(ms, s.s, len))
			if d_s <= MISSILE_HIT_S and absf(lat - s.lateral) <= MISSILE_HIT_LAT:
				hit = true
				if s.shield_timer > 0.0:
					particles.spawn_burst(s.world_pos, Vector3(0.25, 1.0, 0.6), 20, 22.0, 0.45, 0.7)
					if events.has("on_hit_blocked"):
						events["on_hit_blocked"].call(s, m["owner"], NLTypes.ItemKind.MISSILE)
				else:
					var dmg := MISSILE_DMG / float(s.spec["style"]["hull_armor"])
					ShipPhysics.apply_damage(s, dmg, "missile", events)
					s.spinout_timer = maxf(s.spinout_timer, MISSILE_SPIN)
					s.speed *= 0.78
					particles.spawn_burst(s.world_pos, Vector3(1.0, 0.25, 0.15), 28, 28.0, 0.6, 0.85)
					if events.has("on_weapon_hit"):
						events["on_weapon_hit"].call(s, m["owner"], NLTypes.ItemKind.MISSILE)
				break
		if hit:
			missiles.remove_at(i)

	# 3. Pulse Cannon Bolts
	for i in range(bolts.size() - 1, -1, -1):
		var b := bolts[i]
		b["age"] = float(b["age"]) + dt
		if float(b["age"]) >= PULSE_LIFE:
			bolts.remove_at(i)
			continue
		var bs := track.spline.wrap_s(float(b["s"]) + float(b["speed"]) * dt)
		b["s"] = bs
		var blat := float(b["lateral"])
		b["world_pos"] = track.spline.road_position(bs, blat, 1.15)

		var hit := false
		for s in ships:
			if s == b["owner"] or s.eliminated or s.wreck_timer > 0.0:
				continue
			var d_s := absf(NLTypes.wrapped_delta(bs, s.s, len))
			if d_s <= 4.2 and absf(blat - s.lateral) <= PULSE_HIT_RAD:
				hit = true
				if s.shield_timer <= 0.0:
					ShipPhysics.apply_damage(s, PULSE_DMG / float(s.spec["style"]["hull_armor"]), "pulse", events)
					s.speed *= 0.965
					particles.spawn_burst(s.world_pos, Vector3(0.22, 0.85, 1.0), 8, 16.0, 0.3, 0.45)
					if events.has("on_weapon_hit"):
						events["on_weapon_hit"].call(s, b["owner"], NLTypes.ItemKind.PULSE_CANNON)
				else:
					particles.spawn_burst(s.world_pos, Vector3(0.25, 1.0, 0.6), 6, 12.0, 0.25, 0.4)
				break
		if hit:
			bolts.remove_at(i)

	# 4. Plasma Mines
	for i in range(mines.size() - 1, -1, -1):
		var mine := mines[i]
		mine["age"] = float(mine["age"]) + dt
		if float(mine["arm_timer"]) > 0.0:
			mine["arm_timer"] = float(mine["arm_timer"]) - dt
		if float(mine["age"]) >= MINE_LIFE:
			mines.remove_at(i)
			continue
		var triggered := false
		for s in ships:
			if s.eliminated or s.wreck_timer > 0.0 or s.airborne:
				continue
			if s == mine["owner"] and float(mine["arm_timer"]) > 0.0:
				continue
			var d_s := absf(NLTypes.wrapped_delta(float(mine["s"]), s.s, len))
			if d_s <= MINE_HIT_S and absf(float(mine["lateral"]) - s.lateral) <= MINE_HIT_LAT:
				triggered = true
				if s.shield_timer > 0.0:
					particles.spawn_burst(mine["world_pos"], Vector3(0.25, 1.0, 0.6), 18, 22.0, 0.45, 0.7)
					if events.has("on_hit_blocked"):
						events["on_hit_blocked"].call(s, mine["owner"], NLTypes.ItemKind.MINE)
				else:
					ShipPhysics.apply_damage(s, MINE_DMG / float(s.spec["style"]["hull_armor"]), "mine", events)
					s.spinout_timer = maxf(s.spinout_timer, MINE_SPIN)
					s.speed *= 0.76
					particles.spawn_burst(mine["world_pos"], Vector3(1.0, 0.62, 0.12), 26, 26.0, 0.55, 0.85)
					if events.has("on_weapon_hit"):
						events["on_weapon_hit"].call(s, mine["owner"], NLTypes.ItemKind.MINE)
				break
		if triggered:
			mines.remove_at(i)

	# 5. Oil Slicks
	for i in range(oils.size() - 1, -1, -1):
		var oil := oils[i]
		oil["age"] = float(oil["age"]) + dt
		if float(oil["arm_timer"]) > 0.0:
			oil["arm_timer"] = float(oil["arm_timer"]) - dt
		if float(oil["age"]) >= OIL_LIFE:
			oils.remove_at(i)
			continue
		for s in ships:
			if s.eliminated or s.wreck_timer > 0.0 or s.airborne:
				continue
			if s == oil["owner"] and float(oil["arm_timer"]) > 0.0:
				continue
			var d_s := absf(NLTypes.wrapped_delta(float(oil["s"]), s.s, len))
			if d_s <= OIL_HIT_S and absf(float(oil["lateral"]) - s.lateral) <= OIL_HIT_LAT:
				if s.shield_timer <= 0.0 and s.spinout_timer <= 0.1:
					s.spinout_timer = OIL_SPIN
					s.speed *= OIL_SPEED_MULT
					particles.spawn_burst(s.world_pos, Vector3(0.78, 0.42, 1.0), 14, 16.0, 0.45, 0.6)
					if events.has("on_weapon_hit"):
						events["on_weapon_hit"].call(s, oil["owner"], NLTypes.ItemKind.OIL_SLICK)
				oils.remove_at(i)
				break

	# 6. Ship-to-Ship Contact Shove + Slipstream Drafting
	for s in ships:
		s.draft_level = 0.0

	for i in ships.size():
		var a := ships[i]
		if a.eliminated or a.wreck_timer > 0.0:
			continue
		for j in range(i + 1, ships.size()):
			var b := ships[j]
			if b.eliminated or b.wreck_timer > 0.0:
				continue
			var d_s := NLTypes.wrapped_delta(a.s, b.s, len)
			var abs_s := absf(d_s)
			var d_lat := b.lateral - a.lateral
			var abs_lat := absf(d_lat)

			if abs_lat < 3.4 and abs_s >= 6.0 and abs_s <= 55.0:
				var strength := 1.0 - (abs_s - 6.0) / 49.0
				if d_s > 0.0 and not a.airborne:
					a.draft_level = maxf(a.draft_level, strength)
				if d_s < 0.0 and not b.airborne:
					b.draft_level = maxf(b.draft_level, strength)

			if abs_s < CONTACT_S and abs_lat < CONTACT_LAT and absf(a.height - b.height) < 2.2:
				var push_sign := 1.0 if d_lat >= 0.0 else -1.0
				var overlap := CONTACT_LAT - abs_lat
				a.lateral -= push_sign * overlap * 0.5
				b.lateral += push_sign * overlap * 0.5
				a.lateral_vel -= push_sign * CONTACT_SHOVE
				b.lateral_vel += push_sign * CONTACT_SHOVE
				a.speed *= CONTACT_SCRUB_A
				b.speed *= CONTACT_SCRUB_B

				if a.contact_cooldown <= 0.0 or b.contact_cooldown <= 0.0:
					a.contact_cooldown = CONTACT_COOLDOWN
					b.contact_cooldown = CONTACT_COOLDOWN
					ShipPhysics.apply_damage(a, CONTACT_DMG / float(a.spec["style"]["hull_armor"]), "contact", events)
					ShipPhysics.apply_damage(b, CONTACT_DMG / float(b.spec["style"]["hull_armor"]), "contact", events)
					var mid := a.world_pos.lerp(b.world_pos, 0.5)
					particles.spawn_burst(mid, Vector3(1.0, 0.9, 0.35), 12, 18.0, 0.35, 0.5)
					if events.has("on_ship_contact"):
						events["on_ship_contact"].call(a, b)

	particles.update(dt)
