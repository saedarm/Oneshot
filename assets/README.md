# assets/

Real art goes here. Every file is optional: if one is missing, the game uses its built-in placeholder.
Drop a file in with the exact name below and it shows up the next time you run the game.
The full how-to (Blender settings, Mixamo, where to download things) is in the asset guide.

## Weapons — `weapons/<id>.glb`
`p226 deagle mp5 p90 m4 ak47 spas aa12 mk14 m60 barrett rpg minigun volt`

- Barrel along Blender **+Y**, origin at the **grip**, real size (an M4 is ~0.85 m).
- Empty named `Muzzle` at the barrel tip; empty named `Sight` where your eye looks through the sights.
- Name a material `upgrade_accent` to have just that part glow purple when the gun is Overcharged.

## First-person arms — `arms/fp_<class>.glb` (or one `arms/fp_arms.glb` for everything)
Classes: `rifle` (also used by SMGs, LMGs, snipers, minigun, Volt), `pistol`, `shotgun`, `launcher`.
The file's origin is the eye. The gun attaches to a bone named `weapon` (or a node named `GunMount`).
Animations, by name: `idle`, `fire`, `reload`, `draw`, `sprint`, `melee` (`-loop` suffix optional).

## Characters — `characters/soldier.glb` / `.tscn` / `.fbx`
One rigged humanoid, facing Blender **−Y**, origin between the feet, 1.8 m tall.
Optional variants: `soldier_rusher.*`, `soldier_jugg.*`, `soldier_team.*` (whole model), or texture swaps
`soldier_grunt.png`, `soldier_rusher.png`, `soldier_jugg.png`, `soldier_team.png`.
The gun goes on a node named `GunMount` if there is one, otherwise on the right-hand bone.
Animations: `idle walk run strafe_l strafe_r sprint shoot melee heavy_walk downed death_1 death_2 death_3`.

## Animals and vehicles
- `animals/dog.glb` — animations `idle run walk bite death_1`; an object `Vest` (shown only on C4 dogs); an empty `Blink` for the red light.
- `vehicles/heli.glb` — objects `Rotor` and `TailRotor` (spun by the game), optional empty `Spot` for the searchlight.

## Maps
- `textures/<key>/albedo.png`, `normal.png` (OpenGL), `roughness.png`, optional `scale.txt` (meters per repeat, default 4).
  Keys: `asphalt concrete bunker stone dirt cobble tiles shed container planks grav sandbag steel crane rail grave cart pallet jersey board armory bench crate pole`.
- `sky/<map>.exr` (or `.hdr` / `.png` / `.jpg`) — `dockyard`, `village`, `facility`.
- `maps/props/<name>.glb` — fitted onto the existing boxes: `container jersey sandbag grave pallet`.
  Stations (real size, front facing Blender −Y): `armory perk_machine crate wallbuy_board overcharger debris`.
  `crate` may contain an object `Lid` (hinged at the back); `perk_machine` tints a material named `perk_color`.
- `maps/<map>.glb` — a whole map built in Blender replaces that map's layout. Mark spots with empties:
  `PlayerSpawn_1..4`, `Spawn_<zone>_<n>` (`yard` is the start zone), `Door_<zone>_<cost>`,
  `Wall_<weaponid>`, `Perk_<perkid>`, `Crate_<n>`, `ArmoryWeapons`, `ArmoryEquipment`, `Overcharger`.
  Give walls and floors collision with the `-col` / `-colonly` name suffix.

## Effects and fonts
- `fx/muzzle_flash.png` (or a horizontal strip `fx/muzzle_flash_strip.png`), `fx/smoke.png`, `fx/fire.png`, `fx/spark.png`,
  `fx/blood.png`, `fx/bullet_hole.png`, `fx/scorch.png` — white/grayscale PNGs with alpha.
- `fonts/Oswald-Bold.ttf` (whole UI), `fonts/Teko-SemiBold.ttf` (big titles).
