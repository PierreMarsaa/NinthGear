class_name ShipMeshBuilder
extends RefCounted

## Exact 1-to-1 port of buildShipMesh() from js/ships.js (Nitelore: Galaxy)
## Supports all 7 hovercraft variants:
## Dart, SplitWing, Fortress, Delta, Hammerhead, Needle, Genexis.


static func exhaust_offset_x(variant: String) -> float:
	match variant:
		"Fortress":
			return 0.90
		"Needle":
			return 0.38
		_:
			return 0.52


static func exhaust_offset_y(_variant: String) -> float:
	return 0.064


static func exhaust_offset_z(_variant: String) -> float:
	return -2.22


static func _tri_out(g: GeoBuilder, a: Vector3, b: Vector3, c: Vector3, color: Vector3, emissive: float, hint_out: Vector3) -> void:
	var n := NLTypes.safe_normalize((b - a).cross(c - a), hint_out)
	if n.dot(hint_out) < 0.0:
		n = -n
	g.tri(a, b, c, color, emissive, n)


static func _tri_mirror_out(g: GeoBuilder, a: Vector3, b: Vector3, c: Vector3, color: Vector3, emissive: float, hint_out: Vector3) -> void:
	_tri_out(g, a, b, c, color, emissive, hint_out)
	var ma := Vector3(-a.x, a.y, a.z)
	var mb := Vector3(-b.x, b.y, b.z)
	var mc := Vector3(-c.x, c.y, c.z)
	var mh := Vector3(-hint_out.x, hint_out.y, hint_out.z)
	_tri_out(g, ma, mc, mb, color, emissive, mh)


static func _quad_mirror_out(g: GeoBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Vector3, emissive: float, hint_out: Vector3) -> void:
	_tri_mirror_out(g, a, b, c, color, emissive, hint_out)
	_tri_mirror_out(g, a, c, d, color, emissive, hint_out)


static func _add_stripe(g: GeoBuilder, a: Vector3, b: Vector3, width: float, lift: float, col: Vector3) -> void:
	var ab := b - a
	var length := maxf(1e-4, ab.length())
	var dir := ab / length
	var side := NLTypes.safe_normalize(Vector3.UP.cross(dir), Vector3.RIGHT)
	var hw := width * 0.5
	var a_l := Vector3(a.x - side.x * hw, a.y + lift, a.z - side.z * hw)
	var a_r := Vector3(a.x + side.x * hw, a.y + lift, a.z + side.z * hw)
	var b_r := Vector3(b.x + side.x * hw, b.y + lift, b.z + side.z * hw)
	var b_l := Vector3(b.x - side.x * hw, b.y + lift, b.z - side.z * hw)
	_quad_mirror_out(g, a_l, b_l, b_r, a_r, col, 1.0, Vector3.UP)


static func build_ship_mesh(variant: String, livery: Dictionary, scale_val: float = NLTypes.VECTOR_SCALE) -> ArrayMesh:
	var m := GeoBuilder.new()
	var l_hull: Vector3 = livery["hull"]
	var l_sec: Vector3 = livery["secondary"]
	var trim: Vector3 = livery["trim"]
	var exhaust: Vector3 = livery["exhaust"]

	# Stealth metallic carbon with subtle livery tint (exact js/ships.js:319-329)
	var hull := Vector3(0.065 + l_hull.x * 0.16, 0.070 + l_hull.y * 0.16, 0.115 + l_hull.z * 0.16)
	var sec := Vector3(0.040 + l_sec.x * 0.12, 0.045 + l_sec.y * 0.12, 0.075 + l_sec.z * 0.12)
	var canopy := Vector3(
		minf(1.0, trim.x * 0.55 + 0.12),
		minf(1.0, trim.y * 0.55 + 0.15),
		minf(1.0, trim.z * 0.55 + 0.20)
	)
	var dark := Vector3(0.025, 0.028, 0.048)
	var rear_bar := Vector3(1.0, 0.18, 0.30)

	var is_needle := variant == "Needle"
	var is_delta := variant == "Delta"
	var is_fortress := variant == "Fortress"
	var is_split := variant == "SplitWing"
	var is_hammer := variant == "Hammerhead"
	var is_genexis := variant == "Genexis"

	var nose_z := 2.55 if is_needle else (2.15 if is_delta else (1.85 if is_fortress else (1.95 if is_hammer else (2.25 if is_genexis else 2.05))))
	var rear_z := -1.35
	var wing_x := 1.38 if is_delta else (1.24 if is_genexis else (1.18 if is_split else (1.15 if is_fortress else (0.88 if is_needle else 1.02))))
	var spine_y := 0.56 if is_fortress else (0.44 if is_needle else 0.52)

	var p_nose := Vector3(0.0, 0.12, nose_z)
	var p_spine_mid := Vector3(0.0, spine_y, -0.15)
	var p_spine_rear := Vector3(0.0, spine_y * 0.82, rear_z + 0.12)
	var p_keel_mid := Vector3(0.0, -0.22, -0.20)
	var p_keel_rear := Vector3(0.0, -0.18, rear_z + 0.18)
	var p_wing_out := Vector3(wing_x, 0.02, rear_z)
	var p_wing_mid := Vector3(wing_x * 0.52, 0.16, 0.15)
	var p_wing_bot := Vector3(wing_x * 0.88, -0.10, rear_z + 0.08)
	var p_rear_in := Vector3(wing_x * 0.46, 0.24, rear_z + 0.06)
	var p_rear_bot := Vector3(wing_x * 0.46, -0.14, rear_z + 0.10)

	# 1. Razor-sharp stealth carbon dart upper hull
	_tri_mirror_out(m, p_nose, p_spine_mid, p_wing_mid, hull, 0.0, Vector3(0.35, 1.0, 0.15))
	_tri_mirror_out(m, p_nose, p_wing_mid, p_wing_out, sec, 0.0, Vector3(0.35, 1.0, 0.15))
	_tri_mirror_out(m, p_spine_mid, p_spine_rear, p_rear_in, hull, 0.0, Vector3(0.45, 1.0, 0.0))
	_tri_mirror_out(m, p_spine_mid, p_rear_in, p_wing_mid, sec, 0.0, Vector3(0.25, 1.0, 0.0))
	_tri_mirror_out(m, p_wing_mid, p_rear_in, p_wing_out, hull, 0.0, Vector3(0.35, 1.0, 0.0))

	# Lower hull & beveled belly
	_tri_mirror_out(m, p_nose, p_wing_out, p_wing_bot, dark, 0.0, Vector3(0.45, -1.0, 0.0))
	_tri_mirror_out(m, p_nose, p_wing_bot, p_keel_mid, dark, 0.0, Vector3(0.25, -1.0, 0.0))
	_quad_mirror_out(m, p_keel_mid, p_wing_bot, p_rear_bot, p_keel_rear, dark, 0.0, Vector3(0.25, -1.0, 0.0))
	_tri_mirror_out(m, p_wing_bot, p_wing_out, p_rear_bot, dark, 0.0, Vector3(0.35, -1.0, 0.0))

	# Rear transom bulkhead (facing -Z)
	_tri_mirror_out(m, p_spine_rear, p_rear_bot, p_rear_in, dark, 0.0, Vector3(0.0, 0.0, -1.0))
	_tri_mirror_out(m, p_spine_rear, p_keel_rear, p_rear_bot, dark, 0.0, Vector3(0.0, 0.0, -1.0))
	_tri_mirror_out(m, p_rear_in, p_rear_bot, p_wing_out, dark, 0.0, Vector3(0.0, 0.0, -1.0))

	# 2. Conformal glowing neon trim lines
	_add_stripe(m, Vector3(0.05, 0.15, nose_z - 0.14), Vector3(wing_x - 0.04, 0.05, rear_z + 0.06), 0.11, 0.025, trim)
	_add_stripe(m, Vector3(0.14, 0.24, nose_z * 0.52), Vector3(wing_x * 0.44, 0.27, rear_z + 0.10), 0.09, 0.025, trim)
	# Rear trailing-edge wing neon accent (facing -Z for chase camera)
	_quad_mirror_out(
		m,
		Vector3(wing_x * 0.42, 0.24, rear_z + 0.04),
		Vector3(wing_x * 0.98, 0.04, rear_z - 0.01),
		Vector3(wing_x * 0.98, 0.09, rear_z - 0.01),
		Vector3(wing_x * 0.42, 0.29, rear_z + 0.04),
		trim,
		1.0,
		Vector3(0.0, 0.0, -1.0)
	)

	# 3. Glowing smoked-neon cockpit canopy
	var c_front := Vector3(0.0, 0.30, 1.05)
	var c_peak := Vector3(0.0, spine_y + 0.16, 0.05)
	var c_rear := Vector3(0.0, spine_y - 0.04, -0.92)
	var c_side := Vector3(0.28, 0.30, -0.10)
	_tri_mirror_out(m, c_front, c_peak, c_side, canopy, 0.72, Vector3(0.55, 0.9, 0.2))
	_tri_mirror_out(m, c_peak, c_rear, c_side, canopy, 0.65, Vector3(0.55, 0.9, -0.1))

	# 4. Variant-specific silhouettes
	if is_split or is_genexis:
		var f_base_in := Vector3(0.44, 0.06, 0.45)
		var f_base_out := Vector3(0.76, 0.04, 0.25)
		var f_tip := Vector3(0.62, 0.08, nose_z + 0.22)
		var f_bot := Vector3(0.62, -0.08, 0.32)
		_tri_mirror_out(m, f_tip, f_base_in, f_base_out, hull, 0.0, Vector3.UP)
		_tri_mirror_out(m, f_tip, f_base_out, f_bot, dark, 0.0, Vector3(0.4, -1.0, 0.0))
		_tri_mirror_out(m, f_tip, f_bot, f_base_in, dark, 0.0, Vector3(-0.4, -1.0, 0.0))
		var prong_col := Vector3(0.22, 1.0, 0.56) if is_genexis else trim
		_add_stripe(m, f_tip, Vector3(0.60, 0.07, rear_z + 0.25), 0.08, 0.03, prong_col)
	elif is_fortress:
		for sx: float in [-1.0, 1.0]:
			m.box(sx * 0.94, 0.06, -0.35, 0.26, 0.22, 0.96, sec, 0.0)
			m.box(sx * 0.94, 0.30, -0.35, 0.10, 0.03, 0.88, trim, 1.0)
	elif is_hammer:
		var h_in_f := Vector3(0.14, 0.06, nose_z - 0.10)
		var h_in_r := Vector3(0.32, 0.06, nose_z - 0.72)
		var h_out_f := Vector3(1.08, 0.04, nose_z - 0.28)
		var h_out_r := Vector3(1.02, 0.04, nose_z - 0.64)
		_quad_mirror_out(m, h_in_f, h_in_r, h_out_r, h_out_f, hull, 0.0, Vector3.UP)
		_quad_mirror_out(m, h_in_f, h_out_f, h_out_r, h_in_r, dark, 0.0, Vector3.DOWN)
		_add_stripe(m, h_in_f, h_out_f, 0.08, 0.03, trim)

	# Sleek low-profile cantilever tailfins (outer + inner faces)
	var fin_x := 0.92 if is_fortress else wing_x * 0.62
	var fin_tilt := 0.24 if is_needle else 0.14
	var f_base_f := Vector3(fin_x, 0.12, -0.35)
	var f_base_r := Vector3(fin_x, 0.10, rear_z - 0.02)
	var f_top_r := Vector3(fin_x + fin_tilt, 0.54, rear_z - 0.14)
	var f_top_f := Vector3(fin_x + fin_tilt * 0.65, 0.44, -0.88)
	_quad_mirror_out(m, f_base_f, f_base_r, f_top_r, f_top_f, sec, 0.0, Vector3(1.0, 0.25, 0.0))
	_quad_mirror_out(m, f_base_r, f_base_f, f_top_f, f_top_r, hull, 0.0, Vector3(-1.0, 0.25, 0.0))
	_add_stripe(m, f_top_f, f_top_r, 0.055, 0.02, trim)

	# 5. Tight luminous rectangular rear thruster blocks
	var ex_x := 0.56 if is_fortress else (0.24 if is_needle else 0.32)
	var ex_w := 0.20 if is_fortress else 0.16
	var ex_h := 0.12
	var ex_z := rear_z - 0.04
	for sx: float in [-1.0, 1.0]:
		var cx := sx * ex_x
		m.box(cx, 0.04, rear_z + 0.02, ex_w + 0.04, ex_h + 0.04, 0.08, dark, 0.0)
		m.quad(
			Vector3(cx - ex_w, 0.04 - ex_h, ex_z),
			Vector3(cx - ex_w, 0.04 + ex_h, ex_z),
			Vector3(cx + ex_w, 0.04 + ex_h, ex_z),
			Vector3(cx + ex_w, 0.04 - ex_h, ex_z),
			exhaust,
			1.0,
			Vector3(0.0, 0.0, -1.0)
		)
		m.quad(
			Vector3(cx - ex_w * 0.62, 0.04 - ex_h * 0.55, ex_z - 0.02),
			Vector3(cx - ex_w * 0.62, 0.04 + ex_h * 0.55, ex_z - 0.02),
			Vector3(cx + ex_w * 0.62, 0.04 + ex_h * 0.55, ex_z - 0.02),
			Vector3(cx + ex_w * 0.62, 0.04 - ex_h * 0.55, ex_z - 0.02),
			Vector3(0.95, 0.99, 1.0),
			1.0,
			Vector3(0.0, 0.0, -1.0)
		)

	# 6. Crisp luminous rear tail light bar (facing -Z)
	m.quad(
		Vector3(-0.26, 0.24, rear_z + 0.04),
		Vector3(-0.26, 0.30, rear_z + 0.04),
		Vector3(0.26, 0.30, rear_z + 0.04),
		Vector3(0.26, 0.24, rear_z + 0.04),
		rear_bar,
		1.0,
		Vector3(0.0, 0.0, -1.0)
	)

	return m.to_mesh(scale_val)
