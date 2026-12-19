class_name ShipState
extends RefCounted

## Hovercraft runtime state for physics, combat, telemetry, and rendering.
## Ported from com_crabware_nitelore_galaxy_clone/js/physics.js.

var id: String = ""
var name: String = ""
var is_player: bool = false
var spec: Dictionary = {}
var livery: Dictionary = {}
var league: int = NLTypes.League.F6000
var ai_index: int = -1

var s: float = 0.0
var total_distance: float = 0.0
var lateral: float = 0.0
var lateral_vel: float = 0.0
var speed: float = 0.0
var height: float = 0.0
var height_vel: float = 0.0
var landing_dip: float = 0.0
var airborne: bool = false
var airborne_time: float = 0.0

var steer_smoothed: float = 0.0
var airbrake_left: float = 0.0
var airbrake_right: float = 0.0
var visual_roll: float = 0.0
var visual_yaw: float = 0.0
var visual_pitch: float = 0.0
var hover_phase: float = 0.0

var energy: float = 1.0
var boost_meter: float = 0.65
var boost_timer: float = 0.0
var boost_cooldown: float = 0.0
var boost_intensity: float = 0.0
var on_boost_pad: bool = false
var boost_pad_latched: bool = false
var on_energy_strip: bool = false
var draft_level: float = 0.0

var held_item: int = NLTypes.ItemKind.NONE
var shield_timer: float = 0.0
var pulse_timer: float = 0.0
var pulse_fire_cooldown: float = 0.0
var spinout_timer: float = 0.0
var spinout_angle: float = 0.0
var hit_flash_timer: float = 0.0
var contact_cooldown: float = 0.0
var wall_hit_cooldown: float = 0.0
var wall_scraping: bool = false
var wreck_timer: float = 0.0
var eliminated: bool = false

var lap: int = 1
var lap_start_time: float = 0.0
var best_lap_time: float = INF
var last_lap_time: float = 0.0
var lap_times: PackedFloat64Array = PackedFloat64Array()
var finished: bool = false
var finish_time: float = 0.0
var rank: int = 1
var max_speed_reached: float = 0.0
var boost_pads_hit: int = 0
var coins_collected: int = 0

var world_pos: Vector3 = Vector3.ZERO
var world_forward: Vector3 = Vector3.BACK
var world_up: Vector3 = Vector3.UP
var world_right: Vector3 = Vector3.LEFT
var trail_points: Array[Dictionary] = []


func _init(opts: Dictionary) -> void:
	id = String(opts.get("id", ""))
	name = String(opts.get("name", ""))
	is_player = bool(opts.get("is_player", false))
	spec = opts.get("spec", {})
	livery = opts.get("livery", {})
	league = int(opts.get("league", NLTypes.League.F6000))
	ai_index = int(opts.get("ai_index", -1))
	reset(float(opts.get("start_s", 0.0)), float(opts.get("start_lat", 0.0)))


func reset(start_s: float = 0.0, start_lat: float = 0.0) -> void:
	s = start_s
	total_distance = start_s
	lateral = start_lat
	lateral_vel = 0.0
	speed = 0.0
	height = 0.0
	height_vel = 0.0
	landing_dip = 0.0
	airborne = false
	airborne_time = 0.0

	steer_smoothed = 0.0
	airbrake_left = 0.0
	airbrake_right = 0.0
	visual_roll = 0.0
	visual_yaw = 0.0
	visual_pitch = 0.0
	hover_phase = randf() * TAU

	energy = 1.0
	boost_meter = 0.65
	boost_timer = 0.0
	boost_cooldown = 0.0
	boost_intensity = 0.0
	on_boost_pad = false
	boost_pad_latched = false
	on_energy_strip = false
	draft_level = 0.0

	held_item = NLTypes.ItemKind.NONE
	shield_timer = 0.0
	pulse_timer = 0.0
	pulse_fire_cooldown = 0.0
	spinout_timer = 0.0
	spinout_angle = 0.0
	hit_flash_timer = 0.0
	contact_cooldown = 0.0
	wall_hit_cooldown = 0.0
	wall_scraping = false
	wreck_timer = 0.0
	eliminated = false

	lap = 1
	lap_start_time = 0.0
	best_lap_time = INF
	last_lap_time = 0.0
	lap_times = PackedFloat64Array()
	finished = false
	finish_time = 0.0
	rank = 1
	max_speed_reached = 0.0
	boost_pads_hit = 0
	coins_collected = 0

	world_pos = Vector3.ZERO
	world_forward = Vector3.BACK
	world_up = Vector3.UP
	world_right = Vector3.LEFT
	trail_points.clear()


func cruise_speed() -> float:
	var tuning: Dictionary = spec["tuning"]
	var scale := NLTypes.speed_scale(league)
	return (float(tuning["thrust"]) * scale) / float(tuning["drag"])


func boost_ceiling() -> float:
	var tuning: Dictionary = spec["tuning"]
	return float(tuning["boost_ceiling"]) * NLTypes.speed_scale(league)


func speed_kmh() -> int:
	return roundi(speed * 3.6)
