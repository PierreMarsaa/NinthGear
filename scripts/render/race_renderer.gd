class_name RaceRenderer
extends Node3D

## Exact 1-to-1 port of Renderer3D from com_crabware_nitelore_galaxy_clone/js/renderer3d.js.
## Owns WorldEnvironment (ACES + HDR Bloom), sky shader, track/scenery meshes,
## pooled ships/thrusters/underglow/hazards/coins/sky-traffic, animated FinishScanBar,
## dynamic wingtip trails & sparks, race chase/tight/cockpit/attract camera, and 3D garage turntable.

var camera: Camera3D
var camera_mode: int = NLTypes.CameraViewMode.CHASE

var _world_env: WorldEnvironment
var _env: Environment
var _sky_mat: ShaderMaterial
var _post_layer: CanvasLayer
var _vignette_mat: ShaderMaterial

var _scene_shader: Shader
var _alpha_shader: Shader
var _add_shader: Shader
var _underglow_shader: Shader

var _scene_mat: ShaderMaterial
var _mist_mat: ShaderMaterial
var _beams_mat: ShaderMaterial
var _ghost_mat: ShaderMaterial
var _shield_mat: ShaderMaterial
var _veil_mat: ShaderMaterial
var _scanbar_mat: ShaderMaterial
var _trails_mat: ShaderMaterial
var _particles_mat: ShaderMaterial
var _jet_core_mat: ShaderMaterial
var _coin_mat: ShaderMaterial
var _oil_mat: ShaderMaterial
var _mine_mat: ShaderMaterial
var _missile_mat: ShaderMaterial
var _bolt_mat: ShaderMaterial

var _race_root: Node3D
var _garage_root: Node3D

var _track_inst: MeshInstance3D
var _scenery_inst: MeshInstance3D
var _mist_inst: MeshInstance3D
var _beams_inst: MeshInstance3D
var _veil_inst: MeshInstance3D
var _scanbar_inst: MeshInstance3D
var _trails_inst: MeshInstance3D
var _particles_inst: MeshInstance3D
var _ghost_inst: MeshInstance3D

var _garage_pedestal_inst: MeshInstance3D
var _garage_ship_inst: MeshInstance3D
var _garage_ship_mat: ShaderMaterial
var _garage_jet_l: MeshInstance3D
var _garage_jet_r: MeshInstance3D
var _garage_core_l: MeshInstance3D
var _garage_core_r: MeshInstance3D
var _garage_jet_mat: ShaderMaterial
var _garage_underglow_inst: MeshInstance3D
var _garage_underglow_mat: ShaderMaterial

var _prop_meshes: Dictionary = {}
var _ship_mesh_cache: Dictionary = {}
var _ship_pool: Array[Dictionary] = []
var _air_traffic_data: Array[Dictionary] = []
var _air_traffic_pool: Array[MeshInstance3D] = []
var _coin_pool: Array[MeshInstance3D] = []
var _oil_pool: Array[MeshInstance3D] = []
var _mine_pool: Array[MeshInstance3D] = []
var _missile_pool: Array[MeshInstance3D] = []
var _bolt_pool: Array[MeshInstance3D] = []

var _loaded_track_key: String = ""

var cam_pos: Vector3 = Vector3(0.0, 4.0, -10.0)
var cam_look: Vector3 = Vector3(0.0, 1.0, 10.0)
var cam_up: Vector3 = Vector3.UP
var cam_fov: float = NLTypes.CAMERA_BASE_FOV
var _cam_init: bool = false
var _cam_lat_smooth: float = 0.0
var _cam_height_smooth: float = 0.0
var _cam_dist_smooth: float = NLTypes.CAMERA_BASE_DIST

var _shake_time: float = 0.0
var _shake_mag: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_scene_shader = load("res://shaders/nitelore_scene.gdshader")
	_alpha_shader = load("res://shaders/nitelore_scene_alpha.gdshader")
	_add_shader = load("res://shaders/nitelore_scene_add.gdshader")
	_underglow_shader = load("res://shaders/nitelore_underglow.gdshader")
	var sky_shader: Shader = load("res://shaders/nitelore_sky.gdshader")

	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = sky_shader

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.tonemap_exposure = 1.0
	_env.glow_enabled = true
	_env.glow_normalized = false
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.glow_hdr_threshold = 1.0
	_env.glow_hdr_scale = 2.0
	_env.glow_intensity = 0.45 * 1.18
	_env.glow_strength = 0.85
	_env.glow_bloom = 0.0
	_env.set_glow_level(0, 0.0)
	_env.set_glow_level(1, 0.65)
	_env.set_glow_level(2, 0.72)
	_env.set_glow_level(3, 0.45)
	_env.set_glow_level(4, 0.88)
	_env.set_glow_level(5, 0.40)

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = _env
	add_child(_world_env)

	_post_layer = CanvasLayer.new()
	_post_layer.name = "PostVignetteLayer"
	_post_layer.layer = 5
	add_child(_post_layer)
	var vig_rect := ColorRect.new()
	vig_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = load("res://shaders/nitelore_post_vignette.gdshader")
	_vignette_mat.set_shader_parameter("u_boost", 0.0)
	vig_rect.material = _vignette_mat
	_post_layer.add_child(vig_rect)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.near = NLTypes.CAMERA_NEAR
	camera.far = NLTypes.CAMERA_FAR
	camera.fov = NLTypes.CAMERA_BASE_FOV
	camera.current = true
	add_child(camera)

	_init_materials()
	_init_props()
	_init_scene_nodes()


func _make_scene_mat(tint: Vector3 = Vector3.ONE, emi_boost: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _scene_shader
	m.set_shader_parameter("u_tint", tint)
	m.set_shader_parameter("u_emi_boost", emi_boost)
	return m


func _make_add_mat(alpha: float, emi_boost: float, tint: Vector3 = Vector3.ONE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _add_shader
	m.set_shader_parameter("u_alpha", alpha)
	m.set_shader_parameter("u_emi_boost", emi_boost)
	m.set_shader_parameter("u_tint", tint)
	return m


func _init_materials() -> void:
	_scene_mat = _make_scene_mat(Vector3.ONE, 0.0)

	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = _alpha_shader
	_mist_mat.set_shader_parameter("u_alpha", 0.26)
	_mist_mat.set_shader_parameter("u_tint", Vector3.ONE)

	_beams_mat = _make_add_mat(0.20, 0.35)
	_ghost_mat = _make_add_mat(0.36, 0.80, Vector3(0.35, 0.95, 1.0))
	_shield_mat = _make_add_mat(0.22, 0.75)
	_veil_mat = _make_add_mat(0.14, 0.30)
	_scanbar_mat = _make_add_mat(0.92, 0.30)
	_trails_mat = _make_add_mat(0.48, 0.30)
	_particles_mat = _make_add_mat(0.85, 0.30)

	_jet_core_mat = _make_scene_mat(Vector3.ONE, 0.85)
	_coin_mat = _make_scene_mat(Vector3.ONE, 0.20)
	_oil_mat = _make_scene_mat(Vector3.ONE, 0.0)
	_mine_mat = _make_scene_mat(Vector3.ONE, 0.40)
	_missile_mat = _make_scene_mat(Vector3.ONE, 0.60)
	_bolt_mat = _make_scene_mat(Vector3.ONE, 0.70)


func _init_props() -> void:
	_prop_meshes["coin"] = GeoBuilder.build_octahedron(0.85, 1.25, 0.40, Vector3(1.0, 0.86, 0.22), 1.0)
	_prop_meshes["missile"] = GeoBuilder.build_octahedron(0.38, 0.38, 2.0, Vector3(1.0, 0.26, 0.22), 1.0)
	_prop_meshes["bolt"] = GeoBuilder.build_octahedron(0.20, 0.20, 3.0, Vector3(0.30, 0.96, 1.0), 1.0)
	_prop_meshes["mine"] = GeoBuilder.build_octahedron(1.10, 1.00, 1.10, Vector3(1.0, 0.56, 0.12), 1.0)
	_prop_meshes["oil"] = GeoBuilder.build_disc_mesh(2.4, Vector3(0.46, 0.12, 0.70), 0.8)
	_prop_meshes["shield"] = GeoBuilder.build_shield_mesh(2.6, 1.5, 4.0)
	_prop_meshes["jet"] = GeoBuilder.build_thruster_jet(0.24, 0.16, 1.35, Vector3(1.0, 0.72, 0.25))
	_prop_meshes["jet_core"] = GeoBuilder.build_thruster_jet(0.14, 0.09, 0.90, Vector3(0.95, 0.99, 1.0))
	_prop_meshes["traffic"] = GeoBuilder.build_octahedron(1.6, 0.75, 4.2, Vector3(1.0, 0.92, 0.75), 1.0)
	_prop_meshes["underglow"] = GeoBuilder.build_underglow_quad()
	_prop_meshes["pedestal"] = GeoBuilder.build_garage_pedestal()


func _new_mesh_inst(parent: Node3D, inst_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = inst_name
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mesh != null:
		inst.mesh = mesh
	if mat != null:
		inst.material_override = mat
	parent.add_child(inst)
	return inst


func _init_scene_nodes() -> void:
	_race_root = Node3D.new()
	_race_root.name = "RaceRoot"
	add_child(_race_root)

	_scenery_inst = _new_mesh_inst(_race_root, "Scenery", null, _scene_mat)
	_track_inst = _new_mesh_inst(_race_root, "Track", null, _scene_mat)
	_mist_inst = _new_mesh_inst(_race_root, "Mist", null, _mist_mat)
	_beams_inst = _new_mesh_inst(_race_root, "Beams", null, _beams_mat)
	_veil_inst = _new_mesh_inst(_race_root, "FinishVeil", null, _veil_mat)
	_scanbar_inst = _new_mesh_inst(_race_root, "FinishScanBar", null, _scanbar_mat)
	_trails_inst = _new_mesh_inst(_race_root, "WingtipTrails", null, _trails_mat)
	_particles_inst = _new_mesh_inst(_race_root, "Particles", null, _particles_mat)
	_ghost_inst = _new_mesh_inst(_race_root, "GhostShip", null, _ghost_mat)
	_ghost_inst.visible = false

	# Pre-allocate 8 ship render rigs
	for i in 8:
		var s_mat := _make_scene_mat()
		var j_mat := _make_scene_mat(Vector3.ONE, 0.60)
		var ug_mat := ShaderMaterial.new()
		ug_mat.shader = _underglow_shader
		var ship_inst := _new_mesh_inst(_race_root, "Ship_%d" % i, null, s_mat)
		var jet_l := _new_mesh_inst(_race_root, "JetL_%d" % i, _prop_meshes["jet"], j_mat)
		var jet_r := _new_mesh_inst(_race_root, "JetR_%d" % i, _prop_meshes["jet"], j_mat)
		var core_l := _new_mesh_inst(_race_root, "CoreL_%d" % i, _prop_meshes["jet_core"], _jet_core_mat)
		var core_r := _new_mesh_inst(_race_root, "CoreR_%d" % i, _prop_meshes["jet_core"], _jet_core_mat)
		var shield_inst := _new_mesh_inst(_race_root, "Shield_%d" % i, _prop_meshes["shield"], _shield_mat)
		var ug_inst := _new_mesh_inst(_race_root, "Underglow_%d" % i, _prop_meshes["underglow"], ug_mat)
		for node: MeshInstance3D in [ship_inst, jet_l, jet_r, core_l, core_r, shield_inst, ug_inst]:
			node.visible = false
		_ship_pool.append({
			"ship": ship_inst,
			"jet_l": jet_l,
			"jet_r": jet_r,
			"core_l": core_l,
			"core_r": core_r,
			"shield": shield_inst,
			"underglow": ug_inst,
			"ship_mat": s_mat,
			"jet_mat": j_mat,
			"ug_mat": ug_mat,
		})

	# Garage showcase stage
	_garage_root = Node3D.new()
	_garage_root.name = "GarageRoot"
	_garage_root.visible = false
	add_child(_garage_root)

	_garage_pedestal_inst = _new_mesh_inst(_garage_root, "Pedestal", _prop_meshes["pedestal"], _scene_mat)
	_garage_ship_mat = _make_scene_mat(Vector3.ONE, 0.22)
	_garage_ship_inst = _new_mesh_inst(_garage_root, "GarageShip", null, _garage_ship_mat)
	_garage_jet_mat = _make_scene_mat(Vector3.ONE, 0.65)
	_garage_jet_l = _new_mesh_inst(_garage_root, "GarageJetL", _prop_meshes["jet"], _garage_jet_mat)
	_garage_jet_r = _new_mesh_inst(_garage_root, "GarageJetR", _prop_meshes["jet"], _garage_jet_mat)
	_garage_core_l = _new_mesh_inst(_garage_root, "GarageCoreL", _prop_meshes["jet_core"], _jet_core_mat)
	_garage_core_r = _new_mesh_inst(_garage_root, "GarageCoreR", _prop_meshes["jet_core"], _jet_core_mat)
	_garage_underglow_mat = ShaderMaterial.new()
	_garage_underglow_mat.shader = _underglow_shader
	_garage_underglow_inst = _new_mesh_inst(_garage_root, "GarageUnderglow", _prop_meshes["underglow"], _garage_underglow_mat)


func trigger_shake(mag: float, dur: float) -> void:
	_shake_mag = maxf(_shake_mag, mag)
	_shake_time = maxf(_shake_time, dur)


func reset_camera(_focus_ship: ShipState = null) -> void:
	_cam_init = false
	_shake_time = 0.0
	_shake_mag = 0.0


func _get_ship_mesh(spec: Dictionary, livery: Dictionary) -> ArrayMesh:
	var key := "%s:%s" % [String(spec["id"]), String(livery["id"])]
	if _ship_mesh_cache.has(key):
		return _ship_mesh_cache[key]
	var mesh := ShipMeshBuilder.build_ship_mesh(String(spec["variant"]), livery, NLTypes.VECTOR_SCALE)
	_ship_mesh_cache[key] = mesh
	return mesh


func _apply_theme_uniforms(theme: Dictionary, light_dir: Vector3) -> void:
	var sky_top: Vector3 = theme["sky"]
	var horizon: Vector3 = theme["horizon"]
	var mist: Vector3 = theme["mist"]
	var fog: Vector3 = theme["fog"]
	var win_a: Vector3 = theme["win_a"]
	var win_b: Vector3 = theme["win_b"]
	var win_c: Vector3 = theme["win_c"]

	_sky_mat.set_shader_parameter("u_sky_top", sky_top)
	_sky_mat.set_shader_parameter("u_horizon", horizon)
	_sky_mat.set_shader_parameter("u_mist", mist)

	for m: ShaderMaterial in [_scene_mat, _jet_core_mat, _coin_mat, _oil_mat, _mine_mat, _missile_mat, _bolt_mat, _garage_ship_mat, _garage_jet_mat]:
		m.set_shader_parameter("u_light_dir", light_dir)
		m.set_shader_parameter("u_fog_color", fog)
		m.set_shader_parameter("u_fog_start", NLTypes.FOG_START)
		m.set_shader_parameter("u_fog_end", NLTypes.FOG_END_BASE)
		m.set_shader_parameter("u_win_a", win_a)
		m.set_shader_parameter("u_win_b", win_b)
		m.set_shader_parameter("u_win_c", win_c)

	for rig in _ship_pool:
		var sm: ShaderMaterial = rig["ship_mat"]
		var jm: ShaderMaterial = rig["jet_mat"]
		sm.set_shader_parameter("u_light_dir", light_dir)
		sm.set_shader_parameter("u_fog_color", fog)
		sm.set_shader_parameter("u_fog_start", NLTypes.FOG_START)
		sm.set_shader_parameter("u_fog_end", NLTypes.FOG_END_BASE)
		sm.set_shader_parameter("u_win_a", win_a)
		sm.set_shader_parameter("u_win_b", win_b)
		sm.set_shader_parameter("u_win_c", win_c)
		jm.set_shader_parameter("u_light_dir", light_dir)
		jm.set_shader_parameter("u_fog_color", fog)
		jm.set_shader_parameter("u_fog_start", NLTypes.FOG_START)
		jm.set_shader_parameter("u_fog_end", NLTypes.FOG_END_BASE)

	for m_alpha: ShaderMaterial in [_mist_mat, _beams_mat, _ghost_mat, _shield_mat, _veil_mat, _scanbar_mat, _trails_mat, _particles_mat]:
		m_alpha.set_shader_parameter("u_fog_color", fog)
		m_alpha.set_shader_parameter("u_fog_start", NLTypes.FOG_START)
		m_alpha.set_shader_parameter("u_fog_end", NLTypes.FOG_END_BASE)

	for inst in _air_traffic_pool:
		var tm := inst.material_override as ShaderMaterial
		if tm != null:
			tm.set_shader_parameter("u_light_dir", light_dir)
			tm.set_shader_parameter("u_fog_color", fog)
			tm.set_shader_parameter("u_fog_start", NLTypes.FOG_START)
			tm.set_shader_parameter("u_fog_end", NLTypes.FOG_END_BASE)
			tm.set_shader_parameter("u_win_a", win_a)
			tm.set_shader_parameter("u_win_b", win_b)
			tm.set_shader_parameter("u_win_c", win_c)


func _basis_from_ruv(right: Vector3, up: Vector3, forward: Vector3) -> Basis:
	var u := NLTypes.safe_normalize(up, Vector3.UP)
	var f := NLTypes.safe_normalize(forward, Vector3(0.0, 0.0, 1.0))
	var x_axis := NLTypes.safe_normalize(u.cross(f), -right)
	u = NLTypes.safe_normalize(f.cross(x_axis), u)
	return Basis(x_axis, u, f)


func load_track(track: TrackRuntime) -> void:
	var key := "%s_%s" % [String(track.def["id"]), "M" if track.mirrored else "N"]
	if _loaded_track_key == key:
		return
	_loaded_track_key = key
	_cam_init = false

	var data := TrackMeshBuilder.build_all(track)
	_track_inst.mesh = data["track_mesh"]
	_scenery_inst.mesh = data["solid_scenery_mesh"]
	_mist_inst.mesh = data["mist_mesh"]
	_beams_inst.mesh = data["beams_mesh"]
	_air_traffic_data = data["air_traffic"]

	# Build static holographic FinishVeil inside Start/Finish gate
	var f_start := track.spline.frame_at(0.0)
	var hw := track.half_width
	var veil_g := GeoBuilder.new()
	var g_l0 := f_start.position + f_start.right * (-hw) + f_start.up * 0.2
	var g_r0 := f_start.position + f_start.right * hw + f_start.up * 0.2
	var g_r1 := f_start.position + f_start.right * hw + f_start.up * 7.1
	var g_l1 := f_start.position + f_start.right * (-hw) + f_start.up * 7.1
	veil_g.quad(g_l0, g_r0, g_r1, g_l1, Vector3(0.22, 0.78, 1.0), 0.45, -f_start.forward)
	_veil_inst.mesh = veil_g.to_mesh()

	# Pre-populate air traffic pool
	while _air_traffic_pool.size() < _air_traffic_data.size():
		var mat := _make_scene_mat(Vector3.ONE, 0.35)
		var inst := _new_mesh_inst(_race_root, "Traffic_%d" % _air_traffic_pool.size(), _prop_meshes["traffic"], mat)
		_air_traffic_pool.append(inst)
	for i in _air_traffic_pool.size():
		_air_traffic_pool[i].visible = i < _air_traffic_data.size()
		if i < _air_traffic_data.size():
			var mat := _air_traffic_pool[i].material_override as ShaderMaterial
			mat.set_shader_parameter("u_tint", _air_traffic_data[i]["color"])

	# Pre-populate coin pool
	while _coin_pool.size() < track.coins.size():
		var inst := _new_mesh_inst(_race_root, "Coin_%d" % _coin_pool.size(), _prop_meshes["coin"], _coin_mat)
		inst.visible = false
		_coin_pool.append(inst)


func _ensure_pool(pool: Array[MeshInstance3D], needed: int, prefix: String, mesh: Mesh, mat: Material) -> void:
	while pool.size() < needed:
		var inst := _new_mesh_inst(_race_root, "%s_%d" % [prefix, pool.size()], mesh, mat)
		inst.visible = false
		pool.append(inst)
	for i in range(needed, pool.size()):
		pool[i].visible = false


func _update_race_camera(focus_ship: ShipState, track: TrackRuntime, dt: float, is_attract: bool, time: float) -> void:
	if focus_ship == null:
		return
	var f := track.spline.frame_at(focus_ship.s)
	var speed_norm := clampf(focus_ship.speed / maxf(10.0, focus_ship.cruise_speed()), 0.0, 1.45)
	var boost_norm := focus_ship.boost_intensity

	if not _cam_init:
		_cam_lat_smooth = focus_ship.lateral
		_cam_height_smooth = focus_ship.height
		_cam_dist_smooth = NLTypes.CAMERA_BASE_DIST
		cam_up = f.up
		cam_fov = NLTypes.CAMERA_BASE_FOV
		_cam_init = true

	if is_attract:
		var orbit_ang := time * 0.28
		var dist := 13.5 + sin(time * 0.55) * 2.2
		var side_off := sin(orbit_ang) * 6.5
		var up_off := 4.2 + cos(time * 0.45) * 0.9
		_cam_height_smooth = lerpf(_cam_height_smooth, focus_ship.height * 0.65, NLTypes.damp(7.0, dt))
		var cam_s := focus_ship.s - dist
		var f_back := track.spline.frame_at(cam_s)
		cam_pos = track.spline.road_position(cam_s, focus_ship.lateral * 0.5 + side_off, NLTypes.HOVER_HEIGHT + _cam_height_smooth + up_off)
		cam_look = focus_ship.world_pos + f.forward * 14.0
		cam_up = NLTypes.safe_normalize(cam_up.lerp(f_back.up, NLTypes.damp(5.0, dt)), Vector3.UP)
		cam_fov = lerpf(cam_fov, 64.0 + speed_norm * 14.0, NLTypes.damp(6.0, dt))
		return

	if camera_mode == NLTypes.CameraViewMode.COCKPIT:
		cam_pos = focus_ship.world_pos + focus_ship.world_forward * 1.1 + focus_ship.world_up * 1.3
		cam_look = focus_ship.world_pos + f.forward * 42.0
		cam_up = NLTypes.safe_normalize(cam_up.lerp(f.up, NLTypes.damp(12.0, dt)), Vector3.UP)
		cam_fov = lerpf(cam_fov, NLTypes.CAMERA_BASE_FOV + 6.0 + speed_norm * 26.0 + boost_norm * 6.0, NLTypes.damp(7.0, dt))
		return

	var tight := camera_mode == NLTypes.CameraViewMode.TIGHT
	var target_dist := (7.2 if tight else NLTypes.CAMERA_BASE_DIST + 0.8) + speed_norm * NLTypes.CAMERA_SPEED_DIST + boost_norm * 1.5
	var cam_h := 2.45 if tight else NLTypes.CAMERA_HEIGHT + 0.65
	var look_ahead := 20.0 if tight else NLTypes.CAMERA_LOOK_AHEAD + 6.0

	_cam_dist_smooth = lerpf(_cam_dist_smooth, target_dist, NLTypes.damp(7.0, dt))
	_cam_lat_smooth = lerpf(_cam_lat_smooth, focus_ship.lateral - focus_ship.steer_smoothed * 0.55, NLTypes.damp(9.0, dt))
	_cam_height_smooth = lerpf(_cam_height_smooth, focus_ship.height * 0.72, NLTypes.damp(8.0, dt))
	var cam_lat_clamped := clampf(_cam_lat_smooth, -(track.half_width - 1.2), track.half_width - 1.2)
	var cam_s := focus_ship.s - _cam_dist_smooth
	var look_s := focus_ship.s + look_ahead
	var curl_focus := track.curl_at(focus_ship.s)

	if curl_focus > 0.002:
		var sf_cam := track.surface_frame_at(cam_s, cam_lat_clamped * 0.65, NLTypes.HOVER_HEIGHT + cam_h)
		var sf_look := track.surface_frame_at(look_s, focus_ship.lateral * 0.45, NLTypes.HOVER_HEIGHT + NLTypes.CAMERA_LOOK_HEIGHT)
		var sf_focus := track.surface_frame_at(focus_ship.s, focus_ship.lateral * 0.5, 0.0)
		cam_up = NLTypes.safe_normalize(cam_up.lerp(sf_focus["up"], NLTypes.damp(NLTypes.CAMERA_DAMP_RATE, dt)), Vector3.UP)
		cam_pos = sf_cam["position"]
		cam_look = sf_look["position"]
	else:
		var f_cam := track.spline.frame_at(cam_s)
		var cam_deck_lift := track.max_ramp_lift(cam_s)
		cam_up = NLTypes.safe_normalize(cam_up.lerp(f.up, NLTypes.damp(NLTypes.CAMERA_DAMP_RATE, dt)), Vector3.UP)
		cam_pos = f_cam.position + f_cam.right * cam_lat_clamped + f_cam.up * (NLTypes.HOVER_HEIGHT + maxf(cam_deck_lift, _cam_height_smooth) + cam_h)

		var f_look := track.spline.frame_at(look_s)
		var look_deck_lift := track.max_ramp_lift(look_s)
		cam_look = f_look.position + f_look.right * (focus_ship.lateral * 0.65) + f_look.up * (NLTypes.HOVER_HEIGHT + maxf(look_deck_lift, focus_ship.height * 0.5) + NLTypes.CAMERA_LOOK_HEIGHT)

	var target_fov := (
		NLTypes.CAMERA_BASE_FOV
		+ speed_norm * NLTypes.CAMERA_SPEED_FOV
		+ boost_norm * NLTypes.CAMERA_FLARE_FOV
		+ (NLTypes.CAMERA_AIRBORNE_FOV if focus_ship.airborne else 0.0)
	)
	cam_fov = lerpf(cam_fov, target_fov, NLTypes.damp(7.0, dt))

	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - dt)
		var m := _shake_mag * (_shake_time / 0.25)
		cam_pos += Vector3((_rng.randf() - 0.5) * m, (_rng.randf() - 0.5) * m, (_rng.randf() - 0.5) * m)


func _apply_camera() -> void:
	if camera == null:
		return
	camera.fov = cam_fov
	var dir := cam_look - cam_pos
	if dir.length_squared() < 1e-4:
		dir = Vector3(0.0, 0.0, 1.0)
	var fwd := dir.normalized()
	var up := cam_up.normalized()
	if absf(fwd.dot(up)) > 0.99:
		up = Vector3.RIGHT if absf(fwd.y) > 0.9 else Vector3.UP
	camera.look_at_from_position(cam_pos, cam_pos + fwd * 10.0, up)


func render_race(track: TrackRuntime, ships: Array[ShipState], combat: RaceCombat, focus_ship: ShipState, ghost_pos: Variant, time: float, dt: float, is_attract: bool = false) -> void:
	if track == null:
		return
	_race_root.visible = true
	_garage_root.visible = false

	load_track(track)
	_update_race_camera(focus_ship, track, dt, is_attract, time)
	_apply_camera()
	var cam_fwd := NLTypes.safe_normalize(cam_look - cam_pos, Vector3(0.0, 0.0, 1.0))
	_sky_mat.set_shader_parameter("u_yaw", atan2(cam_fwd.x, cam_fwd.z) / TAU)
	_sky_mat.set_shader_parameter("u_pitch", clampf(cam_fwd.y, -0.7, 0.7))
	_apply_theme_uniforms(track.theme, Vector3(0.35, 0.85, 0.38))
	var boost_level := focus_ship.boost_intensity if focus_ship != null else 0.0
	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("u_boost", boost_level)
	if _env != null:
		_env.glow_intensity = 0.45 * 1.18

	# 1. Animated distant flying sky-traffic
	for i in _air_traffic_data.size():
		var car := _air_traffic_data[i]
		var inst := _air_traffic_pool[i]
		var a := float(car["angle"]) + time * float(car["ang_speed"])
		var pos := Vector3(float(car["cx"]) + cos(a) * float(car["rad"]), float(car["y"]), float(car["cz"]) + sin(a) * float(car["rad"]))
		var dir := 1.0 if float(car["ang_speed"]) > 0.0 else -1.0
		var fwd := Vector3(-sin(a) * dir, 0.0, cos(a) * dir)
		var right := fwd.cross(Vector3.UP)
		inst.transform = Transform3D(_basis_from_ruv(right, Vector3.UP, fwd), pos)

	# 2. Collectible golden synth credits
	for i in track.coins.size():
		var c := track.coins[i]
		var inst := _coin_pool[i]
		if bool(c["collected"]):
			inst.visible = false
			continue
		var pos := track.spline.road_position(float(c["s"]), float(c["lateral"]), 1.7 + sin(time * 4.0 + float(i)) * 0.28)
		if pos.distance_to(cam_pos) > 480.0:
			inst.visible = false
			continue
		inst.visible = true
		var ang := time * 3.2 + float(i) * 0.7
		var fwd := Vector3(-sin(ang), 0.0, cos(ang))
		var right := Vector3(cos(ang), 0.0, sin(ang))
		inst.transform = Transform3D(_basis_from_ruv(right, Vector3.UP, fwd), pos)

	# 3. Combat hazards & projectiles
	_ensure_pool(_oil_pool, combat.oils.size(), "Oil", _prop_meshes["oil"], _oil_mat)
	for i in combat.oils.size():
		var oil := combat.oils[i]
		var f := track.spline.frame_at(float(oil["s"]))
		_oil_pool[i].visible = true
		_oil_pool[i].transform = Transform3D(_basis_from_ruv(f.right, f.up, f.forward), oil["world_pos"])

	_ensure_pool(_mine_pool, combat.mines.size(), "Mine", _prop_meshes["mine"], _mine_mat)
	for i in combat.mines.size():
		var mine := combat.mines[i]
		var pulse := 1.0 + sin(time * 12.0 + float(int(mine["id"]))) * 0.14
		_mine_pool[i].visible = true
		_mine_pool[i].transform = Transform3D(Basis.IDENTITY.scaled(Vector3(pulse, pulse, pulse)), mine["world_pos"])

	_ensure_pool(_missile_pool, combat.missiles.size(), "Missile", _prop_meshes["missile"], _missile_mat)
	for i in combat.missiles.size():
		var m := combat.missiles[i]
		var f := track.spline.frame_at(float(m["s"]))
		_missile_pool[i].visible = true
		_missile_pool[i].transform = Transform3D(_basis_from_ruv(f.right, f.up, f.forward), m["world_pos"])

	_ensure_pool(_bolt_pool, combat.bolts.size(), "Bolt", _prop_meshes["bolt"], _bolt_mat)
	for i in combat.bolts.size():
		var b := combat.bolts[i]
		var f := track.spline.frame_at(float(b["s"]))
		_bolt_pool[i].visible = true
		_bolt_pool[i].transform = Transform3D(_basis_from_ruv(f.right, f.up, f.forward), b["world_pos"])

	# 4. Hovercraft ships, twin thruster jets, emerald shields & radial underglow pools
	for i in _ship_pool.size():
		var rig := _ship_pool[i]
		if i >= ships.size():
			for k: String in ["ship", "jet_l", "jet_r", "core_l", "core_r", "shield", "underglow"]:
				(rig[k] as MeshInstance3D).visible = false
			continue

		var ship := ships[i]
		if ship.wreck_timer > 0.0 or ship.eliminated:
			for k: String in ["ship", "jet_l", "jet_r", "core_l", "core_r", "shield", "underglow"]:
				(rig[k] as MeshInstance3D).visible = false
			continue

		var cockpit_hide := (not is_attract) and ship == focus_ship and camera_mode == NLTypes.CameraViewMode.COCKPIT
		var ship_inst: MeshInstance3D = rig["ship"]
		var jet_l: MeshInstance3D = rig["jet_l"]
		var jet_r: MeshInstance3D = rig["jet_r"]
		var core_l: MeshInstance3D = rig["core_l"]
		var core_r: MeshInstance3D = rig["core_r"]
		var shield_inst: MeshInstance3D = rig["shield"]
		var ug_inst: MeshInstance3D = rig["underglow"]
		var ship_mat: ShaderMaterial = rig["ship_mat"]
		var jet_mat: ShaderMaterial = rig["jet_mat"]
		var ug_mat: ShaderMaterial = rig["ug_mat"]

		if cockpit_hide:
			for k: String in ["ship", "jet_l", "jet_r", "core_l", "core_r", "shield", "underglow"]:
				(rig[k] as MeshInstance3D).visible = false
			continue

		var basis := _basis_from_ruv(ship.world_right, ship.world_up, ship.world_forward)
		ship_inst.visible = true
		ship_inst.mesh = _get_ship_mesh(ship.spec, ship.livery)
		ship_inst.transform = Transform3D(basis, ship.world_pos)
		ship_mat.set_shader_parameter("u_tint", Vector3(1.8, 0.4, 0.4) if ship.hit_flash_timer > 0.0 else Vector3.ONE)
		ship_mat.set_shader_parameter("u_emi_boost", 0.15 + ship.boost_intensity * 0.35)

		# Sleek twin plasma thruster jets
		var speed_norm := clampf(ship.speed / maxf(10.0, ship.cruise_speed()), 0.15, 1.5)
		var jet_len := 0.45 + speed_norm * 0.40 + ship.boost_intensity * 1.15 + sin(time * 52.0 + ship.hover_phase) * 0.08
		var ex_x := ShipMeshBuilder.exhaust_offset_x(String(ship.spec["variant"]))
		var tail_base := ship.world_pos - ship.world_forward * 2.18
		var j_scale := basis.scaled(Vector3(0.85 + ship.boost_intensity * 0.25, 0.85 + ship.boost_intensity * 0.25, jet_len))
		var pos_l := tail_base - ship.world_right * ex_x
		var pos_r := tail_base + ship.world_right * ex_x
		jet_mat.set_shader_parameter("u_tint", ship.livery["exhaust"])
		jet_l.visible = true
		jet_r.visible = true
		core_l.visible = true
		core_r.visible = true
		jet_l.transform = Transform3D(j_scale, pos_l)
		jet_r.transform = Transform3D(j_scale, pos_r)
		core_l.transform = Transform3D(j_scale, pos_l)
		core_r.transform = Transform3D(j_scale, pos_r)

		# Active shield dome
		if ship.shield_timer > 0.0:
			var pulse := 1.0 + sin(time * 10.0) * 0.04
			shield_inst.visible = true
			shield_inst.transform = Transform3D(basis.scaled(Vector3(pulse, pulse, pulse)), ship.world_pos)
		else:
			shield_inst.visible = false

		# Signature soft neon underglow pool hugging the road surface
		if track.contains_gap(ship.s) != null:
			ug_inst.visible = false
		else:
			var sf := track.surface_frame_at(ship.s, ship.lateral, 0.09)
			var height_fade := maxf(0.15, 1.0 - ship.height * 0.12)
			var glow_col: Vector3 = ship.livery["exhaust"] if ship.boost_intensity > 0.4 else ship.livery["trim"]
			var ug_basis := _basis_from_ruv(sf["right"], sf["up"], sf["forward"]).scaled(Vector3(4.2, 1.0, 5.4))
			ug_inst.visible = true
			ug_inst.transform = Transform3D(ug_basis, sf["position"])
			ug_mat.set_shader_parameter("u_color", glow_col)
			ug_mat.set_shader_parameter("u_intensity", 0.68 * height_fade)

	# 5. Animated FinishScanBar inside Start/Finish gate
	var f_start := track.spline.frame_at(0.0)
	if f_start.position.distance_to(cam_pos) < 420.0:
		_veil_inst.visible = true
		var scan_h := 0.7 + (0.5 + 0.5 * sin(time * 2.6)) * 6.0
		var sb := GeoBuilder.new()
		var hw := track.half_width
		sb.quad(
			f_start.position + f_start.right * (-hw) + f_start.up * scan_h,
			f_start.position + f_start.right * hw + f_start.up * scan_h,
			f_start.position + f_start.right * hw + f_start.up * (scan_h + 0.28),
			f_start.position + f_start.right * (-hw) + f_start.up * (scan_h + 0.28),
			Vector3(0.65, 0.98, 1.0),
			1.0,
			-f_start.forward
		)
		_scanbar_inst.visible = true
		_scanbar_inst.mesh = sb.to_mesh()
	else:
		_veil_inst.visible = false
		_scanbar_inst.visible = false

	# 6. Time Attack Ghost Ship Hologram
	if ghost_pos != null and focus_ship != null:
		var gf := track.spline.frame_at(float(ghost_pos["s"]))
		var gp := track.spline.road_position(float(ghost_pos["s"]), float(ghost_pos["lateral"]), NLTypes.HOVER_HEIGHT + 0.1)
		_ghost_inst.visible = true
		_ghost_inst.mesh = _get_ship_mesh(focus_ship.spec, focus_ship.livery)
		_ghost_inst.transform = Transform3D(_basis_from_ruv(gf.right, gf.up, gf.forward), gp)
	else:
		_ghost_inst.visible = false

	# 7. Wingtip Neon Trails & 3D Particle Sparks
	_render_wingtip_trails(ships)
	_render_particles(combat.particles.particles)


func _render_wingtip_trails(ships: Array[ShipState]) -> void:
	var g := GeoBuilder.new()
	for ship in ships:
		if ship.wreck_timer > 0.0 or ship.eliminated or ship.trail_points.size() < 2:
			continue
		var pts := ship.trail_points
		var col: Vector3 = ship.livery["exhaust"] if ship.boost_intensity > 0.35 else ship.livery["trim"]
		var half_w := 0.045 + ship.boost_intensity * 0.055
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var fade := pow(float(i + 1) / float(pts.size()), 2.0)
			var c := col * fade
			var up_off := Vector3(0.0, half_w * fade, 0.0)
			for side: String in ["left", "right"]:
				var p0: Vector3 = a[side]
				var p1: Vector3 = b[side]
				g.quad(p0 - up_off, p0 + up_off, p1 + up_off, p1 - up_off, c, 1.0, Vector3.UP)
	if g.positions.size() > 0:
		_trails_inst.visible = true
		_trails_inst.mesh = g.to_mesh()
	else:
		_trails_inst.visible = false


func _render_particles(particles: Array[Dictionary]) -> void:
	if particles.is_empty():
		_particles_inst.visible = false
		return
	var g := GeoBuilder.new()
	for p in particles:
		var frac := clampf(float(p["life"]) / maxf(0.05, float(p["max_life"])), 0.0, 1.0)
		var s := float(p["size"]) * 0.36 * frac
		var p_pos: Vector3 = p["pos"]
		var to_cam := NLTypes.safe_normalize(cam_pos - p_pos, Vector3.BACK)
		var right := Vector3.UP.cross(to_cam)
		if right.length_squared() < 1e-4:
			right = Vector3.RIGHT
		right = right.normalized() * s
		var up := NLTypes.safe_normalize(to_cam.cross(right), Vector3.UP) * s
		var p_col: Vector3 = p["color"]
		var c := p_col * frac
		g.quad(p_pos - right, p_pos + up, p_pos + right, p_pos - up, c, 1.0, to_cam)
	if g.positions.size() > 0:
		_particles_inst.visible = true
		_particles_inst.mesh = g.to_mesh()
	else:
		_particles_inst.visible = false


func render_garage(spec: Dictionary, livery: Dictionary, theme: Dictionary, time: float) -> void:
	_race_root.visible = false
	_garage_root.visible = true

	var orbit := 0.65 + time * 0.38
	cam_pos = Vector3(sin(orbit) * 8.2, 3.2 + sin(time * 0.7) * 0.22, cos(orbit) * 8.2)
	cam_look = Vector3(0.0, 1.05, 0.0)
	cam_up = Vector3.UP
	cam_fov = 44.0
	_apply_camera()
	var cam_fwd := NLTypes.safe_normalize(cam_look - cam_pos, Vector3(0.0, 0.0, 1.0))
	_sky_mat.set_shader_parameter("u_yaw", atan2(cam_fwd.x, cam_fwd.z) / TAU)
	_sky_mat.set_shader_parameter("u_pitch", clampf(cam_fwd.y, -0.7, 0.7))
	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("u_boost", 0.0)
	if _env != null:
		_env.glow_intensity = 0.45 * 1.05

	var light_dir := Vector3(sin(orbit + 0.55) * 0.65, 0.82, cos(orbit + 0.55) * 0.65)
	_apply_theme_uniforms(theme, light_dir)

	var hover_y := 1.42 + sin(time * 3.0) * 0.12
	_garage_ship_inst.mesh = _get_ship_mesh(spec, livery)
	_garage_ship_inst.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1.08, 1.08, 1.08)), Vector3(0.0, hover_y, 0.0))

	var variant := String(spec["variant"])
	var ex_x := 0.96 if variant == "Fortress" else (0.42 if variant == "Needle" else 0.56)
	var jet_len := 0.55 + sin(time * 24.0) * 0.06
	var j_scale := Basis.IDENTITY.scaled(Vector3(0.88, 0.88, jet_len))
	_garage_jet_mat.set_shader_parameter("u_tint", livery["exhaust"])
	_garage_jet_l.transform = Transform3D(j_scale, Vector3(-ex_x, hover_y, -2.35))
	_garage_jet_r.transform = Transform3D(j_scale, Vector3(ex_x, hover_y, -2.35))
	_garage_core_l.transform = Transform3D(j_scale, Vector3(-ex_x, hover_y, -2.35))
	_garage_core_r.transform = Transform3D(j_scale, Vector3(ex_x, hover_y, -2.35))

	_garage_underglow_inst.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(3.8, 1.0, 4.6)), Vector3(0.0, 0.06, 0.0))
	_garage_underglow_mat.set_shader_parameter("u_color", livery["trim"])
	_garage_underglow_mat.set_shader_parameter("u_intensity", 0.42)
