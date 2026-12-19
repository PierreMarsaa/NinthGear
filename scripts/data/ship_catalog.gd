class_name ShipCatalog
extends RefCounted

## Exact ShipCatalog, ShipRoster, ShipTuning, and EngineVoice specs
## Ported verbatim from com_crabware_nitelore_galaxy_clone/js/ships.js.

const SHIP_LIVERIES := [
	{
		"id": "cyber_cyan",
		"name": "CYBER CYAN",
		"hull": Vector3(0.30, 0.38, 0.56),
		"secondary": Vector3(0.16, 0.22, 0.36),
		"trim": Vector3(0.10, 0.95, 1.00),
		"exhaust": Vector3(1.00, 0.48, 0.12),
		"canopy": Vector3(0.08, 0.28, 0.45),
		"hex": Color("#19f2ff"),
	},
	{
		"id": "magenta_pulse",
		"name": "MAGENTA PULSE",
		"hull": Vector3(0.44, 0.22, 0.54),
		"secondary": Vector3(0.24, 0.12, 0.34),
		"trim": Vector3(1.00, 0.18, 0.78),
		"exhaust": Vector3(0.20, 0.95, 1.00),
		"canopy": Vector3(0.35, 0.10, 0.38),
		"hex": Color("#ff2ec7"),
	},
	{
		"id": "solar_gold",
		"name": "SOLAR GOLD",
		"hull": Vector3(0.56, 0.42, 0.20),
		"secondary": Vector3(0.32, 0.22, 0.11),
		"trim": Vector3(1.00, 0.84, 0.24),
		"exhaust": Vector3(1.00, 0.38, 0.10),
		"canopy": Vector3(0.25, 0.18, 0.08),
		"hex": Color("#ffcc33"),
	},
	{
		"id": "crimson_fury",
		"name": "CRIMSON FURY",
		"hull": Vector3(0.58, 0.18, 0.24),
		"secondary": Vector3(0.30, 0.10, 0.15),
		"trim": Vector3(1.00, 0.25, 0.35),
		"exhaust": Vector3(1.00, 0.68, 0.15),
		"canopy": Vector3(0.28, 0.08, 0.12),
		"hex": Color("#ff3852"),
	},
	{
		"id": "emerald_volt",
		"name": "EMERALD VOLT",
		"hull": Vector3(0.20, 0.46, 0.38),
		"secondary": Vector3(0.11, 0.26, 0.23),
		"trim": Vector3(0.22, 1.00, 0.56),
		"exhaust": Vector3(0.15, 0.92, 1.00),
		"canopy": Vector3(0.08, 0.32, 0.26),
		"hex": Color("#38ff8f"),
	},
	{
		"id": "glacier_white",
		"name": "GLACIER SPEC",
		"hull": Vector3(0.84, 0.89, 0.96),
		"secondary": Vector3(0.46, 0.54, 0.66),
		"trim": Vector3(0.22, 0.85, 1.00),
		"exhaust": Vector3(1.00, 0.38, 0.72),
		"canopy": Vector3(0.10, 0.22, 0.38),
		"hex": Color("#e2f1ff"),
	},
]

const RAW_SHIP_SPECS := [
	{
		"id": "vector",
		"name": "VECTOR",
		"variant": "Dart",
		"tagline": "BALANCED INTERCEPTOR",
		"description": "Crisp all-around prototype dart tuned for agile apex control and stable boost runs.",
		"cost": 0,
		"default_livery": "cyber_cyan",
		"tuning": {
			"thrust": 44.0,
			"drag": 0.340,
			"lateral_accel": 40.0,
			"boost_accel": 150.0,
			"boost_ceiling": 195.0,
			"boost_duration": 1.7,
			"boost_cost": 8.0,
			"wall_damage_scale": 1.00,
		},
		"style": {"drift_slip": 1.00, "turn_grip": 1.00, "airbrake_strength": 1.00, "hull_armor": 1.00},
		"voice": {"base_hz": 65.0, "span_hz": 300.0, "boost_hz": 45.0, "cluster_ratio": 1.017, "aux_ratio": 1.50},
	},
	{
		"id": "raptor",
		"name": "RAPTOR",
		"variant": "SplitWing",
		"tagline": "HIGH-SPEED STRIKER",
		"description": "Twin-prong split-wing racer built for sustained terminal velocity and sweeping curves.",
		"cost": 250,
		"default_livery": "crimson_fury",
		"tuning": {
			"thrust": 46.5,
			"drag": 0.346,
			"lateral_accel": 35.0,
			"boost_accel": 150.0,
			"boost_ceiling": 205.0,
			"boost_duration": 1.7,
			"boost_cost": 8.0,
			"wall_damage_scale": 1.00,
		},
		"style": {"drift_slip": 1.12, "turn_grip": 1.02, "airbrake_strength": 1.05, "hull_armor": 0.92},
		"voice": {"base_hz": 68.0, "span_hz": 310.0, "boost_hz": 48.0, "cluster_ratio": 1.026, "aux_ratio": 0.75},
	},
	{
		"id": "titan",
		"name": "TITAN",
		"variant": "Fortress",
		"tagline": "ARMORED BRAWLER",
		"description": "Heavy reinforced twin-hull fortress with maximum lateral grip and battle-hardened armor.",
		"cost": 350,
		"default_livery": "solar_gold",
		"tuning": {
			"thrust": 44.5,
			"drag": 0.340,
			"lateral_accel": 46.0,
			"boost_accel": 150.0,
			"boost_ceiling": 196.0,
			"boost_duration": 1.7,
			"boost_cost": 8.0,
			"wall_damage_scale": 0.85,
		},
		"style": {"drift_slip": 0.88, "turn_grip": 1.12, "airbrake_strength": 0.95, "hull_armor": 1.30},
		"voice": {"base_hz": 52.0, "span_hz": 245.0, "boost_hz": 34.0, "cluster_ratio": 0.986, "aux_ratio": 1.014},
	},
	{
		"id": "nova",
		"name": "NOVA",
		"variant": "Delta",
		"tagline": "OVERDRIVE HYPER-BOOST",
		"description": "Experimental delta frame equipped with extended 2.0s nitro burst and 215 m/s boost ceiling.",
		"cost": 500,
		"default_livery": "magenta_pulse",
		"tuning": {
			"thrust": 45.0,
			"drag": 0.340,
			"lateral_accel": 40.0,
			"boost_accel": 184.0,
			"boost_ceiling": 215.0,
			"boost_duration": 2.0,
			"boost_cost": 7.0,
			"wall_damage_scale": 1.00,
		},
		"style": {"drift_slip": 1.18, "turn_grip": 0.95, "airbrake_strength": 1.00, "hull_armor": 0.70},
		"voice": {"base_hz": 57.0, "span_hz": 282.0, "boost_hz": 62.0, "cluster_ratio": 1.004, "aux_ratio": 0.50},
	},
	{
		"id": "aegis",
		"name": "AEGIS",
		"variant": "Hammerhead",
		"tagline": "PRECISION SHIELD-HULL",
		"description": "Forward-canard hammerhead engineered for razor cornering grip and ultra-low impact damage.",
		"cost": 650,
		"default_livery": "emerald_volt",
		"tuning": {
			"thrust": 45.5,
			"drag": 0.341,
			"lateral_accel": 36.0,
			"boost_accel": 150.0,
			"boost_ceiling": 200.0,
			"boost_duration": 1.7,
			"boost_cost": 8.0,
			"wall_damage_scale": 0.70,
		},
		"style": {"drift_slip": 0.82, "turn_grip": 1.28, "airbrake_strength": 0.70, "hull_armor": 1.25},
		"voice": {"base_hz": 55.0, "span_hz": 255.0, "boost_hz": 32.0, "cluster_ratio": 0.994, "aux_ratio": 1.006},
	},
	{
		"id": "wraith",
		"name": "WRAITH",
		"variant": "Needle",
		"tagline": "APEX DRIFT PHANTOM",
		"description": "Maximum cruise thrust and ferocious airbrake snap-drift for fearless F9000 pilots.",
		"cost": 850,
		"default_livery": "glacier_white",
		"tuning": {
			"thrust": 49.0,
			"drag": 0.352,
			"lateral_accel": 50.0,
			"boost_accel": 162.0,
			"boost_ceiling": 210.0,
			"boost_duration": 1.7,
			"boost_cost": 8.0,
			"wall_damage_scale": 1.15,
		},
		"style": {"drift_slip": 1.35, "turn_grip": 0.78, "airbrake_strength": 1.35, "hull_armor": 0.80},
		"voice": {"base_hz": 58.0, "span_hz": 332.0, "boost_hz": 58.0, "cluster_ratio": 1.031, "aux_ratio": 0.50},
	},
	{
		"id": "genexis",
		"name": "GENEXIS",
		"variant": "Genexis",
		"tagline": "GALAXY SIGNATURE MK-X",
		"description": "Championship signature hull blending responsive turn-in with balanced drift control.",
		"cost": 1100,
		"default_livery": "cyber_cyan",
		"tuning": {
			"thrust": 44.0,
			"drag": 0.340,
			"lateral_accel": 40.0,
			"boost_accel": 150.0,
			"boost_ceiling": 195.0,
			"boost_duration": 1.7,
			"boost_cost": 8.0,
			"wall_damage_scale": 1.00,
		},
		"style": {"drift_slip": 1.08, "turn_grip": 1.08, "airbrake_strength": 1.00, "hull_armor": 0.82},
		"voice": {"base_hz": 66.0, "span_hz": 302.0, "boost_hz": 45.0, "cluster_ratio": 1.008, "aux_ratio": 1.25},
	},
]

static var _specs_built: Array[Dictionary] = []


static func _compute_derived(s: Dictionary) -> void:
	var tuning: Dictionary = s["tuning"]
	var style: Dictionary = s["style"]
	var cruise: float = float(tuning["thrust"]) / float(tuning["drag"])
	s["cruise_speed"] = cruise
	s["bars"] = {
		"speed": roundi(clampf(((cruise - 124.0) / 17.0) * 55.0 + 45.0, 45.0, 100.0)),
		"handling": roundi(clampf((float(tuning["lateral_accel"]) / 50.0) * 65.0 + float(style["turn_grip"]) * 28.0, 45.0, 100.0)),
		"boost": roundi(clampf(((float(tuning["boost_ceiling"]) - 188.0) / 30.0) * 60.0 + float(tuning["boost_duration"]) * 18.0, 45.0, 100.0)),
		"armor": roundi(clampf(float(style["hull_armor"]) * 72.0 + (1.2 - float(tuning["wall_damage_scale"])) * 20.0, 40.0, 100.0)),
	}


static func get_all_specs() -> Array[Dictionary]:
	if _specs_built.is_empty():
		for raw in RAW_SHIP_SPECS:
			var s: Dictionary = raw.duplicate(true)
			_compute_derived(s)
			_specs_built.append(s)
	return _specs_built


static func get_ship_spec(id: String) -> Dictionary:
	for s in get_all_specs():
		if s["id"] == id:
			return s
	return get_all_specs()[0]


static func get_livery(id: String) -> Dictionary:
	for l in SHIP_LIVERIES:
		if l["id"] == id:
			return l
	return SHIP_LIVERIES[0]
