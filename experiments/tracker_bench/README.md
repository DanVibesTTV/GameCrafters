# TrackerStudio performance test

This is a throwaway experiment, not product code. It checks whether a tracker-style synth written in GDScript keeps up in the single-threaded web build.

- `naive_tracker.gd` ports the starter script from the design discussion directly.
- `tracker_synth.gd` is the same sound model, arranged for speed. It keeps state in packed arrays, renders one channel per segment between ticks, and adds an anti-click gain ramp, an LFSR noise generator and a soft limiter.
- `tracker_bench.tscn` measures both synths:
  - Offline: how much faster than real time each one renders.
  - Live: it plays through AudioStreamGenerator and counts buffer skips.

To run the test, open the scene in Godot and press F6. For the browser, export the "Web (TrackerStudio benchmark)" preset. Its `tracker_bench` feature tag swaps in this scene as the main scene.
