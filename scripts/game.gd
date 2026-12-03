extends Node3D
## One Shot — game root. Owns networking, the world, the wave director (host),
## the points economy (host-authoritative), projectiles, sentries and air strikes.

const PORT := 7777
const PlayerScript := preload("res://scripts/player.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const FXScript := preload("res://scripts/fx.gd")
const UIScript := preload("res://scripts/ui.gd")
const LEVELS := [0, 400, 1000, 1800, 2800, 4000, 5500, 7200, 9200, 11500, 14000, 17000, 20500, 24500, 29000]
const ENEMY_POINTS := {"grunt": 60, "rusher": 60, "dog": 50, "c4dog": 50, "jugg": 500, "heli": 1000}
const ENEMY_XP := {"grunt": 10, "rusher": 10, "dog": 8, "c4dog": 8, "jugg": 150, "heli": 300}

var ui
var fx
var world: Node3D
var players_root: Node3D
var enemies_root: Node3D
var nav: NavigationRegion3D
var map_info := {}
var local_player

var my_name := "Player"
var map_id := "dockyard"
var lobby := {}           # peer -> name
var points := {}          # peer -> int (host authoritative, mirrored)
var kills := {}           # peer -> int
var enemies := {}         # eid -> node
var running := false
var open_doors := {}
var crate_loc := 0
var crate_busy := false
var wave := 0
var phase := "pre"
var phase_timer := 0.0
var enemies_left := 0

# host-only
var _next_eid := 1
var _queue: Array = []
var _spawn_cd := 0.0
var _snap_cd := 0.0
var _info_cd := 0.0
var _over_t := 0.0
var _crate_rolls := 0
var _sentries := {}
var _sentry_seq := 0
var _proj_seq := 0
var _projectiles: Array = []

# profile
var xp := 0
var last_ip := ""
var sens := 1.0
var fov := 80.0
var _args := {}

func _ready() -> void:
	_setup_inputs()
	_load_profile()
	fx = FXScript.new()
	fx.game = self
	add_child(fx)
	ui = UIScript.new()
	ui.game = self
	add_child(ui)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _to_menu("Could not connect to host."))
	multiplayer.server_disconnected.connect(func(): _to_menu("Host closed the game."))
	multiplayer.peer_disconnected.connect(_on_peer_left)
	ui.show_menu()
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _args.has("map"):
		map_id = _args["map"]
	if _args.has("autohost"):
		host_game(_args.get("name", "Host"), map_id)
		if _args.has("autostart"):
			get_tree().create_timer(float(_args.get("autostart", "1"))).timeout.connect(start_match)
	elif _args.has("autojoin"):
		join_game(_args.get("name", "Client"), _args["autojoin"])
	if _args.has("quit"):
		get_tree().create_timer(float(_args["quit"])).timeout.connect(func():
			print("[overrun] quit: wave=%d phase=%s enemies=%d points=%s kills=%s" % [wave, phase, enemies.size(), str(points), str(kills)])
			if local_player:
				print("[overrun] me: hp=%.0f state=%s pos=%s" % [local_player.health, local_player.pstate, local_player.global_position])
			for e in enemies.values():
				print("[overrun] enemy %s at %s" % [e.etype, e.global_position])
			get_tree().quit())
	if _args.has("shot"):
		get_tree().create_timer(float(_args.get("shot_at", "6"))).timeout.connect(func():
			get_viewport().get_texture().get_image().save_png(_args["shot"])
			print("[overrun] screenshot saved"))

func _setup_inputs() -> void:
	var keys := {"move_f": [KEY_W], "move_b": [KEY_S], "move_l": [KEY_A], "move_r": [KEY_D], "jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT], "crouch": [KEY_C, KEY_CTRL], "reload": [KEY_R], "interact": [KEY_E, KEY_F],
		"grenade": [KEY_G], "melee": [KEY_V], "airstrike": [KEY_T], "sentry": [KEY_B],
		"slot1": [KEY_1], "slot2": [KEY_2], "slot3": [KEY_3], "pause": [KEY_ESCAPE], "scores": [KEY_TAB]}
	for a in keys:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	for pair in [["fire", MOUSE_BUTTON_LEFT], ["ads", MOUSE_BUTTON_RIGHT]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
			var mb := InputEventMouseButton.new()
			mb.button_index = pair[1]
			InputMap.action_add_event(pair[0], mb)

# ================================================================= profile
func _load_profile() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://oneshot_profile.cfg") == OK:
		xp = cf.get_value("profile", "xp", 0)
		sens = cf.get_value("settings", "sens", 1.0)
		fov = cf.get_value("settings", "fov", 80.0)
		my_name = cf.get_value("profile", "name", "Player")
		last_ip = cf.get_value("profile", "last_ip", "")

func save_profile() -> void:
	var cf := ConfigFile.new()
	cf.set_value("profile", "xp", xp)
	cf.set_value("profile", "name", my_name)
	cf.set_value("profile", "last_ip", last_ip)
	cf.set_value("settings", "sens", sens)
	cf.set_value("settings", "fov", fov)
	cf.save("user://oneshot_profile.cfg")

func level() -> int:
	var lv := 0
	for i in LEVELS.size():
		if xp >= LEVELS[i]:
			lv = i
	return lv

func level_progress() -> float:
	var lv := level()
	if lv >= LEVELS.size() - 1:
		return 1.0
	return float(xp - LEVELS[lv]) / float(LEVELS[lv + 1] - LEVELS[lv])

@rpc("authority", "call_local", "reliable")
func award_xp(amount: int) -> void:
	var before := level()
	xp += amount
	var after := level()
	if after > before:
		var unlocked: Array = []
		for id in WeaponDB.LIST:
			var u: int = WeaponDB.LIST[id]["unlock"]
			if u > before and u <= after:
				unlocked.append(WeaponDB.LIST[id]["name"])
		ui.banner("LEVEL %d" % after, ("Unlocked: " + ", ".join(unlocked)) if unlocked.size() > 0 else "")
		fx.sound("levelup", null, 0.0)
		save_profile()

# ================================================================= lobby / net
func host_game(pname: String, m: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 4)
	if err != OK:
		ui.menu_error("Could not host on port %d (is another copy running?)" % PORT)
		return
	multiplayer.multiplayer_peer = peer
	my_name = pname
	map_id = m
	save_profile()
	lobby = {1: pname}
	ui.show_lobby()
	ui.update_lobby(lobby, map_id)

func join_game(pname: String, ip: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		ui.menu_error("Bad address.")
		return
	multiplayer.multiplayer_peer = peer
	my_name = pname
	last_ip = ip.strip_edges()
	save_profile()
	ui.menu_error("Connecting to %s ..." % ip)

## This PC's IPv4 addresses for the lobby screen, Tailscale (100.64.0.0/10) first.
func host_addresses() -> Array:
	var ts: Array = []
	var lan: Array = []
	for a in IP.get_local_addresses():
		var parts := a.split(".")
		if parts.size() != 4 or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if parts[0] == "100" and int(parts[1]) >= 64 and int(parts[1]) <= 127:
			ts.append({"ip": a, "kind": "Tailscale"})
		else:
			lan.append({"ip": a, "kind": "Local network"})
	return ts + lan

func _on_connected() -> void:
	register.rpc_id(1, my_name)
	ui.show_lobby()

@rpc("any_peer", "reliable")
func register(pname: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if running or lobby.size() >= 4:
		rejected.rpc_id(id, "Game already in progress." if running else "Lobby is full.")
		return
	lobby[id] = pname
	sync_lobby.rpc(lobby, map_id)

@rpc("authority", "reliable")
func rejected(msg: String) -> void:
	_to_menu(msg)

@rpc("authority", "call_local", "reliable")
func sync_lobby(l: Dictionary, m: String) -> void:
	lobby = l
	map_id = m
	ui.update_lobby(lobby, map_id)

func set_map(m: String) -> void:
	if multiplayer.is_server():
		map_id = m
		sync_lobby.rpc(lobby, map_id)

func _on_peer_left(id: int) -> void:
	var who: String = lobby.get(id, "A player")
	lobby.erase(id)
	if multiplayer.is_server() and not running:
		sync_lobby.rpc(lobby, map_id)
	if running and players_root and players_root.has_node(str(id)):
		players_root.get_node(str(id)).queue_free()
		ui.toast("%s left the game" % who)

func leave_game() -> void:
	_to_menu("")

func _to_menu(msg: String) -> void:
	running = false
	save_profile()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if world:
		world.queue_free()
		world = null
	local_player = null
	enemies.clear()
	_projectiles.clear()
	_sentries.clear()
	lobby.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.show_menu()
	if msg != "":
		ui.menu_error(msg)

# ================================================================= match start
func start_match() -> void:
	if multiplayer.is_server():
		start_game.rpc(map_id, lobby, randi())

@rpc("authority", "call_local", "reliable")
func start_game(m: String, l: Dictionary, rng_seed: int) -> void:
	seed(rng_seed)
	map_id = m
	lobby = l
	running = true
	wave = 0
	phase = "pre"
	phase_timer = 12.0
	open_doors.clear()
	enemies.clear()
	crate_loc = 0
	crate_busy = false
	points.clear()
	kills.clear()
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	nav = NavigationRegion3D.new()
	nav.name = "Nav"
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.filter_baking_aabb = AABB(Vector3(-42, -2, -42), Vector3(84, 6, 84))
	nav.navigation_mesh = nm
	world.add_child(nav)
	map_info = MapBuilder.build(m, nav, world)
	print("[overrun] map %s: %d stations, zones %s, %d crate spots" % [m, map_info["stations"].size(), str(map_info["zones"].keys()), map_info["crate_locs"].size()])
	players_root = Node3D.new()
	players_root.name = "Players"
	world.add_child(players_root)
	enemies_root = Node3D.new()
	enemies_root.name = "Enemies"
	world.add_child(enemies_root)
	_update_crate_visuals()
	if multiplayer.is_server() and _args.has("wave"):
		wave = int(_args["wave"]) - 1
	if multiplayer.is_server():
		NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, 0.25)
		NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, 0.25)
		nav.bake_navigation_mesh(false)
	var ids: Array = lobby.keys()
	ids.sort()
	for i in ids.size():
		var id: int = ids[i]
		points[id] = 500
		kills[id] = 0
		var p = PlayerScript.new()
		p.name = str(id)
		p.peer_id = id
		p.slot = i
		p.display_name = lobby[id]
		p.game = self
		p.set_multiplayer_authority(id)
		var sp: Vector3 = map_info["player_spawns"][i % map_info["player_spawns"].size()]
		p.position = sp
		players_root.add_child(p)
		if id == multiplayer.get_unique_id():
			local_player = p
	if lobby.size() == 1 and local_player:
		local_player.equip["selfrevive"] = 1   # solo gets one free self-revive
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ui.show_hud()
	ui.banner(MapBuilder.MAPS[m]["name"].to_upper(), "Survive. First wave in %d seconds." % int(phase_timer))

# ================================================================= queries
func all_players() -> Array:
	if players_root == null:
		return []
	return players_root.get_children()

func nearest_player(pos: Vector3):
	var best = null
	var bd := INF
	for p in all_players():
		if p.pstate != "alive":
			continue
		var d: float = p.global_position.distance_squared_to(pos)
		if d < bd:
			bd = d
			best = p
	return best

func players_center() -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for p in all_players():
		if p.pstate != "dead":
			c += p.global_position
			n += 1
	return c / n if n > 0 else map_info.get("center", Vector3.ZERO)

func my_points() -> int:
	return points.get(multiplayer.get_unique_id(), 0)

func active_crate() -> Dictionary:
	var locs: Array = map_info.get("crate_locs", [])
	if locs.is_empty():
		return {}
	return map_info["stations"][locs[crate_loc]]

func price(kind: String, item: String) -> int:
	match kind:
		"weapon":
			return WeaponDB.LIST[item]["cost"]
		"ammo":
			return WeaponDB.LIST[item]["cost"] / 2
		"perk":
			return WeaponDB.PERKS[item]["cost"]
		"equip":
			return WeaponDB.EQUIP[item]["cost"]
		"upgrade":
			return WeaponDB.UPGRADE_COST
		"crate":
			return WeaponDB.CRATE_COST
		"door":
			return map_info["doors"][item]["cost"] if map_info["doors"].has(item) else 999999
	return 999999

func next_proj_id() -> int:
	_proj_seq += 1
	return multiplayer.get_unique_id() * 100000 + _proj_seq

# ================================================================= economy
@rpc("authority", "call_local", "reliable")
func set_points(peer: int, value: int, k: int) -> void:
	points[peer] = value
	kills[peer] = k

func add_points(peer: int, n: int) -> void:
	if not lobby.has(peer):
		return
	points[peer] = points.get(peer, 0) + n
	set_points.rpc(peer, points[peer], kills.get(peer, 0))

@rpc("any_peer", "call_local", "reliable")
func rpc_buy(kind: String, item: String, held: Array) -> void:
	if not multiplayer.is_server() or not running:
		return
	var who := multiplayer.get_remote_sender_id()
	if who == 0:
		who = 1
	var cost := price(kind, item)
	if points.get(who, 0) < cost:
		deny.rpc_id(who, "Not enough points")
		return
	match kind:
		"door":
			if open_doors.has(item):
				return
			open_door.rpc(item)
		"crate":
			if crate_busy:
				deny.rpc_id(who, "Crate is busy")
				return
			crate_busy = true
			_crate_rolls += 1
			add_points(who, -cost)
			if _crate_rolls > 3 and randf() < 0.18 and map_info["crate_locs"].size() > 1:
				_crate_rolls = 0
				var nl: int = (crate_loc + 1 + randi() % (map_info["crate_locs"].size() - 1)) % map_info["crate_locs"].size()
				crate_bear.rpc(nl)
				add_points(who, cost)
				get_tree().create_timer(4.5).timeout.connect(func(): crate_busy = false)
				return
			var pool := WeaponDB.crate_pool().filter(func(id): return not (id in held))
			var pick: String = pool.pick_random()
			crate_roll.rpc(pick, who)
			get_tree().create_timer(4.0).timeout.connect(func(): crate_busy = false)
			return
	add_points(who, -cost)
	if kind != "door":
		grant.rpc_id(who, kind, item)

@rpc("authority", "call_local", "reliable")
func grant(kind: String, item: String) -> void:
	if local_player:
		local_player.apply_grant(kind, item)

@rpc("authority", "call_local", "reliable")
func deny(msg: String) -> void:
	ui.toast(msg)
	fx.sound("deny", null, -6.0)

@rpc("authority", "call_local", "reliable")
func open_door(id: String) -> void:
	if open_doors.has(id):
		return
	open_doors[id] = true
	var d: Dictionary = map_info["doors"][id]
	fx.sound("debris", d["pos"], 6.0)
	fx.explosion(d["pos"] + Vector3.DOWN, 1.0)
	d["node"].queue_free()
	map_info["zones"][d["zone"]]["active"] = true
	ui.banner("%s OPEN" % map_info["zone_names"][d["zone"]].to_upper(), "More enemies will come from there now.")
	if multiplayer.is_server():
		await get_tree().process_frame
		await get_tree().process_frame
		nav.bake_navigation_mesh(true)

# ---------------------------------------------------------------- mystery crate
func _update_crate_visuals() -> void:
	var locs: Array = map_info.get("crate_locs", [])
	for i in locs.size():
		var n: Node3D = map_info["stations"][locs[i]]["node"]
		var on := i == crate_loc
		n.get_node("Beam").visible = on
		n.get_node("Glow").visible = on
		n.get_node("Label").visible = on

@rpc("authority", "call_local", "reliable")
func crate_roll(weapon: String, who: int) -> void:
	crate_busy = true
	var st := active_crate()
	var n: Node3D = st["node"]
	var lid: Node3D = Assets.find(n, "Lid")
	var show: Node3D = n.get_node("Show")
	fx.sound("crate", st["pos"], 4.0)
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", -1.9, 0.4)
	var ids: Array = WeaponDB.LIST.keys()
	for i in 14:
		tw.tween_callback(func():
			for c in show.get_children():
				c.queue_free()
			var g := Models.gun(ids.pick_random() if i < 13 else weapon)
			g.rotation.y = PI / 2
			g.scale = Vector3.ONE * 1.5
			show.add_child(g))
		tw.tween_interval(0.08 + i * 0.015)
	tw.parallel().tween_property(show, "position:y", 1.4, 2.0)
	tw.tween_callback(func():
		if who == multiplayer.get_unique_id() and local_player and local_player.pstate != "dead":
			local_player.give_weapon(weapon, false)
			ui.toast("Mystery Crate: %s!" % WeaponDB.LIST[weapon]["name"])
		fx.sound("buy", st["pos"], 0.0))
	tw.tween_interval(1.2)
	tw.tween_callback(func():
		for c in show.get_children():
			c.queue_free()
		show.position.y = 1.1)
	tw.tween_property(lid, "rotation:x", 0.0, 0.3)
	tw.tween_callback(func(): crate_busy = false)

@rpc("authority", "call_local", "reliable")
func crate_bear(new_loc: int) -> void:
	crate_busy = true
	var st := active_crate()
	var n: Node3D = st["node"]
	var show: Node3D = n.get_node("Show")
	var bear := Node3D.new()
	var fur := Models.mat(Color(0.55, 0.35, 0.2), 0.95)
	Models.box(bear, Vector3(0.35, 0.4, 0.25), Vector3(0, 0, 0), fur)
	Models.box(bear, Vector3(0.28, 0.25, 0.25), Vector3(0, 0.3, 0), fur)
	Models.box(bear, Vector3(0.08, 0.08, 0.05), Vector3(-0.12, 0.45, 0), fur)
	Models.box(bear, Vector3(0.08, 0.08, 0.05), Vector3(0.12, 0.45, 0), fur)
	show.add_child(bear)
	fx.sound("bear", st["pos"], 4.0)
	ui.banner("BYE BYE", "The crate is moving. Points refunded.")
	var tw := create_tween()
	tw.tween_property(Assets.find(n, "Lid"), "rotation:x", -1.9, 0.4)
	tw.tween_property(show, "position:y", 6.0, 2.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		bear.queue_free()
		show.position.y = 1.1
		Assets.find(n, "Lid").rotation.x = 0.0
		crate_loc = new_loc
		_update_crate_visuals()
		crate_busy = false)

# ================================================================= damage
func request_damage(eid: int, dmg: float, head: bool, kind: String) -> void:
	rpc_damage.rpc_id(1, eid, dmg, head, kind)

@rpc("any_peer", "call_local", "reliable")
func rpc_damage(eid: int, dmg: float, head: bool, kind: String) -> void:
	if not multiplayer.is_server():
		return
	var who := multiplayer.get_remote_sender_id()
	if who == 0:
		who = 1
	apply_enemy_damage(eid, dmg, head, kind, who)

func apply_enemy_damage(eid: int, dmg: float, head: bool, kind: String, who: int) -> void:
	if not enemies.has(eid):
		return
	var e = enemies[eid]
	if e.dead:
		return
	if e.take_damage(dmg, head, kind):
		_kill_enemy(eid, who, head, kind)
	elif kind != "explosion":
		add_points(who, 10)

func _kill_enemy(eid: int, who: int, head: bool, kind: String) -> void:
	var e = enemies[eid]
	enemies.erase(eid)
	var pts: int = ENEMY_POINTS[e.etype] + (40 if head else 0) + (70 if kind == "melee" else 0)
	if lobby.has(who):
		kills[who] = kills.get(who, 0) + 1
		add_points(who, pts)
		award_xp.rpc_id(who, ENEMY_XP[e.etype] + (5 if head else 0))
		killed_notice.rpc_id(who, e.etype, head, pts)
	enemy_killed.rpc(eid)
	if e.etype == "c4dog":
		explode(e.global_position + Vector3.UP * 0.5, 120.0, 6.0, who, "c4", true)

@rpc("authority", "call_local", "reliable")
func killed_notice(etype: String, head: bool, pts: int) -> void:
	ui.kill_notice(etype, head, pts)

@rpc("authority", "call_local", "reliable")
func enemy_killed(eid: int) -> void:
	var e = enemies_root.get_node_or_null("E%d" % eid) if enemies_root else null
	enemies.erase(eid)
	if e:
		e.die()
		if e.etype in ["grunt", "rusher", "jugg"]:
			fx.sound("death", e.global_position + Vector3.UP, 0.0, randf_range(0.8, 1.2), 50.0)
		elif e.etype in ["dog", "c4dog"]:
			fx.sound("yelp", e.global_position, 0.0, randf_range(0.9, 1.1), 50.0)

func detonate_c4(eid: int) -> void:
	if not enemies.has(eid):
		return
	var e = enemies[eid]
	enemies.erase(eid)
	enemy_killed.rpc(eid)
	explode(e.global_position + Vector3.UP * 0.5, 130.0 * (1.0 + (wave - 1) * 0.04), 6.0, 0, "c4", true)

func damage_player(peer: int, amt: float, from: Vector3) -> void:
	var p = players_root.get_node_or_null(str(peer))
	if p:
		p.take_damage.rpc_id(peer, amt, from)

## host: area damage. Player-made explosions only hurt their owner (at 40%).
func explode(pos: Vector3, dmg: float, radius: float, owner: int, kind: String, hurt_players: bool) -> void:
	fx_explosion.rpc(pos, radius)
	for eid in enemies.keys():
		if not enemies.has(eid):
			continue
		var e = enemies[eid]
		var d: float = e.global_position.distance_to(pos)
		if d < radius:
			apply_enemy_damage(eid, dmg * (1.0 - d / radius * 0.6), false, "explosion", owner)
	if not hurt_players:
		return
	var enemy_made: bool = kind in ["c4", "missile"]
	for p in all_players():
		if p.pstate != "alive":
			continue
		var d: float = (p.global_position + Vector3.UP).distance_to(pos)
		if d >= radius:
			continue
		var amt: float = dmg * (1.0 - d / radius * 0.7)
		if enemy_made:
			damage_player(p.peer_id, amt, pos)
		elif p.peer_id == owner:
			damage_player(p.peer_id, amt * 0.4, pos)

@rpc("authority", "call_local", "reliable")
func fx_explosion(pos: Vector3, radius: float) -> void:
	fx.explosion(pos, radius)

@rpc("authority", "call_local", "unreliable")
func fx_shot(from: Vector3, to: Vector3, kind: int) -> void:
	var col := Color(1.0, 0.55, 0.3) if kind != 3 else Color(0.5, 0.9, 1.0)
	fx.tracer(from, to, col, 0.03 if kind == 2 else 0.022)
	fx.flash(from, col, 2.0, 4.0)
	var snd := "rifle"
	if kind == 1:
		snd = "lmg"
	elif kind == 2:
		snd = "chaingun"
	elif kind == 3:
		snd = "smg"
	fx.sound(snd, from, -2.0, randf_range(0.85, 1.0), 110.0)

@rpc("authority", "call_local", "unreliable")
func fx_sound(sname: String, pos: Vector3) -> void:
	fx.sound(sname, pos, 0.0, randf_range(0.9, 1.1), 60.0)

# ================================================================= revive / down
@rpc("any_peer", "call_local", "reliable")
func req_revive(target: int) -> void:
	if not multiplayer.is_server():
		return
	var who := multiplayer.get_remote_sender_id()
	if who == 0:
		who = 1
	var p = players_root.get_node_or_null(str(target))
	if p and p.pstate == "downed":
		p.do_revive.rpc_id(target)
		add_points(who, 100)
		announce_toast.rpc("%s revived %s" % [lobby.get(who, "?"), lobby.get(target, "?")])

@rpc("any_peer", "call_local", "reliable")
func notify_down() -> void:
	if multiplayer.is_server():
		var who := multiplayer.get_remote_sender_id()
		announce_toast.rpc("%s IS DOWN!" % lobby.get(who if who != 0 else 1, "?"))

@rpc("authority", "call_local", "reliable")
func announce_toast(msg: String) -> void:
	ui.toast(msg)

@rpc("authority", "call_local", "reliable")
func announce(title: String, sub: String, snd: String) -> void:
	ui.banner(title, sub)
	if snd != "":
		fx.sound(snd, null, 0.0)

@rpc("authority", "call_local", "reliable")
func respawn_dead() -> void:
	if local_player and local_player.pstate == "dead":
		var sp: Array = map_info["player_spawns"]
		local_player.respawn(sp[randi() % sp.size()])

@rpc("authority", "call_local", "reliable")
func game_over(w: int, final_kills: Dictionary) -> void:
	running = false
	phase = "over"
	var earned := w * 100
	xp += earned
	save_profile()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.show_game_over(w, final_kills, earned)

# ================================================================= projectiles
@rpc("any_peer", "call_local", "reliable")
func spawn_projectile(kind: String, from: Vector3, vel: Vector3, owner: int, dmg: float, radius: float, pid: int) -> void:
	if not running:
		return
	var n := Node3D.new()
	world.add_child(n)
	n.global_position = from
	var life := 4.0
	match kind:
		"frag":
			Models.box(n, Vector3(0.12, 0.14, 0.12), Vector3.ZERO, Models.mat(Color(0.25, 0.3, 0.2), 0.6, 0.3))
			life = 2.4
		_:
			var col := Color(1.0, 0.6, 0.2) if kind == "rocket" else Color(1.0, 0.25, 0.1)
			Models.box(n, Vector3(0.12, 0.12, 0.6), Vector3.ZERO, Models.mat(Color(0.3, 0.32, 0.25), 0.6, 0.4))
			var l := OmniLight3D.new()
			l.light_color = col
			l.light_energy = 3.0
			l.omni_range = 5.0
			n.add_child(l)
			var trail := CPUParticles3D.new()
			trail.amount = 40
			trail.lifetime = 0.8
			trail.local_coords = false
			var qm := QuadMesh.new()
			qm.size = Vector2(0.4, 0.4)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.vertex_color_use_as_albedo = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			qm.material = m
			trail.mesh = qm
			trail.gravity = Vector3(0, 0.5, 0)
			trail.initial_velocity_min = 0.2
			trail.initial_velocity_max = 0.6
			var g := Gradient.new()
			g.set_color(0, Color(1.0, 0.8, 0.4, 0.9))
			g.set_color(1, Color(0.3, 0.3, 0.3, 0.0))
			trail.color_ramp = g
			n.add_child(trail)
			fx.sound("rocket", from, 2.0, 1.0, 120.0)
			if vel.length() > 0.1:
				n.look_at(from + vel, Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT)
	_projectiles.append({"node": n, "kind": kind, "vel": vel, "owner": owner, "dmg": dmg, "radius": radius, "life": life, "id": pid})

func _update_projectiles(delta: float) -> void:
	if world == null:
		return
	var space := get_world_3d().direct_space_state
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		var n: Node3D = p["node"]
		if not is_instance_valid(n):
			_projectiles.remove_at(i)
			continue
		p["life"] -= delta
		if p["kind"] == "frag":
			p["vel"].y -= 15.0 * delta
		var from := n.global_position
		var to: Vector3 = from + p["vel"] * delta
		var mask := 1
		if p["kind"] == "rocket":
			mask = 1 | 4
		elif p["kind"] == "missile":
			mask = 1 | 2
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))
		var boom := false
		var at := to
		if not hit.is_empty():
			if p["kind"] == "frag":
				p["vel"] = p["vel"].bounce(hit.normal) * 0.4
				n.global_position = hit.position + hit.normal * 0.08
				if p["vel"].length() > 3.0:
					fx.sound("clink", hit.position, -6.0)
			else:
				boom = true
				at = hit.position
		else:
			n.global_position = to
			if p["kind"] == "frag":
				n.rotate_x(delta * 10.0)
		if p["life"] <= 0.0:
			boom = true
			at = n.global_position
		if boom:
			n.queue_free()
			_projectiles.remove_at(i)
			if multiplayer.is_server():
				explode(at + Vector3.UP * 0.2, p["dmg"], p["radius"], p["owner"], "missile" if p["kind"] == "missile" else ("rocket" if p["kind"] == "rocket" else "frag"), true)

# ================================================================= sentries & air strikes
@rpc("any_peer", "call_local", "reliable")
func req_sentry(pos: Vector3, yaw: float) -> void:
	if not multiplayer.is_server():
		return
	var who := multiplayer.get_remote_sender_id()
	_sentry_seq += 1
	spawn_sentry.rpc(_sentry_seq, pos, yaw, who if who != 0 else 1)

@rpc("authority", "call_local", "reliable")
func spawn_sentry(id: int, pos: Vector3, yaw: float, owner: int) -> void:
	var root := Node3D.new()
	world.add_child(root)
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + Vector3.DOWN * 5.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	root.global_position = hit.position if not hit.is_empty() else pos
	root.rotation.y = yaw
	var metal := Models.mat(Color(0.25, 0.27, 0.25), 0.5, 0.7)
	for a in 3:
		var leg := Models.box(root, Vector3(0.06, 0.9, 0.06), Vector3(cos(a * TAU / 3) * 0.3, 0.4, sin(a * TAU / 3) * 0.3), metal)
		leg.rotation = Vector3(sin(a * TAU / 3) * 0.4, 0, -cos(a * TAU / 3) * 0.4)
	var headn := Models.pivot(root, Vector3(0, 0.9, 0), "Head")
	Models.box(headn, Vector3(0.35, 0.3, 0.6), Vector3.ZERO, metal)
	Models.box(headn, Vector3(0.06, 0.06, 0.6), Vector3(0, 0.02, -0.5), Models.mat(Color(0.1, 0.1, 0.1), 0.4, 0.8))
	Models.box(headn, Vector3(0.1, 0.06, 0.02), Vector3(0, 0.1, -0.3), Models.mat(Color(0.2, 1, 0.3), 0.3, 0, Color(0.2, 1, 0.3), 3.0))
	_sentries[id] = {"node": root, "head": headn, "owner": owner, "life": 75.0, "cd": 0.0}
	fx.sound("deploy", root.global_position, 0.0)

@rpc("authority", "call_local", "unreliable")
func sentry_fire(id: int, to: Vector3) -> void:
	if not _sentries.has(id):
		return
	var h: Node3D = _sentries[id]["head"]
	if not is_instance_valid(h):
		return
	h.look_at(to, Vector3.UP)
	var m := h.global_position - h.global_basis.z * 0.8
	fx.tracer(m, to, Color(0.6, 1.0, 0.7))
	fx.flash(m, Color(1, 0.8, 0.4), 2.0, 4.0)
	fx.sound("smg", m, -3.0, 1.1, 70.0)

@rpc("authority", "call_local", "reliable")
func remove_sentry(id: int) -> void:
	if _sentries.has(id):
		var n: Node3D = _sentries[id]["node"]
		if is_instance_valid(n):
			fx.explosion(n.global_position, 1.0)
			n.queue_free()
		_sentries.erase(id)

func _tick_sentries(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for id in _sentries.keys():
		var s: Dictionary = _sentries[id]
		s["life"] -= delta
		if s["life"] <= 0.0:
			remove_sentry.rpc(id)
			continue
		s["cd"] -= delta
		if s["cd"] > 0.0:
			continue
		var h: Node3D = s["head"]
		var best = null
		var bd := 32.0
		for e in enemies.values():
			var d: float = e.global_position.distance_to(h.global_position)
			if d < bd:
				var aim: Vector3 = e.global_position + Vector3.UP * (1.0 if e.etype != "heli" else 0.0)
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(h.global_position, aim, 1)).is_empty():
					bd = d
					best = e
		if best == null:
			s["cd"] = 0.3
			continue
		s["cd"] = 0.11
		var to: Vector3 = best.global_position + Vector3.UP * (1.1 if best.etype != "heli" else 0.0)
		sentry_fire.rpc(id, to)
		apply_enemy_damage(best.eid, 30.0 * (1.0 + wave * 0.06), false, "bullet", s["owner"])

@rpc("any_peer", "call_local", "reliable")
func req_airstrike(pos: Vector3, dir: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var who := multiplayer.get_remote_sender_id()
	if who == 0:
		who = 1
	announce.rpc("AIR STRIKE INBOUND", "Called by %s" % lobby.get(who, "?"), "jet")
	if dir.length() < 0.1:
		dir = Vector3.FORWARD
	for i in 7:
		var p := pos + dir * (i - 3) * 4.0 + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		get_tree().create_timer(1.8 + i * 0.16).timeout.connect(func():
			if running:
				explode(p + Vector3.UP * 0.3, 700.0, 7.5, who, "explosion", false))

## --bot: headless self-test. Auto-aims at the nearest enemy and fires, never dies.
func _bot_tick() -> void:
	var p = local_player
	if p == null or p.pstate != "alive":
		return
	p.invuln = 1.0
	if wave == 1 and phase == "active" and not has_meta("bot_bought"):
		set_meta("bot_bought", true)
		points[multiplayer.get_unique_id()] = 99999
		if multiplayer.is_server():
			points[1] = 99999
		rpc_buy.rpc_id(1, "crate", "", ["p226"])
		rpc_buy.rpc_id(1, "perk", "double", [])
		rpc_buy.rpc_id(1, "equip", "sentry", [])
		rpc_buy.rpc_id(1, "door", "west", [])
		rpc_buy.rpc_id(1, "weapon", "m4", ["p226"])
	if p.equip["sentry"] > 0:
		p.equip["sentry"] -= 1
		req_sentry.rpc_id(1, p.global_position + Vector3(2, 0, 0), 0.0)
	var best = null
	var bd := 60.0
	for e in get_tree().get_nodes_in_group("enemy"):
		var d: float = e.global_position.distance_to(p.global_position)
		if d < bd:
			bd = d
			best = e
	if best == null:
		return
	var aim: Vector3 = best.global_position + Vector3.UP * (1.2 if best.etype != "heli" else 0.0)
	var to: Vector3 = aim - p.cam.global_position
	p.rotation.y = atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.head.rotation.x = p.pitch
	var w: Dictionary = p.weapons[p.cur]
	if p.fire_cd <= 0.0 and p.reload_t <= 0.0 and p.switch_t <= 0.0:
		if w["mag"] > 0:
			p._fire()
		else:
			w["reserve"] = 999
			p._reload()

# ================================================================= wave director (host)
func _physics_process(delta: float) -> void:
	if not running:
		return
	_update_projectiles(delta)
	if _args.has("bot"):
		_bot_tick()
	if not multiplayer.is_server():
		return
	_tick_sentries(delta)
	match phase:
		"pre", "intermission":
			phase_timer -= delta
			if phase_timer <= 0.0:
				_start_wave(wave + 1)
		"active":
			_spawn_tick(delta)
			if _queue.is_empty() and enemies.is_empty():
				_end_wave()
	_snap_cd -= delta
	if _snap_cd <= 0.0:
		_snap_cd = 0.05
		var arr := PackedFloat32Array()
		for eid in enemies:
			var e = enemies[eid]
			var p: Vector3 = e.global_position
			arr.append_array([eid, p.x, p.y, p.z, e.rotation.y, e.state])
		if arr.size() > 0:
			enemy_snapshot.rpc(arr)
	_info_cd -= delta
	if _info_cd <= 0.0:
		_info_cd = 0.25
		hud_info.rpc(wave, phase, phase_timer, _queue.size() + enemies.size())
		var all_down := true
		var any := false
		for p in all_players():
			any = true
			if p.pstate == "alive":
				all_down = false
		_over_t = _over_t + 0.25 if (any and all_down) else 0.0
		if _over_t >= 1.5:
			game_over.rpc(wave, kills)

@rpc("authority", "call_remote", "unreliable_ordered")
func enemy_snapshot(arr: PackedFloat32Array) -> void:
	for i in range(0, arr.size(), 6):
		var eid := int(arr[i])
		if enemies.has(eid):
			enemies[eid].net_update(Vector3(arr[i + 1], arr[i + 2], arr[i + 3]), arr[i + 4], int(arr[i + 5]))

@rpc("authority", "call_local", "unreliable")
func hud_info(w: int, ph: String, t: float, left: int) -> void:
	wave = w
	phase = ph
	phase_timer = t
	enemies_left = left

func _compose_wave(n: int) -> Array:
	var pc := maxi(1, lobby.size())
	var mult := 1.0 + 0.6 * (pc - 1)
	var q: Array = []
	var dog_wave := n >= 3 and n % 4 == 3
	if dog_wave:
		for i in int((6 + n * 1.5) * mult):
			q.append("c4dog" if (n >= 7 and randf() < 0.3) else "dog")
	else:
		for i in int((5 + n * 2.2) * mult):
			q.append("grunt")
		if n >= 2:
			for i in int(n * 0.9 * mult):
				q.append("rusher")
		if n >= 4:
			for i in int(n * 0.4 * mult):
				q.append("dog")
		if n >= 5:
			for i in int((n - 3) * 0.5 * mult):
				q.append("c4dog")
	q.shuffle()
	var juggs := 0
	if n >= 5 and n % 5 == 0:
		juggs = n / 5 + (pc - 1) / 2
	elif n >= 12:
		juggs = 1
	for i in juggs:
		q.insert(int(q.size() * (0.3 + 0.3 * i)) % maxi(1, q.size()), "jugg")
	if n >= 6 and n % 5 == 1:
		q.insert(mini(3, q.size()), "heli")
	if n >= 15 and n % 5 == 3:
		q.insert(mini(5, q.size()), "heli")
	return q

func _start_wave(n: int) -> void:
	wave = n
	phase = "active"
	_queue = _compose_wave(n)
	respawn_dead.rpc()
	var sub := "%d hostiles inbound" % _queue.size()
	if "heli" in _queue:
		sub = "ATTACK HELICOPTER INBOUND"
	elif "jugg" in _queue:
		sub = "JUGGERNAUT INBOUND"
	elif _queue.count("dog") + _queue.count("c4dog") > _queue.size() / 2:
		sub = "DOG WAVE — watch for C4 vests" if "c4dog" in _queue else "DOG WAVE"
	announce.rpc("WAVE %d" % n, sub, "wavestart")

func _end_wave() -> void:
	phase = "intermission"
	phase_timer = 20.0
	var bonus := 250 + wave * 50
	for id in lobby:
		add_points(id, bonus)
		award_xp.rpc_id(id, 50 + wave * 20)
	announce.rpc("WAVE %d SURVIVED" % wave, "+%d bonus. Next wave in 20s — hit the armory." % bonus, "waveend")

func _alive_count() -> int:
	return enemies.size()

func _spawn_tick(delta: float) -> void:
	_spawn_cd -= delta
	var cap := 16 + 5 * lobby.size()
	if _spawn_cd > 0.0 or _queue.is_empty() or _alive_count() >= cap:
		return
	_spawn_cd = maxf(0.3, 1.2 - wave * 0.05)
	var t: String = _queue.pop_front()
	var pos := _pick_spawn()
	if t == "heli":
		pos = map_info.get("center", Vector3.ZERO) + Vector3(randf_range(-60, 60), 22, 70)
	spawn_enemy.rpc(_next_eid, t, pos, wave)
	_next_eid += 1

func _pick_spawn() -> Vector3:
	var cands: Array = []
	for z in map_info["zones"]:
		var zd: Dictionary = map_info["zones"][z]
		if zd["active"]:
			cands.append_array(zd["spawns"])
	var good: Array = []
	for s in cands:
		var ok := true
		for p in all_players():
			if p.global_position.distance_to(s) < 14.0:
				ok = false
		if ok:
			good.append(s)
	var pick: Vector3 = (good if good.size() > 0 else cands).pick_random()
	return pick + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2))

@rpc("authority", "call_local", "reliable")
func spawn_enemy(eid: int, etype: String, pos: Vector3, w: int) -> void:
	if not running:
		return
	var e = EnemyScript.new()
	e.name = "E%d" % eid
	e.eid = eid
	e.etype = etype
	e.wave = w
	e.game = self
	e.position = pos
	enemies_root.add_child(e)
	enemies[eid] = e
	if etype == "jugg":
		fx.sound("jugg", null, 0.0)
	elif etype == "heli":
		fx.sound("alarm", null, -2.0)
