class_name NLTypes
extends RefCounted

## Core enums, league rules, visual constants, and math utilities
## Ported from com_crabware_nitelore_galaxy_clone/js/math.js and game.js.

enum League {
	F3000 = 0,
	F6000 = 1,
	F9000 = 2,
}

const LEAGUE_NAMES := ["F3000", "F6000", "F9000"]

enum CameraViewMode {
	CHASE = 0,
	TIGHT = 1,
	COCKPIT = 2,
}

enum RaceMode {
	GRAND_PRIX = 0,
	QUICK_RACE = 1,
	TIME_ATTACK = 2,
	ELIMINATION = 3,
}

enum GameState {
	ATTRACT = 0,
	GARAGE = 1,
	COUNTDOWN = 2,
	RACING = 3,
	PAUSED = 4,
	FINISHED = 5,
	CUP_STANDINGS = 6,
}

enum ItemKind {
	NONE = 0,
	MISSILE = 1,
	PULSE_CANNON = 2,
	MINE = 3,
	SHIELD = 4,
	OIL_SLICK = 5,
}

const ITEM_META := {
	ItemKind.NONE: {"name": "NONE", "short": "---", "color": Color("#475569")},
	ItemKind.MISSILE: {"name": "HOMING MISSILE", "short": "MSL", "color": Color("#ff3b5c")},
	ItemKind.PULSE_CANNON: {"name": "PULSE CANNON", "short": "PLS", "color": Color("#38bdf8")},
	ItemKind.MINE: {"name": "PLASMA MINE", "short": "MNE", "color": Color("#f59e0b")},
	ItemKind.SHIELD: {"name": "ENERGY SHIELD", "short": "SHD", "color": Color("#34d399")},
	ItemKind.OIL_SLICK: {"name": "OIL SLICK", "short": "OIL", "color": Color("#c084fc")},
}

const GP_POINTS := [10, 6, 4, 3, 2, 1]
const GP_PAYOUTS := [140, 100, 75, 55, 40, 25]

## Visual and simulation constants (IosBaselineVisuals)
const FOG_START := 80.0
const FOG_END_BASE := 760.0
const SCENERY_FLOOR_Y := -14.0
const CAMERA_NEAR := 0.3
const CAMERA_FAR := 1600.0
const CAMERA_HEIGHT := 2.7
const CAMERA_BASE_DIST := 9.0
const CAMERA_SPEED_DIST := 1.5
const CAMERA_DAMP_RATE := 6.0
const CAMERA_LOOK_AHEAD := 14.0
const CAMERA_LOOK_HEIGHT := 0.9
const CAMERA_BASE_FOV := 62.0
const CAMERA_SPEED_FOV := 28.0
const CAMERA_FLARE_FOV := 5.0
const CAMERA_AIRBORNE_FOV := 6.0
const HOVER_HEIGHT := 0.74
const HOVER_BOB_AMP := 0.032
const HOVER_BOB_RATE := 4.5
const VECTOR_SCALE := 1.6
const STEP_SIZE := 1.0 / 120.0


static func speed_scale(league: int) -> float:
	if league == League.F3000:
		return 0.88
	if league == League.F9000:
		return 1.12
	return 1.0


static func payout_scale(league: int) -> float:
	if league == League.F3000:
		return 0.8
	if league == League.F9000:
		return 1.3
	return 1.0


static func medal_scale(league: int) -> float:
	if league == League.F3000:
		return 1.0 / 0.88
	if league == League.F9000:
		return 1.0 / 1.12
	return 1.0


static func rival_ace_bonus(league: int) -> float:
	return 0.015 if league == League.F9000 else 0.0


static func rubber_band_lo(league: int) -> float:
	if league == League.F3000:
		return 0.90
	if league == League.F9000:
		return 0.96
	return 0.93


static func rubber_band_hi(league: int) -> float:
	if league == League.F3000:
		return 1.04
	if league == League.F9000:
		return 1.08
	return 1.06


static func damp(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)


static func smoothstep01(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func pos_mod(a: float, m: float) -> float:
	if m <= 0.0:
		return 0.0
	var r := fmod(a, m)
	return r + m if r < 0.0 else r


static func wrapped_delta(a: float, b: float, length: float) -> float:
	var d := fmod(b - a, length)
	if d > length * 0.5:
		d -= length
	if d < -length * 0.5:
		d += length
	return d


static func round_away_from_zero(v: float) -> int:
	return int(floor(v + 0.5)) if v >= 0.0 else int(ceil(v - 0.5))


static func safe_normalize(v: Vector3, fallback: Vector3 = Vector3.BACK) -> Vector3:
	var lsq := v.length_squared()
	if lsq < 1e-12:
		return fallback
	return v / sqrt(lsq)


static func rotate_axis_angle(v: Vector3, axis: Vector3, angle_rad: float) -> Vector3:
	var c := cos(angle_rad)
	var s := sin(angle_rad)
	var d := axis.dot(v)
	var cr := axis.cross(v)
	return v * c + cr * s + axis * (d * (1.0 - c))


static func centripetal_catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var alpha := 0.5
	var d01 := pow(maxf(1e-5, p0.distance_to(p1)), alpha)
	var d12 := pow(maxf(1e-5, p1.distance_to(p2)), alpha)
	var d23 := pow(maxf(1e-5, p2.distance_to(p3)), alpha)

	var t0 := 0.0
	var t1 := d01
	var t2 := t1 + d12
	var t3 := t2 + d23
	var u := t1 + (t2 - t1) * t

	var a1 := p0.lerp(p1, (u - t0) / maxf(1e-6, t1 - t0))
	var a2 := p1.lerp(p2, (u - t1) / maxf(1e-6, t2 - t1))
	var a3 := p2.lerp(p3, (u - t2) / maxf(1e-6, t3 - t2))
	var b1 := a1.lerp(a2, (u - t0) / maxf(1e-6, t2 - t0))
	var b2 := a2.lerp(a3, (u - t1) / maxf(1e-6, t3 - t1))
	return b1.lerp(b2, (u - t1) / maxf(1e-6, t2 - t1))


static func circular_box_blur(values: PackedFloat64Array, radius: int) -> PackedFloat64Array:
	var n := values.size()
	var out := PackedFloat64Array()
	out.resize(n)
	if n == 0 or radius <= 0:
		for i in n:
			out[i] = values[i]
		return out
	var inv := 1.0 / float(radius * 2 + 1)
	for i in n:
		var sum := 0.0
		for k in range(-radius, radius + 1):
			var idx := ((i + k) % n + n) % n
			sum += values[idx]
		out[i] = sum * inv
	return out


static func format_time(sec: float) -> String:
	if is_nan(sec) or is_inf(sec) or sec < 0.0:
		return "--:--.--"
	var mins := int(floor(sec / 60.0))
	var rem := sec - float(mins) * 60.0
	var secs := int(floor(rem))
	var cs := int(floor((rem - float(secs)) * 100.0))
	return "%02d:%02d.%02d" % [mins, secs, cs]


static func ordinal(n: int) -> String:
	if n == 1:
		return "1ST"
	if n == 2:
		return "2ND"
	if n == 3:
		return "3RD"
	return "%dTH" % n


static func fnv1a_hash(text: String, seed: int = 2166136261, prime: int = 16777619) -> int:
	var h := seed & 0xFFFFFFFF
	for i in text.length():
		h = (h ^ text.unicode_at(i)) & 0xFFFFFFFF
		h = Mulberry32.imul32(h, prime)
	return h


static func js_track_hash(track_id: String) -> int:
	return fnv1a_hash(track_id, 2166136261, 16777619)


static func js_scenery_hash(track_id: String) -> int:
	return fnv1a_hash(track_id, 13371337, 2654435761)


class Mulberry32:
	extends RefCounted
	var a: int

	func _init(seed_val: int) -> void:
		a = seed_val & 0xFFFFFFFF

	static func imul32(x: int, y: int) -> int:
		var xu := x & 0xFFFFFFFF
		var yu := y & 0xFFFFFFFF
		var x_lo := xu & 0xFFFF
		var x_hi := (xu >> 16) & 0xFFFF
		var y_lo := yu & 0xFFFF
		var y_hi := (yu >> 16) & 0xFFFF
		var lo := x_lo * y_lo
		var mid := (x_hi * y_lo + x_lo * y_hi) & 0xFFFF
		return (lo + (mid << 16)) & 0xFFFFFFFF

	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t := imul32(a ^ (a >> 15), a | 1)
		t = ((t + imul32(t ^ (t >> 7), t | 61)) ^ t) & 0xFFFFFFFF
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0
