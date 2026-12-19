class_name NiteloreGame
extends Node

## Master game controller, 120 Hz fixed-step simulation, Grand Prix Cup / Quick Race /
## Time Attack / Elimination modes, persistence, and keyboard/touch input polling.
## Exact 1-to-1 port of com_crabware_nitelore_galaxy_clone/js/game.js.

const SAVE_PATH := "user://nitelore_galaxy_save_v1.json"
const GP_POINTS := NLTypes.GP_POINTS
const GP_PAYOUTS := NLTypes.GP_PAYOUTS

@onready var renderer: RaceRenderer = $RaceRenderer
@onready var audio: NiteloreAudio = $NiteloreAudio
@onready var ui: NiteloreUI = $NiteloreUI

var combat := RaceCombat.new()
var save: Dictionary = {}
var state: int = NLTypes.GameState.ATTRACT

# Active session config
var mode: int = NLTypes.RaceMode.QUICK_RACE
var league: int = NLTypes.League.F6000
var mirrored: bool = false
var active_cup: Dictionary = {}
var cup_race_index: int = 0
var cup_scores: Array[Dictionary] = []
var garage_preview_ship_id: String = "vector"

# Active race entities
var track: TrackRuntime = null
var ships: Array[ShipState] = []
var player_ship: ShipState = null
var race_time: float = 0.0
var countdown_timer: float = 0.0
var last_countdown_digit: int = 4
var total_laps: int = 3
var elim_lap_count: int = 0
var last_race_summary: Dictionary = {}

# Time Attack Ghost (10 Hz recording/playback)
var ghost_recording: Array = []
var ghost_record_accum: float = 0.0
var ghost_playback: Array = []
var ghost_cursor: Variant = null

# Simulation loop timing
var sim_accum: float = 0.0
var wall_time: float = 0.0

# Live input state
var touch_input: Dictionary = {
	"left": false,
	"right": false,
	"boost": false,
	"fire": false,
	"airbrake_left": false,
	"airbrake_right": false,
	"brake": false,
}
var fire_latch: bool = false
var boost_latch: bool = false


func _ready() -> void:
	save = load_save()
	league = int(save["league"])
	mirrored = bool(save["mirrored"])
	garage_preview_ship_id = String(save["selected_ship"])

	if renderer != null:
		renderer.camera_mode = int(save["camera_mode"])
	if audio != null:
		audio.set_music_enabled(bool(save["music_enabled"]))
		audio.set_sfx_enabled(bool(save["sfx_enabled"]))
	if ui != null:
		ui.bind_game(self)

	start_attract_demo("neon_vale")


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.001, 0.05)
	tick(dt)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo:
			if kev.keycode == KEY_C and (state == NLTypes.GameState.RACING or state == NLTypes.GameState.COUNTDOWN):
				cycle_camera()
				get_viewport().set_input_as_handled()
			elif (kev.keycode == KEY_ESCAPE or kev.keycode == KEY_P) and (state == NLTypes.GameState.RACING or state == NLTypes.GameState.PAUSED):
				toggle_pause()
				get_viewport().set_input_as_handled()


# =========================================================================
# Persistent Save Management
# =========================================================================
func _default_save() -> Dictionary:
	return {
		"credits": 300,
		"unlocked_ships": ["vector"],
		"selected_ship": "vector",
		"selected_livery": "cyber_cyan",
		"league": NLTypes.League.F6000,
		"mirrored": false,
		"auto_accel": true,
		"camera_mode": NLTypes.CameraViewMode.CHASE,
		"music_enabled": true,
		"sfx_enabled": true,
		"best_times": {},
		"best_ghosts": {},
		"medals": {},
		"cup_trophies": {},
	}


func load_save() -> Dictionary:
	var defaults := _default_save()
	if not FileAccess.file_exists(SAVE_PATH):
		return defaults
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return defaults
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return defaults
	var d := parsed as Dictionary
	for k in defaults.keys():
		if not d.has(k):
			d[k] = defaults[k]
	# Ensure vector is unlocked & selected ship/livery exist
	var unlocked: Array = d.get("unlocked_ships", ["vector"])
	if not unlocked.has("vector"):
		unlocked.append("vector")
	d["unlocked_ships"] = unlocked
	if not (d["best_times"] is Dictionary):
		d["best_times"] = {}
	if not (d["best_ghosts"] is Dictionary):
		d["best_ghosts"] = {}
	if not (d["medals"] is Dictionary):
		d["medals"] = {}
	if not (d["cup_trophies"] is Dictionary):
		d["cup_trophies"] = {}
	return d


func persist_save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(save))
	f.close()


func record_key(track_id: String, p_league: int, p_mirrored: bool) -> String:
	return "%s_%d_%s" % [track_id, p_league, "M" if p_mirrored else "N"]


# =========================================================================
# Lifecycle & Attract Demo Setup
# =========================================================================
func _track_index(track_id: String) -> int:
	for i in TrackLibrary.TRACK_DEFS.size():
		if String(TrackLibrary.TRACK_DEFS[i]["id"]) == track_id:
			return i
	return 0


func start_attract_demo(track_id: String = "neon_vale") -> void:
	state = NLTypes.GameState.ATTRACT
	mode = NLTypes.RaceMode.QUICK_RACE
	active_cup = {}
	track = TrackLibrary.build_track(track_id, false)
	total_laps = 99
	_spawn_grid(true)
	race_time = 0.0
	combat.reset()
	if renderer != null:
		renderer.load_track(track)
		renderer.reset_camera(ships[0] if not ships.is_empty() else null)
	if audio != null:
		audio.set_music_intensity(0.38, _track_index(track_id))
		audio.update_engine(null, false)
	if ui != null:
		ui.on_state_change(state)


func enter_garage() -> void:
	state = NLTypes.GameState.GARAGE
	garage_preview_ship_id = String(save["selected_ship"])
	if audio != null:
		audio.set_music_intensity(0.30, 1)
		audio.update_engine(null, false)
	if ui != null:
		ui.on_state_change(state)


# =========================================================================
# Race Launchers (Quick Race, Grand Prix Cup, Time Attack, Elimination)
# =========================================================================
func start_quick_race(track_id: String, p_mode: int = NLTypes.RaceMode.QUICK_RACE) -> void:
	mode = p_mode
	active_cup = {}
	_launch_track(track_id)


func start_cup(cup_id: String) -> void:
	mode = NLTypes.RaceMode.GRAND_PRIX
	active_cup = TrackLibrary.get_cup(cup_id)
	cup_race_index = 0

	var player_spec := ShipCatalog.get_ship_spec(String(save["selected_ship"]))
	cup_scores = [
		{
			"id": "player",
			"name": "YOU",
			"ship_name": String(player_spec["name"]),
			"is_player": true,
			"points": 0,
			"last_points": 0,
			"last_rank": 1,
		}
	]

	var all_specs := ShipCatalog.get_all_specs()
	var ai_specs: Array[Dictionary] = []
	for s in all_specs:
		if String(s["id"]) != String(player_spec["id"]):
			ai_specs.append(s)
	for i in 5:
		var ai_prof: Dictionary = AIDriver.AI_PILOT_PROFILES[i]
		cup_scores.append({
			"id": "ai_%d" % i,
			"name": String(ai_prof["name"]),
			"ship_name": String(ai_specs[i % ai_specs.size()]["name"]),
			"is_player": false,
			"points": 0,
			"last_points": 0,
			"last_rank": i + 2,
		})

	var track_ids: Array = active_cup["track_ids"]
	_launch_track(String(track_ids[0]))


func advance_cup_race() -> void:
	if active_cup.is_empty():
		return
	cup_race_index += 1
	var track_ids: Array = active_cup["track_ids"]
	if cup_race_index < track_ids.size():
		_launch_track(String(track_ids[cup_race_index]))
	else:
		start_attract_demo(String(track_ids[0]))


func restart_race() -> void:
	if track == null:
		return
	_launch_track(String(track.def["id"]))


func _launch_track(track_id: String) -> void:
	track = TrackLibrary.build_track(track_id, mirrored)
	var is_time_attack := mode == NLTypes.RaceMode.TIME_ATTACK
	var is_elim := mode == NLTypes.RaceMode.ELIMINATION

	total_laps = 5 if is_elim else track.laps
	elim_lap_count = 0
	race_time = 0.0
	sim_accum = 0.0
	countdown_timer = 3.2
	last_countdown_digit = 4
	last_race_summary = {}
	fire_latch = false
	boost_latch = false
	combat.reset()

	ghost_recording = []
	ghost_record_accum = 0.0
	var r_key := record_key(String(track.def["id"]), league, mirrored)
	var best_ghosts: Dictionary = save["best_ghosts"]
	if is_time_attack and best_ghosts.has(r_key) and best_ghosts[r_key] is Array:
		ghost_playback = (best_ghosts[r_key] as Array).duplicate()
	else:
		ghost_playback = []
	ghost_cursor = null

	_spawn_grid(false)
	state = NLTypes.GameState.COUNTDOWN

	if renderer != null:
		renderer.load_track(track)
		renderer.reset_camera(player_ship)
	if audio != null:
		audio.set_music_intensity(0.95, _track_index(track_id))
	if ui != null:
		ui.on_state_change(state)
		var track_name := String(track.def["name"])
		var league_name := String(NLTypes.LEAGUE_NAMES[league])
		ui.show_toast("%s • %s%s" % [track_name, league_name, " MIRROR" if mirrored else ""], "info")


func _spawn_grid(is_attract: bool) -> void:
	ships.clear()
	player_ship = null
	var player_spec := ShipCatalog.get_ship_spec(String(save["selected_ship"]))
	var player_livery := ShipCatalog.get_livery(String(save["selected_livery"]))
	var is_time_attack := (not is_attract) and mode == NLTypes.RaceMode.TIME_ATTACK

	var count := 1 if is_time_attack else 6
	var all_specs := ShipCatalog.get_all_specs()
	var ai_pool: Array[Dictionary] = []
	for s in all_specs:
		if String(s["id"]) != String(player_spec["id"]):
			ai_pool.append(s)

	var livery_pool: Array[Dictionary] = []
	for l in ShipCatalog.SHIP_LIVERIES:
		if String(l["id"]) != String(player_livery["id"]):
			livery_pool.append(l)

	var slots: Array[Dictionary] = []
	for i in count:
		var row := floori(float(i) / 2.0)
		var col := -1.0 if (i % 2 == 0) else 1.0
		slots.append({
			"s": track.length * 0.08 + float(i) * 16.0 if is_attract else track.length - 18.0 - float(row) * 12.0,
			"total_dist": track.length * 0.08 + float(i) * 16.0 if is_attract else -18.0 - float(row) * 12.0,
			"lat": 0.0 if is_time_attack else col * minf(4.8, track.half_width * 0.36),
		})

	if is_time_attack:
		var p := ShipState.new({
			"id": "player",
			"name": "YOU",
			"is_player": true,
			"spec": player_spec,
			"livery": player_livery,
			"league": league,
			"start_s": 0.0,
			"start_lat": 0.0,
		})
		p.total_distance = 0.0
		ships.append(p)
		player_ship = p
	else:
		var player_slot_idx := 3 # Grid P4
		var ai_idx := 0
		for i in count:
			var sl := slots[i]
			var is_player := (not is_attract) and i == player_slot_idx
			var spec := player_spec if is_player else ai_pool[ai_idx % ai_pool.size()]
			var liv := player_livery if is_player else livery_pool[ai_idx % livery_pool.size()]
			var prof: Dictionary = AIDriver.AI_PILOT_PROFILES[ai_idx % AIDriver.AI_PILOT_PROFILES.size()]
			var ship := ShipState.new({
				"id": "player" if is_player else "ai_%d" % ai_idx,
				"name": "YOU" if is_player else String(prof["name"]),
				"is_player": is_player,
				"spec": spec,
				"livery": liv,
				"league": league,
				"ai_index": -1 if is_player else ai_idx,
				"start_s": float(sl["s"]),
				"start_lat": float(sl["lat"]),
			})
			ship.total_distance = float(sl["total_dist"])
			if is_attract:
				ship.speed = ship.cruise_speed() * 0.92
			ShipPhysics.update_world_transform(ship, track, 0.0, 0.0)
			ships.append(ship)
			if is_player:
				player_ship = ship
			else:
				ai_idx += 1
		if is_attract and not ships.is_empty():
			player_ship = ships[0]

	for s in ships:
		ShipPhysics.update_world_transform(s, track, 0.0, 0.0)
	_update_ranks()


# =========================================================================
# Main Frame Tick (120 Hz Fixed-Step Accumulator + Render + HUD)
# =========================================================================
func tick(dt: float) -> void:
	wall_time += dt

	if state == NLTypes.GameState.GARAGE:
		if renderer != null:
			var spec := ShipCatalog.get_ship_spec(garage_preview_ship_id if garage_preview_ship_id != "" else String(save["selected_ship"]))
			var liv := ShipCatalog.get_livery(String(save["selected_livery"]))
			renderer.render_garage(spec, liv, TrackLibrary.get_zone_theme("Neon"), wall_time)
		return

	if state == NLTypes.GameState.COUNTDOWN:
		countdown_timer -= dt
		var digit := ceili(countdown_timer)
		if digit < last_countdown_digit and digit >= 1 and digit <= 3:
			last_countdown_digit = digit
			if audio != null:
				audio.play_countdown(false)
			if ui != null:
				ui.show_countdown(str(digit))
		if countdown_timer <= 0.0:
			state = NLTypes.GameState.RACING
			if audio != null:
				audio.play_countdown(true)
			if ui != null:
				ui.show_countdown("GO!")
				ui.on_state_change(state)
		for s in ships:
			ShipPhysics.update_world_transform(s, track, wall_time, 0.0)
		if audio != null:
			audio.update_engine(player_ship, true)
	elif state == NLTypes.GameState.RACING or state == NLTypes.GameState.ATTRACT or state == NLTypes.GameState.FINISHED:
		sim_accum = minf(0.08, sim_accum + dt)
		var step := NLTypes.STEP_SIZE
		while sim_accum >= step:
			step_simulation(step)
			sim_accum -= step
		if audio != null:
			audio.update_engine(player_ship, state == NLTypes.GameState.RACING)
	elif state == NLTypes.GameState.PAUSED:
		if audio != null:
			audio.update_engine(null, false)

	if renderer != null and track != null:
		var focus := ships[0] if (state == NLTypes.GameState.ATTRACT and not ships.is_empty()) else player_ship
		renderer.render_race(
			track,
			ships,
			combat,
			focus,
			ghost_cursor,
			wall_time,
			dt,
			state == NLTypes.GameState.ATTRACT
		)

	if ui != null and (state == NLTypes.GameState.RACING or state == NLTypes.GameState.COUNTDOWN or state == NLTypes.GameState.FINISHED):
		ui.update_hud(self)


# =========================================================================
# Single 120 Hz Deterministic Physics + Combat + AI Step
# =========================================================================
func step_simulation(dt: float) -> void:
	race_time += dt
	var is_attract := state == NLTypes.GameState.ATTRACT

	var events := {
		"on_boost_start": func(ship: ShipState, is_overdrive: bool) -> void:
			if ship.is_player and not is_attract:
				if audio != null:
					audio.play_boost()
				if renderer != null:
					renderer.trigger_shake(0.45, 0.22)
				if is_overdrive and ui != null:
					ui.show_toast("HULL OVERDRIVE BOOST!", "warn"),
		"on_boost_pad": func(ship: ShipState) -> void:
			if ship.is_player and not is_attract:
				if audio != null:
					audio.play_boost_pad()
				if renderer != null:
					renderer.trigger_shake(0.32, 0.16),
		"on_jump": func(ship: ShipState) -> void:
			if ship.is_player and not is_attract and audio != null:
				audio.play_jump(),
		"on_land": func(ship: ShipState) -> void:
			if ship.is_player and not is_attract:
				if audio != null:
					audio.play_land()
				if renderer != null:
					renderer.trigger_shake(0.4, 0.18),
		"on_wall_hit": func(ship: ShipState, _sign_val: float, vel: float) -> void:
			combat.particles.spawn_burst(ship.world_pos, Vector3(1.0, 0.72, 0.22), 8, 16.0, 0.28, 0.45)
			if ship.is_player and not is_attract and vel > 4.0:
				if audio != null:
					audio.play_wall_hit()
				if renderer != null:
					renderer.trigger_shake(0.45, 0.16),
		"on_item_pad": func(ship: ShipState, _ip: Dictionary) -> void:
			if mode == NLTypes.RaceMode.TIME_ATTACK:
				return
			ship.held_item = combat.roll_item(ship.rank, ships.size())
			if ship.is_player and not is_attract:
				if audio != null:
					audio.play_item_pickup()
				var meta: Dictionary = NLTypes.ITEM_META[ship.held_item]
				if ui != null:
					ui.show_toast("PICKUP: %s" % String(meta["name"]), "item"),
		"on_coin": func(ship: ShipState, _c: Dictionary) -> void:
			if ship.is_player and not is_attract and audio != null:
				audio.play_coin(),
		"on_wreck": func(ship: ShipState, _source: String) -> void:
			combat.particles.spawn_burst(ship.world_pos, Vector3(1.0, 0.35, 0.10), 36, 32.0, 0.75, 1.0)
			if ship.is_player and not is_attract:
				if audio != null:
					audio.play_explosion()
				if renderer != null:
					renderer.trigger_shake(1.2, 0.45)
				if ui != null:
					ui.show_toast("HULL BREACH! EMERGENCY RESPAWN...", "danger"),
		"on_respawn": func(ship: ShipState) -> void:
			if ship.is_player and not is_attract and ui != null:
				ui.show_toast("SHIELD ONLINE — BACK IN RACE", "info"),
		"on_lap_complete": func(ship: ShipState, completed_lap: int, lap_time: float) -> void:
			if is_attract:
				return
			# Elimination Mode: when leader finishes a lap, eliminate last active ship
			if mode == NLTypes.RaceMode.ELIMINATION and completed_lap > elim_lap_count:
				elim_lap_count = completed_lap
				var alive: Array[ShipState] = []
				for s in ships:
					if not s.eliminated:
						alive.append(s)
				if alive.size() > 1:
					alive.sort_custom(func(a: ShipState, b: ShipState) -> bool:
						return a.total_distance > b.total_distance
					)
					var last_ship := alive[alive.size() - 1]
					last_ship.eliminated = true
					last_ship.finished = true
					last_ship.finish_time = race_time
					combat.particles.spawn_burst(last_ship.world_pos, Vector3(1.0, 0.2, 0.25), 32, 26.0, 0.7, 0.9)
					if ui != null:
						ui.show_toast("%s ELIMINATED!" % last_ship.name, "danger" if last_ship.is_player else "warn")
					if last_ship.is_player:
						_finish_race()
						return
					var remaining: Array[ShipState] = []
					for s in ships:
						if not s.eliminated:
							remaining.append(s)
					if remaining.size() == 1 and remaining[0].is_player:
						player_ship.finished = true
						player_ship.finish_time = race_time
						_finish_race()
						return

			if completed_lap >= total_laps:
				ship.finished = true
				ship.finish_time = race_time
				if ship.is_player:
					_finish_race()
			elif ship.is_player:
				var is_final := completed_lap == total_laps - 1
				if audio != null:
					audio.play_lap(is_final)
				if ui != null:
					if is_final:
						ui.show_toast("FINAL LAP! (%s)" % NLTypes.format_time(lap_time), "warn")
					else:
						ui.show_toast("LAP %d/%d • %s" % [completed_lap + 1, total_laps, NLTypes.format_time(lap_time)], "info"),
		"on_weapon_fire": func(ship: ShipState, kind: int, target: Variant) -> void:
			if is_attract:
				return
			if ship.is_player and audio != null:
				if kind == NLTypes.ItemKind.MISSILE:
					audio.play_missile()
				elif kind == NLTypes.ItemKind.SHIELD:
					audio.play_shield()
				elif kind == NLTypes.ItemKind.MINE or kind == NLTypes.ItemKind.OIL_SLICK:
					audio.play_drop_hazard()
				elif kind == NLTypes.ItemKind.PULSE_CANNON:
					audio.play_pulse_shot()
			if target is ShipState and (target as ShipState).is_player and kind == NLTypes.ItemKind.MISSILE and ui != null:
				ui.show_toast("WARNING: INCOMING MISSILE!", "danger"),
		"on_pulse_shot": func(_ship: ShipState) -> void:
			if not is_attract and audio != null:
				audio.play_pulse_shot(),
		"on_weapon_hit": func(victim: ShipState, attacker: Variant, kind: int) -> void:
			if is_attract:
				return
			var att_ship := attacker as ShipState
			var meta: Dictionary = NLTypes.ITEM_META[kind]
			if victim.is_player:
				if audio != null:
					audio.play_explosion()
				if renderer != null:
					renderer.trigger_shake(1.0, 0.35)
				if ui != null and att_ship != null:
					ui.show_toast("HIT BY %s'S %s!" % [att_ship.name, String(meta["short"])], "danger")
			elif att_ship != null and att_ship.is_player:
				if kind != NLTypes.ItemKind.PULSE_CANNON:
					if audio != null:
						audio.play_explosion()
					if ui != null:
						ui.show_toast("DIRECT HIT ON %s!" % victim.name, "good"),
		"on_hit_blocked": func(victim: ShipState, _attacker: Variant, _kind: int) -> void:
			if victim.is_player and not is_attract:
				if audio != null:
					audio.play_shield()
				if ui != null:
					ui.show_toast("SHIELD DEFLECTED ATTACK!", "good"),
		"on_ship_contact": func(a: ShipState, b: ShipState) -> void:
			if (a.is_player or b.is_player) and not is_attract:
				if audio != null:
					audio.play_wall_hit()
				if renderer != null:
					renderer.trigger_shake(0.35, 0.14),
	}

	for ship in ships:
		var input: Dictionary
		if ship.is_player and state == NLTypes.GameState.RACING and not ship.finished and not ship.eliminated:
			input = _read_player_input()
		else:
			input = AIDriver.compute_input(ship, player_ship, ships, track, combat, race_time)

		if bool(input.get("use_item", false)) and not is_attract and mode != NLTypes.RaceMode.TIME_ATTACK:
			combat.use_item(ship, ships, track, events)

		ShipPhysics.step(ship, input, track, race_time, dt, events)

	combat.step(ships, track, dt, events)
	_update_ranks()

	if state == NLTypes.GameState.RACING and mode == NLTypes.RaceMode.TIME_ATTACK and player_ship != null:
		ghost_record_accum += dt
		if ghost_record_accum >= 0.1:
			ghost_record_accum -= 0.1
			if ghost_recording.size() < 3600:
				ghost_recording.append([roundf(player_ship.s * 10.0) / 10.0, roundf(player_ship.lateral * 10.0) / 10.0])
		if ghost_playback.size() > 1:
			var f_idx := race_time * 10.0
			var i0 := mini(ghost_playback.size() - 1, int(floor(f_idx)))
			var i1 := mini(ghost_playback.size() - 1, i0 + 1)
			var frac := f_idx - floorf(f_idx)
			var a: Array = ghost_playback[i0]
			var b: Array = ghost_playback[i1]
			var a0 := float(a[0])
			var b0 := float(b[0])
			var d_s := NLTypes.wrapped_delta(a0, b0, track.length)
			ghost_cursor = {
				"s": track.spline.wrap_s(a0 + d_s * frac),
				"lateral": lerpf(float(a[1]), float(b[1]), frac),
			}


func _update_ranks() -> void:
	var sorted := ships.duplicate()
	sorted.sort_custom(func(a: ShipState, b: ShipState) -> bool:
		if a.eliminated != b.eliminated:
			return not a.eliminated
		if a.finished and b.finished:
			return a.finish_time < b.finish_time
		if a.finished != b.finished:
			return a.finished
		return a.total_distance > b.total_distance
	)
	for i in sorted.size():
		sorted[i].rank = i + 1


# =========================================================================
# Race Completion, Medals, Credits, & Cup Standings
# =========================================================================
func _finish_race() -> void:
	if state == NLTypes.GameState.FINISHED or state == NLTypes.GameState.CUP_STANDINGS:
		return
	state = NLTypes.GameState.FINISHED
	if audio != null:
		audio.play_finish()
		audio.set_music_intensity(0.45, 0)

	_update_ranks()
	var total_race_dist := track.length * float(total_laps)
	for s in ships:
		if not s.finished:
			var rem := maxf(0.0, total_race_dist - s.total_distance)
			var spd := s.speed if s.speed > 0.0 else s.cruise_speed() * 0.9
			s.finish_time = race_time + rem / maxf(40.0, spd)
	_update_ranks()

	var p := player_ship
	var rank := p.rank
	var r_key := record_key(String(track.def["id"]), league, mirrored)
	var medal_scale := NLTypes.medal_scale(league)
	var gold_target := float(track.def["gold"]) * medal_scale
	var silver_target := float(track.def["silver"]) * medal_scale
	var bronze_target := float(track.def["bronze"]) * medal_scale

	var medal := ""
	if not p.eliminated:
		if p.finish_time <= gold_target:
			medal = "GOLD"
		elif p.finish_time <= silver_target:
			medal = "SILVER"
		elif p.finish_time <= bronze_target:
			medal = "BRONZE"

	var best_times: Dictionary = save["best_times"]
	var prev_best := float(best_times.get(r_key, 0.0))
	var is_new_record := (not p.eliminated) and ((not best_times.has(r_key)) or p.finish_time < prev_best)
	if is_new_record:
		best_times[r_key] = p.finish_time
		if mode == NLTypes.RaceMode.TIME_ATTACK and ghost_recording.size() > 20:
			var best_ghosts: Dictionary = save["best_ghosts"]
			best_ghosts[r_key] = ghost_recording.duplicate()

	if medal != "":
		var order := {"BRONZE": 1, "SILVER": 2, "GOLD": 3}
		var medals_dict: Dictionary = save["medals"]
		var prev_medal := String(medals_dict.get(r_key, ""))
		if prev_medal == "" or int(order[medal]) > int(order.get(prev_medal, 0)):
			medals_dict[r_key] = medal

	var base_payout := 0
	if mode == NLTypes.RaceMode.TIME_ATTACK:
		if medal == "GOLD":
			base_payout = 160
		elif medal == "SILVER":
			base_payout = 110
		elif medal == "BRONZE":
			base_payout = 70
		else:
			base_payout = 35
	else:
		base_payout = int(GP_PAYOUTS[mini(GP_PAYOUTS.size() - 1, rank - 1)])

	var coin_bonus := p.coins_collected * 10
	var earned_credits := roundi(float(base_payout) * NLTypes.payout_scale(league)) + coin_bonus
	save["credits"] = int(save["credits"]) + earned_credits

	var cup_bonus := 0
	var cup_finished := false
	if mode == NLTypes.RaceMode.GRAND_PRIX and not active_cup.is_empty():
		for s in ships:
			for entry in cup_scores:
				if String(entry["id"]) == s.id:
					var pts := int(GP_POINTS[mini(GP_POINTS.size() - 1, s.rank - 1)])
					entry["last_points"] = pts
					entry["last_rank"] = s.rank
					entry["points"] = int(entry["points"]) + pts
					break
		cup_scores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["points"]) > int(b["points"])
		)
		var track_ids: Array = active_cup["track_ids"]
		cup_finished = cup_race_index >= track_ids.size() - 1
		if cup_finished:
			var cup_rank := 1
			for i in cup_scores.size():
				if bool(cup_scores[i]["is_player"]):
					cup_rank = i + 1
					break
			if cup_rank <= 3:
				var trophy := "GOLD" if cup_rank == 1 else ("SILVER" if cup_rank == 2 else "BRONZE")
				var c_key := "%s_%d" % [String(active_cup["id"]), league]
				var order := {"BRONZE": 1, "SILVER": 2, "GOLD": 3}
				var trophies: Dictionary = save["cup_trophies"]
				var prev_t := String(trophies.get(c_key, ""))
				if prev_t == "" or int(order[trophy]) > int(order.get(prev_t, 0)):
					trophies[c_key] = trophy
				cup_bonus = roundi((float(active_cup["base_reward"]) / float(cup_rank)) * NLTypes.payout_scale(league))
				save["credits"] = int(save["credits"]) + cup_bonus

	persist_save()

	var sorted_standings := ships.duplicate()
	sorted_standings.sort_custom(func(a: ShipState, b: ShipState) -> bool:
		return a.rank < b.rank
	)
	var standings: Array[Dictionary] = []
	for s in sorted_standings:
		standings.append({
			"rank": s.rank,
			"name": s.name,
			"ship_name": String(s.spec["name"]),
			"is_player": s.is_player,
			"time": s.finish_time,
			"eliminated": s.eliminated,
		})

	var cup_scores_copy: Array[Dictionary] = []
	if not active_cup.is_empty():
		for entry in cup_scores:
			cup_scores_copy.append(entry.duplicate())

	var cup_tracks: Array = active_cup.get("track_ids", [])
	last_race_summary = {
		"mode": mode,
		"track": track.def,
		"league": league,
		"mirrored": mirrored,
		"rank": rank,
		"finish_time": p.finish_time,
		"best_lap": p.best_lap_time if is_finite(p.best_lap_time) else p.finish_time / float(maxi(1, total_laps)),
		"top_speed_kmh": roundi(p.max_speed_reached * 3.6),
		"boost_pads_hit": p.boost_pads_hit,
		"coins_collected": p.coins_collected,
		"medal": medal,
		"medal_targets": {"gold": gold_target, "silver": silver_target, "bronze": bronze_target},
		"is_new_record": is_new_record,
		"earned_credits": earned_credits,
		"cup_bonus": cup_bonus,
		"cup_finished": cup_finished,
		"eliminated": p.eliminated,
		"standings": standings,
		"cup_scores": cup_scores_copy if mode == NLTypes.RaceMode.GRAND_PRIX and not active_cup.is_empty() else [],
		"cup_race_index": cup_race_index,
		"cup_total_races": cup_tracks.size(),
	}

	if ui != null:
		ui.on_state_change(state)


# =========================================================================
# Garage & Settings Actions
# =========================================================================
func select_ship(ship_id: String) -> bool:
	var spec := ShipCatalog.get_ship_spec(ship_id)
	var unlocked: Array = save["unlocked_ships"]
	if not unlocked.has(String(spec["id"])):
		return false
	save["selected_ship"] = String(spec["id"])
	persist_save()
	if audio != null:
		audio.play_ui_click()
	return true


func buy_ship(ship_id: String) -> bool:
	var spec := ShipCatalog.get_ship_spec(ship_id)
	var sid := String(spec["id"])
	var unlocked: Array = save["unlocked_ships"]
	if unlocked.has(sid):
		return select_ship(sid)
	var cost := int(spec["cost"])
	if int(save["credits"]) < cost:
		return false
	save["credits"] = int(save["credits"]) - cost
	unlocked.append(sid)
	save["selected_ship"] = sid
	save["selected_livery"] = String(spec["default_livery"])
	persist_save()
	if audio != null:
		audio.play_item_pickup()
	return true


func unlock_all_ships() -> void:
	var all_ids: Array[String] = []
	for s in ShipCatalog.get_all_specs():
		all_ids.append(String(s["id"]))
	save["unlocked_ships"] = all_ids
	persist_save()
	if audio != null:
		audio.play_item_pickup()


func select_livery(livery_id: String) -> void:
	var liv := ShipCatalog.get_livery(livery_id)
	save["selected_livery"] = String(liv["id"])
	persist_save()
	if audio != null:
		audio.play_ui_click()


func set_league(p_league: int) -> void:
	league = p_league
	save["league"] = p_league
	persist_save()
	if audio != null:
		audio.play_ui_click()


func set_mirrored(p_mirrored: bool) -> void:
	mirrored = p_mirrored
	save["mirrored"] = mirrored
	persist_save()
	if audio != null:
		audio.play_ui_click()


func set_auto_accel(enabled: bool) -> void:
	save["auto_accel"] = enabled
	persist_save()
	if audio != null:
		audio.play_ui_click()


func set_music_enabled(enabled: bool) -> void:
	save["music_enabled"] = enabled
	if audio != null:
		audio.set_music_enabled(enabled)
	persist_save()


func set_sfx_enabled(enabled: bool) -> void:
	save["sfx_enabled"] = enabled
	if audio != null:
		audio.set_sfx_enabled(enabled)
	persist_save()


func cycle_camera() -> void:
	var next_mode := (int(save["camera_mode"]) + 1) % 3
	save["camera_mode"] = next_mode
	if renderer != null:
		renderer.camera_mode = next_mode
	persist_save()
	var names := ["CHASE CAM", "TIGHT CAM", "COCKPIT CAM"]
	if ui != null:
		ui.show_toast(names[next_mode], "info")


func toggle_pause() -> void:
	if state == NLTypes.GameState.RACING:
		state = NLTypes.GameState.PAUSED
		if ui != null:
			ui.on_state_change(state)
	elif state == NLTypes.GameState.PAUSED:
		state = NLTypes.GameState.RACING
		if ui != null:
			ui.on_state_change(state)


# =========================================================================
# Input Polling (Keyboard + Touch)
# =========================================================================
func _read_player_input() -> Dictionary:
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT) or bool(touch_input["left"])
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT) or bool(touch_input["right"])
	var steer := (1.0 if right else 0.0) - (1.0 if left else 0.0)

	var brake := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN) or bool(touch_input["brake"])
	var manual_gas := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var throttle := 0.0 if brake else (1.0 if (bool(save["auto_accel"]) or manual_gas) else 0.0)

	var ab_left := Input.is_physical_key_pressed(KEY_Q) or bool(touch_input["airbrake_left"])
	var ab_right := Input.is_physical_key_pressed(KEY_E) or bool(touch_input["airbrake_right"])

	var boost_pressed := Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT) or bool(touch_input["boost"])
	var fire_pressed := Input.is_physical_key_pressed(KEY_F) or Input.is_physical_key_pressed(KEY_X) or Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER) or bool(touch_input["fire"])

	var use_item := fire_pressed and not fire_latch
	fire_latch = fire_pressed

	var boost := boost_pressed and not boost_latch
	boost_latch = boost_pressed

	return {
		"throttle": throttle,
		"brake": brake,
		"steer": steer,
		"airbrake_left": ab_left,
		"airbrake_right": ab_right,
		"boost": boost,
		"use_item": use_item,
	}
