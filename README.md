# Prize Crew (working title)

A solo submarine salvage prototype built in Godot 4.6. You crew a small sub
alone in a dark trench: navigate by sonar, dock at wrecks, winch crates
aboard, weld breaches when a rival boat's torpedo finds you, and get the
haul back to the extraction buoy.

This is an early solo slice, not a finished game. The full design is in
`docs/Prize_Crew_Game_Design.pdf`: co-op against AI crews first, then crews of
players against each other.

## Run it

1. Install [Godot 4.6](https://godotengine.org/download) (standard build).
2. Open this folder in the Godot project manager and press Play (F5).

The first launch imports the assets, which takes a minute.

## Controls

| On foot | At the helm |
|---|---|
| WASD move, mouse look | W / S engine up / down |
| Shift hurry | A / D rudder |
| E use, hold E to work | Space active sonar ping |
| Esc pause | R silent running |
| | F dock / undock |
| | E leave the helm |

## How a raid goes

1. Take the helm at the front of the control room.
2. Ping to see rocks, wrecks and the rival. Every ping tells the rival where you are.
3. Close in on a wreck, slow down and dock.
4. Walk aft to the dive bay and hold E at the salvage winch to bring crates up. It is noisy.
5. Undock, get back to the buoy, dock, and send the cargo up from the dive bay.

Running silent (red lighting) makes you very hard to hear but limits you to
one-third speed. A torpedo hit opens a breach; find the spray and weld it
before the boat floods.

## What is in here

- `game/sub.tscn`, `scripts/sub/` — the submarine game.
  - `ocean_sim.gd` — the world outside the hull (rocks, wrecks, rival AI, torpedoes, sonar), pure logic.
  - `sonar_screen.gd` — the helm display.
  - `sub_interior.gd` — the walkable interior, built in code.
  - `sub_game.gd` — ties it together: stations, leaks, HUD, audio.
- `showcase/corridor.tscn` — an earlier graphics test scene.
- `assets/` — CC0 models and textures; see `assets/CREDITS.md`.
- `tools/fetch_polyhaven.py` — re-downloads the Poly Haven assets.

## Tests

```
godot --headless --path . --import
godot --headless --path . res://game/sub.tscn -- --selftest   # simulation logic
godot --headless --path . res://game/sub.tscn -- --playtest   # full loop with simulated key presses
```

## Not built yet

- Boarding and stealing the rival's submarine.
- Diving outside the hull; salvage is done from the winch console.
- Weapons for the player, more than one rival, co-op.
- Save slots, settings menu, upgrades.
- The sounds are synthesised placeholders and have not been tuned by ear.
