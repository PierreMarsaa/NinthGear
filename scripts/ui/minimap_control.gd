class_name MinimapControl
extends Control

## Live 2D Track Minimap rendered via Godot CanvasItem _draw().
## Exact 1-to-1 port of _renderMinimap from js/ui.js + styles.css.

var track: TrackRuntime = null
var ships: Array[ShipState] = []
var player_ship: ShipState = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_state(p_track: TrackRuntime, p_ships: Array[ShipState], p_player: ShipState) -> void:
	track = p_track
	ships = p_ships
	player_ship = p_player
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.TRANSPARENT
	sb.border_color = Color(0.098, 0.949, 1.0, 0.28)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.corner_detail = 6
	draw_style_box(sb, Rect2(Vector2.ZERO, size))

	if track == null or track.minimap_pts.is_empty():
		return

	var pad := 14.0
	var draw_w := w - pad * 2.0
	var draw_h := h - pad * 2.0
	var pts := track.minimap_pts

	var poly := PackedVector2Array()
	poly.resize(pts.size() + 1)
	for i in pts.size():
		poly[i] = Vector2(pad + float(pts[i]["u"]) * draw_w, pad + float(pts[i]["v"]) * draw_h)
	poly[pts.size()] = poly[0]

	var track_col: Color = track.theme.get("accent", Color("#19f2ff"))
	draw_polyline(poly, Color(0.098, 0.949, 1.0, 0.35), 5.0, true)
	draw_polyline(poly, track_col, 2.0, true)

	# Start/finish marker dot
	draw_rect(Rect2(poly[0] - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color("#ffffff"), true)

	# AI rivals first
	for s in ships:
		if s.is_player or s.eliminated:
			continue
		var mp := track.project_to_minimap(s.world_pos)
		var pos := Vector2(pad + mp.x * draw_w, pad + mp.y * draw_h)
		var col: Color = s.livery.get("hex", Color("#ff3870"))
		draw_circle(pos, 3.2, col)

	# Player dot on top (white core with crisp cyan stroke)
	if player_ship != null and not player_ship.eliminated:
		var mp := track.project_to_minimap(player_ship.world_pos)
		var p_pos := Vector2(pad + mp.x * draw_w, pad + mp.y * draw_h)
		draw_circle(p_pos, 5.2, Color("#ffffff"))
		draw_arc(p_pos, 5.2, 0.0, TAU, 18, Color("#19f2ff"), 2.0, true)
