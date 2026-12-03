extends CharacterBody3D
## The local player runs input, weapons and interaction. Remote players are
## "puppets" that interpolate the owner's synced state.

const HIP_POS := Vector3(0.21, -0.23, -0.42)
const ADS_POS := Vector3(0.0, -0.105, -0.33)
const TEAM_COLORS := [Color(0.25, 0.35, 0.55), Color(0.55, 0.3, 0.2), Color(0.25, 0.45, 0.3), Color(0.45, 0.4, 0.15)]

var game
var peer_id := 1
var display_name := "Player"
var slot := 0
var is_local := false

var health := 100.0
var max_health := 100.0
var armor := 0.0
var pstate := "alive"     # alive / downed / dead
var bleed := 0.0
var regen_delay := 0.0
var crouching := false
var sprinting := false
var ads_t := 0.0
var weapons: Array = []   # [{id, mag, reserve, up}]
var cur := 0
var stat := {}
var fire_cd := 0.0
var reload_t := 0.0
var switch_t := 0.0
var melee_t := 0.0
var perks := {}
var grenades := 2
var equip := {"sentry": 0, "airstrike": 0, "selfrevive": 0}
var invuln := 0.0

var head: Node3D
var cam: Camera3D
var vm: Node3D
var vm_rig: Node3D
var vm_gun: Node3D
var vm_cam: Camera3D
var _overlay: SubViewportContainer
var _sight: Node3D
var arms := {}
var muzzle_light: OmniLight3D
var muzzle_mesh: MeshInstance3D
var body := {}
var puppet_gun: Node3D
var name_tag: Label3D
var shape: CapsuleShape3D

var pitch := 0.0
var shake := 0.0
var _sway := Vector2.ZERO
var _bob := 0.0
var _kick := 0.0
var _step_cd := 0.0
var _sync_cd := 0.0
var _revive_t := 0.0
var _spin := 0.0
var _flash_t := 0.0
var _flash_frames := 1
var _flash_mat: StandardMaterial3D
var _head_h := 1.62

var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _has_net := false
var _phase := 0.0
var _wid := ""
var _wup := false

func _ready() -> void:
	is_local = peer_id == multiplayer.get_unique_id()
	add_to_group("players")
	collision_layer = 2
	collision_mask = (1 | 4) if is_local else 0
	var cs := CollisionShape3D.new()
	shape = CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.8
	cs.shape = shape
	cs.position.y = 0.9
	add_child(cs)
	head = Node3D.new()
	head.position.y = _head_h
	add_child(head)
	if is_local:
		cam = Camera3D.new()
		cam.fov = game.fov
		cam.near = 0.03
		cam.far = 500.0
		head.add_child(cam)
		cam.current = true
		vm = Node3D.new()
		cam.add_child(vm)
		_setup_overlay()
		muzzle_light = OmniLight3D.new()
		muzzle_light.light_color = Color(1.0, 0.7, 0.35)
		muzzle_light.omni_range = 7.0
		muzzle_light.light_energy = 0.0
		muzzle_light.layers = 3
		cam.add_child(muzzle_light)
		muzzle_light.position = Vector3(0.1, -0.1, -1.0)
		muzzle_mesh = MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.13, 0.13)
		muzzle_mesh.mesh = qm
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.albedo_color = Color(1.0, 0.75, 0.35)
		var fg := Gradient.new()
		fg.set_color(0, Color(1, 1, 1, 1))
		fg.set_color(1, Color(1, 1, 1, 0))
		var ft := GradientTexture2D.new()
		ft.gradient = fg
		ft.fill = GradientTexture2D.FILL_RADIAL
		ft.fill_from = Vector2(0.5, 0.5)
		ft.fill_to = Vector2(0.5, 0.0)
		mm.albedo_texture = ft
		var strip := Assets.texture(["fx/muzzle_flash_strip.png", "fx/muzzle_flash.png"])
		if strip:
			mm.albedo_texture = strip
			_flash_frames = maxi(1, int(round(float(strip.get_width()) / maxf(1.0, strip.get_height()))))
			mm.uv1_scale = Vector3(1.0 / _flash_frames, 1, 1)
		_flash_mat = mm
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		muzzle_mesh.material_override = mm
		muzzle_mesh.visible = false
		weapons = [{"id": "p226", "mag": 15, "reserve": 60, "up": false}]
		_refresh_weapon()
	else:
		var c: Color = TEAM_COLORS[slot % TEAM_COLORS.size()]
		body = Models.humanoid({"uniform": c, "vest": c.darkened(0.4), "skin": Color(0.75, 0.6, 0.5), "helmet": c.darkened(0.6), "boots": Color(0.1, 0.1, 0.1)}, false, "team")
		add_child(body["root"])
		name_tag = Label3D.new()
		name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_tag.no_depth_test = true
		name_tag.font_size = 36
		name_tag.pixel_size = 0.006
		name_tag.outline_size = 8
		name_tag.position.y = 2.3
		name_tag.text = display_name
		name_tag.modulate = c.lightened(0.5)
		add_child(name_tag)
	_net_pos = global_position

# ================================================================= input
func _unhandled_input(event: InputEvent) -> void:
	if not is_local or game.ui.is_blocking():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var zoom: float = lerpf(1.0, stat.get("zoom", 1.0), ads_t)
		var k: float = 0.0022 * game.sens / zoom
		rotate_y(-event.relative.x * k)
		pitch = clampf(pitch - event.relative.y * k, -1.5, 1.5)
		_sway += event.relative * 0.5
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_switch((cur + 1) % weapons.size())
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_switch((cur - 1 + weapons.size()) % weapons.size())

func _physics_process(delta: float) -> void:
	if is_local:
		_local(delta)
	else:
		_puppet(delta)

func _local(delta: float) -> void:
	var blocked: bool = game.ui.is_blocking()
	invuln -= delta
	if pstate == "dead":
		velocity = Vector3.ZERO
		head.position.y = lerpf(head.position.y, 7.0, delta * 2.0)
		_send_sync(delta)
		return
	var input := Vector2.ZERO
	if not blocked:
		input = Input.get_vector("move_l", "move_r", "move_f", "move_b")
	crouching = pstate == "downed" or (not blocked and Input.is_action_pressed("crouch"))
	sprinting = not blocked and Input.is_action_pressed("sprint") and input.y < -0.3 and not crouching and ads_t < 0.3 and pstate == "alive"
	var spd := 5.2
	if sprinting:
		spd = 7.8
	elif pstate == "downed":
		spd = 1.0
	elif crouching:
		spd = 2.6
	spd *= lerpf(1.0, 0.6, ads_t)
	var dir := (global_basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	dir = dir.normalized()
	var accel := 14.0 if is_on_floor() else 3.0
	velocity.x = lerpf(velocity.x, dir.x * spd, clampf(accel * delta, 0, 1))
	velocity.z = lerpf(velocity.z, dir.z * spd, clampf(accel * delta, 0, 1))
	if not is_on_floor():
		velocity.y -= 14.0 * delta
	elif Input.is_action_just_pressed("jump") and not blocked and pstate == "alive" and not crouching:
		velocity.y = 4.8
	move_and_slide()
	if global_position.y < -20.0:
		global_position = game.map_info["player_spawns"][0]
	var target_h := 1.62
	if pstate == "downed":
		target_h = 0.45
	elif crouching:
		target_h = 1.05
	_head_h = lerpf(_head_h, target_h, clampf(delta * 10.0, 0, 1))
	head.position.y = _head_h
	head.rotation.x = pitch
	head.rotation.z = lerpf(head.rotation.z, 0.25 if pstate == "downed" else 0.0, delta * 4.0)
	# footsteps
	var hs := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hs > 2.0:
		_bob += delta * hs * 1.7
		_step_cd -= delta * hs
		if _step_cd <= 0.0:
			_step_cd = 2.6
			game.fx.sound("step", null, -16.0 if crouching else -10.0, randf_range(0.85, 1.15))
	_weapons(delta, blocked)
	_interact(delta, blocked)
	# regen + bleed
	regen_delay -= delta
	if pstate == "alive" and regen_delay <= 0.0 and health < max_health:
		health = minf(max_health, health + (70.0 if perks.has("medic") else 40.0) * delta)
	if pstate == "downed":
		bleed -= delta
		if bleed <= 0.0:
			_bleed_out()
	_send_sync(delta)

func _send_sync(delta: float) -> void:
	_sync_cd -= delta
	if _sync_cd > 0.0:
		return
	_sync_cd = 1.0 / 30.0
	var w: Dictionary = weapons[cur]
	var flags := (1 if crouching else 0) | (2 if pstate == "downed" else 0) | (4 if pstate == "dead" else 0) | (8 if ads_t > 0.5 else 0) | (16 if w["up"] else 0)
	net_state.rpc(global_position, rotation.y, pitch, w["id"], flags)

# ================================================================= weapons
## The gun and arms are drawn by a second camera on render layer 2, layered over
## the main view, so they never clip into walls and keep a fixed field of view.
func _setup_overlay() -> void:
	_overlay = SubViewportContainer.new()
	_overlay.stretch = true
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sv := SubViewport.new()
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_2X
	sv.handle_input_locally = false
	_overlay.add_child(sv)
	game.ui.add_child(_overlay)
	game.ui.move_child(_overlay, 0)
	vm_cam = Camera3D.new()
	vm_cam.cull_mask = 2
	vm_cam.fov = 68.0
	vm_cam.near = 0.01
	vm_cam.far = 10.0
	# copy the map's environment (sky = reflections + ambient) minus the background and the expensive passes
	var env := Environment.new()
	var wes: Array = game.world.find_children("*", "WorldEnvironment", true, false) if game.world else []
	if wes.size() > 0 and wes[0].environment:
		env = wes[0].environment.duplicate()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	if env.sky:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	else:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.55, 0.6)
		env.ambient_light_sky_contribution = 0.0
	env.ambient_light_energy = maxf(env.ambient_light_energy, 0.8)
	vm_cam.environment = env
	sv.add_child(vm_cam)
	# fill light that only touches the viewmodel layer, so guns read at night
	var fill := OmniLight3D.new()
	fill.light_cull_mask = 2
	fill.layers = 2
	fill.light_energy = 0.9
	fill.omni_range = 3.0
	fill.position = Vector3(-0.6, 0.5, 0.3)
	vm.add_child(fill)
	cam.cull_mask = 0xFFFFF & ~2
	# a camera only uses lights on its own layers: put the map's lights on layer 2 too
	if game.world:
		for l in game.world.find_children("*", "Light3D", true, false):
			l.layers |= 2

func _exit_tree() -> void:
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()

func _arms_class(cls: String) -> String:
	match cls:
		"pistol", "shotgun", "launcher":
			return cls
	return "rifle"

func _refresh_weapon() -> void:
	var w: Dictionary = weapons[cur]
	stat = WeaponDB.stat(w["id"], w["up"])
	if muzzle_mesh.get_parent():
		muzzle_mesh.get_parent().remove_child(muzzle_mesh)
	if vm_rig:
		vm_rig.queue_free()
	vm_rig = Node3D.new()
	vm.add_child(vm_rig)
	vm_gun = Models.gun(w["id"], w["up"])
	arms = {}
	var rig := Assets.scene(["arms/fp_%s.glb" % _arms_class(stat["cls"]), "arms/fp_arms.glb"])
	if rig:
		vm_rig.add_child(rig)
		var mount: Node3D = Assets.find(rig, "GunMount")
		if mount == null:
			mount = Assets.attach_to_bone(rig, ["weapon"])
		if mount == null:
			mount = Assets.attach_to_bone(rig, ["righthand", "hand_r", "hand.r"])
		if mount == null:
			mount = rig
		mount.add_child(vm_gun)
		var ap := Assets.anim_player(rig)
		arms = {"anim": ap, "clips": Assets.clip_map(ap), "real": true}
		_arm_anim("draw", true)
	else:
		Models.fp_arms(vm_rig)
		vm_rig.add_child(vm_gun)
	Assets.find(vm_gun, "Muzzle").add_child(muzzle_mesh)
	_sight = Assets.find(vm_gun, "Sight")
	Assets.set_layers(vm_rig, 2)
	Assets.no_shadows(vm_rig)
	_spin = 0.0

## First-person arm clip by name; restart = replay from the start (fire, reload).
func _arm_anim(key: String, restart := false, length := 0.0) -> bool:
	if not Assets.has_clip(arms, key):
		return false
	var ap: AnimationPlayer = arms["anim"]
	var clip: String = arms["clips"][key]
	var speed := 1.0
	if length > 0.0:
		var a := ap.get_animation(clip)
		if a and a.length > 0.0:
			speed = a.length / length
	if restart:
		ap.play(clip, 0.05, speed)
		ap.seek(0.0, true)
	elif ap.current_animation != clip:
		ap.play(clip, 0.15, speed)
	return true

func _weapons(delta: float, blocked: bool) -> void:
	fire_cd -= delta
	switch_t -= delta
	melee_t -= delta
	_flash_t -= delta
	var w: Dictionary = weapons[cur]
	var want_ads: bool = not blocked and Input.is_action_pressed("ads") and not sprinting and reload_t <= 0.0
	ads_t = move_toward(ads_t, 1.0 if want_ads else 0.0, delta / 0.17)
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0:
			var n: int = mini(stat["mag"] - w["mag"], w["reserve"])
			w["mag"] += n
			w["reserve"] -= n
	if blocked:
		return
	for i in 3:
		if Input.is_action_just_pressed("slot%d" % (i + 1)):
			_switch(i)
	var trigger: bool = Input.is_action_pressed("fire") if stat["auto"] else Input.is_action_just_pressed("fire")
	if stat["cls"] == "minigun":
		_spin = move_toward(_spin, 1.0 if Input.is_action_pressed("fire") else 0.0, delta * 1.6)
		trigger = trigger and _spin >= 1.0
	if trigger and fire_cd <= 0.0 and reload_t <= 0.0 and switch_t <= 0.0 and melee_t <= 0.0 and not sprinting:
		if w["mag"] > 0:
			_fire()
		else:
			fire_cd = 0.25
			game.fx.sound("empty", null, -6.0)
			if w["reserve"] > 0:
				_reload()
	if Input.is_action_just_pressed("reload") and w["mag"] < stat["mag"] and w["reserve"] > 0 and reload_t <= 0.0:
		_reload()
	if Input.is_action_just_pressed("melee") and melee_t <= 0.0:
		_melee()
	if Input.is_action_just_pressed("grenade") and grenades > 0 and pstate == "alive":
		grenades -= 1
		var d := -cam.global_basis.z
		game.spawn_projectile.rpc("frag", cam.global_position + d * 0.6, d * 17.0 + Vector3.UP * 3.0 + velocity * 0.4, peer_id, 300.0, 6.5, game.next_proj_id())
		game.fx.sound("throw", null, -6.0)
	if Input.is_action_just_pressed("sentry") and equip["sentry"] > 0 and pstate == "alive":
		equip["sentry"] -= 1
		var fwd := -global_basis.z
		game.req_sentry.rpc_id(1, global_position + fwd * 1.6, rotation.y)
	if Input.is_action_just_pressed("airstrike") and equip["airstrike"] > 0 and pstate == "alive":
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 300.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			game.ui.toast("Aim at the ground to call the strike")
		else:
			equip["airstrike"] -= 1
			var fwd2 := -cam.global_basis.z
			fwd2.y = 0
			game.req_airstrike.rpc_id(1, hit.position, fwd2.normalized())

func _switch(i: int) -> void:
	if i == cur or i >= weapons.size() or i < 0:
		return
	cur = i
	reload_t = 0.0
	switch_t = 0.35
	_refresh_weapon()
	game.fx.sound("switch", null, -10.0)

func _reload() -> void:
	reload_t = stat["reload"] * (0.5 if perks.has("quick") else 1.0)
	_arm_anim("reload", true, reload_t)
	game.fx.sound("reload", null, -6.0)

func _spread_dir(deg: float) -> Vector3:
	var b := cam.global_basis
	var r := tan(deg_to_rad(deg)) * sqrt(randf())
	var a := randf() * TAU
	return (-b.z + b.x * cos(a) * r + b.y * sin(a) * r).normalized()

func _fire() -> void:
	var w: Dictionary = weapons[cur]
	w["mag"] -= 1
	fire_cd = 60.0 / stat["rpm"] * (0.75 if perks.has("double") else 1.0)
	var muzzle: Vector3 = Assets.find(vm_gun, "Muzzle").global_position
	_arm_anim("fire", true)
	game.fx.sound(stat["snd"], null, -3.0, randf_range(0.94, 1.06))
	_flash_t = 0.045
	if _flash_frames > 1:
		_flash_mat.uv1_offset.x = float(randi() % _flash_frames) / _flash_frames
	var rec: float = stat["recoil"] * (0.55 if ads_t > 0.5 else 1.0) * (0.75 if crouching else 1.0)
	pitch = clampf(pitch + deg_to_rad(rec * randf_range(0.6, 1.0)), -1.5, 1.5)
	rotate_y(deg_to_rad(randf_range(-0.35, 0.35) * rec))
	_kick = minf(_kick + 0.02 * rec, 0.12)
	shake = minf(shake + 0.015 * rec, 0.6)
	var spread: float = lerpf(stat["spread"], stat["ads"], ads_t)
	spread += Vector2(velocity.x, velocity.z).length() / 5.0 * 1.5 * (1.0 - ads_t)
	if crouching:
		spread *= 0.7
	if not is_on_floor():
		spread += 3.0
	var from := cam.global_position
	match stat["proj"]:
		"rocket":
			var d := _spread_dir(spread * 0.3)
			game.spawn_projectile.rpc("rocket", from + d * 0.8, d * 48.0, peer_id, stat["dmg"], stat["splash"], game.next_proj_id())
		"volt":
			_volt(from, muzzle, _spread_dir(spread))
		_:
			_hitscan(from, muzzle, spread)

func _hitscan(from: Vector3, muzzle: Vector3, spread: float) -> void:
	var space := get_world_3d().direct_space_state
	var hits := {}
	var any_head := false
	var first_end := from - cam.global_basis.z * 100.0
	for i in int(stat["pellets"]):
		var dir := _spread_dir(spread)
		var origin := from
		var exclude := [get_rid()]
		var end := origin + dir * 300.0
		for k in int(stat.get("pierce", 0)) + 1:
			var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 300.0, 1 | 4, exclude)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				end = origin + dir * 300.0
				break
			end = hit.position
			var c = hit.collider
			if c.is_in_group("enemy"):
				var hd: bool = c.is_head(hit.position)
				any_head = any_head or hd
				var d: float = stat["dmg"] * (stat["head"] if hd else 1.0) * (0.65 if from.distance_to(hit.position) > stat["range"] else 1.0)
				if hits.has(c.eid):
					hits[c.eid][0] += d
					hits[c.eid][1] = hits[c.eid][1] or hd
				else:
					hits[c.eid] = [d, hd]
				game.fx.blood(hit.position)
				exclude.append(c.get_rid())
				origin = hit.position
			else:
				game.fx.impact(hit.position, hit.normal)
				break
		if i == 0:
			first_end = end
		if i < 3:
			game.fx.tracer(muzzle, end)
	for eid in hits:
		game.request_damage(eid, hits[eid][0], hits[eid][1], "bullet")
	if not hits.is_empty():
		game.ui.hitmarker(any_head)
	fire_fx.rpc(muzzle, first_end, stat["snd"])

func _volt(from: Vector3, muzzle: Vector3, dir: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * stat["range"], 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var pts: Array = [muzzle]
	if hit.is_empty():
		pts.append(from + dir * stat["range"])
	else:
		pts.append(hit.position)
		var c = hit.collider
		if c.is_in_group("enemy"):
			var chain := [c]
			var dmg: float = stat["dmg"]
			game.request_damage(c.eid, dmg, false, "volt")
			var last: Vector3 = c.global_position
			for k in int(stat["chains"]):
				var best = null
				var bd := 10.0
				for e in get_tree().get_nodes_in_group("enemy"):
					if e in chain:
						continue
					var dd: float = e.global_position.distance_to(last)
					if dd < bd:
						bd = dd
						best = e
				if best == null:
					break
				chain.append(best)
				dmg *= 0.85
				last = best.global_position
				pts.append(last + Vector3.UP)
				game.request_damage(best.eid, dmg, false, "volt")
			game.ui.hitmarker(false)
	game.fx.lightning(pts)
	volt_fx.rpc(pts)

func _melee() -> void:
	melee_t = 0.55
	_arm_anim("melee", true)
	game.fx.sound("swing", null, -6.0)
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 2.3, 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.collider.is_in_group("enemy"):
		game.request_damage(hit.collider.eid, 160.0 + game.wave * 15.0, false, "melee")
		game.fx.blood(hit.position)
		game.fx.sound("knife", null, -2.0)
		game.ui.hitmarker(false)

# ================================================================= interaction
func _interact(delta: float, blocked: bool) -> void:
	var prompt := ""
	var target = null
	if pstate == "alive":
		for p in game.all_players():
			if p != self and p.pstate == "downed" and p.global_position.distance_to(global_position) < 2.5:
				target = p
	if target != null:
		prompt = "Hold [E] to revive %s" % target.display_name
		if not blocked and Input.is_action_pressed("interact"):
			_revive_t += delta * (2.0 if perks.has("medic") else 1.0)
			if _revive_t >= 3.0:
				_revive_t = 0.0
				game.req_revive.rpc_id(1, target.peer_id)
		else:
			_revive_t = 0.0
		game.ui.set_revive(_revive_t / 3.0)
		game.ui.set_prompt(prompt)
		return
	_revive_t = 0.0
	game.ui.set_revive(0.0)
	if pstate != "alive":
		game.ui.set_prompt("")
		return
	var best = null
	var bd := 2.4
	for st in game.map_info["stations"]:
		if st["type"] == "crate" and st != game.active_crate():
			continue
		var d: float = Vector2(st["pos"].x - global_position.x, st["pos"].z - global_position.z).length()
		if d < bd:
			bd = d
			best = st
	var door_id := ""
	for id in game.map_info["doors"]:
		if game.open_doors.has(id):
			continue
		var dp: Vector3 = game.map_info["doors"][id]["pos"]
		if Vector2(dp.x - global_position.x, dp.z - global_position.z).length() < 3.0:
			door_id = id
	if door_id != "":
		var dd: Dictionary = game.map_info["doors"][door_id]
		prompt = "[E] Clear debris to %s  —  %d" % [game.map_info["zone_names"][dd["zone"]], dd["cost"]]
		if not blocked and Input.is_action_just_pressed("interact"):
			buy("door", door_id)
	elif best != null:
		prompt = _station_prompt(best)
		if not blocked and Input.is_action_just_pressed("interact"):
			_use_station(best)
	game.ui.set_prompt(prompt)

func _has(id: String) -> int:
	for i in weapons.size():
		if weapons[i]["id"] == id:
			return i
	return -1

func _station_prompt(st: Dictionary) -> String:
	var item: String = st["item"]
	match st["type"]:
		"wall":
			var w: Dictionary = WeaponDB.LIST[item]
			if game.level() < w["unlock"]:
				return "%s  —  LOCKED (reach Level %d)" % [w["name"], w["unlock"]]
			if _has(item) >= 0:
				return "[E] Buy %s ammo  —  %d" % [w["name"], w["cost"] / 2]
			return "[E] Buy %s  —  %d" % [w["name"], w["cost"]]
		"armory_weapons":
			return "[E] Open Weapon Armory"
		"armory_equipment":
			return "[E] Open Equipment Armory"
		"crate":
			if game.crate_busy:
				return "Mystery Crate is busy..."
			return "[E] Mystery Crate  —  %d" % WeaponDB.CRATE_COST
		"perk":
			var p: Dictionary = WeaponDB.PERKS[item]
			if perks.has(item):
				return "You already have %s" % p["name"]
			return "[E] %s  —  %d  (%s)" % [p["name"], p["cost"], p["desc"]]
		"upgrade":
			if weapons[cur]["up"]:
				return "This weapon is already overcharged"
			return "[E] Overcharge %s  —  %d" % [stat["name"], WeaponDB.UPGRADE_COST]
	return ""

func _use_station(st: Dictionary) -> void:
	var item: String = st["item"]
	match st["type"]:
		"wall":
			if game.level() < WeaponDB.LIST[item]["unlock"]:
				game.ui.toast("Locked until Level %d" % WeaponDB.LIST[item]["unlock"])
				game.fx.sound("deny", null, -6.0)
			elif _has(item) >= 0:
				buy("ammo", item)
			else:
				buy("weapon", item)
		"armory_weapons":
			game.ui.open_armory("weapons")
		"armory_equipment":
			game.ui.open_armory("equipment")
		"crate":
			if not game.crate_busy:
				buy("crate", "")
		"perk":
			if not perks.has(item):
				buy("perk", item)
		"upgrade":
			if not weapons[cur]["up"]:
				buy("upgrade", weapons[cur]["id"])

func buy(kind: String, item: String) -> void:
	var cost: int = game.price(kind, item)
	if game.my_points() < cost:
		game.ui.toast("Not enough points (%d needed)" % cost)
		game.fx.sound("deny", null, -6.0)
		return
	var held: Array = []
	for w in weapons:
		held.append(w["id"])
	game.rpc_buy.rpc_id(1, kind, item, held)

func apply_grant(kind: String, item: String) -> void:
	game.fx.sound("buy", null, -4.0)
	match kind:
		"weapon":
			give_weapon(item, false)
			game.ui.toast("Bought %s" % WeaponDB.LIST[item]["name"])
		"ammo":
			var i := _has(item)
			if i >= 0:
				_refill(i)
			game.ui.toast("Ammo refilled")
		"perk":
			perks[item] = true
			if item == "jugg":
				max_health = 250.0
				health = 250.0
			game.ui.toast("Perk: %s" % WeaponDB.PERKS[item]["name"])
		"upgrade":
			var i := _has(item)
			if i >= 0:
				weapons[i]["up"] = true
				_refill(i)
				if i == cur:
					_refresh_weapon()
			game.fx.sound("upgrade", null, -2.0)
			game.ui.toast("%s OVERCHARGED" % WeaponDB.LIST[item]["name"])
		"equip":
			match item:
				"frag":
					grenades = mini(grenades + 2, 4)
				"armor":
					armor = 150.0
				"selfrevive":
					equip["selfrevive"] = 1
				"sentry":
					equip["sentry"] += 1
				"airstrike":
					equip["airstrike"] += 1
				"ammo":
					for k in weapons.size():
						_refill(k)
			game.ui.toast("Got %s" % WeaponDB.EQUIP[item]["name"])

func _refill(i: int) -> void:
	var s := WeaponDB.stat(weapons[i]["id"], weapons[i]["up"])
	weapons[i]["mag"] = s["mag"]
	weapons[i]["reserve"] = s["reserve"]

func give_weapon(id: String, up: bool) -> void:
	var i := _has(id)
	if i >= 0:
		if up:
			weapons[i]["up"] = true
		_refill(i)
		cur = i
	else:
		var s := WeaponDB.stat(id, up)
		var entry := {"id": id, "mag": s["mag"], "reserve": s["reserve"], "up": up}
		var slots := 3 if perks.has("holster") else 2
		if weapons.size() < slots:
			weapons.append(entry)
			cur = weapons.size() - 1
		else:
			weapons[cur] = entry
	reload_t = 0.0
	switch_t = 0.4
	_refresh_weapon()

# ================================================================= damage / revive
@rpc("any_peer", "call_local", "reliable")
func take_damage(amt: float, from: Vector3) -> void:
	if not is_local or pstate != "alive" or invuln > 0.0:
		return
	if armor > 0.0:
		var ab := minf(armor, amt * 0.7)
		armor -= ab
		amt -= ab
	health -= amt
	regen_delay = 2.5 if perks.has("medic") else 4.0
	shake = minf(shake + 0.12, 0.6)
	game.ui.damage_flash(from)
	game.fx.sound("hurt", null, -8.0, randf_range(0.9, 1.1))
	if health <= 0.0:
		if equip["selfrevive"] > 0:
			equip["selfrevive"] = 0
			health = max_health * 0.6
			invuln = 2.5
			game.ui.banner("SELF-REVIVE USED", "Get back in there")
			game.fx.sound("revive", null, -2.0)
		else:
			_go_down()

func _go_down() -> void:
	pstate = "downed"
	health = 0.0
	bleed = 30.0
	perks.clear()
	max_health = 100.0
	armor = 0.0
	ads_t = 0.0
	game.fx.sound("down", null, 0.0)
	game.ui.banner("YOU ARE DOWN", "Hold out. A teammate can revive you.")
	game.notify_down.rpc_id(1)
	if weapons.size() > 1:
		var pi := _has("p226")
		if pi >= 0:
			_switch(pi)

func _bleed_out() -> void:
	pstate = "dead"
	game.ui.banner("BLED OUT", "You'll respawn at the start of the next wave")

@rpc("any_peer", "call_local", "reliable")
func do_revive() -> void:
	if not is_local or pstate != "downed":
		return
	pstate = "alive"
	health = max_health * 0.5
	invuln = 1.5
	regen_delay = 1.5
	game.fx.sound("revive", null, -2.0)
	game.ui.banner("REVIVED", "")

func respawn(pos: Vector3) -> void:
	if pstate != "dead":
		return
	pstate = "alive"
	max_health = 100.0
	health = 100.0
	global_position = pos
	velocity = Vector3.ZERO
	weapons = [{"id": "p226", "mag": 15, "reserve": 60, "up": false}]
	cur = 0
	grenades = 2
	head.position.y = 1.62
	_refresh_weapon()
	game.ui.banner("RESPAWNED", "Pistol only. Earn it back.")

func add_shake(v: float) -> void:
	shake = minf(shake + v, 1.0)

# ================================================================= cosmetics
func _process(delta: float) -> void:
	if not is_local:
		return
	shake = move_toward(shake, 0.0, delta * 1.5)
	var sh := shake * shake
	cam.h_offset = randf_range(-1, 1) * sh * 0.12
	cam.v_offset = randf_range(-1, 1) * sh * 0.12
	var zoom: float = lerpf(1.0, stat.get("zoom", 1.0), ads_t)
	cam.fov = lerpf(cam.fov, game.fov / zoom, clampf(delta * 18.0, 0, 1))
	_sway = _sway.lerp(Vector2.ZERO, clampf(delta * 8.0, 0, 1))
	_kick = move_toward(_kick, 0.0, delta * 0.6)
	var hs := Vector2(velocity.x, velocity.z).length()
	var bob := Vector3(sin(_bob) * 0.012, absf(cos(_bob)) * 0.014, 0) * clampf(hs / 5.0, 0, 1.5) * (1.0 - ads_t * 0.85)
	var real_arms := arms.has("real")
	var hip := Vector3.ZERO if real_arms else HIP_POS
	var ads := ADS_POS if not real_arms else Vector3.ZERO
	if _sight and is_instance_valid(_sight):
		# put the Sight empty dead center, 0.3 m in front of the eye
		var o := vm.global_transform.affine_inverse() * _sight.global_position
		ads = Vector3(-o.x, -o.y, -0.3 - o.z)
	var pos := hip.lerp(ads, ads_t) + bob + Vector3(0, 0, _kick)
	var rot := Vector3(_kick * 2.0 - _sway.y * 0.002, -_sway.x * 0.002, 0)
	var anim_busy := false
	if real_arms:
		if reload_t > 0.0:
			anim_busy = Assets.has_clip(arms, "reload")
		elif melee_t > 0.0:
			anim_busy = _arm_anim("melee")
		elif switch_t > 0.0:
			anim_busy = Assets.has_clip(arms, "draw")
		elif sprinting:
			anim_busy = _arm_anim("sprint")
		elif fire_cd <= 0.0 or not Assets.has_clip(arms, "fire"):
			_arm_anim("idle")
	if sprinting and not anim_busy:
		pos += Vector3(-0.05, -0.04, 0.02)
		rot += Vector3(-0.35, 0.6, 0.2)
	if reload_t > 0.0 and not anim_busy:
		pos += Vector3(0, -0.12, 0.05)
		rot += Vector3(-0.6, 0, 0.35)
	if switch_t > 0.0 and not anim_busy:
		pos.y -= switch_t * 0.6
	if melee_t > 0.3 and not anim_busy:
		pos += Vector3(-0.1, 0.05, -0.25)
		rot += Vector3(0, 0.8, 0)
	vm.position = vm.position.lerp(pos, clampf(delta * 20.0, 0, 1))
	vm.rotation = vm.rotation.lerp(rot, clampf(delta * 16.0, 0, 1))
	if vm_gun and stat["cls"] == "minigun":
		vm_gun.rotation.z += delta * 40.0 * _spin
	var scoped: bool = stat["cls"] == "sniper" and ads_t > 0.85
	vm.visible = not scoped and pstate != "dead"
	game.ui.set_scope(scoped)
	muzzle_mesh.visible = _flash_t > 0.0
	muzzle_mesh.rotation.z = randf() * TAU
	muzzle_light.light_energy = 3.0 if _flash_t > 0.0 else 0.0
	if vm_cam:
		vm_cam.global_transform = cam.global_transform
		vm_cam.h_offset = cam.h_offset
		vm_cam.v_offset = cam.v_offset
		vm_cam.fov = lerpf(68.0, 52.0, ads_t)

# ================================================================= puppet
@rpc("authority", "call_remote", "unreliable_ordered")
func net_state(p: Vector3, yaw: float, pt: float, wid: String, flags: int) -> void:
	_net_pos = p
	_net_yaw = yaw
	pitch = pt
	crouching = flags & 1 != 0
	pstate = "downed" if flags & 2 else ("dead" if flags & 4 else "alive")
	var up := flags & 16 != 0
	if wid != _wid or up != _wup:
		_wid = wid
		_wup = up
		if puppet_gun:
			puppet_gun.queue_free()
		if WeaponDB.LIST.has(wid):
			puppet_gun = Models.gun(wid, up)
			body["gun"].add_child(puppet_gun)
	if not _has_net:
		global_position = p
		_has_net = true

@rpc("authority", "call_remote", "unreliable")
func fire_fx(from: Vector3, to: Vector3, snd: String) -> void:
	var m := from
	if puppet_gun and is_instance_valid(puppet_gun):
		m = Assets.find(puppet_gun, "Muzzle").global_position
	game.fx.tracer(m, to)
	game.fx.flash(m)
	game.fx.sound(snd, m, 0.0, randf_range(0.95, 1.05), 120.0)

@rpc("authority", "call_remote", "unreliable")
func volt_fx(pts: Array) -> void:
	game.fx.lightning(pts)
	game.fx.sound("zap", global_position, 0.0)

func _puppet(delta: float) -> void:
	var prev := global_position
	global_position = global_position.lerp(_net_pos, clampf(delta * 15.0, 0, 1))
	velocity = (global_position - prev) / maxf(delta, 0.001)
	rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(delta * 15.0, 0, 1))
	var r: Node3D = body["root"]
	visible = pstate != "dead"
	var hs := Vector2(velocity.x, velocity.z).length()
	var down := pstate == "downed"
	name_tag.text = display_name + ("\n+ DOWNED  -  REVIVE +" if down else "")
	name_tag.modulate = Color(1, 0.3, 0.3) if down else (TEAM_COLORS[slot % TEAM_COLORS.size()] as Color).lightened(0.5)
	if body.has("real"):
		var played := false
		if down:
			played = Assets.play(body, "downed")
		elif hs > 5.5:
			played = Assets.play(body, "run")
		elif hs > 0.3:
			played = Assets.play(body, "walk")
		if not played:
			Assets.play(body, "idle")
		if down and not Assets.has_clip(body, "downed"):
			r.rotation.x = lerpf(r.rotation.x, 1.35, clampf(delta * 6.0, 0, 1))
		elif not down:
			r.rotation.x = lerpf(r.rotation.x, 0.0, clampf(delta * 6.0, 0, 1))
		return
	_phase += delta * hs * 1.9
	var sw := sin(_phase) * clampf(hs / 4.0, 0, 1)
	body["legL"].rotation.x = sw * 0.7
	body["legR"].rotation.x = -sw * 0.7
	body["armL"].rotation.x = -1.25 - pitch * 0.6
	body["armR"].rotation.x = -1.2 - pitch * 0.6
	body["gun"].rotation.x = pitch * 0.6
	r.rotation.x = lerpf(r.rotation.x, 1.35 if down else 0.0, clampf(delta * 6.0, 0, 1))
	r.position.y = lerpf(r.position.y, 0.3 if down else (-0.25 if crouching else 0.0), clampf(delta * 8.0, 0, 1))
