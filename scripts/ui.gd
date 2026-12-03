extends CanvasLayer
## Menus, lobby, HUD, armory screens, pause and game-over. All built in code.

var game

var menu: Control
var lobby_panel: Control
var hud: Control
var armory: Control
var pause: Control
var over: Control

var _name_edit: LineEdit
var _ip_edit: LineEdit
var _map_opt: OptionButton
var _menu_msg: Label
var _profile_lbl: Label
var _xp_bar: ProgressBar
var _lobby_lbl: Label
var _lobby_map: OptionButton
var _start_btn: Button
var _lobby_hint: Label
var _copy_btn: Button

var _wave_lbl: Label
var _left_lbl: Label
var _banner_t: Label
var _banner_s: Label
var _banner_time := 0.0
var _points_lbl: Label
var _team_lbl: Label
var _hp_bar: ProgressBar
var _armor_bar: ProgressBar
var _weapon_lbl: Label
var _ammo_lbl: Label
var _equip_lbl: Label
var _prompt_lbl: Label
var _status_lbl: Label
var _revive_bar: ProgressBar
var _toasts: VBoxContainer
var _vignette: TextureRect
var _scope: Control
var _cross: Control
var _hit: Control
var _armory_title: Label
var _armory_grid: GridContainer
var _armory_kind := ""
var _over_lbl: Label

var _flash := 0.0

class Crosshair extends Control:
	var spread := 8.0
	var hidden_x := false
	func _draw() -> void:
		if hidden_x:
			return
		var c := size / 2
		var col := Color(1, 1, 1, 0.85)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * spread, c + d * (spread + 9), Color(0, 0, 0, 0.6), 4)
			draw_line(c + d * spread, c + d * (spread + 9), col, 2)
		draw_circle(c, 1.5, col)

class Hitmarker extends Control:
	var t := 0.0
	var head := false
	func _draw() -> void:
		if t <= 0.0:
			return
		var c := size / 2
		var col := Color(1, 0.2, 0.2, t * 3.0) if head else Color(1, 1, 1, t * 3.0)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d * 6, c + d * 14, col, 3)

class Scope extends Control:
	func _draw() -> void:
		var c := size / 2
		var r := minf(size.x, size.y) * 0.42
		var black := Color(0, 0, 0, 1)
		draw_rect(Rect2(0, 0, c.x - r, size.y), black)
		draw_rect(Rect2(c.x + r, 0, size.x - c.x - r, size.y), black)
		draw_rect(Rect2(c.x - r, 0, r * 2, c.y - r), black)
		draw_rect(Rect2(c.x - r, c.y + r, r * 2, size.y - c.y - r), black)
		draw_arc(c, r, 0, TAU, 96, black, r * 0.35)
		draw_arc(c, r * 0.83, 0, TAU, 96, Color(0, 0, 0, 0.5), 6)
		draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), black, 2)
		draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), black, 2)
		draw_line(Vector2(c.x - r, c.y), Vector2(c.x - 30, c.y), black, 5)
		draw_line(Vector2(c.x + 30, c.y), Vector2(c.x + r, c.y), black, 5)
		draw_line(Vector2(c.x, c.y + 30), Vector2(c.x, c.y + r), black, 5)

var _title_font: Font

func _ready() -> void:
	var body_font = Assets.res("fonts/Oswald-Bold.ttf")
	if body_font is Font:
		var th := Theme.new()
		th.default_font = body_font
		get_window().theme = th
	var tf = Assets.res("fonts/Teko-SemiBold.ttf")
	if tf is Font:
		_title_font = tf
	_build_menu()
	_build_lobby()
	_build_hud()
	_build_armory()
	_build_pause()
	_build_over()

# ================================================================= helpers
func _lbl(parent: Node, text: String, size := 20, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if _title_font and size >= 36:
		l.add_theme_font_override("font", _title_font)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _btn(parent: Node, text: String, cb: Callable, size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _panel(parent: Node, min_size: Vector2) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(cc)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.07, 0.94)
	sb.border_color = Color(0.55, 0.5, 0.3)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(24)
	sb.set_corner_radius_all(4)
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = min_size
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	return vb

func _full(parent: Node) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

func _maps_into(opt: OptionButton) -> void:
	opt.clear()
	for id in MapBuilder.MAPS:
		opt.add_item(MapBuilder.MAPS[id]["name"])
		opt.set_item_metadata(opt.item_count - 1, id)

func _map_index(id: String) -> int:
	var i := 0
	for k in MapBuilder.MAPS:
		if k == id:
			return i
		i += 1
	return 0

# ================================================================= menu
func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	var bg := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.16, 0.08, 0.04))
	g.set_color(1, Color(0.02, 0.02, 0.03))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 1.1)
	gt.fill_to = Vector2(0.5, -0.2)
	bg.texture = gt
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	menu.add_child(bg)
	var vb := _panel(menu, Vector2(620, 0))
	_lbl(vb, "ONE SHOT", 64, Color(1.0, 0.78, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl(vb, "Co-op wave survival  •  up to 4 players  •  Wyant is one shot", 18, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	_profile_lbl = _lbl(vb, "", 18, Color(0.85, 1.0, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 10)
	vb.add_child(_xp_bar)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	_lbl(hb, "Name", 20).custom_minimum_size.x = 80
	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.max_length = 16
	hb.add_child(_name_edit)
	var hb2 := HBoxContainer.new()
	vb.add_child(hb2)
	_lbl(hb2, "Map", 20).custom_minimum_size.x = 80
	_map_opt = OptionButton.new()
	_map_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_maps_into(_map_opt)
	hb2.add_child(_map_opt)
	_btn(vb, "HOST GAME  (you + friends)", func(): game.host_game(_pname(), _map_opt.get_selected_metadata()))
	_btn(vb, "PLAY SOLO", func():
		game.host_game(_pname(), _map_opt.get_selected_metadata())
		if game.multiplayer.is_server():
			game.start_match())
	var hb3 := HBoxContainer.new()
	vb.add_child(hb3)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Host IP (e.g. 100.x.y.z from Tailscale)"
	_ip_edit.text = "127.0.0.1"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb3.add_child(_ip_edit)
	_btn(hb3, "  JOIN  ", func(): game.join_game(_pname(), _ip_edit.text))
	_menu_msg = _lbl(vb, "", 18, Color(1, 0.6, 0.4), HORIZONTAL_ALIGNMENT_CENTER)
	_menu_msg.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_settings_box())
	var help := _lbl(vb, "WASD move • Shift sprint • C crouch • Space jump • LMB fire • RMB aim • R reload\nE interact/buy • V knife • G grenade • B sentry • T air strike • 1-3/wheel swap • Esc pause", 14, Color(0.7, 0.7, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD
	_btn(vb, "QUIT", func(): get_tree().quit(), 18)

func _settings_box() -> Control:
	var gc := GridContainer.new()
	gc.columns = 3
	_lbl(gc, "Mouse sens", 16)
	var s := HSlider.new()
	s.min_value = 0.2
	s.max_value = 3.0
	s.step = 0.05
	s.custom_minimum_size.x = 300
	s.value = game.sens if game else 1.0
	gc.add_child(s)
	var sl := _lbl(gc, "%.2f" % s.value, 16)
	s.value_changed.connect(func(v):
		game.sens = v
		sl.text = "%.2f" % v
		game.save_profile())
	_lbl(gc, "Field of view", 16)
	var f := HSlider.new()
	f.min_value = 65
	f.max_value = 105
	f.step = 1
	f.value = game.fov if game else 80.0
	gc.add_child(f)
	var fl := _lbl(gc, "%d" % f.value, 16)
	f.value_changed.connect(func(v):
		game.fov = v
		fl.text = "%d" % v
		game.save_profile())
	return gc

func _pname() -> String:
	var n := _name_edit.text.strip_edges()
	return n if n != "" else "Player"

func show_menu() -> void:
	menu.visible = true
	lobby_panel.visible = false
	hud.visible = false
	armory.visible = false
	pause.visible = false
	over.visible = false
	_menu_msg.text = ""
	_name_edit.text = game.my_name
	if game.last_ip != "":
		_ip_edit.text = game.last_ip
	_map_opt.select(_map_index(game.map_id))
	var lv: int = game.level()
	_profile_lbl.text = "Level %d   •   %d XP" % [lv, game.xp]
	_xp_bar.value = game.level_progress() * 100.0
	var ids: Array = WeaponDB.LIST.keys().filter(func(i): return WeaponDB.LIST[i]["unlock"] > lv and WeaponDB.LIST[i]["unlock"] < 99)
	ids.sort_custom(func(a, b): return WeaponDB.LIST[a]["unlock"] < WeaponDB.LIST[b]["unlock"])
	var next := []
	for id in ids:
		next.append("%s (Lv %d)" % [WeaponDB.LIST[id]["name"], WeaponDB.LIST[id]["unlock"]])
	if next.size() > 0:
		_profile_lbl.text += "\nNext unlocks: " + ", ".join(next.slice(0, 3))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func menu_error(msg: String) -> void:
	_menu_msg.text = msg

# ================================================================= lobby
func _build_lobby() -> void:
	lobby_panel = Control.new()
	lobby_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(lobby_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	lobby_panel.add_child(bg)
	var vb := _panel(lobby_panel, Vector2(560, 0))
	_lbl(vb, "LOBBY", 42, Color(1.0, 0.78, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
	_lobby_lbl = _lbl(vb, "", 22)
	_lobby_map = OptionButton.new()
	_maps_into(_lobby_map)
	_lobby_map.item_selected.connect(func(i): game.set_map(_lobby_map.get_item_metadata(i)))
	vb.add_child(_lobby_map)
	_lobby_hint = _lbl(vb, "", 16, Color(0.75, 0.75, 0.75))
	_lobby_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_copy_btn = _btn(vb, "COPY MY ADDRESS", func():
		DisplayServer.clipboard_set(_copy_btn.get_meta("ip", ""))
		_copy_btn.text = "COPIED %s — send it to your friend" % _copy_btn.get_meta("ip", ""), 18)
	_start_btn = _btn(vb, "START", func(): game.start_match())
	_btn(vb, "LEAVE", func(): game.leave_game())

func show_lobby() -> void:
	menu.visible = false
	lobby_panel.visible = true
	var host: bool = game.multiplayer.is_server()
	_start_btn.visible = host
	_lobby_map.disabled = not host
	_copy_btn.visible = false
	if not host:
		_lobby_hint.text = "Connected. Waiting for the host to start..."
		return
	var addrs: Array = game.host_addresses()
	var t := "Your friend types one of these into JOIN:\n"
	for a in addrs:
		t += "   %s   (%s)\n" % [a["ip"], a["kind"]]
	if addrs.is_empty() or addrs[0]["kind"] != "Tailscale":
		t += "\nNo Tailscale address found. Install Tailscale and sign in (see README), or use a local address if you're on the same Wi-Fi."
	else:
		t += "\nUse the Tailscale one unless you're on the same Wi-Fi."
	_lobby_hint.text = t
	if addrs.size() > 0:
		_copy_btn.visible = true
		_copy_btn.set_meta("ip", addrs[0]["ip"])
		_copy_btn.text = "COPY %s" % addrs[0]["ip"]

func update_lobby(l: Dictionary, m: String) -> void:
	var t := "Players (%d/4):\n" % l.size()
	for id in l:
		t += "  • %s%s\n" % [l[id], "  (host)" if id == 1 else ""]
	_lobby_lbl.text = t
	_lobby_map.select(_map_index(m))
	_lobby_map.tooltip_text = MapBuilder.MAPS[m]["desc"]

# ================================================================= HUD
func _build_hud() -> void:
	hud = _full(self)
	_vignette = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.6, 0, 0, 0))
	g.set_color(1, Color(0.6, 0, 0, 1))
	g.add_point(0.55, Color(0.6, 0, 0, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	_vignette.texture = gt
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	hud.add_child(_vignette)
	_scope = Scope.new()
	_scope.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope.visible = false
	hud.add_child(_scope)
	_cross = Crosshair.new()
	_cross.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_cross)
	_hit = Hitmarker.new()
	_hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_hit)

	var tl := VBoxContainer.new()
	tl.position = Vector2(28, 20)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tl)
	_wave_lbl = _lbl(tl, "WAVE 1", 40, Color(0.9, 0.15, 0.1))
	_left_lbl = _lbl(tl, "", 20, Color(0.9, 0.9, 0.9))

	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.position.y = 90
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top)
	_banner_t = _lbl(top, "", 54, Color(1.0, 0.82, 0.4), HORIZONTAL_ALIGNMENT_CENTER)
	_banner_s = _lbl(top, "", 22, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER)

	var center := VBoxContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center.position.y += 70
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(center)
	_prompt_lbl = _lbl(center, "", 24, Color(1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER)
	_revive_bar = ProgressBar.new()
	_revive_bar.custom_minimum_size = Vector2(300, 14)
	_revive_bar.show_percentage = false
	_revive_bar.visible = false
	center.add_child(_revive_bar)
	_status_lbl = _lbl(center, "", 30, Color(1, 0.3, 0.25), HORIZONTAL_ALIGNMENT_CENTER)

	var bl := VBoxContainer.new()
	bl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bl.position = Vector2(28, -250)
	bl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bl)
	_team_lbl = _lbl(bl, "", 18, Color(0.85, 0.9, 1.0))
	_points_lbl = _lbl(bl, "$ 500", 44, Color(0.5, 1.0, 0.5))
	_hp_bar = _bar(bl, Color(0.85, 0.2, 0.15))
	_armor_bar = _bar(bl, Color(0.3, 0.6, 1.0))

	var br := VBoxContainer.new()
	br.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	br.position = Vector2(-430, -190)
	br.custom_minimum_size.x = 400
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(br)
	_weapon_lbl = _lbl(br, "", 24, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo_lbl = _lbl(br, "", 46, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_RIGHT)
	_equip_lbl = _lbl(br, "", 17, Color(0.85, 0.85, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)

	_toasts = VBoxContainer.new()
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_toasts.position = Vector2(-460, -120)
	_toasts.custom_minimum_size.x = 430
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_toasts)

func _bar(parent: Node, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(280, 12)
	b.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.5)
	b.add_theme_stylebox_override("fill", fill)
	b.add_theme_stylebox_override("background", back)
	parent.add_child(b)
	return b

func show_hud() -> void:
	menu.visible = false
	lobby_panel.visible = false
	over.visible = false
	hud.visible = true
	for c in _toasts.get_children():
		c.queue_free()

func banner(title: String, sub: String) -> void:
	_banner_t.text = title
	_banner_s.text = sub
	_banner_time = 4.0
	_banner_t.modulate.a = 1.0
	_banner_s.modulate.a = 1.0

func toast(msg: String, col := Color(1, 1, 1)) -> void:
	var l := _lbl(_toasts, msg, 22, col, HORIZONTAL_ALIGNMENT_RIGHT)
	var tw := l.create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)
	while _toasts.get_child_count() > 6:
		_toasts.get_child(0).free()

func kill_notice(etype: String, head: bool, pts: int) -> void:
	var names := {"grunt": "", "rusher": "", "dog": "", "c4dog": "C4 DOG ", "jugg": "JUGGERNAUT DOWN ", "heli": "HELICOPTER DOWN "}
	var t: String = names.get(etype, "") + ("HEADSHOT " if head else "") + "+%d" % pts
	toast(t, Color(1, 0.85, 0.3) if head or pts > 100 else Color(0.6, 1, 0.6))
	_hit.t = 0.35
	_hit.head = true
	_hit.queue_redraw()

func set_prompt(t: String) -> void:
	_prompt_lbl.text = t

func set_revive(v: float) -> void:
	_revive_bar.visible = v > 0.0
	_revive_bar.value = v * 100.0

func set_scope(on: bool) -> void:
	_scope.visible = on

func hitmarker(head: bool) -> void:
	_hit.t = 0.25
	_hit.head = head
	_hit.queue_redraw()
	game.fx.sound("hitmarker", null, -10.0, 1.3 if head else 1.0)

func damage_flash(_from: Vector3) -> void:
	_flash = minf(_flash + 0.45, 0.9)

func is_blocking() -> bool:
	return armory.visible or pause.visible or over.visible or not hud.visible

func _process(delta: float) -> void:
	if not hud.visible or game == null:
		return
	_banner_time -= delta
	if _banner_time < 1.0:
		_banner_t.modulate.a = maxf(_banner_time, 0.0)
		_banner_s.modulate.a = maxf(_banner_time, 0.0)
	_flash = move_toward(_flash, 0.0, delta * 1.2)
	_hit.t = move_toward(_hit.t, 0.0, delta)
	_hit.queue_redraw()
	var p = game.local_player
	if p == null or not is_instance_valid(p):
		return
	match game.phase:
		"active":
			_wave_lbl.text = "WAVE %d" % game.wave
			_left_lbl.text = "Hostiles remaining: %d" % game.enemies_left
		"pre", "intermission":
			_wave_lbl.text = "WAVE %d" % (game.wave + 1) if game.wave > 0 else "GET READY"
			_left_lbl.text = "Next wave in %d — hit the armory" % ceili(game.phase_timer)
	_points_lbl.text = "$ %d" % game.my_points()
	var team := ""
	for q in game.all_players():
		if q == p:
			continue
		var st := ""
		if q.pstate == "downed":
			st = "  [DOWN]"
		elif q.pstate == "dead":
			st = "  [DEAD]"
		team += "%s   $%d   %d kills%s\n" % [q.display_name, game.points.get(q.peer_id, 0), game.kills.get(q.peer_id, 0), st]
	team += "You: %d kills   Lv %d" % [game.kills.get(p.peer_id, 0), game.level()]
	_team_lbl.text = team
	_hp_bar.max_value = p.max_health
	_hp_bar.value = p.health
	_armor_bar.visible = p.armor > 0.0
	_armor_bar.max_value = 150.0
	_armor_bar.value = p.armor
	var w: Dictionary = p.weapons[p.cur]
	_weapon_lbl.text = p.stat["name"]
	_weapon_lbl.add_theme_color_override("font_color", Color(0.85, 0.6, 1.0) if w["up"] else Color.WHITE)
	_ammo_lbl.text = ("RELOADING" if p.reload_t > 0.0 else "%d" % w["mag"]) + "  /  %d" % w["reserve"]
	_ammo_lbl.add_theme_color_override("font_color", Color(1, 0.35, 0.3) if w["mag"] <= int(p.stat["mag"]) / 4 else Color.WHITE)
	var eq := "Frags %d" % p.grenades
	if p.equip["sentry"] > 0:
		eq += "   •   [B] Sentry x%d" % p.equip["sentry"]
	if p.equip["airstrike"] > 0:
		eq += "   •   [T] Air Strike x%d" % p.equip["airstrike"]
	if p.equip["selfrevive"] > 0:
		eq += "   •   Self-Revive"
	var pk: Array = []
	for k in p.perks:
		pk.append(WeaponDB.PERKS[k]["name"])
	if pk.size() > 0:
		eq += "\n" + ", ".join(pk)
	if p.weapons.size() > 1:
		var names: Array = []
		for i in p.weapons.size():
			names.append(("[%d] " % (i + 1)) + WeaponDB.LIST[p.weapons[i]["id"]]["name"])
		eq += "\n" + "   ".join(names)
	_equip_lbl.text = eq
	if p.pstate == "downed":
		_status_lbl.text = "DOWNED — bleeding out %ds" % ceili(p.bleed)
	elif p.pstate == "dead":
		_status_lbl.text = "BLED OUT — respawning next wave"
	else:
		_status_lbl.text = ""
	var hurt: float = 1.0 - p.health / p.max_health
	_vignette.modulate.a = clampf(hurt * 0.85 + _flash, 0.0, 1.0) if p.pstate == "alive" else 0.8
	var s: Dictionary = p.stat
	var spread: float = lerpf(s["spread"], s["ads"], p.ads_t) + Vector2(p.velocity.x, p.velocity.z).length() / 5.0 * 1.5
	_cross.spread = 4.0 + spread * 6.0
	_cross.hidden_x = p.ads_t > 0.6 or p.sprinting or p.pstate == "dead"
	_cross.queue_redraw()

func _input(event: InputEvent) -> void:
	if not hud.visible or over.visible:
		return
	if event.is_action_pressed("pause"):
		if armory.visible:
			close_armory()
		else:
			pause.visible = not pause.visible
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if pause.visible else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif armory.visible and event.is_action_pressed("interact"):
		close_armory()
		get_viewport().set_input_as_handled()

# ================================================================= armory
func _build_armory() -> void:
	armory = Control.new()
	armory.set_anchors_preset(Control.PRESET_FULL_RECT)
	armory.visible = false
	add_child(armory)
	var vb := _panel(armory, Vector2(760, 0))
	_armory_title = _lbl(vb, "", 36, Color(0.4, 1.0, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	_armory_grid = GridContainer.new()
	_armory_grid.columns = 2
	_armory_grid.add_theme_constant_override("h_separation", 10)
	vb.add_child(_armory_grid)
	_lbl(vb, "Esc / E to close", 16, Color(0.7, 0.7, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	_btn(vb, "CLOSE", close_armory)

func open_armory(kind: String) -> void:
	_armory_kind = kind
	armory.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_armory()

func close_armory() -> void:
	armory.visible = false
	if hud.visible and not pause.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_armory() -> void:
	for c in _armory_grid.get_children():
		c.queue_free()
	var p = game.local_player
	if p == null:
		return
	if _armory_kind == "weapons":
		_armory_title.text = "WEAPON ARMORY   •   $%d" % game.my_points()
		for id in WeaponDB.LIST:
			var w: Dictionary = WeaponDB.LIST[id]
			if w.get("crate_only", false):
				continue
			var b := Button.new()
			b.custom_minimum_size = Vector2(360, 46)
			b.add_theme_font_size_override("font_size", 19)
			var has: bool = p._has(id) >= 0
			if game.level() < w["unlock"]:
				b.text = "%s   —   Locked (Lv %d)" % [w["name"], w["unlock"]]
				b.disabled = true
			elif has:
				b.text = "%s ammo   —   $%d" % [w["name"], w["cost"] / 2]
				b.pressed.connect(func(): _armory_buy("ammo", id))
			else:
				b.text = "%s   —   $%d" % [w["name"], w["cost"]]
				b.pressed.connect(func(): _armory_buy("weapon", id))
			_armory_grid.add_child(b)
	else:
		_armory_title.text = "EQUIPMENT ARMORY   •   $%d" % game.my_points()
		for id in WeaponDB.EQUIP:
			var e: Dictionary = WeaponDB.EQUIP[id]
			var b := Button.new()
			b.custom_minimum_size = Vector2(360, 46)
			b.add_theme_font_size_override("font_size", 19)
			b.text = "%s   —   $%d" % [e["name"], e["cost"]]
			if id == "selfrevive" and p.equip["selfrevive"] > 0:
				b.disabled = true
				b.text = "Self-Revive Kit   —   owned"
			if id == "armor" and p.armor >= 150.0:
				b.disabled = true
				b.text = "Body Armor   —   full"
			b.pressed.connect(func(): _armory_buy("equip", id))
			_armory_grid.add_child(b)

func _armory_buy(kind: String, id: String) -> void:
	game.local_player.buy(kind, id)
	get_tree().create_timer(0.25).timeout.connect(func(): if armory.visible: _refresh_armory())

# ================================================================= pause / over
func _build_pause() -> void:
	pause = Control.new()
	pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause.visible = false
	add_child(pause)
	var vb := _panel(pause, Vector2(520, 0))
	_lbl(vb, "PAUSED", 40, Color(1.0, 0.78, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl(vb, "(the game keeps running — it's co-op)", 15, Color(0.7, 0.7, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_settings_box())
	_btn(vb, "RESUME", func():
		pause.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	_btn(vb, "LEAVE GAME", func(): game.leave_game())

func _build_over() -> void:
	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.visible = false
	add_child(over)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0, 0, 0.6)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.add_child(bg)
	var vb := _panel(over, Vector2(560, 0))
	_lbl(vb, "YOU GOT ONE SHOT", 56, Color(0.95, 0.2, 0.15), HORIZONTAL_ALIGNMENT_CENTER)
	_over_lbl = _lbl(vb, "", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_btn(vb, "BACK TO MENU", func(): game.leave_game())

func show_game_over(w: int, k: Dictionary, earned: int) -> void:
	armory.visible = false
	pause.visible = false
	over.visible = true
	var t := "You survived %d wave%s.\n\n" % [w, "" if w == 1 else "s"]
	for id in game.lobby:
		t += "%s  —  %d kills\n" % [game.lobby[id], k.get(id, 0)]
	t += "\n+%d XP survival bonus   •   Level %d" % [earned, game.level()]
	_over_lbl.text = t
