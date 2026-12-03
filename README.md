# One Shot

A co-op wave survival FPS for up to 4 players: Modern Warfare 3 Survival mixed with Zombies. Built in Godot 4.7 with GDScript. There are no asset downloads. All geometry, textures and sounds are generated in code, so Blender models and real audio can replace them one at a time.

## Playing with a friend

You both need the same build: either `OneShot.exe` or this project opened in Godot 4.7.

1. **Get on the same network.** The easiest way is [Tailscale](https://tailscale.com) (free). You both install it and sign in, and you send your friend the `100.x.y.z` address it shows you. Port forwarding also works: forward **UDP 7777** on your router to your PC and give your friend your public IP. On the same LAN, use your local IP.
2. **Host:** type a name, pick a map and click **HOST GAME**. You land in the lobby.
3. **Friend:** types your IP in the box next to **JOIN** and clicks it.
4. **Host** clicks **START** once everyone is in the lobby. Nobody can join after the match starts.

If Windows Firewall asks, allow One Shot on private networks. Without that, nobody can connect to the host.

## Controls

| Key | Action |
|---|---|
| WASD / Space / Shift / C or Ctrl | Move, jump, sprint, crouch |
| LMB / RMB | Fire / aim down sights |
| R | Reload |
| E (or F) | Buy, use, revive (hold), open armories |
| 1 2 3 / mouse wheel | Switch weapons |
| V | Knife |
| G | Frag grenade |
| B | Deploy sentry gun (if bought) |
| T | Call an air strike where you're aiming (if bought) |
| Esc | Pause menu (the game keeps running) |

## How a match works

- **Points.** You get 10 per hit and 50–100 per kill, with extra for headshots and knife kills. Juggernauts pay 500 and helicopters pay 1000. Clearing a wave pays a bonus to everyone.
- **Waves.** Grunts hold their distance and shoot. Rushers sprint at you with knives. Attack dogs come in packs, and **C4 dogs** blow up when they reach you or when they die. Expect a **juggernaut** every 5th wave. Waves 6, 11, 16… bring an **attack helicopter** that strafes and fires missiles. Wave 3 and every 4th wave after it is a **dog wave**. Each wave scales up enemy health, damage and count, and you get 20 seconds between waves.
- **Weapon Armory / Equipment Armory** kiosks in the start area. You buy any gun you've unlocked, ammo, frags, body armor, a self-revive kit, a sentry gun or an air strike.
- **Wall buys.** Guns are mounted around the map. Buying one you already carry refills its ammo for half price.
- **Mystery Crate** (950). It gives a random gun, including crate-only weapons: the **M134 Minigun** and the **Volt Caster** (chain lightning). After a few rolls the teddy bear can show up. When that happens the crate moves somewhere else and you get your points back.
- **Debris doors** open the other two zones (1000–1500). More stations wait in there, but enemies also start spawning from those zones.
- **Perk machines:** Juggernaut Plating (250 HP), Quick Hands (2× reload), Double Time (+33% fire rate), Field Medic (2× revive speed, faster regen), Extra Holster (3rd weapon). You lose your perks when you go down.
- **Overcharger** (5000). It upgrades the weapon in your hand to Mk II: 2× damage, a bigger mag, double reserve ammo and a purple glow.
- **Downed and revives.** At 0 HP you go down. You can crawl and keep shooting for 30 seconds while a teammate holds E on you. If nobody revives you, you bleed out and respawn at the next wave with only a pistol. The match ends when everyone is down at the same time. Playing solo starts you with one free self-revive.
- **Unlocks.** Your XP and level are saved between matches in `user://oneshot_profile.cfg`. Leveling up unlocks guns for the armory and wall buys: MP5 at Lv 1, M4 at 2, SPAS and Deagle at 3, AK at 4, P90 at 5, MK14 at 6, M60 at 7, RPG at 8, AA-12 at 9 and the Barrett at 10. The crate ignores unlocks.

## Maps

- **Dockyard:** a shipping yard at night with containers and cranes. The Warehouse is to the west and the Pier is to the south.
- **Hill Village:** a stone village at dusk with a piazza and fountain. The Chapel is to the west and the Graveyard is to the south.
- **Facility 9:** a military compound in a storm, with bunkers and a watchtower. The Labs are to the west and the Hangar is to the south.

## Project layout

```
scripts/game.gd     networking, lobby, wave director, economy, projectiles, sentries, air strikes
scripts/player.gd   local FPS controller + weapons + interaction; remote "puppet" players
scripts/enemy.gd    grunt / rusher / dog / C4 dog / juggernaut / attack heli (host-side AI)
scripts/maps.gd     the three maps, procedural materials, lighting, station placement
scripts/weapons.gd  every weapon, perk and equipment number (edit here to rebalance)
scripts/models.gd   placeholder models (humanoids, dogs, heli, every gun)
scripts/fx.gd       tracers, impacts, blood, explosions, decals, sound playback
scripts/ui.gd       menu, lobby, HUD, armory screens, pause, game over
tools/make_sounds.py  regenerates sounds/*.wav (needs numpy)
```

**Netcode:** the host is authoritative for enemies, damage and points. Each player is authoritative for their own movement. Players connect directly over ENet on UDP 7777.

## Swapping in Blender assets

Every builder in `models.gd` returns a `Node3D`. To use a real model, export a `.glb` from Blender into the project and replace the builder body with `return load("res://models/grunt.glb").instantiate()`. Humanoids also return named pivots (`legL`, `legR`, `armL`, `armR`, `head`, `gun`) for the procedural walk cycle. Name the bones or nodes the same way, or swap in an `AnimationPlayer`. To change a sound, drop a `.wav` into `sounds/` with the same name.

## Test flags

Pass these after `--` on the command line:

- `--autohost` / `--autojoin=IP` and `--autostart=SECONDS` set up a match without the menu.
- `--map=village` picks the map.
- `--wave=10` starts at that wave. It's useful for testing juggernauts and helicopters.
- `--bot` makes your player aim and fire on their own and never die. It's a self-test.
