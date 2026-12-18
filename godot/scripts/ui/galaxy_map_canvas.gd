extends Control
class_name GalaxyMapCanvas

## Interactive 3D Holographic Cylinder Star Map Canvas for Project Najmafar (Godot 4.6)
## Inspired by astronomical "Nachbarschaft der Sonne" 3D polar-cylinder charts:
## - True 3D (x, y, z) star coordinates with vertical drop-lines to the equatorial polar disk (y = 0)
## - Left-drag to orbit/tilt 3D view, Right/Middle-drag to pan, Scroll/Pinch to zoom
## - Renders Sector 1 Lore Region territories (Big Trash, Jann-Imperium, INSAN-Zone, Vora'kith, Sternenfriedhof)

signal system_selected(sys_id: int)
signal system_activated(sys_id: int)

var star_entries: Array[Dictionary] = []
var entry_by_id: Dictionary = {}
var visible_ids_map: Dictionary = {}

var current_sys_id: int = 1
var selected_sys_id: int = 1
var hovered_sys_id: int = -1

# 3D Camera Orbit State
var cam_center: Vector3 = Vector3.ZERO
var cam_yaw: float = -0.34
var cam_pitch: float = 0.56 # ~32 deg elevated tilt (classic 3D cylinder chart angle)
var zoom_level: float = 1.0

var drag_mode: String = "" # "", "orbit", "pan"
var drag_moved_px: float = 0.0
var pulse_time: float = 0.0

const CYLINDER_RADIUS: float = 355.0
const CYLINDER_HALF_H: float = 78.0
const PERSPECTIVE_DIST: float = 920.0

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK

func _process(delta: float) -> void:
	if is_visible_in_tree():
		pulse_time += delta
		queue_redraw()

func setup_entries(entries: Array[Dictionary]) -> void:
	star_entries = entries
	entry_by_id.clear()
	for e in star_entries:
		var sid: int = int(e.get("id", -1))
		entry_by_id[sid] = e
	queue_redraw()

func set_filtered_ids(ids: Dictionary) -> void:
	visible_ids_map = ids
	queue_redraw()

func set_current_and_selected(cur_id: int, sel_id: int) -> void:
	current_sys_id = cur_id
	selected_sys_id = sel_id
	queue_redraw()

func set_selected_system(sys_id: int, pan_to: bool = false) -> void:
	selected_sys_id = sys_id
	if pan_to and entry_by_id.has(sys_id):
		var e: Dictionary = entry_by_id[sys_id]
		cam_center = Vector3(float(e.get("x", 0.0)), 0.0, float(e.get("z", 0.0)))
		if zoom_level < 1.30:
			zoom_level = 1.55
	queue_redraw()

func center_on_system(sys_id: int, target_zoom: float = -1.0) -> void:
	if entry_by_id.has(sys_id):
		var e: Dictionary = entry_by_id[sys_id]
		cam_center = Vector3(float(e.get("x", 0.0)), 0.0, float(e.get("z", 0.0)))
		if target_zoom > 0.0:
			zoom_level = clamp(target_zoom, 0.55, 7.0)
		queue_redraw()

func reset_full_galaxy_view() -> void:
	cam_center = Vector3.ZERO
	cam_yaw = -0.34
	cam_pitch = 0.56
	zoom_level = 1.0
	queue_redraw()

func get_scale_px() -> float:
	var min_dim: float = max(240.0, min(size.x, size.y))
	return (min_dim / 760.0) * zoom_level

func _project_3d(world_pos: Vector3) -> Dictionary:
	var p: Vector3 = world_pos - cam_center
	var cy: float = cos(cam_yaw)
	var sy: float = sin(cam_yaw)
	var cp: float = cos(cam_pitch)
	var sp: float = sin(cam_pitch)

	# Rotate around Y axis (yaw)
	var rx: float = p.x * cy - p.z * sy
	var rz: float = p.x * sy + p.z * cy

	# Rotate around X axis (pitch: positive pitch looks down from above)
	var ry_screen: float = p.y * cp - rz * sp
	var depth: float = p.y * sp + rz * cp

	var persp: float = PERSPECTIVE_DIST / max(120.0, PERSPECTIVE_DIST - depth * 0.65)
	var sc: float = get_scale_px() * persp
	var screen_pos := Vector2(
		size.x * 0.5 + rx * sc,
		size.y * 0.5 - ry_screen * sc
	)
	return {
		"pos": screen_pos,
		"depth": depth,
		"persp": persp
	}

func _build_3d_ring_points(center_pos: Vector3, radius: float, segments: int = 64) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(segments + 1)
	for i in range(segments + 1):
		var ang: float = (float(i) / float(segments)) * TAU
		var wp := Vector3(center_pos.x + cos(ang) * radius, center_pos.y, center_pos.z + sin(ang) * radius)
		var pr: Dictionary = _project_3d(wp)
		pts[i] = pr["pos"] as Vector2
	return pts

func _draw_3d_disc(center_pos: Vector3, radius: float, fill_col: Color, border_col: Color, border_w: float = 1.4, segments: int = 48) -> void:
	var ring_pts: PackedVector2Array = _build_3d_ring_points(center_pos, radius, segments)
	var poly_pts := PackedVector2Array()
	poly_pts.resize(segments)
	for i in range(segments):
		poly_pts[i] = ring_pts[i]
	if fill_col.a > 0.001:
		draw_colored_polygon(poly_pts, fill_col)
	if border_col.a > 0.001:
		draw_polyline(ring_pts, border_col, border_w, true)

func _pick_star_at(screen_pos: Vector2) -> int:
	var best_match_id: int = -1
	var best_match_dist: float = 16.0
	var best_dim_id: int = -1
	var best_dim_dist: float = 10.0

	for e in star_entries:
		var sid: int = int(e.get("id", -1))
		var wp := Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0)))
		var pr: Dictionary = _project_3d(wp)
		var sp: Vector2 = pr["pos"] as Vector2
		if sp.x < -20.0 or sp.y < -20.0 or sp.x > size.x + 20.0 or sp.y > size.y + 20.0:
			continue
		var d: float = sp.distance_to(screen_pos)
		var is_vis: bool = visible_ids_map.is_empty() or visible_ids_map.has(sid)
		if is_vis:
			if d < best_match_dist:
				best_match_dist = d
				best_match_id = sid
		else:
			if d < best_dim_dist:
				best_dim_dist = d
				best_dim_id = sid

	if best_match_id != -1:
		return best_match_id
	return best_dim_id

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_level = clamp(zoom_level * 1.14, 0.55, 7.0)
			queue_redraw()
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_level = clamp(zoom_level / 1.14, 0.55, 7.0)
			queue_redraw()
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				drag_mode = "pan" if mb.shift_pressed else "orbit"
				drag_moved_px = 0.0
				if mb.double_click:
					var hit_dbl: int = _pick_star_at(mb.position)
					if hit_dbl != -1:
						selected_sys_id = hit_dbl
						system_selected.emit(hit_dbl)
						system_activated.emit(hit_dbl)
						drag_mode = ""
				accept_event()
				return
			else:
				var was_click: bool = (drag_mode != "" and drag_moved_px < 6.0)
				drag_mode = ""
				if was_click:
					var hit_id: int = _pick_star_at(mb.position)
					if hit_id != -1:
						selected_sys_id = hit_id
						system_selected.emit(hit_id)
						queue_redraw()
				accept_event()
				return
		elif mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				drag_mode = "pan"
				drag_moved_px = 0.0
			else:
				drag_mode = ""
			accept_event()
			return

	elif event is InputEventMagnifyGesture:
		var mag: InputEventMagnifyGesture = event as InputEventMagnifyGesture
		zoom_level = clamp(zoom_level * clamp(mag.factor, 0.78, 1.30), 0.55, 7.0)
		queue_redraw()
		accept_event()
		return

	elif event is InputEventPanGesture:
		var pan: InputEventPanGesture = event as InputEventPanGesture
		cam_yaw += pan.delta.x * 0.04
		cam_pitch = clamp(cam_pitch + pan.delta.y * 0.03, 0.14, 1.48)
		queue_redraw()
		accept_event()
		return

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if drag_mode == "orbit":
			drag_moved_px += mm.relative.length()
			cam_yaw += mm.relative.x * 0.0085
			cam_pitch = clamp(cam_pitch + mm.relative.y * 0.0075, 0.14, 1.48)
			queue_redraw()
		elif drag_mode == "pan":
			drag_moved_px += mm.relative.length()
			var sc_pan: float = max(0.001, get_scale_px())
			var dx: float = -mm.relative.x / sc_pan
			var dz: float = mm.relative.y / (sc_pan * max(0.28, sin(cam_pitch)))
			var cy: float = cos(cam_yaw)
			var sy: float = sin(cam_yaw)
			cam_center.x = clamp(cam_center.x + (dx * cy + dz * sy), -340.0, 340.0)
			cam_center.z = clamp(cam_center.z + (-dx * sy + dz * cy), -340.0, 340.0)
			queue_redraw()
		else:
			var new_hover: int = _pick_star_at(mm.position)
			if new_hover != hovered_sys_id:
				hovered_sys_id = new_hover
				queue_redraw()
		accept_event()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.012, 0.024, 0.055, 0.99), true)

	var font: Font = get_theme_default_font()
	var pulse: float = 0.5 + 0.5 * sin(pulse_time * 4.2)

	# 1. 3D Holographic Cylinder Volume (Bottom Rim, Equatorial Polar Disk, Top Rim)
	var bot_ring: PackedVector2Array = _build_3d_ring_points(Vector3(0.0, -CYLINDER_HALF_H, 0.0), CYLINDER_RADIUS, 72)
	var eq_ring: PackedVector2Array = _build_3d_ring_points(Vector3.ZERO, CYLINDER_RADIUS, 72)
	var top_ring: PackedVector2Array = _build_3d_ring_points(Vector3(0.0, CYLINDER_HALF_H, 0.0), CYLINDER_RADIUS, 72)

	# Faint bottom & top cylinder discs
	draw_polyline(bot_ring, Color(0.28, 0.52, 0.78, 0.16), 1.1, true)
	draw_polyline(top_ring, Color(0.32, 0.62, 0.90, 0.22), 1.2, true)

	# 8 subtle vertical cylinder cage ribs
	for rib_i in range(8):
		var rib_ang: float = (float(rib_i) / 8.0) * TAU
		var p_top: Vector2 = (_project_3d(Vector3(cos(rib_ang) * CYLINDER_RADIUS, CYLINDER_HALF_H, sin(rib_ang) * CYLINDER_RADIUS)))["pos"] as Vector2
		var p_bot: Vector2 = (_project_3d(Vector3(cos(rib_ang) * CYLINDER_RADIUS, -CYLINDER_HALF_H, sin(rib_ang) * CYLINDER_RADIUS)))["pos"] as Vector2
		draw_line(p_top, p_bot, Color(0.28, 0.54, 0.80, 0.11), 1.0)

	# Equatorial Reference Plane (y = 0) with Polar Concentric Rings & Radial Spokes
	_draw_3d_disc(Vector3.ZERO, CYLINDER_RADIUS, Color(0.05, 0.12, 0.24, 0.28), Color(0.32, 0.64, 0.92, 0.34), 1.4, 72)
	for ring_r in [90.0, 180.0, 270.0]:
		var r_pts: PackedVector2Array = _build_3d_ring_points(Vector3.ZERO, ring_r, 64)
		draw_polyline(r_pts, Color(0.28, 0.56, 0.82, 0.18), 1.0, true)

	for spoke_i in range(12):
		var s_ang: float = (float(spoke_i) / 12.0) * TAU
		var p_a: Vector2 = (_project_3d(Vector3.ZERO))["pos"] as Vector2
		var p_b: Vector2 = (_project_3d(Vector3(cos(s_ang) * CYLINDER_RADIUS, 0.0, sin(s_ang) * CYLINDER_RADIUS)))["pos"] as Vector2
		draw_line(p_a, p_b, Color(0.26, 0.52, 0.78, 0.12), 1.0)

	# 2. Sector 1 Lore Region Territories projected onto the Equatorial Plane (y = 0)
	for reg in GameState.SECTOR_ONE_REGIONS:
		var rx: float = float(reg.get("x", 0.0))
		var rz: float = float(reg.get("z", 0.0))
		var rad_ly: float = float(reg.get("radius", 100.0))
		var rcol: Color = reg.get("color", Color(0.4, 0.7, 1.0)) as Color
		var r_id: String = str(reg.get("id", ""))

		var fill_alpha: float = 0.13 if r_id == "region_big_trash" else 0.075
		_draw_3d_disc(
			Vector3(rx, 0.0, rz),
			rad_ly,
			Color(rcol.r, rcol.g, rcol.b, fill_alpha),
			Color(rcol.r, rcol.g, rcol.b, 0.44 if r_id == "region_big_trash" else 0.30),
			1.5,
			44
		)

		# 3D floating space-junk cloud inside BIG TRASH
		if r_id == "region_big_trash":
			for j in range(32):
				var j_ang: float = float(j) * 2.39996
				var j_rad: float = sqrt(float(j + 1) / 33.0) * (rad_ly * 0.90)
				var j_y: float = sin(float(j) * 1.7) * 34.0
				var j_pr: Dictionary = _project_3d(Vector3(rx + cos(j_ang) * j_rad, j_y, rz + sin(j_ang) * j_rad))
				var j_pt: Vector2 = j_pr["pos"] as Vector2
				draw_rect(Rect2(j_pt - Vector2(1.5, 1.0), Vector2(3.0, 2.0)), Color(0.98, 0.78, 0.30, 0.42), true)

		if font:
			var lbl_pr: Dictionary = _project_3d(Vector3(rx, 4.0, rz - rad_ly * 0.78))
			var lbl_pt: Vector2 = lbl_pr["pos"] as Vector2
			var r_lbl: String = str(reg.get("short_name", ""))
			var lbl_w: float = float(r_lbl.length()) * 6.5
			draw_string(font, lbl_pt + Vector2(-lbl_w * 0.5, 0.0), r_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(rcol.r, rcol.g, rcol.b, 0.88))

	# 3. Najmafar's Psionic Warp Range Ring (on equatorial plane) & 3D Fold Vector Line
	var cur_wp := Vector3.ZERO
	var has_cur: bool = entry_by_id.has(current_sys_id)
	var max_warp_ly: float = GameState.get_max_warp_range()
	if has_cur:
		var ce: Dictionary = entry_by_id[current_sys_id]
		cur_wp = Vector3(float(ce.get("x", 0.0)), float(ce.get("y", 0.0)), float(ce.get("z", 0.0)))
		_draw_3d_disc(
			Vector3(cur_wp.x, 0.0, cur_wp.z),
			max_warp_ly,
			Color(0.0, 0.95, 0.58, 0.055),
			Color(0.14, 0.96, 0.62, 0.58),
			1.6,
			56
		)
		if font:
			var rng_lbl_pt: Vector2 = (_project_3d(Vector3(cur_wp.x, 0.0, cur_wp.z - max_warp_ly)))["pos"] as Vector2
			draw_string(font, rng_lbl_pt + Vector2(-46.0, -6.0), "🟢 Reichweite: %.0f Lj" % max_warp_ly, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.28, 1.0, 0.68, 0.88))

	if has_cur and selected_sys_id != current_sys_id and entry_by_id.has(selected_sys_id):
		var se: Dictionary = entry_by_id[selected_sys_id]
		var sel_wp := Vector3(float(se.get("x", 0.0)), float(se.get("y", 0.0)), float(se.get("z", 0.0)))
		var p_from: Vector2 = (_project_3d(cur_wp))["pos"] as Vector2
		var p_to: Vector2 = (_project_3d(sel_wp))["pos"] as Vector2
		var dist_ly: float = Vector2(cur_wp.x, cur_wp.z).distance_to(Vector2(sel_wp.x, sel_wp.z))
		var in_range: bool = (dist_ly <= max_warp_ly + 0.5)
		var line_glow: Color = Color(0.18, 0.95, 0.65, 0.26) if in_range else Color(1.0, 0.42, 0.22, 0.24)
		var line_core: Color = Color(0.35, 1.0, 0.72, 0.94) if in_range else Color(1.0, 0.52, 0.25, 0.92)
		draw_line(p_from, p_to, line_glow, 4.2)
		draw_dashed_line(p_from, p_to, line_core, 1.8, 7.0)
		if font:
			var mid_pt: Vector2 = (p_from + p_to) * 0.5
			var badge_txt: String = ("%.0f Lj ✓" % dist_ly) if in_range else ("%.0f Lj (Zwischensprung!)" % dist_ly)
			var bw: float = float(badge_txt.length()) * 6.5 + 14.0
			draw_rect(Rect2(mid_pt + Vector2(-bw * 0.5, -18.0), Vector2(bw, 18.0)), Color(0.02, 0.06, 0.14, 0.92), true)
			draw_string(font, mid_pt + Vector2(-bw * 0.5 + 7.0, -5.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, line_core)

	# 4. Project & Depth-Sort all 3D Star Systems (back-to-front)
	var projected_stars: Array[Dictionary] = []
	for e in star_entries:
		var sid: int = int(e.get("id", -1))
		var wx: float = float(e.get("x", 0.0))
		var wy: float = float(e.get("y", 0.0))
		var wz: float = float(e.get("z", 0.0))
		var pr_star: Dictionary = _project_3d(Vector3(wx, wy, wz))
		var pr_base: Dictionary = _project_3d(Vector3(wx, 0.0, wz))
		var sp: Vector2 = pr_star["pos"] as Vector2
		if sp.x < -40.0 or sp.y < -40.0 or sp.x > size.x + 40.0 or sp.y > size.y + 40.0:
			continue
		projected_stars.append({
			"entry": e,
			"sid": sid,
			"sp": sp,
			"base_sp": pr_base["pos"] as Vector2,
			"depth": float(pr_star["depth"]),
			"persp": float(pr_star["persp"]),
			"wy": wy
		})

	projected_stars.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["depth"]) < float(b["depth"])
	)

	var base_dot_r: float = clamp(2.1 + zoom_level * 0.55, 2.2, 5.8)
	var filter_empty: bool = visible_ids_map.is_empty()

	for item in projected_stars:
		var e: Dictionary = item["entry"] as Dictionary
		var sid: int = int(item["sid"])
		var sp: Vector2 = item["sp"] as Vector2
		var base_sp: Vector2 = item["base_sp"] as Vector2
		var persp: float = float(item["persp"])
		var wy: float = float(item["wy"])

		var matched: bool = filter_empty or visible_ids_map.has(sid)
		var scol: Color = e.get("color", Color(0.75, 0.85, 1.0)) as Color
		var alpha: float = 0.94 if matched else 0.14
		var r: float = (base_dot_r if matched else (base_dot_r * 0.72)) * clamp(persp, 0.65, 1.55)

		var is_visited: bool = GameState.visited_system_ids.has(sid)
		var is_depot: bool = bool(e.get("is_depot", false))
		var is_lore: bool = bool(e.get("is_lore", false))
		var is_core_anchor: bool = bool(e.get("is_core_anchor", false))

		# Vertical Drop-Line (Stem) connecting 3D star to its equatorial base foot-dot (Nachbarschaft-der-Sonne style!)
		var stem_col: Color = Color(0.42, 0.78, 1.0, 0.34 * alpha) if wy >= 0.0 else Color(0.58, 0.48, 0.95, 0.30 * alpha)
		if is_lore or is_depot or sid == current_sys_id or sid == selected_sys_id:
			stem_col.a = min(0.85, stem_col.a * 2.2)
		draw_line(base_sp, sp, stem_col, 1.15 if (is_lore or is_depot) else 0.85)
		draw_circle(base_sp, 1.4 if matched else 0.9, Color(stem_col.r, stem_col.g, stem_col.b, min(0.85, stem_col.a + 0.18)))

		# Star Body
		if is_core_anchor:
			draw_circle(sp, r * 2.6, Color(0.58, 0.22, 1.0, 0.36 * alpha))
			draw_circle(sp, r * 1.45, Color(0.06, 0.03, 0.12, alpha))
			draw_arc(sp, r * 1.55, 0.0, TAU, 20, Color(0.92, 0.62, 1.0, alpha), 1.8)
			draw_arc(sp, r * 2.9 + pulse * 2.0, 0.0, TAU, 24, Color(0.75, 0.42, 1.0, 0.88 * alpha), 1.6)
		else:
			if matched:
				draw_circle(sp, r * 2.1, Color(scol.r, scol.g, scol.b, 0.18))
			draw_circle(sp, r, Color(scol.r, scol.g, scol.b, alpha))
			if matched and r >= 2.6:
				draw_circle(sp, r * 0.45, Color(1.0, 1.0, 1.0, 0.75 * alpha))

		if is_visited and sid != current_sys_id:
			draw_arc(sp, r + 2.8, 0.0, TAU, 16, Color(0.2, 0.95, 0.65, 0.75 if matched else 0.25), 1.3)

		if is_depot:
			var dep_r: float = r + 4.5 + pulse * 2.5
			draw_arc(sp, dep_r, 0.0, TAU, 20, Color(1.0, 0.68, 0.12, 0.96), 2.0)
			if font:
				draw_string(font, sp + Vector2(dep_r + 5.0, 4.0), "🔶 INSAN-Depot", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(1.0, 0.78, 0.24, 0.98))
		elif is_lore and matched:
			var anchor_key: String = str(e.get("story_anchor", ""))
			var ring_col: Color = Color(0.45, 0.85, 1.0, 0.85)
			if anchor_key == "anleiter":
				ring_col = Color(0.98, 0.78, 0.24, 0.95)
			elif anchor_key == "vorakith":
				ring_col = Color(0.30, 0.96, 0.52, 0.95)
			elif anchor_key == "valeria":
				ring_col = Color(0.98, 0.52, 0.22, 0.95)
			elif anchor_key == "monk":
				ring_col = Color(0.38, 0.86, 1.0, 0.98)
			elif anchor_key == "event_horizon_shrine":
				ring_col = Color(0.82, 0.46, 1.0, 0.98)
			draw_arc(sp, r + 3.8 + pulse * 1.4, 0.0, TAU, 18, ring_col, 1.6)
			if font and (zoom_level >= 0.78 or anchor_key != ""):
				var short_name: String = str(e.get("short_label", e.get("name", "")))
				draw_string(font, sp + Vector2(r + 6.0, 4.0), short_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, ring_col)
		elif matched and zoom_level >= 2.0 and font:
			draw_string(font, sp + Vector2(r + 4.0, 3.0), str(e.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.76, 0.86, 0.96, 0.76))

	# 5. Highlight Hovered, Selected, and Current Player System on top
	if hovered_sys_id != -1 and entry_by_id.has(hovered_sys_id):
		var he: Dictionary = entry_by_id[hovered_sys_id]
		var hsp: Vector2 = (_project_3d(Vector3(float(he.get("x", 0.0)), float(he.get("y", 0.0)), float(he.get("z", 0.0)))))["pos"] as Vector2
		draw_arc(hsp, base_dot_r + 6.0, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, 0.88), 1.5)

	if entry_by_id.has(selected_sys_id):
		var se2: Dictionary = entry_by_id[selected_sys_id]
		var ssp: Vector2 = (_project_3d(Vector3(float(se2.get("x", 0.0)), float(se2.get("y", 0.0)), float(se2.get("z", 0.0)))))["pos"] as Vector2
		var sel_r: float = base_dot_r + 6.8 + pulse * 1.8
		draw_arc(ssp, sel_r, 0.0, TAU, 24, Color(0.25, 0.92, 1.0, 0.98), 2.0)
		draw_line(ssp + Vector2(-sel_r - 4.0, 0.0), ssp + Vector2(-sel_r + 2.0, 0.0), Color(0.25, 0.92, 1.0, 0.95), 1.6)
		draw_line(ssp + Vector2(sel_r - 2.0, 0.0), ssp + Vector2(sel_r + 4.0, 0.0), Color(0.25, 0.92, 1.0, 0.95), 1.6)

	if has_cur:
		var csp: Vector2 = (_project_3d(cur_wp))["pos"] as Vector2
		var cur_r: float = base_dot_r + 4.5 + pulse * 2.2
		draw_circle(csp, base_dot_r + 1.5, Color(0.0, 1.0, 0.58, 1.0))
		draw_arc(csp, cur_r, 0.0, TAU, 24, Color(0.0, 1.0, 0.58, 0.95), 2.2)
		if font:
			draw_string(font, csp + Vector2(cur_r + 5.0, 4.0), "📍 Najmafar", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.25, 1.0, 0.68, 1.0))

	# 6. Hover Telemetry Banner (top-left) & 3D Controls Hint (bottom-left)
	if font and hovered_sys_id != -1 and entry_by_id.has(hovered_sys_id):
		var h_info: Dictionary = entry_by_id[hovered_sys_id]
		var h_dist: float = Vector2(cur_wp.x, cur_wp.z).distance_to(Vector2(float(h_info.get("x", 0.0)), float(h_info.get("z", 0.0))))
		var h_y: float = float(h_info.get("y", 0.0))
		var h_text: String = "#%d  %s  •  %s  •  %.0f Lj (Höhe %+.0f Lj)  •  %d Planeten" % [
			hovered_sys_id,
			str(h_info.get("name", "System")),
			str(h_info.get("sector_name", "Sektor")),
			h_dist,
			h_y,
			int(h_info.get("planets_count", 0))
		]
		var box_w: float = min(size.x - 20.0, float(h_text.length()) * 6.8 + 22.0)
		draw_rect(Rect2(Vector2(10.0, 10.0), Vector2(box_w, 26.0)), Color(0.03, 0.08, 0.16, 0.92), true)
		draw_rect(Rect2(Vector2(10.0, 10.0), Vector2(box_w, 26.0)), Color(0.25, 0.82, 1.0, 0.55), false, 1.2)
		draw_string(font, Vector2(18.0, 27.0), h_text, HORIZONTAL_ALIGNMENT_LEFT, box_w - 14.0, 12, Color(0.92, 0.97, 1.0, 1.0))

	if font:
		var hint_rect := Rect2(Vector2(10.0, size.y - 30.0), Vector2(size.x - 20.0, 22.0))
		draw_rect(hint_rect, Color(0.02, 0.05, 0.11, 0.84), true)
		var zoom_txt: String = "🖱️ Links-Ziehen: 3D Drehen/Kippen  •  Rechts-Ziehen: Verschieben  •  Scroll: Zoom (%.1fx)  •  Doppelklick: Raumfalten" % zoom_level
		draw_string(font, Vector2(16.0, size.y - 14.0), zoom_txt, HORIZONTAL_ALIGNMENT_LEFT, size.x - 32.0, 11, Color(0.68, 0.80, 0.94, 0.92))

	draw_rect(rect, Color(0.28, 0.62, 0.92, 0.42), false, 1.5)
