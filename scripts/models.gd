class_name Models
extends RefCounted
## Procedural placeholder models. Swap any of these for Blender .glb scenes later:
## each builder returns a Node3D (plus named pivots for animation).

static var _mats := {}

static func mat(c: Color, rough := 0.8, metal := 0.0, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%.2f" % [c.to_html(), rough, metal, emit.to_html(), emit_e]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	_mats[key] = m
	return m

static func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func cyl(parent: Node3D, r: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func pivot(parent: Node3D, pos: Vector3, nm: String) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n

# ---------------------------------------------------------------- humanoid
# palette keys: uniform, vest, skin, helmet, boots, extra (optional accent)
## variant: "grunt", "rusher", "jugg" or "team". Uses assets/characters/soldier.* when present.
static func humanoid(p: Dictionary, bulky := false, variant := "grunt") -> Dictionary:
	var real := _real_humanoid(p, bulky, variant)
	if not real.is_empty():
		return real
	var root := Node3D.new()
	var uni := mat(p["uniform"], 0.9)
	var vest := mat(p["vest"], 0.85)
	var skin := mat(p["skin"], 0.7)
	var helm := mat(p["helmet"], 0.5, 0.3)
	var boots := mat(p["boots"], 0.7)
	var parts := {"root": root}
	for side in [-1, 1]:
		var leg := pivot(root, Vector3(0.12 * side, 0.95, 0), "leg")
		box(leg, Vector3(0.17, 0.9, 0.2), Vector3(0, -0.45, 0), uni)
		box(leg, Vector3(0.19, 0.12, 0.3), Vector3(0, -0.88, -0.05), boots)
		parts["legL" if side < 0 else "legR"] = leg
	box(root, Vector3(0.5, 0.64, 0.3), Vector3(0, 1.28, 0), uni)
	box(root, Vector3(0.56, 0.42, 0.36), Vector3(0, 1.32, 0), vest)
	var head := pivot(root, Vector3(0, 1.62, 0), "head")
	box(head, Vector3(0.24, 0.27, 0.26), Vector3(0, 0.1, 0), skin)
	box(head, Vector3(0.31, 0.14, 0.33), Vector3(0, 0.25, 0), helm)
	parts["head"] = head
	for side in [-1, 1]:
		var arm := pivot(root, Vector3(0.33 * side, 1.52, 0), "arm")
		box(arm, Vector3(0.14, 0.58, 0.15), Vector3(0, -0.27, 0), uni)
		box(arm, Vector3(0.11, 0.1, 0.11), Vector3(0, -0.58, 0), skin)
		arm.rotation.x = -1.2
		arm.rotation.z = -0.25 * side
		parts["armL" if side < 0 else "armR"] = arm
	if p.has("extra"):
		box(parts["armL"], Vector3(0.16, 0.12, 0.17), Vector3(0, -0.1, 0), mat(p["extra"], 0.6))
	if bulky:
		var plate := mat(p["helmet"], 0.45, 0.5)
		box(root, Vector3(0.7, 0.55, 0.48), Vector3(0, 1.3, 0), plate)
		box(root, Vector3(0.3, 0.2, 0.3), Vector3(-0.38, 1.55, 0), plate)
		box(root, Vector3(0.3, 0.2, 0.3), Vector3(0.38, 1.55, 0), plate)
		box(head, Vector3(0.36, 0.36, 0.38), Vector3(0, 0.14, 0), plate)
		box(head, Vector3(0.28, 0.05, 0.02), Vector3(0, 0.15, -0.2), mat(Color(1, 0.4, 0.1), 0.3, 0, Color(1, 0.35, 0.05), 4.0))
		for side in [-1, 1]:
			var leg: Node3D = parts["legL" if side < 0 else "legR"]
			box(leg, Vector3(0.24, 0.5, 0.28), Vector3(0, -0.3, 0), plate)
	var mount := pivot(root, Vector3(0.12, 1.3, -0.42), "gun")
	parts["gun"] = mount
	return parts

static func _real_humanoid(p: Dictionary, bulky: bool, variant: String) -> Dictionary:
	var model := Assets.scene(["characters/soldier_%s.tscn" % variant, "characters/soldier_%s.glb" % variant,
		"characters/soldier.tscn", "characters/soldier.glb", "characters/soldier.fbx"])
	if model == null:
		return {}
	var root := Node3D.new()
	model.rotation.y = PI   # Blender/Mixamo models face +Z; the game faces -Z
	root.add_child(model)
	var tex := Assets.texture(["characters/soldier_%s.png" % variant, "characters/soldier_%s.jpg" % variant])
	if tex:
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var m = mi.get_active_material(si)
				if m is StandardMaterial3D:
					var d: StandardMaterial3D = m.duplicate()
					d.albedo_texture = tex
					mi.set_surface_override_material(si, d)
	elif variant != "grunt":
		# no texture variant: tint the whole model toward the placeholder palette
		Assets.tint(model, p["uniform"].lightened(0.35))
	if bulky:
		# visor glow so juggernauts still read at a distance
		var visor := Assets.attach_to_bone(model, ["head"])
		if visor:
			box(visor, Vector3(0.22, 0.04, 0.02), Vector3(0, 0.1, -0.13), mat(Color(1, 0.4, 0.1), 0.3, 0, Color(1, 0.35, 0.05), 4.0))
	var mount: Node3D = Assets.find(model, "GunMount")
	if mount == null:
		var hand := Assets.attach_to_bone(model, ["righthand", "hand_r", "r_hand", "hand.r"])
		mount = Node3D.new()
		mount.name = "GunMount"
		if hand:
			hand.add_child(mount)
			mount.rotation_degrees = Vector3(0, 0, -90)
		else:
			mount.position = Vector3(0.12, 1.3, -0.42)
			root.add_child(mount)
	var ap := Assets.anim_player(model)
	return {"root": root, "anim": ap, "clips": Assets.clip_map(ap), "gun": mount, "real": true}

# ---------------------------------------------------------------- dog
static func dog(c4: bool) -> Dictionary:
	var model := Assets.scene(["animals/dog.glb", "animals/dog.tscn"])
	if model:
		var r := Node3D.new()
		model.rotation.y = PI
		r.add_child(model)
		var vest: Node3D = Assets.find(model, "Vest")
		if vest:
			vest.visible = c4
		var out := {"root": r, "anim": Assets.anim_player(model), "real": true}
		out["clips"] = Assets.clip_map(out["anim"])
		if c4:
			var at: Node3D = Assets.find(model, "Blink")
			if at == null:
				at = Node3D.new()
				at.position = Vector3(0, 0.9, 0)
				r.add_child(at)
			out["blink"] = box(at, Vector3(0.06, 0.06, 0.06), Vector3.ZERO, mat(Color(1, 0, 0), 0.3, 0, Color(1, 0, 0), 6.0))
			var bl := OmniLight3D.new()
			bl.light_color = Color(1, 0.1, 0.05)
			bl.omni_range = 2.5
			bl.light_energy = 1.5
			at.add_child(bl)
			out["blink_light"] = bl
		return out
	var root := Node3D.new()
	var fur := mat(Color(0.16, 0.12, 0.09), 0.95)
	var fur2 := mat(Color(0.45, 0.3, 0.18), 0.95)
	var parts := {"root": root}
	box(root, Vector3(0.32, 0.36, 0.9), Vector3(0, 0.6, 0), fur)
	var head := pivot(root, Vector3(0, 0.8, -0.5), "head")
	box(head, Vector3(0.26, 0.26, 0.32), Vector3(0, 0.05, -0.05), fur)
	box(head, Vector3(0.15, 0.13, 0.22), Vector3(0, -0.02, -0.28), fur2)
	box(head, Vector3(0.06, 0.12, 0.05), Vector3(-0.09, 0.22, 0.02), fur)
	box(head, Vector3(0.06, 0.12, 0.05), Vector3(0.09, 0.22, 0.02), fur)
	box(head, Vector3(0.18, 0.03, 0.03), Vector3(0, 0.08, -0.21), mat(Color(1, 0.9, 0.2), 0.3, 0, Color(1, 0.8, 0.1), 1.5))
	parts["head"] = head
	var legs: Array = []
	for z in [-0.32, 0.32]:
		for x in [-0.12, 0.12]:
			var lg := pivot(root, Vector3(x, 0.45, z), "leg")
			box(lg, Vector3(0.09, 0.45, 0.1), Vector3(0, -0.22, 0), fur2)
			legs.append(lg)
	parts["legs"] = legs
	var tail := box(root, Vector3(0.06, 0.06, 0.35), Vector3(0, 0.75, 0.55), fur)
	tail.rotation.x = 0.6
	if c4:
		box(root, Vector3(0.38, 0.22, 0.5), Vector3(0, 0.82, 0), mat(Color(0.25, 0.27, 0.2), 0.8))
		box(root, Vector3(0.3, 0.1, 0.35), Vector3(0, 0.96, 0), mat(Color(0.75, 0.7, 0.55), 0.6))
		var blink := box(root, Vector3(0.07, 0.07, 0.07), Vector3(0, 1.04, -0.1), mat(Color(1, 0, 0), 0.3, 0, Color(1, 0, 0), 6.0))
		parts["blink"] = blink
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.1, 0.05)
		light.omni_range = 2.5
		light.light_energy = 1.5
		light.position = Vector3(0, 1.1, 0)
		root.add_child(light)
		parts["blink_light"] = light
	return parts

# ---------------------------------------------------------------- attack heli
static func heli() -> Dictionary:
	var model := Assets.scene(["vehicles/heli.glb", "vehicles/heli.tscn"])
	if model:
		var r := Node3D.new()
		model.rotation.y = PI
		r.add_child(model)
		var rotor: Node3D = Assets.find(model, "Rotor")
		var trotor: Node3D = Assets.find(model, "TailRotor")
		if rotor == null:
			rotor = Node3D.new()
			r.add_child(rotor)
		if trotor == null:
			trotor = Node3D.new()
			r.add_child(trotor)
		var spot_at: Node3D = Assets.find(model, "Spot")
		if spot_at:
			var sp := SpotLight3D.new()
			sp.light_energy = 8.0
			sp.spot_range = 60.0
			sp.spot_angle = 14.0
			sp.rotation.x = -PI / 2
			spot_at.add_child(sp)
		return {"root": r, "rotor": rotor, "trotor": trotor, "real": true}
	var root := Node3D.new()
	var hull := mat(Color(0.2, 0.23, 0.2), 0.6, 0.4)
	var dark := mat(Color(0.08, 0.08, 0.08), 0.5, 0.5)
	var glass := mat(Color(0.05, 0.08, 0.1), 0.05, 0.9)
	box(root, Vector3(1.8, 1.7, 4.6), Vector3(0, 0, 0), hull)
	box(root, Vector3(1.4, 1.1, 1.6), Vector3(0, -0.15, -2.9), hull)
	box(root, Vector3(1.3, 0.8, 1.6), Vector3(0, 0.6, -1.9), glass)
	box(root, Vector3(0.5, 0.5, 5.5), Vector3(0, 0.3, 5.0), hull)
	box(root, Vector3(0.12, 1.5, 0.9), Vector3(0, 0.9, 7.5), hull)
	var trotor := pivot(root, Vector3(0.18, 0.9, 7.5), "trotor")
	box(trotor, Vector3(0.04, 2.0, 0.18), Vector3.ZERO, dark)
	for side in [-1, 1]:
		box(root, Vector3(1.6, 0.1, 0.8), Vector3(1.4 * side, -0.2, -0.3), hull)
		cyl(root, 0.22, 1.4, Vector3(2.0 * side, -0.45, -0.3), dark, Vector3(PI / 2, 0, 0))
		box(root, Vector3(0.08, 0.08, 3.5), Vector3(0.7 * side, -1.15, 0), dark)
	cyl(root, 0.12, 1.2, Vector3(0, -1.0, -3.3), dark, Vector3(PI / 2, 0, 0))
	var rotor := pivot(root, Vector3(0, 1.2, 0), "rotor")
	box(rotor, Vector3(12.0, 0.06, 0.4), Vector3.ZERO, dark)
	box(rotor, Vector3(0.4, 0.06, 12.0), Vector3.ZERO, dark)
	var spot := SpotLight3D.new()
	spot.light_color = Color(1, 0.95, 0.8)
	spot.light_energy = 8.0
	spot.spot_range = 60.0
	spot.spot_angle = 14.0
	spot.position = Vector3(0, -1.0, -3.0)
	spot.rotation = Vector3(-1.0, 0, 0)
	root.add_child(spot)
	return {"root": root, "rotor": rotor, "trotor": trotor}

# ---------------------------------------------------------------- guns
## Origin = grip; model points down -Z. A "Muzzle" marker sits at the barrel tip.
## Uses assets/weapons/<id>.glb when present (with optional Muzzle/Sight empties).
static func gun(id: String, upgraded := false) -> Node3D:
	var g := Assets.scene(["weapons/%s.glb" % id, "weapons/%s.tscn" % id])
	if g == null:
		return _box_gun(id, upgraded)
	if upgraded:
		var accent := mat(Color(0.5, 0.1, 0.9), 0.2, 0.6, Color(0.6, 0.15, 1.0), 2.5)
		var found := false
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var m = mi.get_active_material(si)
				if m and m.resource_name == "upgrade_accent":
					mi.set_surface_override_material(si, accent)
					found = true
		if not found:
			Assets.tint(g, Color(0.85, 0.7, 1.0))
	if Assets.find(g, "Muzzle") == null:
		var bb := Assets.bounds(g)
		var mz := Marker3D.new()
		mz.name = "Muzzle"
		mz.position = Vector3(bb.get_center().x, bb.get_center().y, bb.position.z)
		g.add_child(mz)
	return g

static func _box_gun(id: String, upgraded := false) -> Node3D:
	var cls: String = WeaponDB.LIST[id]["cls"]
	var root := Node3D.new()
	var body := mat(Color(0.12, 0.12, 0.13), 0.45, 0.7)
	var wood := mat(Color(0.35, 0.2, 0.1), 0.7, 0.0)
	var tan := mat(Color(0.55, 0.48, 0.35), 0.7, 0.1)
	var accent := body
	if upgraded:
		accent = mat(Color(0.5, 0.1, 0.9), 0.2, 0.6, Color(0.6, 0.15, 1.0), 2.5)
	var muzzle_z := -0.5
	match cls:
		"pistol":
			box(root, Vector3(0.045, 0.06, 0.24), Vector3(0, 0.06, -0.08), body)
			box(root, Vector3(0.04, 0.12, 0.06), Vector3(0, -0.02, 0.0), body, Vector3(0.25, 0, 0))
			box(root, Vector3(0.03, 0.03, 0.06), Vector3(0, 0.03, -0.21), accent)
			muzzle_z = -0.24
		"smg":
			box(root, Vector3(0.06, 0.09, 0.36), Vector3(0, 0.04, -0.12), body)
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.06, 0.02), body, Vector3(0.2, 0, 0))
			box(root, Vector3(0.035, 0.16, 0.05), Vector3(0, -0.08, -0.16), accent, Vector3(-0.15, 0, 0))
			box(root, Vector3(0.025, 0.025, 0.12), Vector3(0, 0.05, -0.36), body)
			box(root, Vector3(0.04, 0.06, 0.18), Vector3(0, 0.03, 0.14), body)
			box(root, Vector3(0.02, 0.03, 0.08), Vector3(0, 0.1, -0.05), body)
			muzzle_z = -0.42
		"rifle", "dmr":
			var furn := wood if id == "ak47" else (tan if cls == "dmr" else body)
			box(root, Vector3(0.06, 0.1, 0.45), Vector3(0, 0.04, -0.15), body)
			box(root, Vector3(0.065, 0.08, 0.25), Vector3(0, 0.03, -0.45), furn)
			box(root, Vector3(0.025, 0.025, 0.25), Vector3(0, 0.04, -0.68), accent)
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.06, 0.02), body, Vector3(0.2, 0, 0))
			box(root, Vector3(0.04, 0.18, 0.07), Vector3(0, -0.09, -0.15), accent, Vector3(-0.3 if id == "ak47" else -0.1, 0, 0))
			box(root, Vector3(0.05, 0.09, 0.26), Vector3(0, 0.0, 0.2), furn)
			if cls == "dmr":
				cyl(root, 0.025, 0.22, Vector3(0, 0.13, -0.12), body, Vector3(PI / 2, 0, 0))
			else:
				box(root, Vector3(0.03, 0.05, 0.06), Vector3(0, 0.11, -0.12), body)
			muzzle_z = -0.81
		"shotgun":
			box(root, Vector3(0.07, 0.1, 0.4), Vector3(0, 0.04, -0.12), body)
			box(root, Vector3(0.04, 0.04, 0.5), Vector3(0, 0.08, -0.5), accent)
			box(root, Vector3(0.05, 0.05, 0.35), Vector3(0, 0.02, -0.45), wood if id == "spas" else body)
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.06, 0.02), body, Vector3(0.2, 0, 0))
			box(root, Vector3(0.055, 0.09, 0.26), Vector3(0, 0.0, 0.2), body)
			if id == "aa12":
				box(root, Vector3(0.12, 0.12, 0.12), Vector3(0, -0.08, -0.12), accent)
			muzzle_z = -0.76
		"lmg":
			box(root, Vector3(0.08, 0.12, 0.5), Vector3(0, 0.04, -0.15), body)
			box(root, Vector3(0.035, 0.035, 0.45), Vector3(0, 0.05, -0.6), accent)
			box(root, Vector3(0.14, 0.12, 0.14), Vector3(-0.08, -0.05, -0.12), mat(Color(0.3, 0.32, 0.22), 0.8))
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.06, 0.04), body, Vector3(0.2, 0, 0))
			box(root, Vector3(0.06, 0.1, 0.28), Vector3(0, 0.0, 0.24), wood)
			box(root, Vector3(0.1, 0.02, 0.02), Vector3(0, 0.0, -0.65), body)
			muzzle_z = -0.85
		"sniper":
			box(root, Vector3(0.07, 0.11, 0.6), Vector3(0, 0.04, -0.2), body)
			box(root, Vector3(0.035, 0.035, 0.55), Vector3(0, 0.05, -0.75), accent)
			box(root, Vector3(0.08, 0.05, 0.08), Vector3(0, 0.05, -1.03), body)
			cyl(root, 0.035, 0.32, Vector3(0, 0.15, -0.15), body, Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.05, 0.14, 0.1), Vector3(0, -0.08, -0.2), body)
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.06, 0.04), body, Vector3(0.2, 0, 0))
			box(root, Vector3(0.06, 0.1, 0.3), Vector3(0, 0.0, 0.25), body)
			muzzle_z = -1.07
		"launcher":
			cyl(root, 0.045, 0.9, Vector3(0, 0.07, -0.25), mat(Color(0.3, 0.32, 0.2), 0.8), Vector3(PI / 2, 0, 0))
			var tip := cyl(root, 0.075, 0.25, Vector3(0, 0.07, -0.78), accent if upgraded else mat(Color(0.3, 0.35, 0.25), 0.6), Vector3(PI / 2, 0, 0))
			tip.scale = Vector3(1, 1, 1)
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.04, 0.0), wood, Vector3(0.2, 0, 0))
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.04, -0.2), wood, Vector3(0.2, 0, 0))
			muzzle_z = -0.9
		"minigun":
			for i in 6:
				var a := TAU * i / 6.0
				cyl(root, 0.018, 0.8, Vector3(cos(a) * 0.05, 0.05 + sin(a) * 0.05, -0.5), accent, Vector3(PI / 2, 0, 0))
			cyl(root, 0.09, 0.3, Vector3(0, 0.05, -0.05), body, Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.2, 0.18, 0.2), Vector3(-0.12, -0.08, 0.05), mat(Color(0.3, 0.32, 0.22), 0.8))
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.06, 0.12), body)
			muzzle_z = -0.9
		"volt":
			var glow := mat(Color(0.3, 0.9, 1.0), 0.2, 0.3, Color(0.3, 0.85, 1.0), 4.0)
			if upgraded:
				glow = mat(Color(1.0, 0.3, 0.9), 0.2, 0.3, Color(1.0, 0.3, 0.9), 4.0)
			box(root, Vector3(0.08, 0.12, 0.35), Vector3(0, 0.04, -0.1), mat(Color(0.5, 0.42, 0.25), 0.3, 0.9))
			for i in 3:
				cyl(root, 0.05, 0.03, Vector3(0, 0.05, -0.3 - i * 0.08), glow, Vector3(PI / 2, 0, 0))
			cyl(root, 0.02, 0.35, Vector3(0, 0.05, -0.4), glow, Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.06, 0.02), body, Vector3(0.2, 0, 0))
			muzzle_z = -0.6
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, 0.05, muzzle_z)
	root.add_child(mz)
	return root

# arms for the first-person viewmodel
static func fp_arms(parent: Node3D) -> void:
	var sleeve := mat(Color(0.28, 0.3, 0.33), 0.9)
	var glove := mat(Color(0.12, 0.11, 0.1), 0.8)
	box(parent, Vector3(0.09, 0.09, 0.4), Vector3(0.03, -0.1, 0.25), sleeve, Vector3(0.35, 0, 0))
	box(parent, Vector3(0.085, 0.085, 0.09), Vector3(0.0, -0.04, 0.03), glove)
	box(parent, Vector3(0.07, 0.07, 0.36), Vector3(-0.13, -0.17, -0.02), sleeve, Vector3(0.45, -0.45, 0))
	box(parent, Vector3(0.075, 0.075, 0.08), Vector3(-0.04, -0.05, -0.2), glove)
