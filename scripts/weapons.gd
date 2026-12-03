class_name WeaponDB
extends RefCounted
## All weapon, perk and equipment data lives here. Tweak numbers freely.

# cls drives the viewmodel shape. proj: "" = hitscan, "rocket", "volt" (chain lightning).
# unlock = player level needed to buy it at a wall or the armory (the crate ignores unlocks).
const LIST := {
	"p226":    {"name": "P226", "cls": "pistol", "dmg": 34.0, "rpm": 420.0, "auto": false, "mag": 15, "reserve": 90, "reload": 1.3, "spread": 1.6, "ads": 0.4, "recoil": 1.3, "range": 30.0, "head": 2.2, "cost": 500, "unlock": 0, "snd": "pistol", "zoom": 1.2},
	"deagle":  {"name": "Desert Eagle", "cls": "pistol", "dmg": 95.0, "rpm": 240.0, "auto": false, "mag": 7, "reserve": 49, "reload": 1.6, "spread": 2.0, "ads": 0.4, "recoil": 4.0, "range": 35.0, "head": 2.5, "cost": 900, "unlock": 3, "snd": "sniper", "zoom": 1.25},
	"mp5":     {"name": "MP5", "cls": "smg", "dmg": 27.0, "rpm": 800.0, "auto": true, "mag": 30, "reserve": 180, "reload": 1.8, "spread": 2.4, "ads": 0.8, "recoil": 0.9, "range": 25.0, "head": 1.8, "cost": 1000, "unlock": 1, "snd": "smg", "zoom": 1.25},
	"p90":     {"name": "P90", "cls": "smg", "dmg": 24.0, "rpm": 900.0, "auto": true, "mag": 50, "reserve": 250, "reload": 2.2, "spread": 2.4, "ads": 0.9, "recoil": 0.8, "range": 25.0, "head": 1.8, "cost": 1500, "unlock": 5, "snd": "smg", "zoom": 1.25},
	"m4":      {"name": "M4A1", "cls": "rifle", "dmg": 33.0, "rpm": 750.0, "auto": true, "mag": 30, "reserve": 210, "reload": 2.0, "spread": 2.6, "ads": 0.35, "recoil": 1.1, "range": 45.0, "head": 2.0, "cost": 1500, "unlock": 2, "snd": "rifle", "zoom": 1.4},
	"ak47":    {"name": "AK-47", "cls": "rifle", "dmg": 42.0, "rpm": 600.0, "auto": true, "mag": 30, "reserve": 180, "reload": 2.3, "spread": 2.8, "ads": 0.45, "recoil": 1.6, "range": 45.0, "head": 2.0, "cost": 1750, "unlock": 4, "snd": "rifle", "zoom": 1.4},
	"spas":    {"name": "SPAS-12", "cls": "shotgun", "dmg": 24.0, "pellets": 8, "rpm": 75.0, "auto": false, "mag": 8, "reserve": 48, "reload": 2.6, "spread": 5.5, "ads": 4.0, "recoil": 5.0, "range": 12.0, "head": 1.5, "cost": 1250, "unlock": 3, "snd": "shotgun", "zoom": 1.15},
	"aa12":    {"name": "AA-12", "cls": "shotgun", "dmg": 19.0, "pellets": 6, "rpm": 300.0, "auto": true, "mag": 20, "reserve": 80, "reload": 2.8, "spread": 5.0, "ads": 4.0, "recoil": 2.5, "range": 12.0, "head": 1.5, "cost": 3000, "unlock": 9, "snd": "shotgun", "zoom": 1.15},
	"mk14":    {"name": "MK14 EBR", "cls": "dmr", "dmg": 80.0, "rpm": 360.0, "auto": false, "mag": 20, "reserve": 100, "reload": 2.4, "spread": 2.5, "ads": 0.1, "recoil": 2.6, "range": 70.0, "head": 2.4, "cost": 2000, "unlock": 6, "snd": "sniper", "zoom": 2.2},
	"m60":     {"name": "M60E4", "cls": "lmg", "dmg": 40.0, "rpm": 560.0, "auto": true, "mag": 100, "reserve": 300, "reload": 4.5, "spread": 3.2, "ads": 0.6, "recoil": 1.3, "range": 50.0, "head": 1.9, "cost": 2500, "unlock": 7, "snd": "rifle", "zoom": 1.4},
	"barrett": {"name": "Barrett .50", "cls": "sniper", "dmg": 320.0, "rpm": 55.0, "auto": false, "mag": 10, "reserve": 40, "reload": 3.4, "spread": 6.0, "ads": 0.0, "recoil": 7.0, "range": 200.0, "head": 3.0, "cost": 3500, "unlock": 10, "snd": "sniper", "zoom": 4.5, "pierce": 3},
	"rpg":     {"name": "RPG-7", "cls": "launcher", "dmg": 650.0, "rpm": 60.0, "auto": false, "mag": 1, "reserve": 8, "reload": 2.6, "spread": 1.0, "ads": 0.3, "recoil": 6.0, "range": 200.0, "head": 1.0, "cost": 3000, "unlock": 8, "snd": "rocket", "zoom": 1.3, "proj": "rocket", "splash": 5.0},
	# Mystery-crate exclusives
	"minigun": {"name": "M134 Minigun", "cls": "minigun", "dmg": 32.0, "rpm": 1800.0, "auto": true, "mag": 300, "reserve": 600, "reload": 5.0, "spread": 3.5, "ads": 2.5, "recoil": 0.5, "range": 40.0, "head": 1.6, "cost": 0, "unlock": 99, "snd": "minigun", "zoom": 1.1, "crate_only": true},
	"volt":    {"name": "Volt Caster", "cls": "volt", "dmg": 450.0, "rpm": 160.0, "auto": false, "mag": 12, "reserve": 60, "reload": 2.2, "spread": 0.8, "ads": 0.2, "recoil": 2.0, "range": 80.0, "head": 1.5, "cost": 0, "unlock": 99, "snd": "zap", "zoom": 1.3, "proj": "volt", "chains": 4, "crate_only": true},
}

const PERKS := {
	"jugg":    {"name": "Juggernaut Plating", "cost": 2500, "desc": "Max health 250", "color": Color(0.9, 0.15, 0.1)},
	"quick":   {"name": "Quick Hands", "cost": 3000, "desc": "Reload twice as fast", "color": Color(0.2, 0.8, 0.2)},
	"double":  {"name": "Double Time", "cost": 2000, "desc": "Fire 33% faster", "color": Color(0.95, 0.75, 0.1)},
	"medic":   {"name": "Field Medic", "cost": 1500, "desc": "Revive in half the time, faster regen", "color": Color(0.2, 0.6, 1.0)},
	"holster": {"name": "Extra Holster", "cost": 4000, "desc": "Carry a third weapon", "color": Color(0.6, 0.3, 0.9)},
}

const EQUIP := {
	"ammo":       {"name": "Ammo Refill (all guns)", "cost": 750},
	"frag":       {"name": "Frag Grenades x2", "cost": 400},
	"armor":      {"name": "Body Armor", "cost": 1250},
	"selfrevive": {"name": "Self-Revive Kit", "cost": 2000},
	"sentry":     {"name": "Sentry Gun", "cost": 2000},
	"airstrike":  {"name": "Air Strike", "cost": 3500},
}

const CRATE_COST := 950
const UPGRADE_COST := 5000

static func stat(id: String, upgraded: bool) -> Dictionary:
	var s: Dictionary = LIST[id].duplicate()
	if not s.has("pellets"):
		s["pellets"] = 1
	if not s.has("proj"):
		s["proj"] = ""
	if upgraded:
		s["name"] = "★ " + s["name"] + " Mk II"
		s["dmg"] = s["dmg"] * (1.5 if s["proj"] == "rocket" else 2.0)
		s["mag"] = int(ceil(s["mag"] * 1.5))
		s["reserve"] = s["reserve"] * 2
		s["rpm"] = s["rpm"] * 1.1
		if s.has("splash"):
			s["splash"] = s["splash"] * 1.4
	return s

static func crate_pool() -> Array:
	# weighted: wonder weapons are rarer
	var pool: Array = []
	for id in LIST:
		if id == "p226":
			continue
		var weight := 1 if LIST[id].get("crate_only", false) else 3
		for i in weight:
			pool.append(id)
	return pool
