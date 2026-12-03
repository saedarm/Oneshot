extends Node3D
## Visual + audio effects. Purely cosmetic, runs on every peer.

var game
var _streams := {}
var _decals: Array = []
var _hole_tex: GradientTexture2D
var _scorch_tex: GradientTexture2D

func _ready() -> void:
	_hole_tex = Assets.texture("fx/bullet_hole.png")
	if _hole_tex == null:
		_hole_tex = _radial(Color(0.03, 0.03, 0.03, 1.0), Color(0.1, 0.1, 0.1, 0.0))
	_scorch_tex = Assets.texture("fx/scorch.png")
	if _scorch_tex == null:
		_scorch_tex = _radial(Color(0.02, 0.02, 0.02, 0.9), Color(0.05, 0.04, 0.03, 0.0))

func _radial(a: Color, b: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	g.add_point(0.35, a)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t

# ------------------------------------------------------------------ audio
func stream(sname: String) -> AudioStream:
	if not _streams.has(sname):
		var path := "res://sounds/%s.wav" % sname
		_streams[sname] = load(path) if ResourceLoader.exists(path) else null
	return _streams[sname]

func sound(sname: String, pos = null, vol_db := 0.0, pitch := 1.0, max_dist := 80.0) -> void:
	var s := stream(sname)
	if s == null:
		return
	var p: Node
	if pos == null:
		var a := AudioStreamPlayer.new()
		a.stream = s
		a.volume_db = vol_db
		a.pitch_scale = pitch
		p = a
		add_child(a)
		a.play()
		a.finished.connect(a.queue_free)
	else:
		var a3 := AudioStreamPlayer3D.new()
		a3.stream = s
		a3.volume_db = vol_db
		a3.pitch_scale = pitch
		a3.max_distance = max_dist
		a3.unit_size = 6.0
		add_child(a3)
		a3.global_position = pos
		a3.play()
		a3.finished.connect(a3.queue_free)

func loop_player(sname: String, parent: Node3D, vol_db := 0.0) -> AudioStreamPlayer3D:
	var s := stream(sname)
	if s == null:
		return null
	var dup: AudioStream = s.duplicate()
	if dup is AudioStreamWAV:
		dup.loop_mode = AudioStreamWAV.LOOP_FORWARD
		dup.loop_begin = 0
		dup.loop_end = int(dup.get_length() * dup.mix_rate)
	var a := AudioStreamPlayer3D.new()
	a.stream = dup
	a.volume_db = vol_db
	a.max_distance = 140.0
	a.unit_size = 12.0
	a.autoplay = true
	parent.add_child(a)
	return a

# ------------------------------------------------------------------ visuals
func _later_free(n: Node, t: float) -> void:
	get_tree().create_timer(t).timeout.connect(func(): if is_instance_valid(n): n.queue_free())

func _flat_mat(c: Color, emit := 0.0, billboard := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m

func tracer(from: Vector3, to: Vector3, color := Color(1.0, 0.85, 0.5), width := 0.025) -> void:
	var len := from.distance_to(to)
	if len < 0.5:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, len)
	mi.mesh = bm
	var m := _flat_mat(color, 3.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (from + to) * 0.5
	if not (to - from).normalized().is_equal_approx(Vector3.UP):
		mi.look_at(to, Vector3.UP)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.08)
	tw.tween_callback(mi.queue_free)

func flash(pos: Vector3, color := Color(1, 0.75, 0.4), energy := 3.0, rng := 5.0, t := 0.06) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.layers = 3
	add_child(l)
	l.global_position = pos
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, t)
	tw.tween_callback(l.queue_free)

func _burst(pos: Vector3, amount: int, color_a: Color, color_b: Color, size: float, vel_min: float, vel_max: float, life: float, grav: float, dir := Vector3.UP, spread := 180.0, emit := 0.0, tex_name := "") -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = _flat_mat(Color.WHITE, emit, true)
	if tex_name != "":
		var t := Assets.texture("fx/%s.png" % tex_name)
		if t:
			qm.material.albedo_texture = t
	p.mesh = qm
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = vel_min
	p.initial_velocity_max = vel_max
	p.gravity = Vector3(0, grav, 0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	var g := Gradient.new()
	g.set_color(0, color_a)
	g.set_color(1, Color(color_b, 0.0))
	p.color_ramp = g
	var c := Curve.new()
	c.add_point(Vector2(0, 0.6))
	c.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = c
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_later_free(p, life + 0.3)
	return p

func _decal(pos: Vector3, normal: Vector3, tex: Texture2D, size: float) -> void:
	var d := Decal.new()
	d.texture_albedo = tex
	d.size = Vector3(size, 0.3, size)
	d.cull_mask = 1
	add_child(d)
	d.global_position = pos
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	d.global_basis = Basis(side, up, side.cross(up)).orthonormalized()
	d.rotate_object_local(Vector3.UP, randf() * TAU)
	_decals.append(d)
	if _decals.size() > 90:
		var old = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()

func impact(pos: Vector3, normal: Vector3) -> void:
	_burst(pos + normal * 0.05, 8, Color(1, 0.8, 0.4), Color(1, 0.4, 0.1), 0.04, 3, 7, 0.25, -12, normal, 40, 4.0, "spark")
	_burst(pos + normal * 0.1, 5, Color(0.6, 0.57, 0.5, 0.7), Color(0.5, 0.5, 0.5), 0.35, 0.5, 1.5, 0.7, 0.5, normal, 30, 0.0, "smoke")
	_decal(pos, normal, _hole_tex, 0.12)

func blood(pos: Vector3) -> void:
	_burst(pos, 14, Color(0.6, 0.02, 0.02), Color(0.3, 0.0, 0.0), 0.12, 1.5, 4.5, 0.45, -9.0, Vector3.UP, 180.0, 0.0, "blood")

func explosion(pos: Vector3, radius: float) -> void:
	var s := clampf(radius / 5.0, 0.5, 2.0)
	flash(pos + Vector3.UP, Color(1.0, 0.6, 0.25), 14.0 * s, radius * 3.0, 0.45)
	_burst(pos, 40, Color(1.0, 0.85, 0.4), Color(0.9, 0.2, 0.0), 1.2 * s, 2, 9 * s, 0.5, 2.0, Vector3.UP, 180, 6.0, "fire")
	_burst(pos, 28, Color(0.25, 0.23, 0.2, 0.9), Color(0.15, 0.15, 0.15), 2.2 * s, 1, 4 * s, 2.2, 1.2, Vector3.UP, 70, 0.0, "smoke")
	_burst(pos, 30, Color(1, 0.8, 0.4), Color(1, 0.3, 0.0), 0.06, 8, 20, 0.8, -14, Vector3.UP, 80, 5.0, "spark")
	_decal(pos + Vector3.UP * 0.1, Vector3.UP, _scorch_tex, radius * 0.9)
	sound("explosion", pos, 6.0, randf_range(0.85, 1.05), 200.0)
	if game and game.local_player and is_instance_valid(game.local_player):
		var d: float = game.local_player.global_position.distance_to(pos)
		if d < radius * 5.0:
			game.local_player.add_shake(clampf(1.2 - d / (radius * 5.0), 0.1, 1.0))

func lightning(points: Array) -> void:
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var prev := a
		var segs := 6
		for k in range(1, segs + 1):
			var t := float(k) / segs
			var p := a.lerp(b, t)
			if k < segs:
				p += Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))
			tracer(prev, p, Color(0.5, 0.9, 1.0), 0.05)
			prev = p
		flash(b, Color(0.4, 0.8, 1.0), 5.0, 6.0, 0.15)
