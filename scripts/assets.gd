class_name Assets
extends RefCounted
## Optional real art. Every lookup returns null when the file isn't there,
## so the game falls back to its procedural placeholder. Paths are relative
## to res://assets/ — see assets/README.md for the full list of names.

const ROOT := "res://assets/"
const LOOPING := ["idle", "walk", "run", "strafe_l", "strafe_r", "sprint", "heavy_walk", "shoot", "downed"]

static var _cache := {}

static func has(rel: String) -> bool:
	return res(rel) != null

static func res(rel: String) -> Resource:
	if not _cache.has(rel):
		var p := ROOT + rel
		_cache[rel] = load(p) if ResourceLoader.exists(p) else null
	return _cache[rel]

## First path in the list that exists, instanced. null if none do.
static func scene(paths) -> Node3D:
	if paths is String:
		paths = [paths]
	for rel in paths:
		var r := res(rel)
		if r is PackedScene:
			return r.instantiate()
	return null

static func texture(paths) -> Texture2D:
	if paths is String:
		paths = [paths]
	for rel in paths:
		var r := res(rel)
		if r is Texture2D:
			return r
	return null

static func text(rel: String) -> String:
	var p := ROOT + rel
	if FileAccess.file_exists(p):
		return FileAccess.get_file_as_string(p).strip_edges()
	return ""

static func find(root: Node, nm: String) -> Node:
	if root == null:
		return null
	if root.name == nm:
		return root
	return root.find_child(nm, true, false)

static func anim_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	var list := root.find_children("*", "AnimationPlayer", true, false)
	return list[0] if list.size() > 0 else null

static func skeleton(root: Node) -> Skeleton3D:
	var list := root.find_children("*", "Skeleton3D", true, false)
	return list[0] if list.size() > 0 else null

## Index of the first bone whose lowercased name contains any of the needles.
static func find_bone(sk: Skeleton3D, needles: Array) -> int:
	if sk == null:
		return -1
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i).to_lower().replace(".", "_")
		for nd in needles:
			if n.ends_with(nd) or n.contains(nd):
				return i
	return -1

static func attach_to_bone(root: Node3D, needles: Array) -> Node3D:
	var sk := skeleton(root)
	var bi := find_bone(sk, needles)
	if bi < 0:
		return null
	var ba := BoneAttachment3D.new()
	sk.add_child(ba)
	ba.bone_idx = bi
	return ba

## Maps simple clip names ("run", "death_1") to whatever the AnimationPlayer
## calls them ("run-loop", "soldier/run", a library "run" holding "mixamo.com").
static func clip_map(ap: AnimationPlayer) -> Dictionary:
	var m := {}
	if ap == null:
		return m
	for lib_name in ap.get_animation_library_list():
		var lib := ap.get_animation_library(lib_name)
		var names := lib.get_animation_list()
		for a in names:
			var full: String = (str(lib_name) + "/" + str(a)) if str(lib_name) != "" else str(a)
			var key := str(a).to_lower()
			if (key == "mixamo.com" or names.size() == 1) and str(lib_name) != "":
				key = str(lib_name).to_lower()
			key = key.trim_suffix("-loop").trim_suffix("_loop").trim_suffix("-cycle").trim_suffix("_cycle")
			if not m.has(key):
				m[key] = full
			var base := key.get_slice("_", 0)
			if LOOPING.has(key) or LOOPING.has(base):
				var anim := lib.get_animation(a)
				if anim:
					anim.loop_mode = Animation.LOOP_LINEAR
	return m

## Play a clip by simple name if the model has it. Returns false if missing.
static func play(parts: Dictionary, key: String, blend := 0.15, speed := 1.0) -> bool:
	var ap: AnimationPlayer = parts.get("anim")
	if ap == null:
		return false
	var m: Dictionary = parts.get("clips", {})
	if not m.has(key):
		return false
	if ap.current_animation != m[key] or not ap.is_playing():
		ap.play(m[key], blend, speed)
	return true

static func has_clip(parts: Dictionary, key: String) -> bool:
	return parts.get("clips", {}).has(key)

## Recolors surfaces whose material is named `mat_name` (or every surface when mat_name == "").
static func tint(root: Node, col: Color, mat_name := "", emissive := false) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			if mat_name != "" and (m == null or m.resource_name != mat_name):
				continue
			if m is StandardMaterial3D:
				var d: StandardMaterial3D = m.duplicate()
				d.albedo_color = d.albedo_color * col if mat_name == "" else col
				if emissive:
					d.emission_enabled = true
					d.emission = col
					d.emission_energy_multiplier = 2.5
				mi.set_surface_override_material(s, d)

static func set_layers(root: Node, bits: int) -> void:
	for v in root.find_children("*", "VisualInstance3D", true, false):
		v.layers = bits
	if root is VisualInstance3D:
		root.layers = bits

static func no_shadows(root: Node) -> void:
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Combined AABB of every mesh under root, in root's local space.
static func bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				xf = n.transform * xf
			n = n.get_parent()
		var bb: AABB = xf * mi.mesh.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out

## Scales a model uniformly so its longest side matches `length`, and sits it on y=0 centered.
static func fit(model: Node3D, length: float) -> void:
	var bb := bounds(model)
	var longest := maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	if longest <= 0.0001:
		return
	var s := length / longest
	model.scale = Vector3.ONE * s
	var c := bb.get_center()
	model.position = Vector3(-c.x * s, -bb.position.y * s, -c.z * s)
