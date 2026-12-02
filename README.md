# Hulljack

A co-op submarine salvage prototype built in Godot 4.6. You crew a small sub
in a dark trench, alone or with up to three friends: navigate by sonar, dock at wrecks, winch crates
aboard, weld breaches when a rival boat's torpedo finds you, and get the
haul back to the extraction buoy.

This is an early slice, not a finished game. The full design is in
`docs/Hulljack_Game_Design.pdf`: co-op against AI crews first, then crews of
players against each other.

## Run it

1. Install [Godot 4.6](https://godotengine.org/download) (standard build).
2. Open this folder in the Godot project manager and press Play (F5).

The first launch imports the assets, which takes a minute.

## Playing with friends

One player hosts and up to three others join.

1. The host chooses **Host a crew** on the title screen.
2. Each friend types the host's address into the box and chooses **Join**.

On the same home network, the address is the host's local IP (for example
`192.168.1.20`). Over the internet the host has to forward UDP port 24642 on
their router, or everyone can use a virtual LAN tool. Steam invites, which
remove this step, are planned but not built.

The host's game runs the raid. If the host quits, the raid ends for everyone.
Cargo money is split equally between the crew.

To try it alone, start two copies on one computer and give the second its own
save file:

```
godot --path . -- --host
godot --path . -- --join=127.0.0.1 --profile=second
```

## Controls

| On foot | At the helm |
|---|---|
| WASD move, mouse look | W / S engine up / down |
| Shift hurry | A / D rudder |
| E use, hold E to work | Space active sonar ping |
| Esc pause | R silent running |
| | L headlights |
| | F dock / undock |
| | E leave the helm |

## How a raid goes

1. Take the helm at the front of the control room.
2. Ping to see rocks, wrecks and the rival. Every ping tells the rival where you are.
3. Close in on a wreck, slow down and dock.
4. Walk aft to the dive bay and hold E at the salvage winch to bring crates up. It is noisy.
5. Undock, get back to the buoy, dock, and send the cargo up from the dive bay.

Running silent (red lighting) makes you very hard to hear but limits you to
one-third speed, and switches the headlights off. A lit boat can be seen at
close range however quiet it is. A torpedo hit opens a breach; find the spray and weld it
before the boat floods.

## What is in here

- `game/sub.tscn`, `scripts/sub/` — the submarine game.
  - `ocean_sim.gd` — the world outside the hull (rocks, wrecks, rival AI, torpedoes, sonar), pure logic.
  - `sonar_screen.gd`, `gauge_panel.gd` — the sonar scope, read-outs and analog dials on the helm dash.
  - `ocean_view.gd` — the trench drawn in 3D outside the windshield.
  - `sub_interior.gd` — the walkable interior, built in code.
  - `sub_game.gd` — ties it together: stations, leaks, HUD, audio, and co-op (the host owns the simulation; others mirror it).
  - `crew_avatar.gd` — other players as characters aboard.
  - `diver_suit.gd` — the heavy dive suit, built from simple shapes on the character skeleton; crewmates wear it.
- `showcase/targets.tscn` — stills built toward the concept targets in `docs/concepts` (dive suit in an airlock, vault door and drone).
- `showcase/corridor.tscn` — an earlier graphics test scene.
- `assets/` — CC0 models and textures; see `assets/CREDITS.md`.
- `tools/fetch_polyhaven.py` — re-downloads the Poly Haven assets.

## Tests

```
godot --headless --path . --import
godot --headless --path . res://game/sub.tscn -- --selftest   # simulation logic
godot --headless --path . res://game/sub.tscn -- --playtest   # full loop with simulated key presses
```

Co-op test (start all three; each prints its own PASS/FAIL list):

```
godot --headless --path . res://game/sub.tscn -- --host --nettest=host --profile=nt_host
godot --headless --path . res://game/sub.tscn -- --join=127.0.0.1 --nettest=client --profile=nt_client
godot --headless --path . res://game/sub.tscn -- --join=127.0.0.1 --nettest=idle --profile=nt_idle
```

## Not built yet

- Boarding and stealing the rival's submarine.
- Diving outside the hull; salvage is done from the winch console.
- Depth: the ocean outside the windshield is all at one level, and wrecks are stand-in shapes you can pass through.
- Weapons for the player, more than one rival.
- Steam invites; friends currently join by address.
- Save slots, settings menu, upgrades.
- The sounds are synthesised placeholders and have not been tuned by ear.
