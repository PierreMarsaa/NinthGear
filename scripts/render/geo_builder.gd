class_name GeoBuilder
extends RefCounted

## Procedural flat-shaded / custom-normal ArrayMesh builder.
## Enforces Godot CW front-face winding, stores vertex RGB in COLOR,
## and stores emissive/window-tag (-1.0 or 0..1) in UV.x.

var positions: PackedVector3Array = PackedVector3Array()
var normals: PackedVector3Array = PackedVector3Array()
var colors: PackedColorArray = PackedColorArray()
var uvs: PackedVector2Array = PackedVector2Array()


func tri(a: Vector3, b: Vector3, c: Vector3, color: Vector3, emissive: float = 0.0, forced_normal: Vector3 = Vector3.ZERO) -> void:
	var n: Vector3
	if forced_normal.length_squared() > 1e-6:
		n = forced_normal.normalized()
	else:
		n = NLTypes.safe_normalize((b - a).cross(c - a), Vector3.UP)

	var col := Color(color.x, color.y, color.z, 1.0)
	var uv := Vector2(emissive, 0.0)

	# Godot front-faces are CW when viewed from +n (so (b-a)x(c-a) points along -n).
	# If (b-a)x(c-a) . n > 0 (CCW), swap b and c.
	if (b - a).cross(c - a).dot(n) > 0.0:
		positions.append(a)
		positions.append(c)
		positions.append(b)
	else:
		positions.append(a)
		positions.append(b)
		positions.append(c)

	normals.append(n)
	normals.append(n)
	normals.append(n)
	colors.append(col)
	colors.append(col)
	colors.append(col)
	uvs.append(uv)
	uvs.append(uv)
	uvs.append(uv)


func tri_cw(a: Vector3, b: Vector3, c: Vector3, color: Vector3, emissive: float = 0.0) -> void:
	var n := NLTypes.safe_normalize((c - a).cross(b - a), Vector3.UP)
	var col := Color(color.x, color.y, color.z, 1.0)
	var uv := Vector2(emissive, 0.0)
	positions.append(a)
	positions.append(b)
	positions.append(c)
	normals.append(n)
	normals.append(n)
	normals.append(n)
	colors.append(col)
	colors.append(col)
	colors.append(col)
	uvs.append(uv)
	uvs.append(uv)
	uvs.append(uv)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Vector3, emissive: float = 0.0, forced_normal: Vector3 = Vector3.ZERO) -> void:
	tri(a, b, c, color, emissive, forced_normal)
	tri(a, c, d, color, emissive, forced_normal)


func quad_cw(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Vector3, emissive: float = 0.0) -> void:
	tri_cw(a, b, c, color, emissive)
	tri_cw(a, c, d, color, emissive)


func tri_vcol(a: Vector3, b: Vector3, c: Vector3, ca: Vector3, cb: Vector3, cc: Vector3, emissive: float = 0.0, forced_normal: Vector3 = Vector3.ZERO) -> void:
	var n: Vector3
	if forced_normal.length_squared() > 1e-6:
		n = forced_normal.normalized()
	else:
		n = NLTypes.safe_normalize((b - a).cross(c - a), Vector3.UP)

	var uv := Vector2(emissive, 0.0)
	if (b - a).cross(c - a).dot(n) > 0.0:
		positions.append(a)
		positions.append(c)
		positions.append(b)
		colors.append(Color(ca.x, ca.y, ca.z, 1.0))
		colors.append(Color(cc.x, cc.y, cc.z, 1.0))
		colors.append(Color(cb.x, cb.y, cb.z, 1.0))
	else:
		positions.append(a)
		positions.append(b)
		positions.append(c)
		colors.append(Color(ca.x, ca.y, ca.z, 1.0))
		colors.append(Color(cb.x, cb.y, cb.z, 1.0))
		colors.append(Color(cc.x, cc.y, cc.z, 1.0))

	normals.append(n)
	normals.append(n)
	normals.append(n)
	uvs.append(uv)
	uvs.append(uv)
	uvs.append(uv)


func quad_vgrad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col_bot: Vector3, col_top: Vector3, emissive: float = 0.0, forced_normal: Vector3 = Vector3.ZERO) -> void:
	tri_vcol(a, b, c, col_bot, col_bot, col_top, emissive, forced_normal)
	tri_vcol(a, c, d, col_bot, col_top, col_top, emissive, forced_normal)


func tri_cw_mirror(a: Vector3, b: Vector3, c: Vector3, color: Vector3, emissive: float = 0.0) -> void:
	tri_cw(a, b, c, color, emissive)
	var ma := Vector3(-a.x, a.y, a.z)
	var mb := Vector3(-b.x, b.y, b.z)
	var mc := Vector3(-c.x, c.y, c.z)
	tri_cw(ma, mc, mb, color, emissive)


func quad_cw_mirror(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Vector3, emissive: float = 0.0) -> void:
	tri_cw_mirror(a, b, c, color, emissive)
	tri_cw_mirror(a, c, d, color, emissive)


func box(cx: float, cy: float, cz: float, hx: float, hy: float, hz: float, color: Vector3, emissive: float = 0.0) -> void:
	var v0 := Vector3(cx - hx, cy - hy, cz - hz)
	var v1 := Vector3(cx + hx, cy - hy, cz - hz)
	var v2 := Vector3(cx + hx, cy + hy, cz - hz)
	var v3 := Vector3(cx - hx, cy + hy, cz - hz)
	var v4 := Vector3(cx - hx, cy - hy, cz + hz)
	var v5 := Vector3(cx + hx, cy - hy, cz + hz)
	var v6 := Vector3(cx + hx, cy + hy, cz + hz)
	var v7 := Vector3(cx - hx, cy + hy, cz + hz)
	quad(v3, v2, v6, v7, color, emissive, Vector3.UP)
	quad(v0, v4, v5, v1, color, emissive, Vector3.DOWN)
	quad(v4, v7, v6, v5, color, emissive, Vector3.BACK)
	quad(v1, v2, v3, v0, color, emissive, Vector3.FORWARD)
	quad(v1, v5, v6, v2, color, emissive, Vector3.RIGHT)
	quad(v0, v3, v7, v4, color, emissive, Vector3.LEFT)


func tower_box(cx: float, y_bot: float, y_top: float, cz: float, hx: float, hz: float, wall_color: Vector3, roof_trim_color: Variant = null) -> void:
	var v0 := Vector3(cx - hx, y_bot, cz - hz)
	var v1 := Vector3(cx + hx, y_bot, cz - hz)
	var v2 := Vector3(cx + hx, y_top, cz - hz)
	var v3 := Vector3(cx - hx, y_top, cz - hz)
	var v4 := Vector3(cx - hx, y_bot, cz + hz)
	var v5 := Vector3(cx + hx, y_bot, cz + hz)
	var v6 := Vector3(cx + hx, y_top, cz + hz)
	var v7 := Vector3(cx - hx, y_top, cz + hz)
	# Matte Roof
	quad(v3, v2, v6, v7, wall_color, -0.5, Vector3.UP)
	# 4 vertical facades tagged -1.0 for procedural lit windows
	quad(v4, v7, v6, v5, wall_color, -1.0, Vector3.BACK)
	quad(v1, v2, v3, v0, wall_color, -1.0, Vector3.FORWARD)
	quad(v1, v5, v6, v2, wall_color, -1.0, Vector3.RIGHT)
	quad(v0, v3, v7, v4, wall_color, -1.0, Vector3.LEFT)

	if roof_trim_color != null:
		var trim: Vector3 = roof_trim_color
		var t := 0.22
		var rim_y := y_top + t * 0.5
		box(cx, rim_y, cz - hz, hx + t, t * 0.5, t * 0.5, trim, 0.9)
		box(cx, rim_y, cz + hz, hx + t, t * 0.5, t * 0.5, trim, 0.9)
		box(cx - hx, rim_y, cz, t * 0.5, t * 0.5, hz + t, trim, 0.9)
		box(cx + hx, rim_y, cz, t * 0.5, t * 0.5, hz + t, trim, 0.9)


func to_mesh(scale_val: float = 1.0) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if positions.is_empty():
		return mesh
	var scaled_pos: PackedVector3Array
	if absf(scale_val - 1.0) > 1e-6:
		scaled_pos = PackedVector3Array()
		scaled_pos.resize(positions.size())
		for i in positions.size():
			scaled_pos[i] = positions[i] * scale_val
	else:
		scaled_pos = positions

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = scaled_pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func build_thruster_jet(w: float, h: float, length: float, color: Vector3) -> ArrayMesh:
	var g := GeoBuilder.new()
	var f0 := Vector3(-w, -h, 0.0)
	var f1 := Vector3(w, -h, 0.0)
	var f2 := Vector3(w, h, 0.0)
	var f3 := Vector3(-w, h, 0.0)
	var tip := Vector3(0.0, 0.0, -length)
	g.tri_cw(f0, f1, tip, color, 1.0)
	g.tri_cw(f1, f2, tip, color, 1.0)
	g.tri_cw(f2, f3, tip, color, 1.0)
	g.tri_cw(f3, f0, tip, color, 1.0)
	return g.to_mesh()


static func build_octahedron(rx: float, ry: float, rz: float, color: Vector3, emissive: float = 1.0) -> ArrayMesh:
	var g := GeoBuilder.new()
	var top := Vector3(0.0, ry, 0.0)
	var bot := Vector3(0.0, -ry, 0.0)
	var ring := [
		Vector3(rx, 0.0, 0.0),
		Vector3(0.0, 0.0, rz),
		Vector3(-rx, 0.0, 0.0),
		Vector3(0.0, 0.0, -rz),
	]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		g.tri_cw(top, a, b, color, emissive)
		g.tri_cw(bot, b, a, color, emissive)
	return g.to_mesh()


static func build_shield_mesh(rx: float, ry: float, rz: float) -> ArrayMesh:
	var g := GeoBuilder.new()
	var rings := 7
	var segs := 14
	var c := Vector3(0.22, 1.0, 0.62)
	for i in rings:
		var la0 := -PI * 0.5 + (float(i) / float(rings)) * PI
		var la1 := -PI * 0.5 + (float(i + 1) / float(rings)) * PI
		for j in segs:
			var lo0 := (float(j) / float(segs)) * TAU
			var lo1 := (float(j + 1) / float(segs)) * TAU
			var p00 := Vector3(cos(la0) * cos(lo0) * rx, sin(la0) * ry, cos(la0) * sin(lo0) * rz)
			var p01 := Vector3(cos(la0) * cos(lo1) * rx, sin(la0) * ry, cos(la0) * sin(lo1) * rz)
			var p11 := Vector3(cos(la1) * cos(lo1) * rx, sin(la1) * ry, cos(la1) * sin(lo1) * rz)
			var p10 := Vector3(cos(la1) * cos(lo0) * rx, sin(la1) * ry, cos(la1) * sin(lo0) * rz)
			g.quad(p00, p01, p11, p10, c, 1.0)
	return g.to_mesh()


static func build_disc_mesh(radius: float, color: Vector3, emissive: float = 0.6) -> ArrayMesh:
	var g := GeoBuilder.new()
	var segs := 12
	var center := Vector3.ZERO
	for i in segs:
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		g.tri(
			center,
			Vector3(cos(a0) * radius, 0.0, sin(a0) * radius),
			Vector3(cos(a1) * radius, 0.0, sin(a1) * radius),
			color,
			emissive,
			Vector3.UP
		)
	return g.to_mesh()


static func build_garage_pedestal() -> ArrayMesh:
	var g := GeoBuilder.new()
	var segs := 32
	var r_outer := 6.2
	var r_inner := 5.75
	var c_deck := Vector3(0.06, 0.05, 0.14)
	var c_ring_cyan := Vector3(0.10, 0.95, 1.00)
	var c_ring_mag := Vector3(1.00, 0.18, 0.78)
	var c_rib := Vector3(0.10, 0.08, 0.24)
	for i in segs:
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		g.tri(
			Vector3.ZERO,
			Vector3(c1 * r_inner, 0.0, s1 * r_inner),
			Vector3(c0 * r_inner, 0.0, s0 * r_inner),
			c_rib if (i % 4 == 0) else c_deck,
			-0.4,
			Vector3.UP
		)
		var ring_col := c_ring_cyan if (i % 2 == 0) else c_ring_mag
		g.quad(
			Vector3(c0 * r_inner, 0.03, s0 * r_inner),
			Vector3(c1 * r_inner, 0.03, s1 * r_inner),
			Vector3(c1 * r_outer, 0.03, s1 * r_outer),
			Vector3(c0 * r_outer, 0.03, s0 * r_outer),
			ring_col,
			0.95,
			Vector3.UP
		)
		g.quad(
			Vector3(c0 * r_outer, 0.03, s0 * r_outer),
			Vector3(c1 * r_outer, 0.03, s1 * r_outer),
			Vector3(c1 * (r_outer + 0.45), -0.9, s1 * (r_outer + 0.45)),
			Vector3(c0 * (r_outer + 0.45), -0.9, s0 * (r_outer + 0.45)),
			Vector3(0.03, 0.02, 0.08),
			-0.4
		)
	return g.to_mesh()


static func build_underglow_quad() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var pos := PackedVector3Array([
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, -1.0), Vector3(1.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, 1.0), Vector3(-1.0, 0.0, 1.0),
	])
	var nrm := PackedVector3Array([
		Vector3.UP, Vector3.UP, Vector3.UP,
		Vector3.UP, Vector3.UP, Vector3.UP,
	])
	var uv := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0),
		Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0),
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
