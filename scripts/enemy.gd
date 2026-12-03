extends CharacterBody3D
## One script for every enemy type. The host runs the AI; clients only
## interpolate toward the host's snapshots and animate.

const STATS := {
	"grunt":  {"hp": 100.0, "speed": 3.8, "dmg": 7.0, "range": 30.0, "stop": 13.0},
	"rusher": {"hp": 90.0, "speed": 6.6, "dmg": 28.0},
	"dog":    {"hp": 60.0, "speed": 8.6, "dmg": 16.0},
	"c4dog":  {"hp": 50.0, "speed": 7.9, "dmg": 0.0},
	"jugg":   {"hp": 1500.0, "speed": 2.4, "dmg": 9.0, "range": 26.0, "stop": 8.0},
	"heli":   {"hp": 3000.0, "speed": 11.0, "dmg": 10.0},
}

var game
var eid := 0
var etype := "grunt"
var wave := 1
var hp := 100.0
var dead := false
var state := 0          # 0 move/idle, 1 shooting, 2 melee
var parts := {}
var is_host := false

# client interpolation
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _has_net := false
var _last_pos := Vector3.ZERO
var _phase := 0.0
var _gun: Node3D

# host AI
var agent: NavigationAgent3D
var _path_cd := 0.0
var _shoot_cd := 1.0
var _burst := 0
var _attack_cd := 0.0
var _beep_cd := 0.0
var _orbit := 0.0
var _strafe_cd := 4.0
var _missile_cd := 8.0
var _bark_cd := 0.0
var _loop: AudioStreamPlayer3D

func _ready() -> void:
	is_host = multiplayer.is_server()
	add_to_group("enemy")
	var s: Dictionary = STATS[etype]
	hp = s["hp"] * (1.0 + (wave - 1) * (0.08 if etype in ["jugg", "heli"] else 0.15))
	collision_layer = 4
	collision_mask = 1 | 2 if is_host else 0
	var cs := CollisionShape3D.new()
	add_child(cs)
	match etype:
		"dog", "c4dog":
			var sh := BoxShape3D.new()
			sh.size = Vector3(0.5, 0.9, 1.2)
			cs.shape = sh
			cs.position.y = 0.45
			parts = Models.dog(etype == "c4dog")
		"heli":
			var sh := BoxShape3D.new()
			sh.size = Vector3(3.0, 2.4, 9.0)
			cs.shape = sh
			cs.position.z = 1.5
			parts = Models.heli()
			collision_mask = 0
		_:
			var sh := CapsuleShape3D.new()
			sh.radius = 0.38
			sh.height = 1.85
			cs.shape = sh
			cs.position.y = 0.93
			var pal := {"uniform": Color(0.3, 0.33, 0.22), "vest": Color(0.2, 0.21, 0.15), "skin": Color(0.72, 0.58, 0.48), "helmet": Color(0.22, 0.25, 0.17), "boots": Color(0.1, 0.09, 0.08)}
			if etype == "rusher":
				pal = {"uniform": Color(0.1, 0.1, 0.11), "vest": Color(0.16, 0.15, 0.14), "skin": Color(0.12, 0.12, 0.12), "helmet": Color(0.08, 0.08, 0.08), "boots": Color(0.05, 0.05, 0.05), "extra": Color(0.7, 0.05, 0.05)}
			elif etype == "jugg":
				pal = {"uniform": Color(0.12, 0.13, 0.12), "vest": Color(0.1, 0.1, 0.1), "skin": Color(0.6, 0.5, 0.4), "helmet": Color(0.18, 0.19, 0.2), "boots": Color(0.06, 0.06, 0.06)}
			parts = Models.humanoid(pal, etype == "jugg", etype)
			if etype == "jugg":
				parts["root"].scale = Vector3.ONE * 1.3
				sh.radius = 0.55
				sh.height = 2.4
				cs.position.y = 1.2
			if etype == "rusher":
				var holder: Node3D = parts["gun"] if parts.has("real") else parts["armR"]
				Models.box(holder, Vector3(0.03, 0.05, 0.3), Vector3(0, -0.62, -0.15) if not parts.has("real") else Vector3(0, 0, -0.15), Models.mat(Color(0.7, 0.7, 0.72), 0.2, 0.9))
			else:
				_gun = Models.gun("m60" if etype == "jugg" else ("ak47" if randf() < 0.5 else "m4"))
				parts["gun"].add_child(_gun)
	add_child(parts["root"])
	if etype == "heli":
		_loop = game.fx.loop_player("rotor", self, 4.0)
	if is_host and etype != "heli":
		agent = NavigationAgent3D.new()
		agent.path_desired_distance = 0.8
		agent.target_desired_distance = 1.0
		agent.radius = 0.5
		agent.height = 1.8
		agent.path_max_distance = 4.0
		add_child(agent)
	_last_pos = global_position
	_orbit = randf() * TAU
	_bark_cd = randf_range(1.0, 5.0)

func net_update(p: Vector3, yaw: float, st: int) -> void:
	if not _has_net or p.distance_to(global_position) > 6.0:
		global_position = p
		rotation.y = yaw
	_net_pos = p
	_net_yaw = yaw
	state = st
	_has_net = true

func is_head(hit_pos: Vector3) -> bool:
	if etype in ["grunt", "rusher"]:
		return hit_pos.y - global_position.y > 1.52
	if etype == "jugg":
		return hit_pos.y - global_position.y > 2.0
	if etype in ["dog", "c4dog"]:
		return (hit_pos - global_position).dot(-global_basis.z) > 0.4 and hit_pos.y - global_position.y > 0.6
	return false

## host only; returns true when this hit kills
func take_damage(dmg: float, head: bool, kind: String) -> bool:
	if dead:
		return false
	var m := 1.0
	if etype == "jugg":
		m = 1.0 if head else 0.5
		if kind == "explosion" or kind == "rocket":
			m = 1.6
	elif etype == "heli":
		m = 0.6
		if kind == "explosion" or kind == "rocket":
			m = 3.0
		elif kind == "volt":
			m = 1.2
	hp -= dmg * m
	return hp <= 0.0

# ------------------------------------------------------------------ host AI
func _physics_process(delta: float) -> void:
	if dead:
		return
	if not is_host:
		if _has_net:
			global_position = global_position.lerp(_net_pos, clampf(delta * 12.0, 0.0, 1.0))
			rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(delta * 12.0, 0.0, 1.0))
		return
	if etype == "heli":
		_heli(delta)
		return
	var s: Dictionary = STATS[etype]
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = -0.5
	var tgt = game.nearest_player(global_position)
	if tgt == null:
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		return
	var tp: Vector3 = tgt.global_position
	var to_t := tp - global_position
	to_t.y = 0
	var dist := to_t.length()
	_path_cd -= delta
	if _path_cd <= 0.0:
		agent.target_position = tp
		_path_cd = 0.3 if dist < 15.0 else 0.7
	var move := true
	state = 0
	match etype:
		"grunt", "jugg":
			if dist < s["range"] and _los(tgt):
				_shoot(delta, tgt, dist, s)
				if dist < s["stop"]:
					move = false
		"rusher", "dog":
			_attack_cd -= delta
			if dist < 1.8:
				move = false
				state = 2
				if _attack_cd <= 0.0:
					_attack_cd = 0.9 if etype == "rusher" else 0.7
					game.damage_player(tgt.peer_id, s["dmg"] * (1.0 + (wave - 1) * 0.04), global_position)
					game.fx_sound.rpc("knife" if etype == "rusher" else "bite", global_position)
		"c4dog":
			_beep_cd -= delta
			if _beep_cd <= 0.0:
				_beep_cd = clampf(dist / 12.0, 0.15, 1.0)
				game.fx_sound.rpc("beep", global_position)
			if dist < 2.4:
				game.detonate_c4(eid)
				return
	if etype in ["dog", "c4dog"]:
		_bark_cd -= delta
		if _bark_cd <= 0.0:
			_bark_cd = randf_range(2.5, 6.0)
			game.fx_sound.rpc("bark", global_position)
	var spd: float = s["speed"]
	if move:
		var nxt := agent.get_next_path_position()
		var dir := nxt - global_position
		dir.y = 0
		if dir.length() < 0.1:
			dir = to_t
		dir = dir.normalized()
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		if state == 0:
			_face(dir, delta)
		else:
			_face(to_t, delta)
	else:
		# hold position but keep shuffling sideways so they're not statues
		var side := global_basis.x * sin(Time.get_ticks_msec() / 700.0 + eid) * (1.6 if etype == "grunt" else 0.6)
		velocity.x = move_toward(velocity.x, side.x, 30 * delta)
		velocity.z = move_toward(velocity.z, side.z, 30 * delta)
		_face(to_t, delta)
	# separation so they don't stack inside each other
	for o in game.enemies.values():
		if o == self or o.etype == "heli":
			continue
		var off: Vector3 = global_position - o.global_position
		off.y = 0
		var d := off.length()
		if d < 1.0 and d > 0.001:
			velocity += off / d * (1.0 - d) * 6.0
	move_and_slide()

func _face(dir: Vector3, delta: float) -> void:
	if dir.length() < 0.01:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 10.0, 0, 1))

func _los(tgt) -> bool:
	var from := global_position + Vector3(0, 1.35 if etype != "heli" else -1.0, 0)
	var to: Vector3 = tgt.global_position + Vector3(0, 1.35, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _shoot(delta: float, tgt, dist: float, s: Dictionary) -> void:
	state = 1
	_shoot_cd -= delta
	if _shoot_cd > 0.0:
		return
	if _burst <= 0:
		_burst = 22 if etype == "jugg" else randi_range(3, 5)
	_burst -= 1
	_shoot_cd = 0.1 if etype == "jugg" else 0.14
	if _burst == 0:
		_shoot_cd = randf_range(1.6, 2.2) if etype == "jugg" else randf_range(0.9, 1.8)
	var chance := clampf(0.5 - dist * 0.013, 0.08, 0.5)
	if tgt.velocity.length() > 5.5:
		chance *= 0.6
	if tgt.crouching:
		chance *= 0.8
	var aim: Vector3 = tgt.global_position + Vector3(0, 1.3, 0)
	var hit := randf() < chance
	var end := aim if hit else aim + Vector3(randf_range(-1.5, 1.5), randf_range(-0.8, 1.2), randf_range(-1.5, 1.5))
	var muzzle := global_position + Vector3(0, 1.35 * (1.3 if etype == "jugg" else 1.0), 0) - global_basis.z * 0.7
	game.fx_shot.rpc(muzzle, end, 1 if etype == "jugg" else 0)
	if hit:
		game.damage_player(tgt.peer_id, s["dmg"] * (1.0 + (wave - 1) * 0.05), global_position)

func _heli(delta: float) -> void:
	var center: Vector3 = game.players_center()
	_orbit += delta * 0.22
	var desired := center + Vector3(cos(_orbit) * 24.0, 19.0, sin(_orbit) * 24.0)
	global_position = global_position.move_toward(desired, STATS["heli"]["speed"] * delta)
	var look := center - global_position
	look.y = 0
	_face(look, delta * 0.5)
	var tgt = game.nearest_player(global_position)
	if tgt == null:
		return
	_strafe_cd -= delta
	_missile_cd -= delta
	if _strafe_cd <= 0.0 and _los(tgt):
		if _burst <= 0:
			_burst = 18
		_burst -= 1
		_strafe_cd = 0.09
		if _burst == 0:
			_strafe_cd = randf_range(3.0, 5.0)
		state = 1
		var aim: Vector3 = tgt.global_position + Vector3(0, 1.2, 0)
		var hit := randf() < 0.28
		var end := aim if hit else aim + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		game.fx_shot.rpc(global_position + Vector3(0, -1.0, 0) - global_basis.z * 3.3, end, 2)
		if hit:
			game.damage_player(tgt.peer_id, STATS["heli"]["dmg"] * (1.0 + (wave - 1) * 0.04), global_position)
	if _missile_cd <= 0.0:
		_missile_cd = randf_range(7.0, 10.0)
		for side in [-1, 1]:
			var from: Vector3 = global_position + global_basis.x * 2.0 * side + Vector3(0, -0.5, 0)
			var aim2: Vector3 = tgt.global_position + Vector3(randf_range(-2, 2), 0.5, randf_range(-2, 2))
			game.spawn_projectile.rpc("missile", from, (aim2 - from).normalized() * 30.0, 0, 70.0 * (1.0 + (wave - 1) * 0.04), 5.0, game.next_proj_id())

# ------------------------------------------------------------------ cosmetics (all peers)
func _process(delta: float) -> void:
	if etype == "heli":
		parts["rotor"].rotate_y(delta * 30.0)
		parts["trotor"].rotate_x(delta * 40.0)
		if dead:
			rotate_y(delta * 4.0)
		return
	if dead:
		return
	var spd := (global_position - _last_pos).length() / maxf(delta, 0.001)
	_last_pos = global_position
	if parts.has("blink"):
		var on := fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.2
		parts["blink"].visible = on
		parts["blink_light"].visible = on
	if parts.has("real"):
		_animate(spd)
		return
	_phase += delta * spd * (1.6 if etype in ["dog", "c4dog"] else 1.9)
	var sw := sin(_phase) * clampf(spd / 4.0, 0.0, 1.0)
	if etype in ["dog", "c4dog"]:
		var legs: Array = parts["legs"]
		for i in legs.size():
			legs[i].rotation.x = sw * 0.8 * (1 if i % 2 == 0 else -1) * (1 if i < 2 else -1)
		parts["head"].rotation.x = sin(_phase * 0.5) * 0.1
	else:
		parts["legL"].rotation.x = sw * 0.7
		parts["legR"].rotation.x = -sw * 0.7
		if etype == "rusher":
			parts["armL"].rotation.x = -sw * 0.8
			parts["armR"].rotation.x = sw * 0.8 if state != 2 else -2.2 + sin(Time.get_ticks_msec() / 60.0) * 0.8
		else:
			parts["armL"].rotation.x = -1.25
			parts["armR"].rotation.x = -1.2
		parts["root"].position.y = absf(sw) * 0.04

## Real (rigged) models: pick a clip from movement speed and AI state.
func _animate(spd: float) -> void:
	if etype in ["dog", "c4dog"]:
		if state == 2 and Assets.play(parts, "bite"):
			return
		if spd > 0.3:
			if not Assets.play(parts, "run"):
				Assets.play(parts, "walk")
		else:
			Assets.play(parts, "idle")
		return
	if state == 2 and Assets.play(parts, "melee"):
		return
	if state == 1:
		if spd < 0.5 and Assets.play(parts, "shoot"):
			return
		var side := global_basis.x.dot((_net_pos - global_position) if not is_host else velocity)
		if Assets.play(parts, "strafe_r" if side > 0 else "strafe_l"):
			return
	if spd > 4.5:
		if etype == "rusher" and Assets.play(parts, "sprint"):
			return
		if Assets.play(parts, "run"):
			return
	if spd > 0.3:
		if etype == "jugg" and Assets.play(parts, "heavy_walk"):
			return
		if Assets.play(parts, "walk"):
			return
	Assets.play(parts, "idle")

## all peers: play the death
func die() -> void:
	dead = true
	collision_layer = 0
	collision_mask = 0
	remove_from_group("enemy")
	if _loop:
		_loop.stop()
	var r: Node3D = parts["root"]
	var tw := create_tween()
	if etype == "heli":
		tw.tween_property(self, "global_position:y", 0.5, 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): game.fx.explosion(global_position, 9.0))
		tw.tween_property(r, "scale", Vector3(1, 0.4, 1), 0.2)
		tw.tween_interval(6.0)
	elif parts.has("real") and _play_death():
		tw.tween_interval(4.5)
		tw.tween_property(r, "position:y", -1.5, 1.5)
	else:
		var fall := -PI / 2 if randf() < 0.5 else PI / 2
		if etype in ["dog", "c4dog"]:
			tw.tween_property(r, "rotation:z", fall, 0.35)
		else:
			tw.tween_property(r, "rotation:x", fall, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(r, "position:y", 0.15, 0.5)
		tw.tween_interval(4.0)
		tw.tween_property(r, "position:y", -1.2, 1.5)
	tw.tween_callback(queue_free)

func _play_death() -> bool:
	var opts: Array = []
	for k in parts.get("clips", {}):
		if str(k).begins_with("death"):
			opts.append(k)
	if opts.is_empty():
		return false
	var ap: AnimationPlayer = parts["anim"]
	var clip: String = parts["clips"][opts.pick_random()]
	var anim := ap.get_animation(clip)
	if anim:
		anim.loop_mode = Animation.LOOP_NONE
	ap.play(clip, 0.1)
	return true
