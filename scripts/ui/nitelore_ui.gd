class_name NiteloreUI
extends CanvasLayer

## Complete Synthwave Glass UI, Top Bar, Modals, 3D Garage Overlay, Live HUD, & Touch Controls.
## Exact 1-to-1 Godot Control + CSS Shader port of index.html, styles.css, and js/ui.js.

const BG_DEEP := Color("#070316")
const GLASS := Color(0.043, 0.031, 0.110, 0.78)
const GLASS_STRONG := Color(0.039, 0.027, 0.102, 0.90)
const BORDER := Color(0.098, 0.949, 1.0, 0.28)
const CYAN := Color("#19f2ff")
const MAGENTA := Color("#ff2ec7")
const ORANGE := Color("#ff7324")
const EMERALD := Color("#38ff8f")
const GOLD := Color("#ffd447")
const DANGER := Color("#ff3852")
const PURPLE := Color("#c084fc")
const TEXT_COL := Color("#eef6ff")
const MUTED := Color("#9aa7c7")

var game: NiteloreGame = null
var active_modal: String = "main"
var track_select_mode: int = NLTypes.RaceMode.QUICK_RACE

var _font_ui: Font
var _font_mono: Font
var _font_body: Font
var _logo_tex: Texture2D
var _blur_shader: Shader
var _text_grad_shader: Shader
var _vignette_mat: ShaderMaterial
var _vig_opacity: float = 0.0
var _vig_target: float = 0.0

# Root screen containers
var _vignette_rect: ColorRect
var _top_bar_scrim: TextureRect
var _top_bar: Control
var _modal_main: Control
var _modal_cups: Control
var _modal_tracks: Control
var _overlay_garage: Control
var _modal_settings: Control
var _race_hud: Control
var _modal_pause: Control
var _modal_results: Control
var _touch_controls: Control

# Top bar refs
var _credits_lbl: Label
var _active_ship_dot: ColorRect
var _active_ship_lbl: Label
var _league_btns: Array[Button] = []
var _league_active_fill: Array[TextureRect] = []
var _mirror_btn: Button
var _music_btn: Button
var _sfx_btn: Button

# Dynamic lists & modal labels
var _cups_grid: GridContainer
var _tracks_title_lbl: Label
var _tracks_sub_lbl: Label
var _tracks_grid: GridContainer
var _garage_ship_list: VBoxContainer
var _garage_detail_box: VBoxContainer
var _garage_livery_grid: GridContainer
var _results_box: VBoxContainer

# Settings toggles
var _chk_auto_accel: CheckButton
var _chk_mirror: CheckButton
var _chk_music: CheckButton
var _chk_sfx: CheckButton

# In-race HUD refs
var _hud_pos: Label
var _hud_pos_total: Label
var _hud_lap: Label
var _hud_track_name: Label
var _hud_time: Label
var _hud_best_lap: Label
var _hud_toast_panel: PanelContainer
var _hud_toast_lbl: Label
var _hud_countdown: Label
var _cd_tween: Tween = null
var _hud_status_box: HFlowContainer
var _hud_hull_pct: Label
var _hud_hull_bar: ProgressBar
var _sb_hull_normal: StyleBoxTexture
var _sb_hull_low: StyleBoxTexture
var _hud_boost_pct: Label
var _hud_boost_bar: ProgressBar
var _sb_boost_normal: StyleBoxTexture
var _sb_boost_active: StyleBoxTexture
var _hud_item_panel: PanelContainer
var _hud_item_code: Label
var _hud_item_name: Label
var _hud_speed: Label
var _hud_speed_bar: ProgressBar
var _minimap: MinimapControl

var _toast_timer: float = 0.0
var _toast_style: StyleBoxFlat
var _item_box_style: StyleBoxFlat


func _ready() -> void:
	layer = 10
	_font_ui = load("res://assets/fonts/ChakraPetch-BoldItalic.ttf")
	_font_mono = load("res://assets/fonts/NovaMono-Regular.ttf")
	var body_sf := SystemFont.new()
	body_sf.font_names = PackedStringArray(["SF Pro Text", "Segoe UI", "Helvetica Neue", "Arial", "sans-serif"])
	_font_body = body_sf
	_logo_tex = load("res://assets/images/logo.png")
	_blur_shader = load("res://shaders/ui_glass_blur.gdshader")
	_text_grad_shader = load("res://shaders/ui_text_gradient.gdshader")
	_init_bar_styles()
	_build_ui()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _hud_toast_panel != null:
			_hud_toast_panel.visible = false
	if _vignette_mat != null and not is_equal_approx(_vig_opacity, _vig_target):
		var step := delta / 0.12
		_vig_opacity = move_toward(_vig_opacity, _vig_target, step)
		_vignette_mat.set_shader_parameter("u_opacity", _vig_opacity)


func bind_game(g: NiteloreGame) -> void:
	game = g
	refresh_header()
	on_state_change(game.state)


# =========================================================================
# StyleBox, Gradient, Frosted Glass & Control Builders
# =========================================================================
func _sb(bg: Color, border: Color = BORDER, bw: int = 1, radius: int = 12, pad_h: int = 12, pad_v: int = 8, shadow_col: Color = Color.TRANSPARENT, shadow_sz: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	if shadow_sz > 0:
		s.shadow_color = shadow_col
		s.shadow_size = shadow_sz
		s.shadow_offset = Vector2.ZERO
	return s


func _format_credits(amount: int) -> String:
	var neg := amount < 0
	var s := str(abs(amount))
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return ("-" + out) if neg else out


func _make_grad_tex(stops: Array, from_v: Vector2, to_v: Vector2, w: int = 256, h: int = 64) -> GradientTexture2D:
	var grad := Gradient.new()
	var offsets := PackedFloat32Array()
	var cols := PackedColorArray()
	for st in stops:
		offsets.append(float(st[0]))
		cols.append(st[1] as Color)
	grad.offsets = offsets
	grad.colors = cols
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = w
	tex.height = h
	tex.fill_from = from_v
	tex.fill_to = to_v
	return tex


func _init_bar_styles() -> void:
	var make_fill := func(stops: Array) -> StyleBoxTexture:
		var st := StyleBoxTexture.new()
		st.texture = _make_grad_tex(stops, Vector2(0.0, 0.5), Vector2(1.0, 0.5), 256, 16)
		return st

	_sb_hull_normal = make_fill.call([[0.0, Color("#10b981")], [1.0, EMERALD]])
	_sb_hull_low = make_fill.call([[0.0, Color("#dc2626")], [1.0, DANGER]])
	_sb_boost_normal = make_fill.call([[0.0, ORANGE], [1.0, GOLD]])
	_sb_boost_active = make_fill.call([[0.0, CYAN], [1.0, MAGENTA]])


func _attach_blur_bg(host: Control, radius: int, tint_a: Color = GLASS, tint_b: Color = GLASS, grad_mix: float = 0.0, blur_lod: float = 2.0) -> Panel:
	var mask := Panel.new()
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.show_behind_parent = true
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.add_theme_stylebox_override("panel", _sb(Color.WHITE, Color.TRANSPARENT, 0, radius, 0, 0))
	host.add_child(mask)

	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _blur_shader
	mat.set_shader_parameter("u_tint_a", tint_a)
	mat.set_shader_parameter("u_tint_b", tint_b)
	mat.set_shader_parameter("u_grad_mix", grad_mix)
	mat.set_shader_parameter("u_blur_lod", blur_lod)
	rect.material = mat
	mask.add_child(rect)
	return mask


func _lbl(txt: String, sz: int = 14, col: Color = TEXT_COL, mono: bool = false, hud_outline: bool = false, body: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	var fnt: Font = _font_mono if mono else (_font_body if body else _font_ui)
	l.add_theme_font_override("font", fnt)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if hud_outline:
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.06, 0.90))
		l.add_theme_constant_override("outline_size", 3)
	return l


func _make_grad_bar(w: int, h: int, fill_sb: StyleBox, initial_pct: float = 100.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = initial_pct
	pb.custom_minimum_size = Vector2(w, h)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.add_theme_stylebox_override("background", _sb(Color(1.0, 1.0, 1.0, 0.11), Color.TRANSPARENT, 0, 4, 0, 0))
	pb.add_theme_stylebox_override("fill", fill_sb)
	return pb


func _styled_btn(txt: String, bg: Color, border: Color, txt_col: Color = TEXT_COL, sz: int = 13, radius: int = 6, pad_h: int = 12, pad_v: int = 6, with_blur: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font_ui)
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_color_override("font_color", txt_col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", CYAN)
	b.add_theme_color_override("font_disabled_color", MUTED)
	if with_blur:
		_attach_blur_bg(b, radius, bg, bg, 0.0, 1.8)
		b.add_theme_stylebox_override("normal", _sb(Color.TRANSPARENT, border, 1, radius, pad_h, pad_v))
		b.add_theme_stylebox_override("hover", _sb(Color(1.0, 1.0, 1.0, 0.06), CYAN, 1, radius, pad_h, pad_v))
		b.add_theme_stylebox_override("pressed", _sb(Color(0.0, 0.0, 0.0, 0.18), MAGENTA, 1, radius, pad_h, pad_v))
	else:
		b.add_theme_stylebox_override("normal", _sb(bg, border, 1, radius, pad_h, pad_v))
		b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.08), CYAN, 1, radius, pad_h, pad_v))
		b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.12), border, 1, radius, pad_h, pad_v))
	return b


func _primary_btn(txt: String, sz: int = 14, pad_h: int = 18, pad_v: int = 9) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font_ui)
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_color_override("font_color", Color("#050210"))
	b.add_theme_color_override("font_hover_color", Color("#050210"))
	b.add_theme_color_override("font_pressed_color", Color("#050210"))
	b.add_theme_color_override("font_disabled_color", Color(0.55, 0.62, 0.72, 0.65))
	b.add_theme_stylebox_override("normal", _sb(Color.TRANSPARENT, Color.TRANSPARENT, 0, 7, pad_h, pad_v, Color(CYAN.r, CYAN.g, CYAN.b, 0.35), 14))
	b.add_theme_stylebox_override("hover", _sb(Color(1.0, 1.0, 1.0, 0.14), Color.TRANSPARENT, 0, 7, pad_h, pad_v, Color(CYAN.r, CYAN.g, CYAN.b, 0.50), 18))
	b.add_theme_stylebox_override("pressed", _sb(Color(0.0, 0.0, 0.0, 0.14), Color.TRANSPARENT, 0, 7, pad_h, pad_v, Color(CYAN.r, CYAN.g, CYAN.b, 0.25), 10))
	b.add_theme_stylebox_override("disabled", _sb(Color(0.18, 0.22, 0.34, 0.7), Color.TRANSPARENT, 0, 7, pad_h, pad_v))

	var mask := Panel.new()
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.show_behind_parent = true
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.add_theme_stylebox_override("panel", _sb(Color.WHITE, Color.TRANSPARENT, 0, 7, 0, 0))
	b.add_child(mask)

	var grad_rect := TextureRect.new()
	grad_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	grad_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grad_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad_rect.stretch_mode = TextureRect.STRETCH_SCALE
	grad_rect.texture = _make_grad_tex([[0.0, CYAN], [0.52, Color("#3b82f6")], [1.0, MAGENTA]], Vector2(0.0, 0.0), Vector2(1.0, 1.0), 256, 64)
	mask.add_child(grad_rect)
	return b


func _secondary_btn(txt: String, sz: int = 13, pad_h: int = 14, pad_v: int = 7) -> Button:
	return _styled_btn(txt, Color(0.086, 0.110, 0.220, 0.85), BORDER, TEXT_COL, sz, 7, pad_h, pad_v)


func _build_ui() -> void:
	# 0. Radial boost speed vignette (layer behind BackBufferCopy so UI never dims)
	_vignette_rect = ColorRect.new()
	_vignette_rect.name = "SpeedVignette"
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = load("res://shaders/speed_vignette.gdshader")
	_vignette_mat.set_shader_parameter("u_opacity", 0.0)
	_vignette_rect.material = _vignette_mat
	add_child(_vignette_rect)

	# Viewport buffer snapshot so every frosted glass panel blurs live 3D graphics cleanly
	var bbc := BackBufferCopy.new()
	bbc.name = "GlassBlurCopy"
	bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	bbc.rect = Rect2(0, 0, 2000, 2000)
	add_child(bbc)

	_build_race_hud()
	_build_main_modal()
	_build_garage_overlay()
	_build_cups_modal()
	_build_tracks_modal()
	_build_settings_modal()
	_build_pause_modal()
	_build_results_modal()
	_build_top_bar()


# =========================================================================
# Top Navigation & League Bar
# =========================================================================
func _build_top_bar() -> void:
	_top_bar_scrim = TextureRect.new()
	_top_bar_scrim.name = "TopBarScrim"
	_top_bar_scrim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar_scrim.offset_bottom = 76
	_top_bar_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_top_bar_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_top_bar_scrim.texture = _make_grad_tex([[0.0, Color(0.024, 0.012, 0.078, 0.90)], [1.0, Color(0.024, 0.012, 0.078, 0.0)]], Vector2(0.5, 0.0), Vector2(0.5, 1.0), 16, 64)
	add_child(_top_bar_scrim)

	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 20
	bar.offset_top = 12
	bar.offset_right = -20
	bar.offset_bottom = 50
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(bar)
	_top_bar = bar

	var left := HBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	bar.add_child(left)

	var cr_panel := PanelContainer.new()
	_attach_blur_bg(cr_panel, 6, GLASS, GLASS, 0.0, 1.8)
	cr_panel.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, Color(GOLD.r, GOLD.g, GOLD.b, 0.42), 1, 6, 13, 6))
	left.add_child(cr_panel)
	_credits_lbl = _lbl("300 CR", 13, GOLD, true)
	cr_panel.add_child(_credits_lbl)

	var ship_panel := PanelContainer.new()
	_attach_blur_bg(ship_panel, 6, GLASS, GLASS, 0.0, 1.8)
	ship_panel.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, BORDER, 1, 6, 13, 6))
	left.add_child(ship_panel)
	var ship_hb := HBoxContainer.new()
	ship_hb.add_theme_constant_override("separation", 8)
	ship_panel.add_child(ship_hb)
	_active_ship_dot = ColorRect.new()
	_active_ship_dot.custom_minimum_size = Vector2(10, 10)
	_active_ship_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_active_ship_dot.color = CYAN
	ship_hb.add_child(_active_ship_dot)
	_active_ship_lbl = _lbl("VECTOR", 13, TEXT_COL)
	ship_hb.add_child(_active_ship_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)

	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	bar.add_child(right)

	var league_panel := PanelContainer.new()
	_attach_blur_bg(league_panel, 6, GLASS, GLASS, 0.0, 1.8)
	league_panel.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, BORDER, 1, 6, 0, 0))
	league_panel.clip_contents = true
	right.add_child(league_panel)
	var league_hb := HBoxContainer.new()
	league_hb.add_theme_constant_override("separation", 0)
	league_panel.add_child(league_hb)
	_league_btns.clear()
	_league_active_fill.clear()
	for i in NLTypes.LEAGUE_NAMES.size():
		var idx: int = i
		var lb := Button.new()
		lb.text = NLTypes.LEAGUE_NAMES[i]
		lb.focus_mode = Control.FOCUS_NONE
		lb.add_theme_font_override("font", _font_ui)
		lb.add_theme_font_size_override("font_size", 13)
		lb.add_theme_color_override("font_color", MUTED)
		lb.add_theme_color_override("font_hover_color", Color.WHITE)
		lb.add_theme_color_override("font_pressed_color", Color.WHITE)
		lb.add_theme_stylebox_override("normal", _sb(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 12, 6))
		lb.add_theme_stylebox_override("hover", _sb(Color(1.0, 1.0, 1.0, 0.06), Color.TRANSPARENT, 0, 0, 12, 6))
		lb.add_theme_stylebox_override("pressed", _sb(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 12, 6))

		var fill := TextureRect.new()
		fill.set_anchors_preset(Control.PRESET_FULL_RECT)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.show_behind_parent = true
		fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fill.stretch_mode = TextureRect.STRETCH_SCALE
		fill.texture = _make_grad_tex([[0.0, Color(CYAN.r, CYAN.g, CYAN.b, 0.28)], [1.0, Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.28)]], Vector2(0.0, 0.0), Vector2(1.0, 1.0), 128, 32)
		fill.visible = false
		lb.add_child(fill)
		_league_active_fill.append(fill)

		lb.pressed.connect(func() -> void:
			if game != null:
				game.set_league(idx)
				refresh_header()
				if active_modal == "tracks":
					render_tracks()
				elif active_modal == "cups":
					render_cups()
				elif game.state == NLTypes.GameState.GARAGE:
					render_garage()
		)
		league_hb.add_child(lb)
		_league_btns.append(lb)

	_mirror_btn = _styled_btn("MIRROR: OFF", GLASS, BORDER, MUTED, 12, 6, 12, 6, true)
	_mirror_btn.pressed.connect(func() -> void:
		if game != null:
			game.set_mirrored(not game.mirrored)
			refresh_header()
			if active_modal == "tracks":
				render_tracks()
	)
	right.add_child(_mirror_btn)

	_music_btn = _styled_btn("MUSIC", GLASS, BORDER, MUTED, 12, 6, 12, 6, true)
	_music_btn.pressed.connect(func() -> void:
		if game != null:
			game.set_music_enabled(not bool(game.save["music_enabled"]))
			if game.audio != null:
				game.audio.play_ui_click()
			refresh_header()
	)
	right.add_child(_music_btn)

	_sfx_btn = _styled_btn("SFX", GLASS, BORDER, MUTED, 12, 6, 12, 6, true)
	_sfx_btn.pressed.connect(func() -> void:
		if game != null:
			game.set_sfx_enabled(not bool(game.save["sfx_enabled"]))
			if game.audio != null:
				game.audio.play_ui_click()
			refresh_header()
	)
	right.add_child(_sfx_btn)


# =========================================================================
# Main Title Screen (Left-aligned without box over horizontal scrim)
# =========================================================================
func _build_main_modal() -> void:
	var root := Control.new()
	root.name = "ModalMain"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root)
	_modal_main = root

	# Exact styles.css:195 linear-gradient(90deg, rgba(6,3,20,0.86) 0%, rgba(6,3,20,0.42) 48%, rgba(6,3,20,0.05) 100%)
	var scrim := TextureRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.texture = _make_grad_tex(
		[[0.0, Color(0.024, 0.012, 0.078, 0.86)], [0.48, Color(0.024, 0.012, 0.078, 0.42)], [1.0, Color(0.024, 0.012, 0.078, 0.05)]],
		Vector2(0.0, 0.5),
		Vector2(1.0, 0.5),
		256,
		16
	)
	root.add_child(scrim)

	# .title-panel (max-width 470px, no box border, anchored bottom-left)
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vb.offset_left = 36
	vb.offset_right = 506
	vb.offset_bottom = -34
	vb.offset_top = -615
	vb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_theme_constant_override("separation", 12)
	root.add_child(vb)

	# Brand lockup
	var lockup := HBoxContainer.new()
	lockup.add_theme_constant_override("separation", 16)
	vb.add_child(lockup)

	var logo_frame := PanelContainer.new()
	logo_frame.custom_minimum_size = Vector2(68, 68)
	logo_frame.clip_contents = true
	logo_frame.add_theme_stylebox_override("panel", _sb(Color.BLACK, CYAN, 2, 14, 0, 0, Color(CYAN.r, CYAN.g, CYAN.b, 0.45), 18))
	lockup.add_child(logo_frame)
	var logo_rect := TextureRect.new()
	logo_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	logo_rect.texture = _logo_tex
	logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	logo_frame.add_child(logo_rect)

	var title_vb := VBoxContainer.new()
	title_vb.add_theme_constant_override("separation", 2)
	lockup.add_child(title_vb)
	title_vb.add_child(_lbl("ANTI-GRAVITY CIRCUIT", 12, CYAN))

	var h1 := _lbl("NITELORE\nGALAXY", 44, Color.WHITE)
	h1.add_theme_constant_override("line_spacing", -6)
	var grad_mat := ShaderMaterial.new()
	grad_mat.shader = _text_grad_shader
	grad_mat.set_shader_parameter("u_height", 92.0)
	h1.material = grad_mat
	title_vb.add_child(h1)

	var desc := _lbl("120 Hz zero-G hovercraft racing across 12 lifted 3D circuits with 360° vertical loops, 700m corkscrews, 7 distinct ships, combat weapons, and live procedural synthwave audio.", 13, Color("#c7d4ee"), false, false, true)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)

	# Menu Grid: Hero full-width + 2-column GridContainer holding ALL 5 remaining buttons cleanly
	var gp_btn := _make_menu_card_btn(
		"GRAND PRIX CUPS",
		"3 CHAMPIONSHIPS • 4 RACES EACH • TROPHIES & CREDITS",
		true
	)
	gp_btn.pressed.connect(func() -> void:
		if game != null and game.audio != null:
			game.audio.play_ui_click()
		open_modal("cups")
	)
	vb.add_child(gp_btn)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)

	var add_item := func(title: String, sub: String, cb: Callable) -> void:
		var b := _make_menu_card_btn(title, sub, false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(cb)
		grid.add_child(b)

	add_item.call("QUICK RACE", "12 CIRCUITS • 6-SHIP COMBAT", func() -> void:
		open_track_select(NLTypes.RaceMode.QUICK_RACE)
	)
	add_item.call("TIME ATTACK", "GOLD / SILVER / BRONZE + GHOST", func() -> void:
		open_track_select(NLTypes.RaceMode.TIME_ATTACK)
	)
	add_item.call("ELIMINATION", "5 LAPS • SURVIVE THE CUT", func() -> void:
		open_track_select(NLTypes.RaceMode.ELIMINATION)
	)
	add_item.call("SHIP GARAGE", "7 HOVERCRAFT • 6 NEON LIVERIES", func() -> void:
		if game != null:
			if game.audio != null:
				game.audio.play_ui_click()
			game.enter_garage()
	)
	add_item.call("SETTINGS", "CONTROLS • AUDIO • FREE PLAY", func() -> void:
		if game != null and game.audio != null:
			game.audio.play_ui_click()
		open_modal("settings")
	)

	# .controls-strip with styled <kbd> pills
	var strip := HFlowContainer.new()
	strip.add_theme_constant_override("h_separation", 10)
	strip.add_theme_constant_override("v_separation", 6)
	vb.add_child(strip)
	var strip_items := [
		[["A", "D"], "STEER"],
		[["Q", "E"], "AIRBRAKES"],
		[["SPACE"], "BOOST"],
		[["F"], "WEAPON"],
		[["C"], "CAMERA"],
	]
	for item in strip_items:
		var grp := HBoxContainer.new()
		grp.add_theme_constant_override("separation", 3)
		strip.add_child(grp)
		var keys_arr: Array = item[0]
		for k in keys_arr:
			var kp := PanelContainer.new()
			kp.add_theme_stylebox_override("panel", _sb(Color(0.039, 0.055, 0.149, 0.7), Color(CYAN.r, CYAN.g, CYAN.b, 0.38), 1, 4, 6, 2))
			kp.add_child(_lbl(String(k), 11, CYAN, true))
			grp.add_child(kp)
		var act_l := _lbl(" " + String(item[1]), 11, MUTED, true)
		act_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grp.add_child(act_l)


func _make_menu_card_btn(title: String, sub: String, hero: bool) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 62 if hero else 58)

	if hero:
		_attach_blur_bg(btn, 8, Color(CYAN.r, CYAN.g, CYAN.b, 0.24), Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.24), 1.0, 2.0)
	else:
		_attach_blur_bg(btn, 8, GLASS, GLASS, 0.0, 2.0)

	var make_menu_sb := func(bg_tint: Color, brd: Color, shadow_col: Color = Color.TRANSPARENT, shadow_sz: int = 0) -> StyleBoxFlat:
		var s := _sb(bg_tint, brd, 1, 8, 16, 10, shadow_col, shadow_sz)
		s.border_width_left = 4 if hero else 3
		s.border_color = CYAN
		return s

	btn.add_theme_stylebox_override("normal", make_menu_sb.call(Color.TRANSPARENT, BORDER))
	btn.add_theme_stylebox_override("hover", make_menu_sb.call(Color(0.08, 0.10, 0.24, 0.35), CYAN, Color(CYAN.r, CYAN.g, CYAN.b, 0.30), 16))
	btn.add_theme_stylebox_override("pressed", make_menu_sb.call(Color(0.0, 0.0, 0.0, 0.25), MAGENTA, Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.25), 12))

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_right = -12
	box.offset_top = 6
	box.offset_bottom = -6
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	btn.add_child(box)

	var t := _lbl(title, 17, Color.WHITE)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(t)
	var s := _lbl(sub, 10, MUTED, false, false, true)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(s)

	btn.mouse_entered.connect(func() -> void:
		box.offset_left = 20
		box.offset_right = -8
	)
	btn.mouse_exited.connect(func() -> void:
		box.offset_left = 16
		box.offset_right = -12
	)
	return btn


# =========================================================================
# Centered Modal Backdrop Shell (with frosted backdrop blur)
# =========================================================================
func _create_backdrop_modal(modal_name: String, max_w: int, max_h: int) -> Dictionary:
	var bg := Control.new()
	bg.name = modal_name
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	add_child(bg)

	var blur := ColorRect.new()
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _blur_shader
	mat.set_shader_parameter("u_tint_a", Color(0.024, 0.012, 0.078, 0.72))
	mat.set_shader_parameter("u_tint_b", Color(0.024, 0.012, 0.078, 0.72))
	mat.set_shader_parameter("u_grad_mix", 0.0)
	mat.set_shader_parameter("u_blur_lod", 2.0)
	blur.material = mat
	bg.add_child(blur)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 58
	center.offset_left = 24
	center.offset_right = -24
	center.offset_bottom = -20
	bg.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(max_w, max_h)
	card.add_theme_stylebox_override("panel", _sb(GLASS_STRONG, BORDER, 1, 12, 24, 22, Color(CYAN.r, CYAN.g, CYAN.b, 0.16), 22))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	return {"backdrop": bg, "card": card, "vbox": vb}


func _add_modal_header(parent: VBoxContainer, title: String, sub: String, back_cb: Callable = Callable()) -> Dictionary:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	parent.add_child(hb)

	var tvb := VBoxContainer.new()
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tvb.add_theme_constant_override("separation", 2)
	hb.add_child(tvb)
	var h2 := _lbl(title, 26, Color.WHITE)
	tvb.add_child(h2)
	var sub_l := _lbl(sub, 12, CYAN)
	tvb.add_child(sub_l)

	if back_cb.is_valid():
		var back := _secondary_btn("← BACK", 13, 14, 7)
		back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		back.pressed.connect(back_cb)
		hb.add_child(back)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(CYAN.r, CYAN.g, CYAN.b, 0.2)
	parent.add_child(sep)

	return {"title": h2, "sub": sub_l}


# =========================================================================
# Grand Prix Cups Modal
# =========================================================================
func _build_cups_modal() -> void:
	var m := _create_backdrop_modal("ModalCups", 1040, 580)
	_modal_cups = m["backdrop"]
	var vb: VBoxContainer = m["vbox"]
	_add_modal_header(vb, "GRAND PRIX CUPS", "4-RACE CHAMPIONSHIP SERIES • POINTS: 10 / 6 / 4 / 3 / 2 / 1", func() -> void:
		if game != null and game.audio != null:
			game.audio.play_ui_click()
		open_modal("main")
	)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_cups_grid = GridContainer.new()
	_cups_grid.columns = 3
	_cups_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cups_grid.add_theme_constant_override("h_separation", 16)
	_cups_grid.add_theme_constant_override("v_separation", 16)
	scroll.add_child(_cups_grid)


func render_cups() -> void:
	if game == null:
		return
	for ch in _cups_grid.get_children():
		ch.queue_free()

	for cup in TrackLibrary.CUPS:
		var c_id := String(cup["id"])
		var c_key := "%s_%d" % [c_id, game.league]
		var trophies: Dictionary = game.save["cup_trophies"]
		var trophy := String(trophies.get(c_key, ""))
		var reward := roundi(float(cup["base_reward"]) * NLTypes.payout_scale(game.league))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _sb(Color(0.063, 0.055, 0.149, 0.88), BORDER, 1, 10, 0, 0))
		card.clip_contents = true
		_cups_grid.add_child(card)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 0)
		card.add_child(cvb)

		var poster_wrap := Control.new()
		poster_wrap.custom_minimum_size = Vector2(0, 132)
		poster_wrap.clip_contents = true
		cvb.add_child(poster_wrap)

		var poster := TextureRect.new()
		poster.set_anchors_preset(Control.PRESET_FULL_RECT)
		poster.texture = load(String(cup["poster"]))
		poster.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		poster.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		poster_wrap.add_child(poster)

		# Exact styles.css:457 vertical poster scrim
		var scrim := TextureRect.new()
		scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
		scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scrim.stretch_mode = TextureRect.STRETCH_SCALE
		scrim.texture = _make_grad_tex([[0.0, Color(0.031, 0.016, 0.094, 0.25)], [1.0, Color(0.047, 0.039, 0.125, 0.96)]], Vector2(0.5, 0.0), Vector2(0.5, 1.0), 16, 64)
		poster_wrap.add_child(scrim)

		var series_pill := PanelContainer.new()
		series_pill.set_anchors_preset(Control.PRESET_TOP_LEFT)
		series_pill.offset_left = 12
		series_pill.offset_top = 12
		series_pill.add_theme_stylebox_override("panel", _sb(Color(0.027, 0.016, 0.086, 0.78), Color(CYAN.r, CYAN.g, CYAN.b, 0.35), 1, 4, 8, 4))
		poster_wrap.add_child(series_pill)
		series_pill.add_child(_lbl(String(cup["series"]), 11, CYAN))

		if trophy != "":
			var mb := _make_medal_badge(trophy)
			mb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			mb.offset_right = -12
			mb.offset_top = 12
			poster_wrap.add_child(mb)

		var body_pad := MarginContainer.new()
		body_pad.add_theme_constant_override("margin_left", 16)
		body_pad.add_theme_constant_override("margin_right", 16)
		body_pad.add_theme_constant_override("margin_top", 14)
		body_pad.add_theme_constant_override("margin_bottom", 16)
		body_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cvb.add_child(body_pad)

		var bvb := VBoxContainer.new()
		bvb.add_theme_constant_override("separation", 10)
		body_pad.add_child(bvb)

		bvb.add_child(_lbl(String(cup["name"]), 20, TEXT_COL))
		var p_desc := _lbl(String(cup["description"]), 12, MUTED, false, false, true)
		p_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p_desc.custom_minimum_size = Vector2(0, 44)
		bvb.add_child(p_desc)

		var tracks_flow := HFlowContainer.new()
		tracks_flow.add_theme_constant_override("h_separation", 6)
		tracks_flow.add_theme_constant_override("v_separation", 6)
		bvb.add_child(tracks_flow)
		var track_ids: Array = cup["track_ids"]
		for idx in track_ids.size():
			var td := TrackLibrary.get_track_def(String(track_ids[idx]))
			var tp := PanelContainer.new()
			tp.add_theme_stylebox_override("panel", _sb(Color(CYAN.r, CYAN.g, CYAN.b, 0.09), Color(CYAN.r, CYAN.g, CYAN.b, 0.22), 1, 4, 7, 3))
			tp.add_child(_lbl("%d. %s" % [idx + 1, String(td["name"])], 11, Color("#cde8ff")))
			tracks_flow.add_child(tp)

		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bvb.add_child(spacer)

		var foot := HBoxContainer.new()
		bvb.add_child(foot)
		var rew_lbl := _lbl("1ST PRIZE: +%d CR" % reward, 12, GOLD, true)
		rew_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rew_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(rew_lbl)
		var race_btn := _primary_btn("RACE CUP", 13, 14, 7)
		race_btn.pressed.connect(func() -> void:
			if game != null:
				game.start_cup(c_id)
		)
		foot.add_child(race_btn)


# =========================================================================
# 12-Circuit Track Select Modal
# =========================================================================
func _build_tracks_modal() -> void:
	var m := _create_backdrop_modal("ModalTracks", 1040, 580)
	_modal_tracks = m["backdrop"]
	var vb: VBoxContainer = m["vbox"]
	var hdr := _add_modal_header(vb, "QUICK RACE", "SELECT CIRCUIT", func() -> void:
		if game != null and game.audio != null:
			game.audio.play_ui_click()
		open_modal("main")
	)
	_tracks_title_lbl = hdr["title"]
	_tracks_sub_lbl = hdr["sub"]

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_tracks_grid = GridContainer.new()
	_tracks_grid.columns = 3
	_tracks_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tracks_grid.add_theme_constant_override("h_separation", 12)
	_tracks_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_tracks_grid)


func render_tracks() -> void:
	if game == null:
		return
	var titles := {
		NLTypes.RaceMode.QUICK_RACE: ["QUICK RACE", "6-SHIP COMBAT CIRCUIT • CHOOSE YOUR TRACK"],
		NLTypes.RaceMode.TIME_ATTACK: ["TIME ATTACK", "SOLO GHOST TRIAL • BEAT GOLD / SILVER / BRONZE TARGETS"],
		NLTypes.RaceMode.ELIMINATION: ["ELIMINATION", "5 LAPS • LAST PILOT ELIMINATED EVERY LAP"],
	}
	var pair: Array = titles.get(track_select_mode, titles[NLTypes.RaceMode.QUICK_RACE])
	_tracks_title_lbl.text = String(pair[0])
	_tracks_sub_lbl.text = "%s (%s%s)" % [String(pair[1]), String(NLTypes.LEAGUE_NAMES[game.league]), " • MIRROR" if game.mirrored else ""]

	for ch in _tracks_grid.get_children():
		ch.queue_free()

	var m_scale := NLTypes.medal_scale(game.league)
	var best_times: Dictionary = game.save["best_times"]
	var medals: Dictionary = game.save["medals"]

	for td in TrackLibrary.TRACK_DEFS:
		var td_id := String(td["id"])
		var theme := TrackLibrary.get_zone_theme(String(td["zone"]))
		var accent: Color = theme.get("accent", CYAN)
		var r_key := game.record_key(td_id, game.league, game.mirrored)
		var best := float(best_times.get(r_key, 0.0))
		var medal := String(medals.get(r_key, ""))
		var gold_time := NLTypes.format_time(float(td["gold"]) * m_scale)

		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 128)
		var sb_n := _sb(Color(0.055, 0.047, 0.133, 0.85), Color(1.0, 1.0, 1.0, 0.14), 1, 9, 0, 0)
		sb_n.border_width_left = 3
		sb_n.border_color = Color(accent.r, accent.g, accent.b, 0.88)
		var sb_h := _sb(Color(accent.r, accent.g, accent.b, 0.12), CYAN, 1, 9, 0, 0, Color(CYAN.r, CYAN.g, CYAN.b, 0.22), 14)
		sb_h.border_width_left = 3
		btn.add_theme_stylebox_override("normal", sb_n)
		btn.add_theme_stylebox_override("hover", sb_h)
		btn.add_theme_stylebox_override("pressed", sb_h)
		btn.pressed.connect(func() -> void:
			if game != null:
				game.start_quick_race(td_id, track_select_mode)
		)
		_tracks_grid.add_child(btn)

		var pad := MarginContainer.new()
		pad.set_anchors_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_theme_constant_override("margin_left", 14)
		pad.add_theme_constant_override("margin_right", 14)
		pad.add_theme_constant_override("margin_top", 10)
		pad.add_theme_constant_override("margin_bottom", 10)
		btn.add_child(pad)

		var tvb := VBoxContainer.new()
		tvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tvb.add_theme_constant_override("separation", 5)
		pad.add_child(tvb)

		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tvb.add_child(top)
		var z_lbl := _lbl(String(theme["name"]), 11, CYAN)
		z_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		z_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(z_lbl)
		if medal != "":
			top.add_child(_make_medal_badge(medal))
		else:
			var d_lbl := _lbl("★".repeat(int(td["difficulty"])), 12, GOLD)
			d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top.add_child(d_lbl)

		var n_lbl := _lbl(String(td["name"]), 18, Color.WHITE)
		n_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tvb.add_child(n_lbl)

		var s_lbl := _lbl(String(td["subtitle"]), 11, MUTED, false, false, true)
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tvb.add_child(s_lbl)

		var tags := HBoxContainer.new()
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tags.add_theme_constant_override("separation", 6)
		tvb.add_child(tags)
		tags.add_child(_make_tag_pill("%d LAPS" % int(td["laps"]), false))
		if bool(td["has_loop"]):
			tags.add_child(_make_tag_pill("360° LOOP", true))
		if bool(td["has_corkscrew"]):
			tags.add_child(_make_tag_pill("CORKSCREW", true))

		var times := HBoxContainer.new()
		times.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tvb.add_child(times)
		var g_lbl := _lbl("GOLD %s" % gold_time, 11, MUTED, true)
		g_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		times.add_child(g_lbl)
		var b_lbl := _lbl("BEST %s" % NLTypes.format_time(best) if best > 0.0 else "NO RECORD", 11, CYAN if best > 0.0 else MUTED, true)
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		times.add_child(b_lbl)


func _make_tag_pill(txt: String, feat: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.20) if feat else Color(1.0, 1.0, 1.0, 0.07)
	p.add_theme_stylebox_override("panel", _sb(bg, Color.TRANSPARENT, 0, 4, 7, 2))
	var l := _lbl(txt, 10, Color("#ffb6ec") if feat else Color("#dbe7ff"))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


func _make_medal_badge(medal: String) -> PanelContainer:
	var col := GOLD if medal == "GOLD" else (Color("#e2e8f0") if medal == "SILVER" else Color("#fb923c"))
	var bg := Color(col.r, col.g, col.b, 0.22)
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _sb(bg, col, 1, 4, 7, 2))
	var l := _lbl(medal, 10, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


# =========================================================================
# 3D Ship Garage Overlay (Frosted Glass Columns + Open 3D Center)
# =========================================================================
func _build_garage_overlay() -> void:
	var root := HBoxContainer.new()
	root.name = "OverlayGarage"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 66
	root.offset_bottom = -22
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	root.visible = false
	add_child(root)
	_overlay_garage = root

	# Left column: 7 hovercraft list + menu/race buttons
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(310, 0)
	_attach_blur_bg(left_panel, 12, GLASS, GLASS, 0.0, 2.2)
	left_panel.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, BORDER, 1, 12, 16, 16))
	root.add_child(left_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 12)
	left_panel.add_child(lvb)
	lvb.add_child(_lbl("HOVERCRAFT FLEET (7)", 14, CYAN))

	var ship_scroll := ScrollContainer.new()
	ship_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvb.add_child(ship_scroll)

	_garage_ship_list = VBoxContainer.new()
	_garage_ship_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_garage_ship_list.add_theme_constant_override("separation", 7)
	ship_scroll.add_child(_garage_ship_list)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	lvb.add_child(actions)
	var back_btn := _secondary_btn("← MENU", 13, 14, 8)
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.pressed.connect(func() -> void:
		if game != null:
			if game.audio != null:
				game.audio.play_ui_click()
			var tid := String(game.track.def["id"]) if game.track != null else "neon_vale"
			game.start_attract_demo(tid)
			open_modal("main")
	)
	actions.add_child(back_btn)

	var race_btn := _primary_btn("RACE →", 13, 14, 8)
	race_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	race_btn.pressed.connect(func() -> void:
		if game != null:
			game.start_attract_demo("neon_vale")
			open_track_select(NLTypes.RaceMode.QUICK_RACE)
	)
	actions.add_child(race_btn)

	var center_gap := Control.new()
	center_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center_gap)

	# Right column: Detail + Stat bars + Neon Livery grid
	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(330, 0)
	_attach_blur_bg(right_panel, 12, GLASS, GLASS, 0.0, 2.2)
	right_panel.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, BORDER, 1, 12, 16, 16))
	root.add_child(right_panel)

	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 10)
	right_panel.add_child(rvb)

	_garage_detail_box = VBoxContainer.new()
	_garage_detail_box.add_theme_constant_override("separation", 10)
	rvb.add_child(_garage_detail_box)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvb.add_child(spacer)

	rvb.add_child(_lbl("NEON LIVERY", 14, CYAN))
	_garage_livery_grid = GridContainer.new()
	_garage_livery_grid.columns = 3
	_garage_livery_grid.add_theme_constant_override("h_separation", 7)
	_garage_livery_grid.add_theme_constant_override("v_separation", 7)
	rvb.add_child(_garage_livery_grid)


func render_garage() -> void:
	if game == null:
		return
	for ch in _garage_ship_list.get_children():
		ch.queue_free()

	var unlocked_list: Array = game.save["unlocked_ships"]
	var selected_id := String(game.save["selected_ship"])
	var preview_id := game.garage_preview_ship_id if game.garage_preview_ship_id != "" else selected_id

	for spec in ShipCatalog.get_all_specs():
		var sid := String(spec["id"])
		var unlocked := unlocked_list.has(sid)
		var is_selected := selected_id == sid
		var is_previewed := preview_id == sid
		var cost := int(spec["cost"])

		var bg := Color(CYAN.r, CYAN.g, CYAN.b, 0.16) if is_selected else (Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.12) if is_previewed else Color(0.063, 0.063, 0.157, 0.78))
		var brd := CYAN if is_selected else (MAGENTA if is_previewed else Color(0.58, 0.64, 0.72, 0.24))
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 50)
		btn.add_theme_stylebox_override("normal", _sb(bg, brd, 1, 7, 12, 8))
		btn.add_theme_stylebox_override("hover", _sb(Color(CYAN.r, CYAN.g, CYAN.b, 0.14), CYAN, 1, 7, 12, 8))
		btn.add_theme_stylebox_override("pressed", _sb(bg, CYAN, 1, 7, 12, 8))
		btn.pressed.connect(func() -> void:
			if game == null:
				return
			game.garage_preview_ship_id = sid
			if unlocked:
				game.select_ship(sid)
				refresh_header()
			render_garage()
		)
		_garage_ship_list.add_child(btn)

		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.offset_right = -12
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)

		var lbox := VBoxContainer.new()
		lbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbox.alignment = BoxContainer.ALIGNMENT_CENTER
		lbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbox)
		var nm := _lbl(String(spec["name"]), 16, Color.WHITE if unlocked else Color(0.82, 0.86, 0.96, 0.78))
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbox.add_child(nm)
		var tg := _lbl(String(spec["tagline"]), 10, MUTED)
		tg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbox.add_child(tg)

		var badge_txt := "EQUIPPED" if is_selected else ("OWNED" if unlocked else "%d CR" % cost)
		var badge_col := CYAN if is_selected else (EMERALD if unlocked else GOLD)
		var b_lbl := _lbl(badge_txt, 11, badge_col, true)
		b_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(b_lbl)

	_render_garage_detail(ShipCatalog.get_ship_spec(preview_id))

	for ch in _garage_livery_grid.get_children():
		ch.queue_free()
	var active_liv := String(game.save["selected_livery"])
	for liv in ShipCatalog.SHIP_LIVERIES:
		var lid := String(liv["id"])
		var lhex: Color = liv["hex"]
		var is_act := active_liv == lid
		var lb := Button.new()
		lb.focus_mode = Control.FOCUS_NONE
		lb.custom_minimum_size = Vector2(90, 38)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg_l := Color(lhex.r, lhex.g, lhex.b, 0.14) if is_act else Color(0.055, 0.059, 0.141, 0.8)
		lb.add_theme_stylebox_override("normal", _sb(bg_l, lhex if is_act else Color(0.58, 0.64, 0.72, 0.24), 1, 6, 8, 6))
		lb.add_theme_stylebox_override("hover", _sb(Color(lhex.r, lhex.g, lhex.b, 0.20), lhex, 1, 6, 8, 6))
		lb.pressed.connect(func() -> void:
			if game != null:
				game.select_livery(lid)
				render_garage()
				refresh_header()
		)
		_garage_livery_grid.add_child(lb)

		var hb := HBoxContainer.new()
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 8
		hb.offset_right = -6
		hb.add_theme_constant_override("separation", 6)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lb.add_child(hb)

		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.color = lhex
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(sw)

		var short_name := String(liv["name"]).split(" ")[0]
		var ln := _lbl(short_name, 11, Color.WHITE if is_act else Color("#cbd5e1"))
		ln.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ln)


func _render_garage_detail(spec: Dictionary) -> void:
	for ch in _garage_detail_box.get_children():
		ch.queue_free()

	var sid := String(spec["id"])
	var unlocked_list: Array = game.save["unlocked_ships"]
	var unlocked := unlocked_list.has(sid)
	var cost := int(spec["cost"])
	var can_buy := int(game.save["credits"]) >= cost

	var scale := NLTypes.speed_scale(game.league)
	var tuning: Dictionary = spec["tuning"]
	var bars: Dictionary = spec["bars"]
	var voice: Dictionary = spec["voice"]
	var cruise_kmh := roundi(float(spec["cruise_speed"]) * scale * 3.6)
	var boost_kmh := roundi(float(tuning["boost_ceiling"]) * scale * 3.6)

	var hdr := HBoxContainer.new()
	_garage_detail_box.add_child(hdr)
	var h_left := VBoxContainer.new()
	h_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(h_left)
	h_left.add_child(_lbl(String(spec["name"]), 28, Color.WHITE))
	h_left.add_child(_lbl("%s CHASSIS • %s" % [String(spec["variant"]).to_upper(), String(spec["tagline"])], 11, CYAN))

	var spec_pill := PanelContainer.new()
	spec_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spec_pill.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, BORDER, 1, 4, 7, 3))
	spec_pill.add_child(_lbl("%s SPEC" % String(NLTypes.LEAGUE_NAMES[game.league]), 11, MUTED))
	hdr.add_child(spec_pill)

	var desc := _lbl(String(spec["description"]), 12, Color("#c7d4ee"), false, false, true)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_garage_detail_box.add_child(desc)

	var stat_rows := [
		["TOP SPEED", int(bars["speed"]), CYAN],
		["HANDLING", int(bars["handling"]), EMERALD],
		["NITRO BOOST", int(bars["boost"]), ORANGE],
		["HULL ARMOR", int(bars["armor"]), PURPLE],
	]
	for sr in stat_rows:
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 8)
		_garage_detail_box.add_child(rh)
		var l_lbl := _lbl(String(sr[0]), 11, MUTED)
		l_lbl.custom_minimum_size = Vector2(88, 0)
		rh.add_child(l_lbl)

		var val := int(sr[1])
		var pb := _make_grad_bar(120, 7, _sb(sr[2] as Color, Color.TRANSPARENT, 0, 4, 0, 0), float(val))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(pb)

		var n_lbl := _lbl(str(val), 11, Color.WHITE, true)
		n_lbl.custom_minimum_size = Vector2(28, 0)
		n_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rh.add_child(n_lbl)

	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 8)
	sgrid.add_theme_constant_override("v_separation", 8)
	_garage_detail_box.add_child(sgrid)
	var cells := [
		["CRUISE", "%d KM/H" % cruise_kmh],
		["BOOST MAX", "%d KM/H" % boost_kmh],
		["BOOST DUR", "%.1fs" % float(tuning["boost_duration"])],
		["TURBINE", "%d Hz" % int(voice["base_hz"])],
	]
	for cell in cells:
		var cp := PanelContainer.new()
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp.add_theme_stylebox_override("panel", _sb(Color(0.039, 0.047, 0.118, 0.7), Color.TRANSPARENT, 0, 6, 9, 7))
		sgrid.add_child(cp)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 1)
		cp.add_child(cv)
		cv.add_child(_lbl(String(cell[0]), 10, MUTED))
		cv.add_child(_lbl(String(cell[1]), 13, CYAN, true))

	if not unlocked:
		var buy_txt := "UNLOCK %s FOR %d CR" % [String(spec["name"]), cost] if can_buy else "NEED %d CR (HAVE %d CR)" % [cost, int(game.save["credits"])]
		var buy_btn := _primary_btn(buy_txt, 13, 14, 9)
		buy_btn.disabled = not can_buy
		buy_btn.pressed.connect(func() -> void:
			if game != null and game.buy_ship(sid):
				render_garage()
				refresh_header()
				show_toast("%s UNLOCKED & EQUIPPED!" % String(spec["name"]), "good")
		)
		_garage_detail_box.add_child(buy_btn)


# =========================================================================
# Settings & Controls Modal
# =========================================================================
func _build_settings_modal() -> void:
	var m := _create_backdrop_modal("ModalSettings", 560, 520)
	_modal_settings = m["backdrop"]
	var vb: VBoxContainer = m["vbox"]
	_add_modal_header(vb, "SETTINGS & CONTROLS", "OFFLINE CLEAN BUILD • ZERO ADS / IAP", func() -> void:
		if game != null and game.audio != null:
			game.audio.play_ui_click()
		open_modal("main")
	)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	var svb := VBoxContainer.new()
	svb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svb.add_theme_constant_override("separation", 10)
	scroll.add_child(svb)

	var add_toggle_row := func(title: String, sub: String, cb: Callable) -> CheckButton:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _sb(Color(0.063, 0.063, 0.157, 0.8), Color(0.58, 0.64, 0.72, 0.2), 1, 8, 14, 10))
		svb.add_child(p)
		var hb := HBoxContainer.new()
		p.add_child(hb)
		var lvb := VBoxContainer.new()
		lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(lvb)
		lvb.add_child(_lbl(title, 13, TEXT_COL))
		lvb.add_child(_lbl(sub, 11, MUTED, false, false, true))
		var chk := CheckButton.new()
		chk.focus_mode = Control.FOCUS_NONE
		chk.toggled.connect(cb)
		hb.add_child(chk)
		return chk

	_chk_auto_accel = add_toggle_row.call("AUTO-ACCELERATE", "Continuous forward thrust (hold S / Down to brake)", func(on: bool) -> void:
		if game != null:
			game.set_auto_accel(on)
	)
	_chk_mirror = add_toggle_row.call("MIRROR MODE", "Flip all turns, loops, corkscrews, and pads horizontally", func(on: bool) -> void:
		if game != null:
			game.set_mirrored(on)
			refresh_header()
	)
	_chk_music = add_toggle_row.call("SYNTHWAVE MUSIC", "Procedural 128 BPM soundtrack", func(on: bool) -> void:
		if game != null:
			game.set_music_enabled(on)
			refresh_header()
	)
	_chk_sfx = add_toggle_row.call("ENGINE & COMBAT SFX", "Per-ship multi-harmonic EngineVoice & weapon DSP", func(on: bool) -> void:
		if game != null:
			game.set_sfx_enabled(on)
			refresh_header()
	)

	var free_p := PanelContainer.new()
	free_p.add_theme_stylebox_override("panel", _sb(Color(0.063, 0.063, 0.157, 0.8), Color(0.58, 0.64, 0.72, 0.2), 1, 8, 14, 10))
	svb.add_child(free_p)
	var fhb := HBoxContainer.new()
	free_p.add_child(fhb)
	var flvb := VBoxContainer.new()
	flvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fhb.add_child(flvb)
	flvb.add_child(_lbl("FREE PLAY GARAGE", 13, TEXT_COL))
	flvb.add_child(_lbl("Unlock all 7 hovercraft immediately for testing", 11, MUTED, false, false, true))
	var unlock_btn := _secondary_btn("UNLOCK ALL", 12, 12, 7)
	unlock_btn.pressed.connect(func() -> void:
		if game != null:
			game.unlock_all_ships()
			refresh_header()
			show_toast("ALL 7 HOVERCRAFT UNLOCKED!", "good")
	)
	fhb.add_child(unlock_btn)

	var kb_box := PanelContainer.new()
	kb_box.add_theme_stylebox_override("panel", _sb(Color(0.031, 0.039, 0.102, 0.7), Color(CYAN.r, CYAN.g, CYAN.b, 0.2), 1, 8, 14, 12))
	svb.add_child(kb_box)
	var kb_grid := GridContainer.new()
	kb_grid.columns = 2
	kb_grid.add_theme_constant_override("h_separation", 14)
	kb_grid.add_theme_constant_override("v_separation", 7)
	kb_box.add_child(kb_grid)
	var binds := [
		["A / D / ← / →", "Steer"],
		["W / ↑", "Throttle"],
		["S / ↓", "Aero Brake"],
		["Q / E", "L / R Airbrakes"],
		["SPACE / SHIFT", "Nitro Boost"],
		["F / X / ENTER", "Fire Weapon"],
		["C", "Cycle Camera"],
		["ESC / P", "Pause Race"],
	]
	for b in binds:
		var khb := HBoxContainer.new()
		khb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		khb.add_theme_constant_override("separation", 8)
		kb_grid.add_child(khb)
		khb.add_child(_lbl(String(b[0]), 12, CYAN, true))
		khb.add_child(_lbl(String(b[1]), 12, Color("#cbd5e1"), true))


func sync_settings_ui() -> void:
	if game == null:
		return
	if _chk_auto_accel != null:
		_chk_auto_accel.set_pressed_no_signal(bool(game.save["auto_accel"]))
	if _chk_mirror != null:
		_chk_mirror.set_pressed_no_signal(game.mirrored)
	if _chk_music != null:
		_chk_music.set_pressed_no_signal(bool(game.save["music_enabled"]))
	if _chk_sfx != null:
		_chk_sfx.set_pressed_no_signal(bool(game.save["sfx_enabled"]))


# =========================================================================
# In-Race Synthwave HUD + Minimap + Mobile Touch Overlay
# =========================================================================
func _build_race_hud() -> void:
	var hud := Control.new()
	hud.name = "RaceHud"
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_PASS
	hud.visible = false
	add_child(hud)
	_race_hud = hud

	# Top-Left: Position, Lap, Track Name
	var tl := VBoxContainer.new()
	tl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl.offset_left = 22
	tl.offset_top = 16
	tl.add_theme_constant_override("separation", 2)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tl)

	var pos_hb := HBoxContainer.new()
	pos_hb.add_theme_constant_override("separation", 6)
	pos_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(pos_hb)
	_hud_pos = _lbl("1ST", 54, Color.WHITE, false, true)
	pos_hb.add_child(_hud_pos)
	_hud_pos_total = _lbl("/ 6", 18, MUTED, false, true)
	_hud_pos_total.size_flags_vertical = Control.SIZE_SHRINK_END
	pos_hb.add_child(_hud_pos_total)

	_hud_lap = _lbl("LAP 1 / 3", 17, CYAN, false, true)
	tl.add_child(_hud_lap)
	_hud_track_name = _lbl("NEON VALE • F6000", 11, MUTED, false, true)
	tl.add_child(_hud_track_name)

	# Top-Center: Race Timer, Gold Secondary Line, Toast
	var tc := VBoxContainer.new()
	tc.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tc.offset_left = -210
	tc.offset_right = 210
	tc.offset_top = 14
	tc.alignment = BoxContainer.ALIGNMENT_CENTER
	tc.add_theme_constant_override("separation", 3)
	tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tc)

	_hud_time = _lbl("00:00.00", 28, TEXT_COL, true, true)
	_hud_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tc.add_child(_hud_time)
	_hud_best_lap = _lbl("COINS 0", 12, GOLD, true, true)
	_hud_best_lap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tc.add_child(_hud_best_lap)

	_hud_toast_panel = PanelContainer.new()
	_toast_style = _sb(Color(0.039, 0.031, 0.110, 0.86), CYAN, 1, 6, 14, 6)
	_hud_toast_panel.add_theme_stylebox_override("panel", _toast_style)
	_hud_toast_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hud_toast_panel.visible = false
	_hud_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc.add_child(_hud_toast_panel)
	_hud_toast_lbl = _lbl("", 13, TEXT_COL)
	_hud_toast_panel.add_child(_hud_toast_lbl)

	# Top-Right: Quick Buttons + Frosted 150x150 Minimap
	var tr := VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_right = -22
	tr.offset_left = -188
	tr.offset_top = 16
	tr.add_theme_constant_override("separation", 8)
	tr.mouse_filter = Control.MOUSE_FILTER_PASS
	hud.add_child(tr)

	var mini_btns := HBoxContainer.new()
	mini_btns.alignment = BoxContainer.ALIGNMENT_END
	mini_btns.add_theme_constant_override("separation", 6)
	tr.add_child(mini_btns)

	var cam_btn := _styled_btn("CAM [C]", GLASS, BORDER, Color.WHITE, 12, 5, 10, 5, true)
	cam_btn.pressed.connect(func() -> void:
		if game != null:
			game.cycle_camera()
	)
	mini_btns.add_child(cam_btn)

	var pause_btn := _styled_btn("PAUSE [P]", GLASS, BORDER, Color.WHITE, 12, 5, 10, 5, true)
	pause_btn.pressed.connect(func() -> void:
		if game != null:
			game.toggle_pause()
	)
	mini_btns.add_child(pause_btn)

	var mm_wrap := HBoxContainer.new()
	mm_wrap.alignment = BoxContainer.ALIGNMENT_END
	mm_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.add_child(mm_wrap)
	var mm_frame := PanelContainer.new()
	mm_frame.custom_minimum_size = Vector2(150, 150)
	_attach_blur_bg(mm_frame, 10, Color(0.031, 0.024, 0.094, 0.65), Color(0.031, 0.024, 0.094, 0.65), 0.0, 1.5)
	mm_frame.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, Color.TRANSPARENT, 0, 10, 0, 0))
	mm_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_wrap.add_child(mm_frame)
	_minimap = MinimapControl.new()
	_minimap.set_anchors_preset(Control.PRESET_FULL_RECT)
	mm_frame.add_child(_minimap)

	# Center: Countdown (with cdPop scale/alpha animation matching styles.css:960-986)
	_hud_countdown = _lbl("3", 112, Color.WHITE, false, true)
	_hud_countdown.set_anchors_preset(Control.PRESET_CENTER)
	_hud_countdown.offset_left = -200
	_hud_countdown.offset_right = 200
	_hud_countdown.offset_top = -120
	_hud_countdown.offset_bottom = 20
	_hud_countdown.pivot_offset = Vector2(200, 70)
	_hud_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_countdown.visible = false
	_hud_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_hud_countdown)

	# Bottom-Left: Status Badges + Individual .gauge-block cards
	var bl := VBoxContainer.new()
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.offset_left = 22
	bl.offset_bottom = -20
	bl.offset_top = -168
	bl.offset_right = 267
	bl.alignment = BoxContainer.ALIGNMENT_END
	bl.add_theme_constant_override("separation", 8)
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bl)

	_hud_status_box = HFlowContainer.new()
	_hud_status_box.add_theme_constant_override("h_separation", 6)
	_hud_status_box.add_theme_constant_override("v_separation", 4)
	_hud_status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(_hud_status_box)

	var make_gauge_block := func(title: String, init_pct_txt: String, fill_sb: StyleBox, init_val: float) -> Dictionary:
		var blk := PanelContainer.new()
		_attach_blur_bg(blk, 7, Color(0.031, 0.024, 0.094, 0.72), Color(0.031, 0.024, 0.094, 0.72), 0.0, 1.4)
		blk.add_theme_stylebox_override("panel", _sb(Color.TRANSPARENT, Color(CYAN.r, CYAN.g, CYAN.b, 0.25), 1, 7, 10, 6))
		bl.add_child(blk)
		var gvb := VBoxContainer.new()
		gvb.add_theme_constant_override("separation", 4)
		blk.add_child(gvb)
		var ghb := HBoxContainer.new()
		gvb.add_child(ghb)
		var tl_l := _lbl(title, 11, MUTED)
		tl_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ghb.add_child(tl_l)
		var pct_l := _lbl(init_pct_txt, 11, TEXT_COL, true)
		ghb.add_child(pct_l)
		var bar := _make_grad_bar(223, 9, fill_sb, init_val)
		gvb.add_child(bar)
		return {"pct": pct_l, "bar": bar}

	var hull_blk: Dictionary = make_gauge_block.call("HULL INTEGRITY", "100%", _sb_hull_normal, 100.0)
	_hud_hull_pct = hull_blk["pct"]
	_hud_hull_bar = hull_blk["bar"]

	var boost_blk: Dictionary = make_gauge_block.call("NITRO BOOST [SPACE]", "65%", _sb_boost_normal, 65.0)
	_hud_boost_pct = boost_blk["pct"]
	_hud_boost_bar = boost_blk["bar"]

	# Bottom-Center: Weapon Module
	var bc := CenterContainer.new()
	bc.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bc.offset_left = -90
	bc.offset_right = 90
	bc.offset_top = -94
	bc.offset_bottom = -20
	bc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bc)

	_hud_item_panel = PanelContainer.new()
	_hud_item_panel.custom_minimum_size = Vector2(162, 68)
	_attach_blur_bg(_hud_item_panel, 8, Color(0.031, 0.024, 0.094, 0.78), Color(0.031, 0.024, 0.094, 0.78), 0.0, 1.5)
	_item_box_style = _sb(Color.TRANSPARENT, Color(0.58, 0.64, 0.72, 0.30), 1, 8, 14, 7)
	_hud_item_panel.add_theme_stylebox_override("panel", _item_box_style)
	bc.add_child(_hud_item_panel)
	var ivb := VBoxContainer.new()
	ivb.alignment = BoxContainer.ALIGNMENT_CENTER
	ivb.add_theme_constant_override("separation", 2)
	_hud_item_panel.add_child(ivb)
	_hud_item_code = _lbl("---", 20, MUTED)
	_hud_item_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ivb.add_child(_hud_item_code)
	_hud_item_name = _lbl("NO ITEM [F]", 10, Color("#cbd5e1"))
	_hud_item_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ivb.add_child(_hud_item_name)

	# Bottom-Right: Speedometer + Gradient Bar + Hints
	var br := VBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.offset_right = -22
	br.offset_left = -330
	br.offset_bottom = -18
	br.offset_top = -132
	br.alignment = BoxContainer.ALIGNMENT_END
	br.add_theme_constant_override("separation", 6)
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(br)

	var spd_hb := HBoxContainer.new()
	spd_hb.alignment = BoxContainer.ALIGNMENT_END
	spd_hb.add_theme_constant_override("separation", 6)
	br.add_child(spd_hb)
	_hud_speed = _lbl("000", 62, Color.WHITE, true, true)
	spd_hb.add_child(_hud_speed)
	var unit_l := _lbl("KM/H", 14, CYAN, false, true)
	unit_l.size_flags_vertical = Control.SIZE_SHRINK_END
	spd_hb.add_child(unit_l)

	var sb_spd := StyleBoxTexture.new()
	sb_spd.texture = _make_grad_tex([[0.0, CYAN], [0.65, Color("#a855f7")], [1.0, MAGENTA]], Vector2(0.0, 0.5), Vector2(1.0, 0.5), 256, 16)
	_hud_speed_bar = _make_grad_bar(210, 7, sb_spd, 0.0)
	_hud_speed_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	br.add_child(_hud_speed_bar)

	var hints_l := _lbl("A/D STEER • Q/E AIRBRAKE • SPACE BOOST • F ITEM • C CAM", 10, Color(0.80, 0.84, 0.89, 0.72), true, true)
	hints_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br.add_child(hints_l)

	_build_touch_controls(hud)


func _build_touch_controls(hud: Control) -> void:
	var tc := Control.new()
	tc.name = "TouchControls"
	tc.set_anchors_preset(Control.PRESET_FULL_RECT)
	tc.mouse_filter = Control.MOUSE_FILTER_PASS
	tc.visible = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	hud.add_child(tc)
	_touch_controls = tc

	var bind_touch := func(txt: String, key: String, w: int) -> Button:
		var b := _styled_btn(txt, Color(0.039, 0.027, 0.102, 0.72), Color(CYAN.r, CYAN.g, CYAN.b, 0.45), TEXT_COL, 13, 14, 10, 10, true)
		b.custom_minimum_size = Vector2(w, 58)
		b.button_down.connect(func() -> void:
			if game != null:
				game.touch_input[key] = true
		)
		b.button_up.connect(func() -> void:
			if game != null:
				game.touch_input[key] = false
		)
		return b

	var left_hb := HBoxContainer.new()
	left_hb.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	left_hb.offset_left = 18
	left_hb.offset_bottom = -132
	left_hb.offset_top = -196
	left_hb.add_theme_constant_override("separation", 8)
	tc.add_child(left_hb)
	left_hb.add_child(bind_touch.call("AB L", "airbrake_left", 58))
	left_hb.add_child(bind_touch.call("◀", "left", 68))
	left_hb.add_child(bind_touch.call("▶", "right", 68))
	left_hb.add_child(bind_touch.call("AB R", "airbrake_right", 58))

	var right_hb := HBoxContainer.new()
	right_hb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_hb.offset_right = -18
	right_hb.offset_left = -180
	right_hb.offset_bottom = -132
	right_hb.offset_top = -196
	right_hb.alignment = BoxContainer.ALIGNMENT_END
	right_hb.add_theme_constant_override("separation", 8)
	tc.add_child(right_hb)
	right_hb.add_child(bind_touch.call("BOOST", "boost", 74))
	right_hb.add_child(bind_touch.call("FIRE", "fire", 74))


# =========================================================================
# Pause & Results Modals
# =========================================================================
func _build_pause_modal() -> void:
	var m := _create_backdrop_modal("ModalPause", 440, 290)
	_modal_pause = m["backdrop"]
	var vb: VBoxContainer = m["vbox"]
	_add_modal_header(vb, "RACE PAUSED", "PRESS ESC OR P TO RESUME")

	var resume := _primary_btn("RESUME RACE", 15, 20, 10)
	resume.pressed.connect(func() -> void:
		if game != null:
			game.toggle_pause()
	)
	vb.add_child(resume)

	var restart := _secondary_btn("RESTART CIRCUIT", 14, 18, 10)
	restart.pressed.connect(func() -> void:
		if game != null:
			game.restart_race()
	)
	vb.add_child(restart)

	var quit := _secondary_btn("QUIT TO MAIN MENU", 14, 18, 10)
	quit.pressed.connect(func() -> void:
		if game != null:
			var tid := String(game.track.def["id"]) if game.track != null else "neon_vale"
			game.start_attract_demo(tid)
			open_modal("main")
	)
	vb.add_child(quit)


func _build_results_modal() -> void:
	var m := _create_backdrop_modal("ModalResults", 860, 560)
	_modal_results = m["backdrop"]
	var vb: VBoxContainer = m["vbox"]

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_results_box = VBoxContainer.new()
	_results_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results_box.add_theme_constant_override("separation", 14)
	scroll.add_child(_results_box)


func render_results() -> void:
	if game == null or game.last_race_summary.is_empty():
		return
	for ch in _results_box.get_children():
		ch.queue_free()

	var r := game.last_race_summary
	var td: Dictionary = r["track"]
	var r_mode := int(r["mode"])
	var medal := String(r["medal"])
	var eliminated := bool(r["eliminated"])

	var title := ""
	if eliminated:
		title = "ELIMINATED"
	elif r_mode == NLTypes.RaceMode.TIME_ATTACK:
		title = "%s MEDAL!" % medal if medal != "" else "RUN COMPLETE"
	else:
		title = "%s PLACE" % NLTypes.ordinal(int(r["rank"]))

	var hdr := HBoxContainer.new()
	_results_box.add_child(hdr)
	var hvb := VBoxContainer.new()
	hvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hvb)
	hvb.add_child(_lbl("%s • %s%s" % [String(td["name"]), String(NLTypes.LEAGUE_NAMES[int(r["league"])]), " MIRROR" if bool(r["mirrored"]) else ""], 12, CYAN))
	hvb.add_child(_lbl(title, 38, Color.WHITE))

	var badges := HBoxContainer.new()
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badges.add_theme_constant_override("separation", 8)
	hdr.add_child(badges)
	if medal != "":
		badges.add_child(_make_medal_badge(medal))
	if bool(r["is_new_record"]):
		var rec := PanelContainer.new()
		rec.add_theme_stylebox_override("panel", _sb(Color(CYAN.r, CYAN.g, CYAN.b, 0.2), CYAN, 1, 4, 10, 4))
		rec.add_child(_lbl("NEW RECORD!", 12, CYAN))
		badges.add_child(rec)

	var stats_grid := GridContainer.new()
	stats_grid.columns = 4
	stats_grid.add_theme_constant_override("h_separation", 10)
	_results_box.add_child(stats_grid)
	var cr_total := int(r["earned_credits"]) + int(r["cup_bonus"])
	var summary_cells := [
		["TOTAL TIME", NLTypes.format_time(float(r["finish_time"])), Color.WHITE],
		["BEST LAP", NLTypes.format_time(float(r["best_lap"])), Color.WHITE],
		["TOP SPEED", "%d KM/H" % int(r["top_speed_kmh"]), Color.WHITE],
		["CREDITS EARNED", "+%d CR" % cr_total, GOLD],
	]
	for sc in summary_cells:
		var sp := PanelContainer.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.add_theme_stylebox_override("panel", _sb(Color(0.059, 0.063, 0.157, 0.85), Color(CYAN.r, CYAN.g, CYAN.b, 0.22), 1, 8, 12, 10))
		stats_grid.add_child(sp)
		var svb := VBoxContainer.new()
		svb.add_theme_constant_override("separation", 2)
		sp.add_child(svb)
		svb.add_child(_lbl(String(sc[0]), 10, MUTED))
		svb.add_child(_lbl(String(sc[1]), 18, sc[2], true))

	if r_mode == NLTypes.RaceMode.TIME_ATTACK:
		var targets: Dictionary = r["medal_targets"]
		var mb := PanelContainer.new()
		mb.add_theme_stylebox_override("panel", _sb(Color(0.059, 0.063, 0.157, 0.85), BORDER, 1, 8, 14, 12))
		_results_box.add_child(mb)
		var mhb := HBoxContainer.new()
		mhb.alignment = BoxContainer.ALIGNMENT_CENTER
		mhb.add_theme_constant_override("separation", 24)
		mb.add_child(mhb)
		mhb.add_child(_lbl("GOLD <= %s" % NLTypes.format_time(float(targets["gold"])), 13, GOLD, true))
		mhb.add_child(_lbl("SILVER <= %s" % NLTypes.format_time(float(targets["silver"])), 13, Color("#e2e8f0"), true))
		mhb.add_child(_lbl("BRONZE <= %s" % NLTypes.format_time(float(targets["bronze"])), 13, Color("#fb923c"), true))
	else:
		_results_box.add_child(_lbl("RACE CLASSIFICATION", 12, CYAN))
		var standings: Array = r["standings"]
		for st in standings:
			var row_p := PanelContainer.new()
			var me := bool(st["is_player"])
			row_p.add_theme_stylebox_override("panel", _sb(Color(CYAN.r, CYAN.g, CYAN.b, 0.14) if me else Color(1.0, 1.0, 1.0, 0.03), CYAN if me else Color.TRANSPARENT, 1 if me else 0, 6, 12, 6))
			_results_box.add_child(row_p)
			var rhb := HBoxContainer.new()
			row_p.add_child(rhb)
			var pos_l := _lbl(NLTypes.ordinal(int(st["rank"])), 13, CYAN if me else TEXT_COL)
			pos_l.custom_minimum_size = Vector2(56, 0)
			rhb.add_child(pos_l)
			var nm_l := _lbl(String(st["name"]), 13, TEXT_COL)
			nm_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rhb.add_child(nm_l)
			var sh_l := _lbl(String(st["ship_name"]), 12, MUTED)
			sh_l.custom_minimum_size = Vector2(140, 0)
			rhb.add_child(sh_l)
			var tm_txt := "OUT" if bool(st["eliminated"]) else NLTypes.format_time(float(st["time"]))
			rhb.add_child(_lbl(tm_txt, 13, TEXT_COL, true))

	var cup_scores: Array = r["cup_scores"]
	if not cup_scores.is_empty():
		_results_box.add_child(_lbl("%s STANDINGS (RACE %d/%d)" % [String(game.active_cup["name"]), int(r["cup_race_index"]) + 1, int(r["cup_total_races"])], 12, CYAN))
		for i in cup_scores.size():
			var cs: Dictionary = cup_scores[i]
			var me := bool(cs["is_player"])
			var cp := PanelContainer.new()
			cp.add_theme_stylebox_override("panel", _sb(Color(CYAN.r, CYAN.g, CYAN.b, 0.14) if me else Color(1.0, 1.0, 1.0, 0.03), CYAN if me else Color.TRANSPARENT, 1 if me else 0, 6, 12, 6))
			_results_box.add_child(cp)
			var chb := HBoxContainer.new()
			cp.add_child(chb)
			var pos_l := _lbl(NLTypes.ordinal(i + 1), 13, CYAN if me else TEXT_COL)
			pos_l.custom_minimum_size = Vector2(56, 0)
			chb.add_child(pos_l)
			var nm_l := _lbl(String(cs["name"]), 13, TEXT_COL)
			nm_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			chb.add_child(nm_l)
			var sh_l := _lbl(String(cs["ship_name"]), 12, MUTED)
			sh_l.custom_minimum_size = Vector2(120, 0)
			chb.add_child(sh_l)
			var lp_l := _lbl("+%d" % int(cs["last_points"]), 12, EMERALD, true)
			lp_l.custom_minimum_size = Vector2(56, 0)
			chb.add_child(lp_l)
			chb.add_child(_lbl("%d PTS" % int(cs["points"]), 13, GOLD, true))

	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	_results_box.add_child(acts)
	if not cup_scores.is_empty() and not bool(r["cup_finished"]):
		var nxt := _primary_btn("NEXT CIRCUIT →", 14, 18, 10)
		nxt.pressed.connect(func() -> void:
			if game != null:
				game.advance_cup_race()
		)
		acts.add_child(nxt)
	else:
		var rty := _primary_btn("RACE AGAIN", 14, 18, 10)
		rty.pressed.connect(func() -> void:
			if game != null:
				game.restart_race()
		)
		acts.add_child(rty)

	var mm := _secondary_btn("MAIN MENU", 14, 18, 10)
	mm.pressed.connect(func() -> void:
		if game != null:
			game.start_attract_demo(String(td["id"]))
			open_modal("main")
	)
	acts.add_child(mm)


# =========================================================================
# State Transitions, Modals, Header Refresh, Countdown Pop & HUD Update
# =========================================================================
func on_state_change(st: int) -> void:
	for ctrl: Control in [_modal_main, _modal_cups, _modal_tracks, _overlay_garage, _modal_settings, _modal_pause, _modal_results, _race_hud, _top_bar, _top_bar_scrim]:
		if ctrl != null:
			ctrl.visible = false
	refresh_header()

	if st == NLTypes.GameState.ATTRACT:
		_vig_target = 0.0
		_vig_opacity = 0.0
		_vignette_mat.set_shader_parameter("u_opacity", 0.0)
		_top_bar_scrim.visible = true
		_top_bar.visible = true
		open_modal("main" if active_modal == "none" else active_modal)
	elif st == NLTypes.GameState.GARAGE:
		_vig_target = 0.0
		_vig_opacity = 0.0
		_vignette_mat.set_shader_parameter("u_opacity", 0.0)
		_top_bar_scrim.visible = true
		_top_bar.visible = true
		_overlay_garage.visible = true
		render_garage()
	elif st == NLTypes.GameState.COUNTDOWN or st == NLTypes.GameState.RACING:
		active_modal = "none"
		_race_hud.visible = true
		if game != null and game.track != null:
			_hud_track_name.text = "%s • %s%s" % [String(game.track.def["name"]), String(NLTypes.LEAGUE_NAMES[game.league]), " [M]" if game.mirrored else ""]
	elif st == NLTypes.GameState.PAUSED:
		_race_hud.visible = true
		_modal_pause.visible = true
	elif st == NLTypes.GameState.FINISHED:
		_vig_target = 0.0
		_vig_opacity = 0.0
		_vignette_mat.set_shader_parameter("u_opacity", 0.0)
		_modal_results.visible = true
		render_results()


func open_modal(modal_name: String) -> void:
	active_modal = modal_name
	_modal_main.visible = modal_name == "main"
	_modal_cups.visible = modal_name == "cups"
	_modal_tracks.visible = modal_name == "tracks"
	_modal_settings.visible = modal_name == "settings"
	if modal_name == "cups":
		render_cups()
	elif modal_name == "tracks":
		render_tracks()
	elif modal_name == "settings":
		sync_settings_ui()


func open_track_select(p_mode: int) -> void:
	track_select_mode = p_mode
	if game != null and game.audio != null:
		game.audio.play_ui_click()
	open_modal("tracks")


func refresh_header() -> void:
	if game == null:
		return
	_credits_lbl.text = "%s CR" % _format_credits(int(game.save["credits"]))
	var ship := ShipCatalog.get_ship_spec(String(game.save["selected_ship"]))
	var liv := ShipCatalog.get_livery(String(game.save["selected_livery"]))
	_active_ship_dot.color = liv["hex"]
	_active_ship_lbl.text = String(ship["name"])

	for i in _league_btns.size():
		var active := i == game.league
		_league_active_fill[i].visible = active
		_league_btns[i].add_theme_color_override("font_color", Color.WHITE if active else MUTED)

	var m_on := game.mirrored
	_mirror_btn.text = "MIRROR: ON" if m_on else "MIRROR: OFF"
	_mirror_btn.add_theme_stylebox_override("normal", _sb(Color.TRANSPARENT, CYAN if m_on else Color(0.58, 0.64, 0.72, 0.30), 1, 6, 12, 6, Color(CYAN.r, CYAN.g, CYAN.b, 0.22) if m_on else Color.TRANSPARENT, 10 if m_on else 0))
	_mirror_btn.add_theme_color_override("font_color", CYAN if m_on else MUTED)

	var mus := bool(game.save["music_enabled"])
	_music_btn.add_theme_stylebox_override("normal", _sb(Color.TRANSPARENT, CYAN if mus else Color(0.58, 0.64, 0.72, 0.30), 1, 6, 12, 6, Color(CYAN.r, CYAN.g, CYAN.b, 0.22) if mus else Color.TRANSPARENT, 10 if mus else 0))
	_music_btn.add_theme_color_override("font_color", CYAN if mus else MUTED)

	var sfx := bool(game.save["sfx_enabled"])
	_sfx_btn.add_theme_stylebox_override("normal", _sb(Color.TRANSPARENT, CYAN if sfx else Color(0.58, 0.64, 0.72, 0.30), 1, 6, 12, 6, Color(CYAN.r, CYAN.g, CYAN.b, 0.22) if sfx else Color.TRANSPARENT, 10 if sfx else 0))
	_sfx_btn.add_theme_color_override("font_color", CYAN if sfx else MUTED)


func show_countdown(text: String) -> void:
	if _hud_countdown == null:
		return
	if _cd_tween != null and _cd_tween.is_valid():
		_cd_tween.kill()
	_hud_countdown.text = text
	_hud_countdown.add_theme_color_override("font_color", EMERALD if text == "GO!" else Color.WHITE)
	_hud_countdown.visible = true
	_hud_countdown.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_hud_countdown.scale = Vector2(1.65, 1.65)
	_cd_tween = create_tween()
	_cd_tween.set_parallel(true)
	_cd_tween.tween_property(_hud_countdown, "modulate:a", 1.0, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cd_tween.tween_property(_hud_countdown, "scale", Vector2(1.0, 1.0), 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cd_tween.chain().tween_interval(0.49)
	_cd_tween.chain().set_parallel(true)
	_cd_tween.tween_property(_hud_countdown, "modulate:a", 0.0, 0.17)
	_cd_tween.tween_property(_hud_countdown, "scale", Vector2(0.85, 0.85), 0.17)
	_cd_tween.chain().tween_callback(func() -> void:
		if _hud_countdown != null:
			_hud_countdown.visible = false
	)


func show_toast(msg: String, kind: String = "info") -> void:
	if _hud_toast_panel == null:
		return
	var col := CYAN
	var txt_col := TEXT_COL
	match kind:
		"good":
			col = EMERALD
			txt_col = Color("#7dffb6")
		"warn":
			col = ORANGE
			txt_col = Color("#ffb870")
		"danger":
			col = DANGER
			txt_col = Color("#ff8a99")
		"item":
			col = Color("#60a5fa")
			txt_col = Color("#93c5fd")
	_toast_style.border_color = col
	_hud_toast_lbl.text = msg
	_hud_toast_lbl.add_theme_color_override("font_color", txt_col)
	_hud_toast_panel.visible = true
	_toast_timer = 2.4


func update_hud(g: NiteloreGame) -> void:
	var p := g.player_ship
	if p == null:
		return

	var total_active := g.ships.size()
	if g.mode == NLTypes.RaceMode.ELIMINATION:
		total_active = 0
		for s in g.ships:
			if not s.eliminated:
				total_active += 1

	_hud_pos.text = NLTypes.ordinal(p.rank)
	_hud_pos_total.text = "/ %d" % total_active
	var lap_shown := mini(g.total_laps, maxi(1, p.lap))
	_hud_lap.text = "LAP %d / %d" % [lap_shown, g.total_laps]

	_hud_time.text = NLTypes.format_time(g.race_time)
	if is_finite(p.best_lap_time):
		_hud_best_lap.text = "BEST %s" % NLTypes.format_time(p.best_lap_time)
	elif g.mode == NLTypes.RaceMode.TIME_ATTACK and g.track != null:
		_hud_best_lap.text = "GOLD %s" % NLTypes.format_time(float(g.track.def["gold"]) * NLTypes.medal_scale(g.league))
	else:
		_hud_best_lap.text = "COINS %d" % p.coins_collected

	var kmh := p.speed_kmh()
	_hud_speed.text = "%03d" % kmh
	var speed_frac := clampf(p.speed / maxf(10.0, p.boost_ceiling()), 0.0, 1.0)
	_hud_speed_bar.value = speed_frac * 100.0

	var vig := clampf(p.boost_intensity * 0.65 + (0.25 if p.speed > p.cruise_speed() else 0.0), 0.0, 0.85)
	_vig_target = vig

	var hull_pct := roundi(p.energy * 100.0)
	_hud_hull_bar.value = clampf(p.energy * 100.0, 0.0, 100.0)
	_hud_hull_bar.add_theme_stylebox_override("fill", _sb_hull_low if hull_pct < 32 else _sb_hull_normal)
	_hud_hull_pct.text = "%d%%" % hull_pct

	var boost_pct := roundi(p.boost_meter * 100.0)
	_hud_boost_bar.value = clampf(p.boost_meter * 100.0, 0.0, 100.0)
	var boost_act := p.boost_timer > 0.0 or p.on_boost_pad
	_hud_boost_bar.add_theme_stylebox_override("fill", _sb_boost_active if boost_act else _sb_boost_normal)
	_hud_boost_pct.text = "BOOST!" if p.boost_timer > 0.0 else "%d%%" % boost_pct

	var meta: Dictionary = NLTypes.ITEM_META.get(p.held_item, NLTypes.ITEM_META[NLTypes.ItemKind.NONE])
	var armed := p.held_item != NLTypes.ItemKind.NONE or p.pulse_timer > 0.0
	var item_col: Color = meta["color"]
	_item_box_style.border_color = item_col if armed else Color(0.58, 0.64, 0.72, 0.30)
	_hud_item_code.text = "FIRING" if p.pulse_timer > 0.0 else String(meta["short"])
	_hud_item_code.add_theme_color_override("font_color", item_col if armed else MUTED)
	_hud_item_name.text = "PULSE %.1fs" % p.pulse_timer if p.pulse_timer > 0.0 else String(meta["name"])
	_hud_item_name.add_theme_color_override("font_color", Color("#cbd5e1"))

	for ch in _hud_status_box.get_children():
		ch.queue_free()
	if p.shield_timer > 0.0:
		_add_status_badge("SHIELD %.1fs" % p.shield_timer, EMERALD)
	if p.on_energy_strip:
		_add_status_badge("REPAIRING +", Color("#6ee7b7"))
	if p.draft_level > 0.25:
		_add_status_badge("SLIPSTREAM", CYAN)
	if p.airborne:
		_add_status_badge("AIRBORNE", GOLD)

	if _minimap != null:
		_minimap.update_state(g.track, g.ships, p)


func _add_status_badge(txt: String, col: Color) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _sb(Color(col.r, col.g, col.b, 0.22), col, 1, 4, 7, 2))
	p.add_child(_lbl(txt, 10, col))
	_hud_status_box.add_child(p)


func get_hud_snapshot() -> Dictionary:
	return {
		"state": game.state if game != null else -1,
		"credits": _credits_lbl.text if _credits_lbl != null else "",
		"active_ship": _active_ship_lbl.text if _active_ship_lbl != null else "",
		"pos": _hud_pos.text if _hud_pos != null else "",
		"pos_total": _hud_pos_total.text if _hud_pos_total != null else "",
		"lap": _hud_lap.text if _hud_lap != null else "",
		"track_name": _hud_track_name.text if _hud_track_name != null else "",
		"time": _hud_time.text if _hud_time != null else "",
		"speed": _hud_speed.text if _hud_speed != null else "",
		"hull": _hud_hull_pct.text if _hud_hull_pct != null else "",
		"boost": _hud_boost_pct.text if _hud_boost_pct != null else "",
		"item_code": _hud_item_code.text if _hud_item_code != null else "",
		"main_visible": _modal_main.visible if _modal_main != null else false,
		"cups_visible": _modal_cups.visible if _modal_cups != null else false,
		"tracks_visible": _modal_tracks.visible if _modal_tracks != null else false,
		"garage_visible": _overlay_garage.visible if _overlay_garage != null else false,
		"settings_visible": _modal_settings.visible if _modal_settings != null else false,
		"hud_visible": _race_hud.visible if _race_hud != null else false,
		"pause_visible": _modal_pause.visible if _modal_pause != null else false,
	}
