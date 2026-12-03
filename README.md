# One Shot

A co-op wave survival FPS for up to 4 players: Modern Warfare 3 Survival mixed with Zombies. Built in Godot 4.7 with GDScript. There are no asset downloads. All geometry, textures and sounds are generated in code, so Blender models and real audio can replace them one at a time.

## Playing with a friend (Tailscale)

One of you hosts, which means the match runs on that PC, and the other joins. [Tailscale](https://tailscale.com) (free) puts both PCs on a private network over the internet, so there's no router setup or port forwarding.

**One-time setup (about 10 minutes)**

1. **Both of you:** install Tailscale from tailscale.com and sign in. A Google or Microsoft account works.
2. **Host (Sam):** get Wyant onto your network. Either:
    - **Invite him:** in the Tailscale admin console (login.tailscale.com), go to Users → Invite users. He accepts and signs in, and his PC joins your network.
    - **Or share just your PC:** go to Machines → the ⋯ menu next to your PC → Share, and send him the link. He only sees your PC, nothing else on your network.
3. **Check it works:** each of you should see the other PC (or just the shared one) in the Tailscale app, with an address starting with `100.`.

**Every time you play**

1. **Host:** open One Shot → type a name → pick a map → **HOST GAME**. The lobby lists your addresses with the Tailscale one first. Click **COPY 100.x.y.z** and text it to Wyant.
2. **Wyant:** paste it into the box next to **JOIN** and click it. The game remembers the last address, so next time it's already filled in.
3. **Host:** click **START** once he's in the lobby. Nobody can join after the match starts.

**If he can't connect**

- The first time you host, Windows asks whether One Shot may use the network. Click **Allow**. If you missed it: Windows Security → Firewall & network protection → Allow an app through firewall → tick **OneShot.exe** for both Private and Public. Tailscale's network sometimes counts as Public.
- Make sure Tailscale shows **Connected** on both PCs, and that you're both on the same game version. Rebuild or re-download if one of you pulled new code.
- On the same Wi-Fi, a local address (192.168.x.x) from the lobby list also works without Tailscale.

**How it works:** the host's copy of the game runs the enemies, waves and points, and talks to the other copy over UDP port 7777. Tailscale makes the host's PC reachable at its `100.x` address as if you were on the same LAN, and encrypts the traffic between the two PCs. The host plays with no lag. The joiner's lag is whatever the internet path between your houses is, usually 20–60 ms within the US, which is fine for this game.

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
scripts/assets.gd   optional real-art loader (falls back to placeholders when a file is missing)
scripts/ui.gd       menu, lobby, HUD, armory screens, pause, game over
tools/make_sounds.py  regenerates sounds/*.wav (needs numpy)
```

**Netcode:** the host is authoritative for enemies, damage and points. Each player is authoritative for their own movement. Players connect directly over ENet on UDP 7777.

## Swapping in real art

Drop files into `assets/` with the names listed in [`assets/README.md`](assets/README.md). Each one is optional: when a file is missing, the game keeps using its built-in placeholder, so you can upgrade one gun, one texture or one prop at a time. Sounds work the same way: replace any file in `sounds/` with a `.wav` of the same name.

Before adding big files, run `git lfs install` once (`.gitattributes` already routes `.glb`, `.blend`, `.fbx`, textures and fonts through Git LFS), and log every downloaded asset in `CREDITS.md`.

## Test flags

Pass these after `--` on the command line:

- `--autohost` / `--autojoin=IP` and `--autostart=SECONDS` set up a match without the menu.
- `--map=village` picks the map.
- `--wave=10` starts at that wave. It's useful for testing juggernauts and helicopters.
- `--bot` makes your player aim and fire on their own and never die. It's a self-test.
