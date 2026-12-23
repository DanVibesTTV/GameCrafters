# Pinball physics test

This is a throwaway experiment, not the pinball editor. It asks whether pinball should use Godot's built-in 2D physics or Jolt in 3D with the ball locked to the table's plane. It is a Godot project of its own, so its physics settings never reach the main project (which ignores this folder).

- `pin_table.gd` describes one small table (launcher, arch, three bumpers, two slingshots, two flippers) in millimetres. `pin_flipper.gd` holds the flipper's shape and swing.
- `pin_world.gd` is what both engines offer; `pin_world_2d.gd` and `pin_world_3d.gd` implement it.
- `main.tscn` shows both tables side by side, playable with the same buttons (arrows or A/D, or touch the left and right half).
- `bench.gd` runs the tests at 60, 120, 240 and 480 physics ticks per second.

| Suite | Question |
| --- | --- |
| `wall` | How many balls at 2 to 10 m/s pass through a 4 or 12 mm wall? |
| `flipper` | How many pass through a moving flipper, and how far is each shot from the same engine at 1920 Hz? |
| `arch` | How much speed is left after an arch of 24 straight pieces? |
| `cradle` | Does a ball held on a raised flipper stay still? |
| `soak` | Ten minutes of play per setting: does the ball leave through a wall? |
| `repeat` | Do the same button presses give the same positions, bit for bit? |
| `speed` | How long does one physics tick take? |

## Running it

- Play: open this folder as a project in Godot 4.8 and press F5.
- Desktop tests: `godot --headless --path experiments/pinball_physics -- wall flipper` (or `soak@240` for one rate). Results are printed as JSON after `RESULT`. Run `speed` alone.
- Browser: `godot --headless --path experiments/pinball_physics --export-release Web ../../build/pinball_physics/index.html`, serve the folder and open `index.html`, or `index.html#bench=wall,flipper` for tests.

## Result (Godot 4.8, 2026-12-23)

Stay with 2D physics, at 240 ticks per second, with `CCD_MODE_CAST_RAY` on the ball. At that setting neither engine lost a ball, and shots were equally accurate.

- `CCD_MODE_CAST_SHAPE` in 2D let exactly as many balls through walls as no CCD at all. Use the ray cast.
- At 60 and 120 Hz Jolt lost more balls through moving flippers than 2D did.
- Godot 2D repeats a run exactly on the same build, but desktop and browser drift apart within seconds. Jolt gave the same bits on both (Linux x86-64 and Chromium), as long as each game gets a fresh physics space. Restarting in a used space changes Jolt's result.
- Jolt needs the table scaled up (here 50 mm = 1 unit) and `max_angular_velocity` raised, or it caps the spin of balls and flippers.
- `physics_ticks_per_second` is read once per drawn frame. Change it, wait a frame, then start.
