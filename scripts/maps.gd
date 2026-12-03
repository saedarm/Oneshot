class_name MapBuilder
extends RefCounted
## Builds a map out of primitive geometry with procedural materials.
## Every map shares the same topology (start zone + two locked zones behind
## debris doors) but different dressing, lighting and station placement.
##   yard  : x -20..40, z -15..40   (start)
##   west  : x -40..-20             (door at x=-20, z=0)
##   south : x -20..40, z -40..-15  (door at z=-15, x=20)

const MAPS := {
	"dockyard": {"name": "Dockyard", "desc": "Night shipping yard. Containers, cranes, a warehouse and the pier."},
	"village": {"name": "Hill Village", "desc": "Dusk in an old stone village. Piazza, chapel and the graveyard."},
	"facility": {"name": "Facility 9", "desc": "Storm over a military compound. Bunkers, labs and the hangar."},
}

var root: Node3D
var world: Node3D
var map_id := ""
var env_only := false   # true when the map geometry comes from assets/maps/<id>.glb
var mats := {}
var info := {
	"stations": [], "zones": {}, "doors": {}, "player_spawns": [],
	"crate_locs": [], "center": Vector3(10, 0, 5), "zone_names": {},
}

static func build(id: String, nav_root: Node3D, world_root: Node3D) -> Dictionary:
	var b := MapBuilder.new()
	b.root = nav_root
	b.world = world_root
	b.map_id = id
	var custom := Assets.scene(["maps/%s.glb" % id, "maps/%s.tscn" % id])
	b.env_only = custom != null
	match id:
		"village":
			b._village()
		"facility":
			b._facility()
		_:
			b._dockyard()
	if custom:
		b._from_scene(custom)
	return b.info

# ================================================================= helpers
func tex_mat(key: String, base: Color, rough := 0.9, metal := 0.0, uv := 0.25, freq := 0.05, contrast := 0.3, bump := 3.0) -> StandardMaterial3D:
	if mats.has(key):
		return mats[key]
	var real := _photo_mat(key, base, metal)
	if real:
		mats[key] = real
		return real
	var m := StandardMaterial3D.new()
	var n := FastNoiseLite.new()
	n.seed = absi(key.hash()) % 10000
	n.frequency = freq
	n.fractal_octaves = 5
	var g := Gradient.new()
	g.set_color(0, base.darkened(contrast))
	g.set_color(1, base.lightened(contrast * 0.4))
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	t.color_ramp = g
	m.albedo_texture = t
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = bump
	nt.noise = n
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 0.7
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv
	mats[key] = m
	return m

## Real textures from assets/textures/<key>/ (albedo/normal/roughness .png or .jpg).
## Container colors share one "container" folder and are tinted per color.
func _photo_mat(key: String, base: Color, metal: float) -> StandardMaterial3D:
	var folder := "container" if key.begins_with("cont_") else key
	var t := "textures/%s/" % folder
	var alb := Assets.texture([t + "albedo.png", t + "albedo.jpg"])
	if alb == null:
		return null
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	if folder == "container":
		m.albedo_color = base.lightened(0.35)
	var nrm := Assets.texture([t + "normal.png", t + "normal.jpg"])
	if nrm:
		m.normal_enabled = true
		m.normal_texture = nrm
	var rough := Assets.texture([t + "roughness.png", t + "roughness.jpg"])
	m.roughness = 1.0
	if rough:
		m.roughness_texture = rough
	m.metallic = metal
	var meters := Assets.text(t + "scale.txt").to_float()
	if meters <= 0.0:
		meters = 4.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / meters
	return m

## Swaps a box's look for assets/maps/props/<name>.glb, fitted to the box. Returns true if used.
func _prop(parent: Node3D, pname: String, size: Vector3) -> bool:
	if pname == "":
		return false
	var model := Assets.scene(["maps/props/%s.glb" % pname, "maps/props/%s.tscn" % pname])
	if model == null:
		return false
	var holder := Node3D.new()
	holder.add_child(model)
	var bb := Assets.bounds(model)
	if (bb.size.x > bb.size.z) != (size.x > size.z) and absf(size.x - size.z) > 0.3:
		model.rotation.y = PI / 2
	Assets.fit(model, maxf(size.x, maxf(size.y, size.z)))
	if model.rotation.y != 0.0:
		model.position = Vector3(model.position.z, model.position.y, -model.position.x)
	holder.position.y = -size.y * 0.5
	parent.add_child(holder)
	return true

## Removes the placeholder box meshes directly under a station/door once a real model is in.
func _strip_boxes(holder: Node3D) -> void:
	for c in holder.get_children():
		if c is MeshInstance3D and c.name != "Beam":
			c.free()

func block(x: float, z: float, w: float, d: float, h: float, m: Material, y0 := 0.0, rot := 0.0, solid := true, prop := "") -> Node3D:
	var n: Node3D
	if solid:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(w, h, d)
		cs.shape = sh
		sb.add_child(cs)
		n = sb
	else:
		n = Node3D.new()
	if not _prop(n, prop, Vector3(w, h, d)):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, d)
		mi.mesh = bm
		mi.material_override = m
		n.add_child(mi)
	n.position = Vector3(x, y0 + h * 0.5, z)
	n.rotation.y = rot
	root.add_child(n)
	return n

# wall along X at z, from x0..x1, with gap ranges [[a,b],...]
func wall_x(x0: float, x1: float, z: float, h: float, m: Material, t := 0.5, gaps := [], lintel := 0.0) -> void:
	var cuts := [x0]
	for g in gaps:
		cuts.append(g[0])
		cuts.append(g[1])
	cuts.append(x1)
	for i in range(0, cuts.size(), 2):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		if b - a > 0.05:
			block((a + b) * 0.5, z, b - a, t, h, m)
	if lintel > 0.0:
		for g in gaps:
			block((g[0] + g[1]) * 0.5, z, g[1] - g[0], t, h - lintel, m, lintel)

func wall_z(z0: float, z1: float, x: float, h: float, m: Material, t := 0.5, gaps := [], lintel := 0.0) -> void:
	var cuts := [z0]
	for g in gaps:
		cuts.append(g[0])
		cuts.append(g[1])
	cuts.append(z1)
	for i in range(0, cuts.size(), 2):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		if b - a > 0.05:
			block(x, (a + b) * 0.5, t, b - a, h, m)
	if lintel > 0.0:
		for g in gaps:
			block(x, (g[0] + g[1]) * 0.5, t, g[1] - g[0], h - lintel, m, lintel)

## Hollow building with door openings. doors: [["n"|"s"|"e"|"w", offset_along_wall], ...]
func building(cx: float, cz: float, w: float, d: float, h: float, wm: Material, roof_m: Material, doors: Array, light_col := Color(1, 0.8, 0.5)) -> void:
	var gaps := {"n": [], "s": [], "e": [], "w": []}
	for dr in doors:
		var c: float = (cx if dr[0] in ["n", "s"] else cz) + dr[1]
		gaps[dr[0]].append([c - 1.3, c + 1.3])
	wall_x(cx - w / 2, cx + w / 2, cz - d / 2, h, wm, 0.4, gaps["n"], 2.8)
	wall_x(cx - w / 2, cx + w / 2, cz + d / 2, h, wm, 0.4, gaps["s"], 2.8)
	wall_z(cz - d / 2 + 0.2, cz + d / 2 - 0.2, cx - w / 2, h, wm, 0.4, gaps["w"], 2.8)
	wall_z(cz - d / 2 + 0.2, cz + d / 2 - 0.2, cx + w / 2, h, wm, 0.4, gaps["e"], 2.8)
	block(cx, cz, w + 0.6, d + 0.6, 0.35, roof_m, h)
	lamp(Vector3(cx, h - 0.6, cz), light_col, 2.0, maxf(w, d) * 0.8, false, false)

func lamp(pos: Vector3, col: Color, energy := 2.5, rng := 14.0, shadows := false, post := true, flicker := false) -> OmniLight3D:
	if post:
		block(pos.x, pos.z, 0.18, 0.18, pos.y, tex_mat("pole", Color(0.2, 0.2, 0.2), 0.5, 0.8))
		block(pos.x, pos.z, 0.5, 0.3, 0.15, Models.mat(col, 0.3, 0.0, col, 4.0), pos.y, 0.0, false)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadows
	l.position = pos - Vector3(0, 0.25, 0)
	world.add_child(l)
	if flicker:
		var tw := l.create_tween().set_loops()
		tw.tween_property(l, "light_energy", energy * 0.2, 0.08)
		tw.tween_property(l, "light_energy", energy, 0.05)
		tw.tween_interval(randf_range(0.6, 2.5))
	return l

func label(parent: Node3D, text: String, pos: Vector3, col := Color.WHITE, size := 40) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 10
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	return l

func container(x: float, z: float, along_x: bool, col: Color, stack := 1) -> void:
	var m := tex_mat("cont_%s" % col.to_html(), col, 0.6, 0.5, 0.5, 0.15, 0.35, 5.0)
	for i in stack:
		var w := 6.0 if along_x else 2.5
		var d := 2.5 if along_x else 6.0
		block(x, z, w, d, 2.6, m, i * 2.6, 0.0, true, "container")

func zone(id: String, nice: String, spawns: Array, active := false) -> void:
	info["zones"][id] = {"spawns": spawns, "active": active}
	info["zone_names"][id] = nice

func door(id: String, x: float, z: float, along_x: bool, cost: int, opens: String) -> void:
	var holder := StaticBody3D.new()
	holder.collision_layer = 1
	holder.position = Vector3(x, 0, z)
	root.add_child(holder)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.2 if along_x else 0.8, 3.2, 0.8 if along_x else 3.2)
	cs.shape = sh
	cs.position.y = 1.6
	holder.add_child(cs)
	var wood := tex_mat("planks", Color(0.4, 0.28, 0.16), 0.9, 0.0, 0.6, 0.2, 0.4)
	for i in 5:
		var r := deg_to_rad(randf_range(-35, 35))
		var mi := Models.box(holder, Vector3(3.2, 0.25, 0.12) if along_x else Vector3(0.12, 0.25, 3.2), Vector3(0, 0.4 + i * 0.6, 0), wood)
		if along_x:
			mi.rotation.z = r
		else:
			mi.rotation.x = r
	Models.box(holder, Vector3(1.0, 1.0, 1.0), Vector3(0.5, 0.5, 0.2), wood, Vector3(0, 0.4, 0))
	var deb := Assets.scene(["maps/props/debris.glb", "maps/props/debris.tscn"])
	if deb:
		_strip_boxes(holder)
		deb.rotation.y = 0.0 if along_x else PI / 2
		holder.add_child(deb)
	label(holder, "%s\nClear debris  [%d]" % [info["zone_names"].get(opens, opens), cost], Vector3(0, 3.6, 0), Color(1, 0.85, 0.5))
	info["doors"][id] = {"node": holder, "cost": cost, "zone": opens, "pos": Vector3(x, 1.2, z)}

# yaw: station front (+Z local) faces direction (sin yaw, 0, cos yaw)
func station(type: String, item: String, x: float, z: float, yaw: float) -> void:
	var holder := StaticBody3D.new()
	holder.collision_layer = 1
	holder.position = Vector3(x, 0, z)
	holder.rotation.y = yaw
	root.add_child(holder)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	cs.shape = sh
	holder.add_child(cs)
	var cost := 0
	match type:
		"wall":
			var w: Dictionary = WeaponDB.LIST[item]
			cost = w["cost"]
			sh.size = Vector3(1.8, 2.2, 0.3)
			cs.position.y = 1.1
			var board := tex_mat("board", Color(0.3, 0.32, 0.28), 0.85, 0.1, 0.8)
			Models.box(holder, Vector3(1.8, 1.0, 0.12), Vector3(0, 1.5, 0), board)
			Models.box(holder, Vector3(0.12, 1.2, 0.12), Vector3(-0.7, 0.5, 0), board)
			Models.box(holder, Vector3(0.12, 1.2, 0.12), Vector3(0.7, 0.5, 0), board)
			var g := Models.gun(item)
			g.position = Vector3(0.25, 1.48, 0.12)
			g.rotation.y = PI / 2
			g.scale = Vector3.ONE * 1.6
			holder.add_child(g)
			label(holder, "%s  [%d]" % [w["name"], cost], Vector3(0, 2.25, 0.1), Color(0.85, 1.0, 0.85), 34)
		"armory_weapons", "armory_equipment":
			sh.size = Vector3(1.6, 1.5, 0.9)
			cs.position.y = 0.75
			var green := tex_mat("armory", Color(0.22, 0.27, 0.18), 0.7, 0.3, 0.5)
			Models.box(holder, Vector3(1.6, 1.1, 0.9), Vector3(0, 0.55, 0), green)
			Models.box(holder, Vector3(1.2, 0.7, 0.1), Vector3(0, 1.45, -0.2), green, Vector3(-0.3, 0, 0))
			var scr_col := Color(0.2, 1.0, 0.4) if type == "armory_weapons" else Color(0.3, 0.7, 1.0)
			Models.box(holder, Vector3(1.0, 0.55, 0.02), Vector3(0, 1.46, -0.14), Models.mat(scr_col * 0.3, 0.2, 0, scr_col, 2.0), Vector3(-0.3, 0, 0))
			label(holder, "WEAPON ARMORY" if type == "armory_weapons" else "EQUIPMENT ARMORY", Vector3(0, 2.2, 0), scr_col, 38)
			var l := OmniLight3D.new()
			l.light_color = scr_col
			l.light_energy = 1.2
			l.omni_range = 4.0
			l.position = Vector3(0, 1.6, 0.5)
			holder.add_child(l)
		"perk":
			var p: Dictionary = WeaponDB.PERKS[item]
			cost = p["cost"]
			sh.size = Vector3(1.1, 2.3, 0.9)
			cs.position.y = 1.15
			var c: Color = p["color"]
			Models.box(holder, Vector3(1.1, 2.1, 0.9), Vector3(0, 1.05, 0), tex_mat("perk_" + item, c.darkened(0.3), 0.4, 0.5, 0.5))
			Models.box(holder, Vector3(0.9, 0.35, 0.05), Vector3(0, 1.85, 0.46), Models.mat(c, 0.2, 0, c, 3.0))
			Models.box(holder, Vector3(0.7, 0.7, 0.05), Vector3(0, 1.1, 0.46), Models.mat(Color(0.05, 0.05, 0.05), 0.1, 0.5))
			label(holder, "%s  [%d]\n%s" % [p["name"], cost, p["desc"]], Vector3(0, 2.75, 0), c.lightened(0.4), 32)
			var l := OmniLight3D.new()
			l.light_color = c
			l.light_energy = 1.8
			l.omni_range = 4.5
			l.position = Vector3(0, 2.0, 0.8)
			holder.add_child(l)
		"upgrade":
			cost = WeaponDB.UPGRADE_COST
			sh.size = Vector3(2.4, 1.2, 1.1)
			cs.position.y = 0.6
			var metal := tex_mat("bench", Color(0.25, 0.25, 0.28), 0.4, 0.8, 0.5)
			Models.box(holder, Vector3(2.4, 0.15, 1.1), Vector3(0, 1.0, 0), metal)
			Models.box(holder, Vector3(2.2, 0.9, 0.9), Vector3(0, 0.45, 0), metal)
			var purple := Color(0.6, 0.2, 1.0)
			Models.cyl(holder, 0.3, 0.6, Vector3(-0.7, 1.4, 0), Models.mat(purple, 0.2, 0, purple, 4.0))
			Models.cyl(holder, 0.3, 0.6, Vector3(0.7, 1.4, 0), Models.mat(purple, 0.2, 0, purple, 4.0))
			label(holder, "OVERCHARGER  [%d]\nUpgrade your current weapon" % cost, Vector3(0, 2.4, 0), purple.lightened(0.5), 34)
			var l := OmniLight3D.new()
			l.light_color = purple
			l.light_energy = 3.0
			l.omni_range = 6.0
			l.position = Vector3(0, 1.8, 0.4)
			holder.add_child(l)
		"crate":
			cost = WeaponDB.CRATE_COST
			sh.size = Vector3(1.6, 0.9, 0.8)
			cs.position.y = 0.45
			var wood := tex_mat("crate", Color(0.42, 0.28, 0.14), 0.8, 0.0, 0.8, 0.15)
			Models.box(holder, Vector3(1.6, 0.7, 0.8), Vector3(0, 0.35, 0), wood)
			var lid := Models.pivot(holder, Vector3(0, 0.7, -0.4), "Lid")
			Models.box(lid, Vector3(1.62, 0.16, 0.82), Vector3(0, 0.08, 0.4), wood)
			var gold := Color(1.0, 0.8, 0.3)
			var beam := Models.cyl(holder, 0.22, 40.0, Vector3(0, 20.0, 0), _beam_mat(gold))
			beam.name = "Beam"
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var lbl := label(holder, "MYSTERY CRATE  [%d]" % cost, Vector3(0, 1.6, 0), gold, 36)
			lbl.name = "Label"
			var show := Models.pivot(holder, Vector3(0, 1.1, 0), "Show")
			show.name = "Show"
			var l := OmniLight3D.new()
			l.name = "Glow"
			l.light_color = gold
			l.light_energy = 2.0
			l.omni_range = 5.0
			l.position = Vector3(0, 1.2, 0)
			holder.add_child(l)
			info["crate_locs"].append(info["stations"].size())
	var prop_name: String = {"wall": "wallbuy_board", "armory_weapons": "armory", "armory_equipment": "armory",
		"perk": "perk_machine", "upgrade": "overcharger", "crate": "crate"}.get(type, "")
	var model := Assets.scene(["maps/props/%s.glb" % prop_name, "maps/props/%s.tscn" % prop_name])
	if model:
		_strip_boxes(holder)
		holder.add_child(model)
		if type == "perk":
			Assets.tint(model, WeaponDB.PERKS[item]["color"], "perk_color", true)
		if type == "crate" and Assets.find(model, "Lid"):
			var ours := holder.get_node("Lid")
			holder.remove_child(ours)
			ours.free()
	var front := Vector3(sin(yaw), 0, cos(yaw))
	info["stations"].append({"type": type, "item": item, "cost": cost, "node": holder, "pos": Vector3(x, 1.0, z) + front * 1.1})

func _beam_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c, 0.05)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func environment(sky_top: Color, horizon: Color, sun_rot: Vector3, sun_col: Color, sun_e: float, fog_col: Color, fog_d: float, vol_d: float, ambient_e := 0.4) -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var pano := Assets.texture(["sky/%s.exr" % map_id, "sky/%s.hdr" % map_id, "sky/%s.png" % map_id, "sky/%s.jpg" % map_id])
	if pano:
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = pano
		sky.sky_material = pm
	else:
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = sky_top
		sm.sky_horizon_color = horizon
		sm.ground_horizon_color = horizon.darkened(0.3)
		sm.ground_bottom_color = horizon.darkened(0.8)
		sm.sun_angle_max = 20.0
		sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = ambient_e
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_intensity = 2.0
	env.ssil_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.fog_enabled = true
	env.fog_light_color = fog_col
	env.fog_density = fog_d
	env.fog_sky_affect = 0.6
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = vol_d
	env.volumetric_fog_albedo = fog_col.lightened(0.3)
	env.volumetric_fog_length = 80.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = sun_rot
	sun.light_color = sun_col
	sun.light_energy = sun_e
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.light_volumetric_fog_energy = 1.5
	world.add_child(sun)

## Shared outer frame: ground, perimeter, divider walls with debris doors, spawn zones.
func frame(ground: Material, wall_m: Material, wall_h: float, south_rail := false, door_names := ["West", "South"], costs := [1000, 1250]) -> void:
	block(0, 0, 84, 84, 1.0, ground, -1.0)
	var outside := MeshInstance3D.new()
	var om := PlaneMesh.new()
	om.size = Vector2(400, 400)
	outside.mesh = om
	outside.material_override = ground
	outside.position = Vector3(0, -0.02, 158.0 if south_rail else 0.0)
	world.add_child(outside)
	wall_x(-40.5, 40.5, 40, wall_h, wall_m, 1.0)
	wall_z(-40, 40, 40, wall_h, wall_m, 1.0)
	wall_z(-40, 40, -40, wall_h, wall_m, 1.0)
	if south_rail:
		wall_x(-40.5, 40.5, -40, 1.3, tex_mat("rail", Color(0.5, 0.45, 0.1), 0.5, 0.7))
	else:
		wall_x(-40.5, 40.5, -40, wall_h, wall_m, 1.0)
	wall_z(-40, 40, -20, wall_h - 0.5, wall_m, 0.6, [[-1.6, 1.6]], 3.3)
	wall_x(-19.7, 40, -15, wall_h - 0.5, wall_m, 0.6, [[18.4, 21.6]], 3.3)
	zone("yard", "Main Area", [Vector3(-15, 0.5, 37.5), Vector3(5, 0.5, 37.5), Vector3(22, 0.5, 37.5), Vector3(37.5, 0.5, 35), Vector3(37.5, 0.5, 15), Vector3(37.5, 0.5, -10)], true)
	zone("west", door_names[0], [Vector3(-37.5, 0.5, 37.5), Vector3(-37.5, 0.5, -37.5), Vector3(-37.5, 0.5, 10), Vector3(-24, 0.5, -37)])
	zone("south", door_names[1], [Vector3(-17, 0.5, -37.5), Vector3(37.5, 0.5, -37.5), Vector3(37.5, 0.5, -18), Vector3(8, 0.5, -37.5)])
	door("west", -20, 0, false, costs[0], "west")
	door("south", 20, -15, true, costs[1], "south")
	info["player_spawns"] = [Vector3(8, 0.5, 10), Vector3(11, 0.5, 10), Vector3(8, 0.5, 13), Vector3(11, 0.5, 13)]

# ================================================================= DOCKYARD
func _dockyard() -> void:
	environment(Color(0.04, 0.06, 0.14), Color(0.22, 0.24, 0.32), Vector3(-35, 130, 0), Color(0.6, 0.68, 0.95), 0.9, Color(0.16, 0.17, 0.22), 0.008, 0.02, 1.1)
	if env_only:
		return
	var asphalt := tex_mat("asphalt", Color(0.17, 0.17, 0.18), 0.95, 0.0, 0.3, 0.12, 0.35, 2.0)
	var concrete := tex_mat("concrete", Color(0.42, 0.41, 0.39), 0.9, 0.0, 0.2, 0.06)
	frame(asphalt, concrete, 5.0, true, ["Warehouse", "Pier"], [1000, 1250])
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 60)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.02, 0.05, 0.08)
	wm.roughness = 0.05
	wm.metallic = 0.6
	water.material_override = wm
	water.position = Vector3(10, -0.9, -71)
	world.add_child(water)
	block(10, -43, 120, 6, 1.0, asphalt, -2.0)
	# yard containers
	var cols := [Color(0.55, 0.12, 0.08), Color(0.1, 0.25, 0.45), Color(0.15, 0.4, 0.2), Color(0.6, 0.42, 0.1), Color(0.35, 0.35, 0.38)]
	container(0, 26, false, cols[0], 2)
	container(-12, 31, true, cols[1])
	container(25, 30, false, cols[2])
	container(32, 12, true, cols[3], 2)
	container(-10, 4, false, cols[4])
	container(24, 2, true, cols[1])
	container(1, -8, true, cols[0])
	container(-4, 14, true, cols[2])
	var barrier := tex_mat("jersey", Color(0.6, 0.58, 0.55), 0.9)
	for p in [Vector3(16, 0, 22), Vector3(-14, 0, 20), Vector3(30, 0, -6), Vector3(5, 0, 33)]:
		block(p.x, p.z, 2.5, 0.6, 1.0, barrier, 0.0, 0.0, true, "jersey")
	# warehouse
	var metal := tex_mat("shed", Color(0.45, 0.47, 0.5), 0.5, 0.6, 0.4, 0.3, 0.3)
	building(-30, -5, 14, 24, 7, metal, metal, [["e", 5], ["e", -9], ["w", 0], ["n", 0], ["s", 0]], Color(0.9, 0.95, 1.0))
	var wood := tex_mat("pallet", Color(0.45, 0.33, 0.2), 0.9, 0.0, 0.6)
	for p in [Vector3(-27, 0, -12), Vector3(-34, 0, 2), Vector3(-26, 0, 3)]:
		block(p.x, p.z, 1.8, 1.8, 1.4, wood, 0.0, 0.0, true, "pallet")
	container(-30, 25, true, cols[3])
	container(-28, -32, true, cols[4], 2)
	# pier: crane + containers
	var yellow := tex_mat("crane", Color(0.75, 0.6, 0.1), 0.5, 0.6, 0.4)
	for p in [Vector3(0, 0, -23), Vector3(10, 0, -23), Vector3(0, 0, -31), Vector3(10, 0, -31)]:
		block(p.x, p.z, 0.8, 0.8, 16, yellow)
	block(5, -27, 12, 9, 1.0, yellow, 16)
	block(5, -27, 2.5, 22, 1.2, yellow, 17)
	container(-3, -19, true, cols[0])
	container(20, -35, false, cols[2])
	container(-8, -30, false, cols[1], 2)
	container(32, -30, false, cols[4])
	for p in [Vector3(-12, 5, 22), Vector3(15, 5, 36), Vector3(36, 5, 25), Vector3(-30, 5, 20), Vector3(-34, 5, -30), Vector3(22, 5, -24), Vector3(-14, 5, -36), Vector3(36, 5, -5)]:
		lamp(p, Color(1.0, 0.58, 0.22), 3.0, 18.0, false)
	lamp(Vector3(5, 15.5, -27), Color(1.0, 0.9, 0.7), 6.0, 30.0, true, false)
	lamp(Vector3(10, 5, 5), Color(1.0, 0.58, 0.22), 3.0, 18.0, true)
	# stations
	station("armory_weapons", "", 6, 18.5, PI)
	station("armory_equipment", "", 12, 18.5, PI)
	station("wall", "p226", 18, 9, -PI / 2)
	station("wall", "mp5", -5, 38.8, PI)
	station("wall", "m4", 38.8, 24, -PI / 2)
	station("wall", "deagle", -19.2, 30, PI / 2)
	station("wall", "p90", 30, 38.8, PI)
	station("perk", "jugg", -17, 12, PI / 2)
	station("crate", "", 20, 16, PI)
	station("wall", "spas", -21, 20, -PI / 2)
	station("wall", "ak47", -30, -16.4, 0)
	station("wall", "aa12", -38.8, -20, PI / 2)
	station("perk", "quick", -36, 25, PI / 2)
	station("perk", "double", -25, 34, PI)
	station("crate", "", -33, -5, PI / 2)
	station("upgrade", "", 10, -36, 0)
	station("perk", "medic", 36, -20, -PI / 2)
	station("perk", "holster", -16, -25, PI / 2)
	station("wall", "mk14", 26, -38.6, 0)
	station("wall", "m60", -5, -15.6, PI)
	station("wall", "rpg", 38.8, -30, -PI / 2)
	station("wall", "barrett", -12, -38.6, 0)
	station("crate", "", 27, -24, PI)

# ================================================================= VILLAGE
func _house(x: float, z: float, w: float, d: float, h: float, stone: Material, roof: Material) -> void:
	block(x, z, w, d, h, stone)
	var r1 := block(x, z - d * 0.25, w + 0.6, d * 0.58, 0.25, roof, h + d * 0.12, 0.0, false)
	r1.rotation.x = 0.45
	var r2 := block(x, z + d * 0.25, w + 0.6, d * 0.58, 0.25, roof, h + d * 0.12, 0.0, false)
	r2.rotation.x = -0.45
	var glow := Models.mat(Color(1, 0.7, 0.3), 0.3, 0, Color(1, 0.65, 0.3), 2.0)
	Models.box(root, Vector3(0.7, 0.9, 0.05), Vector3(x + w * 0.25, h * 0.6, z + d / 2 + 0.03), glow)
	Models.box(root, Vector3(0.7, 0.9, 0.05), Vector3(x - w * 0.25, h * 0.6, z - d / 2 - 0.03), glow)

func _village() -> void:
	environment(Color(0.25, 0.3, 0.5), Color(0.95, 0.55, 0.3), Vector3(-12, -60, 0), Color(1.0, 0.65, 0.4), 1.1, Color(0.6, 0.45, 0.4), 0.008, 0.015, 0.5)
	if env_only:
		return
	var dirt := tex_mat("dirt", Color(0.36, 0.3, 0.22), 0.95, 0.0, 0.3, 0.1, 0.4, 3.0)
	var stone := tex_mat("stone", Color(0.62, 0.57, 0.48), 0.9, 0.0, 0.35, 0.18, 0.35, 6.0)
	var roof := tex_mat("tiles", Color(0.55, 0.25, 0.15), 0.8, 0.0, 0.8, 0.3, 0.35)
	var cobble := tex_mat("cobble", Color(0.45, 0.43, 0.4), 0.9, 0.0, 0.8, 0.35, 0.45, 8.0)
	frame(dirt, stone, 4.0, false, ["Chapel", "Graveyard"], [1000, 1250])
	block(10, 12, 26, 22, 0.05, cobble)
	# fountain
	block(10, 4, 4, 4, 0.8, stone)
	block(10, 4, 1, 1, 2.2, stone)
	var water := Models.box(root, Vector3(3.4, 0.05, 3.4), Vector3(10, 0.83, 4), Models.mat(Color(0.1, 0.2, 0.25), 0.05, 0.5))
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_house(-8, 30, 7, 6, 4.5, stone, roof)
	_house(26, 32, 8, 6, 5, stone, roof)
	_house(31, 4, 6, 8, 4.5, stone, roof)
	_house(-10, 2, 6, 7, 4.5, stone, roof)
	_house(22, -7, 7, 5, 4, stone, roof)
	_house(-2, -9, 6, 5, 4, stone, roof)
	var cart := tex_mat("cart", Color(0.4, 0.28, 0.15), 0.9, 0.0, 0.8)
	for p in [Vector3(4, 0, 24), Vector3(20, 0, 22), Vector3(-15, 0, 15), Vector3(34, 0, 22)]:
		block(p.x, p.z, 1.4, 2.4, 1.2, cart)
	for p in [Vector3(-2, 0, 18), Vector3(16, 0, 34), Vector3(30, 0, -12)]:
		block(p.x, p.z, 3.0, 0.7, 0.9, stone)
	# chapel (west)
	building(-30, 0, 12, 20, 7, stone, roof, [["e", 0], ["n", 0], ["s", 0]], Color(1.0, 0.75, 0.4))
	block(-30, 13, 4, 4, 14, stone)
	block(-30, 13, 4.6, 4.6, 0.4, roof, 14)
	for z in [-5, -1, 3]:
		block(-32, z, 2.5, 0.5, 0.8, cart)
		block(-28, z, 2.5, 0.5, 0.8, cart)
	_house(-32, 30, 6, 6, 4.5, stone, roof)
	_house(-26, -28, 6, 7, 4.5, stone, roof)
	# graveyard (south)
	var grave := tex_mat("grave", Color(0.5, 0.5, 0.52), 0.85, 0.0, 0.8, 0.4, 0.4, 4.0)
	for i in 28:
		var gx := -16.0 + (i % 7) * 5.0 + randf_range(-0.4, 0.4)
		var gz := -20.0 - int(i / 7) * 4.5
		if absf(gx - 10) < 3 and gz < -32:
			continue
		block(gx, gz, 0.8, 0.25, randf_range(0.8, 1.3), grave, 0.0, randf_range(-0.15, 0.15), true, "grave")
	block(28, -30, 5, 5, 3.5, stone)
	block(28, -30, 5.6, 5.6, 0.4, roof, 3.5)
	var gold := Color(1.0, 0.65, 0.3)
	for p in [Vector3(0, 4, 20), Vector3(18, 4, 14), Vector3(-15, 4, 34), Vector3(36, 4, 30), Vector3(-36, 4, 20), Vector3(-24, 4, -12), Vector3(2, 4, -26), Vector3(30, 4, -22)]:
		lamp(p, gold, 2.2, 14.0, false, true, randf() < 0.3)
	station("armory_weapons", "", 6, 18.5, PI)
	station("armory_equipment", "", 12, 18.5, PI)
	station("wall", "p226", 16, 9, -PI / 2)
	station("wall", "mp5", 5, 38.8, PI)
	station("wall", "m4", 38.8, 14, -PI / 2)
	station("wall", "deagle", -19.2, 24, PI / 2)
	station("wall", "p90", -4, -14.4, PI)
	station("perk", "jugg", 38.6, 38.6 - 3, -PI / 2)
	station("crate", "", 24, 18, PI)
	station("wall", "spas", -21, 26, -PI / 2)
	station("wall", "ak47", -35.6, 0, PI / 2)
	station("wall", "aa12", -38.8, -16, PI / 2)
	station("perk", "quick", -36, 36, PI / 2)
	station("perk", "double", -24, -38.6, 0)
	station("crate", "", -30, -7, 0)
	station("upgrade", "", 10, -37, 0)
	station("perk", "medic", 37, -36, -PI / 2)
	station("perk", "holster", -17.5, -37, PI / 2)
	station("wall", "mk14", 38.8, -28, -PI / 2)
	station("wall", "m60", 0, -15.6, PI)
	station("wall", "rpg", 14, -15.6, PI)
	station("wall", "barrett", -18, -15.6, PI)
	station("crate", "", 22, -22, PI / 2)

# ================================================================= FACILITY
func _facility() -> void:
	environment(Color(0.1, 0.12, 0.15), Color(0.3, 0.33, 0.36), Vector3(-50, 30, 0), Color(0.75, 0.8, 0.9), 1.0, Color(0.22, 0.24, 0.27), 0.009, 0.025, 1.0)
	if env_only:
		return
	var ground := tex_mat("grav", Color(0.3, 0.3, 0.28), 0.95, 0.0, 0.4, 0.2, 0.4, 4.0)
	var concrete := tex_mat("bunker", Color(0.48, 0.48, 0.46), 0.9, 0.0, 0.18, 0.05, 0.3, 4.0)
	var sand := tex_mat("sandbag", Color(0.5, 0.45, 0.32), 0.95, 0.0, 1.0, 0.4, 0.35, 6.0)
	var steel := tex_mat("steel", Color(0.32, 0.34, 0.36), 0.4, 0.8, 0.4, 0.3, 0.3)
	frame(ground, concrete, 6.0, false, ["Labs", "Hangar"], [1250, 1500])
	building(-2, 26, 10, 8, 4, concrete, concrete, [["s", 0], ["n", 2], ["e", 0]], Color(0.8, 0.9, 1.0))
	building(28, 26, 8, 10, 4, concrete, concrete, [["w", 0], ["s", 0]], Color(0.8, 0.9, 1.0))
	for p in [Vector3(-12, 0, 10), Vector3(22, 0, 12), Vector3(30, 0, -4), Vector3(0, 0, 2), Vector3(16, 0, -8)]:
		block(p.x, p.z, 3.5, 1.0, 1.1, sand, 0.0, 0.0, true, "sandbag")
		block(p.x + 1.4, p.z + 1.3, 1.0, 2.0, 1.1, sand, 0.0, 0.0, true, "sandbag")
	# watchtower
	for p in [Vector3(-14, 0, -8), Vector3(-10, 0, -8), Vector3(-14, 0, -4), Vector3(-10, 0, -4)]:
		block(p.x, p.z, 0.35, 0.35, 7, steel)
	block(-12, -6, 5, 5, 0.3, steel, 7)
	lamp(Vector3(-12, 8, -6), Color(1, 0.95, 0.85), 5.0, 30.0, true, false)
	# labs (west)
	building(-30, 18, 14, 12, 4.5, concrete, concrete, [["e", 0], ["s", 0]], Color(0.6, 1.0, 0.8))
	building(-30, -18, 14, 14, 4.5, concrete, concrete, [["e", 0], ["n", 0], ["n", -4]], Color(0.6, 1.0, 0.8))
	var tank := Models.mat(Color(0.2, 0.6, 0.3), 0.1, 0.3, Color(0.2, 0.9, 0.4), 1.5)
	for p in [Vector3(-34, 0, 18), Vector3(-26, 0, 20)]:
		block(p.x, p.z, 1.2, 1.2, 2.2, tank)
	for p in [Vector3(-26, 0, 4), Vector3(-36, 0, 2)]:
		block(p.x, p.z, 2.2, 1.0, 1.1, sand)
	# hangar (south)
	building(10, -28, 22, 14, 8, steel, steel, [["n", -6], ["n", 6], ["e", 0], ["w", 0]], Color(1.0, 0.9, 0.7))
	var plane := Models.mat(Color(0.3, 0.33, 0.3), 0.5, 0.6)
	block(10, -28, 2.2, 9, 2.0, plane)
	block(10, -27, 12, 2.2, 0.3, plane, 1.6)
	for p in [Vector3(-12, 0, -24), Vector3(32, 0, -22), Vector3(-6, 0, -35), Vector3(30, 0, -35)]:
		block(p.x, p.z, 3.0, 1.0, 1.1, sand)
	var red := Color(1.0, 0.1, 0.05)
	for p in [Vector3(-19.5, 5.2, 4), Vector3(17, 5.2, -14.6), Vector3(39.4, 5.5, 0), Vector3(-39.4, 5.5, -10), Vector3(10, 7.5, -20.8)]:
		lamp(p, red, 3.0, 12.0, false, false, true)
	for p in [Vector3(6, 5, 16), Vector3(-16, 5, 30), Vector3(36, 5, 36), Vector3(36, 5, 8), Vector3(-36, 5, -36), Vector3(36, 5, -36)]:
		lamp(p, Color(0.85, 0.9, 1.0), 2.5, 16.0)
	station("armory_weapons", "", 6, 18.5, PI)
	station("armory_equipment", "", 12, 18.5, PI)
	station("wall", "p226", 18, 9, -PI / 2)
	station("wall", "mp5", 14, 38.8, PI)
	station("wall", "m4", 38.8, 18, -PI / 2)
	station("wall", "deagle", -19.2, 24, PI / 2)
	station("wall", "p90", -2, 29.6, PI)
	station("perk", "jugg", 28, 30.4, 0)
	station("crate", "", 22, 4, PI / 2)
	station("wall", "spas", -21, -10, -PI / 2)
	station("wall", "ak47", -30, 23.6, PI)
	station("wall", "aa12", -38.8, 34, PI / 2)
	station("perk", "quick", -30, 9, 0)
	station("perk", "double", -34, -18, PI / 2)
	station("crate", "", -26, -18, -PI / 2)
	station("upgrade", "", 10, -33.6, 0)
	station("perk", "medic", 36, -15.8, PI)
	station("perk", "holster", -16, -37, PI / 2)
	station("wall", "mk14", 38.8, -26, -PI / 2)
	station("wall", "m60", -5, -15.6, PI)
	station("wall", "rpg", 2, -38.8, 0)
	station("wall", "barrett", 25, -15.6, PI)
	station("crate", "", 34, -28, -PI / 2)

# ================================================================= BLENDER-BUILT MAPS
## assets/maps/<id>.glb replaces the hand-written layout. Gameplay spots are
## empties named by convention (see the asset guide):
##   PlayerSpawn_<n>  Spawn_<zone>_<n>  Door_<zone>_<cost>  Wall_<weaponid>
##   Perk_<perkid>  Crate_<n>  ArmoryWeapons  ArmoryEquipment  Overcharger
## Collision comes from -col / -colonly objects in the file (layer 1).
func _from_scene(model: Node3D) -> void:
	root.add_child(model)
	var markers: Array = model.find_children("*", "Node3D", true, false)
	markers.sort_custom(func(a, b): return str(a.name) < str(b.name))
	var spawns := {}
	var doors: Array = []
	for n in markers:
		var nm := str(n.name)
		var parts := nm.split("_")
		var pos: Vector3 = n.global_position
		var yaw: float = n.global_rotation.y
		if nm.begins_with("PlayerSpawn"):
			info["player_spawns"].append(pos + Vector3.UP * 0.5)
		elif nm.begins_with("Spawn_") and parts.size() >= 2:
			var z := parts[1].to_lower()
			if not spawns.has(z):
				spawns[z] = []
			spawns[z].append(pos + Vector3.UP * 0.5)
		elif nm.begins_with("Door_") and parts.size() >= 3:
			doors.append([parts[1].to_lower(), int(parts[2]), pos, yaw])
		elif nm.begins_with("Wall_") and parts.size() >= 2:
			var wid := nm.substr(5).to_lower()
			if WeaponDB.LIST.has(wid):
				station("wall", wid, pos.x, pos.z, yaw)
		elif nm.begins_with("Perk_") and parts.size() >= 2:
			var pid := nm.substr(5).to_lower()
			if WeaponDB.PERKS.has(pid):
				station("perk", pid, pos.x, pos.z, yaw)
		elif nm.begins_with("Crate_"):
			station("crate", "", pos.x, pos.z, yaw)
		elif nm == "ArmoryWeapons":
			station("armory_weapons", "", pos.x, pos.z, yaw)
		elif nm == "ArmoryEquipment":
			station("armory_equipment", "", pos.x, pos.z, yaw)
		elif nm == "Overcharger":
			station("upgrade", "", pos.x, pos.z, yaw)
	if not spawns.has("yard"):
		spawns["yard"] = []
	for z in spawns:
		zone(z, z.capitalize(), spawns[z], z == "yard")
	for d in doors:
		var z: String = d[0]
		if not info["zones"].has(z):
			zone(z, z.capitalize(), [], false)
		var along_x := absf(sin(d[3])) < 0.7
		door(z, d[2].x, d[2].z, along_x, d[1], z)
	if info["player_spawns"].is_empty():
		info["player_spawns"] = [Vector3(0, 1, 0), Vector3(2, 1, 0), Vector3(0, 1, 2), Vector3(2, 1, 2)]
	var c := Vector3.ZERO
	for p in info["player_spawns"]:
		c += p
	info["center"] = c / info["player_spawns"].size()
	if info["zones"]["yard"]["spawns"].is_empty():
		push_warning("Map %s has no Spawn_yard_N empties; enemies will spawn at the player spawn." % map_id)
		info["zones"]["yard"]["spawns"] = [info["center"] + Vector3(20, 0, 20)]
