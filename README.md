# Northwind

A sled dog racing game for Steam Deck, PC, and Android. It uses Godot 4.7.2 and GDScript.

This is Phase 1 of the spec: a playable racing prototype. There is one sled, four dogs, and one kind of course, a procedural forest trail. There is no kennel, career, or opponent yet.

## Play

Open the project in Godot 4.7.2 and press F5.

| Action | Keyboard | Gamepad / Steam Deck | Touch |
| --- | --- | --- | --- |
| Steer | A D or arrows | Left stick or D-pad | Drag on the left half |
| Hike | W | Right trigger or A | Hold HIKE |
| Brake | S | Left trigger or B | Hold BRAKE |
| Boost | Space | Right bumper | Hold BOOST |
| Camera | C | View | |
| Pause | Esc | Menu | Pause button |
| Restart | R | Y | From the pause menu |

The dogs trot without input. Hike makes them faster and costs stamina. Boost costs much more. Ease off on descents and let the dogs rest. The dogs follow gentle turns by themselves. Sharp turns need you.

## How it fits together

| Folder | Job |
| --- | --- |
| `src/course` | Makes a trail from a seed, checks it, and shapes the land around it |
| `src/sim` | Sled physics, stamina, collisions, and tipping. It has no nodes, so it runs headless |
| `src/world` | Turns the course into meshes |
| `src/actors` | Dogs, sled, and musher, with their animation |
| `src/race` | Race flow and camera |
| `src/core` | Input for all devices, and saved best times |
| `data` | Sled tuning and dog looks. Edit these in the inspector |

All handling numbers are in `src/sim/sled_tuning.gd`. Override them in `data/standard_sled.tres`.

The game uses the Compatibility renderer on every platform. It is the fastest path on midrange phones, and it also runs in a browser.

## Test

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --fixed-fps 60 --path . --script res://tests/flow_test.gd
```

The first test script generates 120 trails and validates each one. It then drives 8 full races with a computer driver. `tests/feel_probe.gd` prints how the sled behaves under careless driving. `tests/capture.gd` saves screenshots.

## Build

`export_presets.cfg` has presets for Linux / Steam Deck, Windows, Web, and Android. `tools/playtest/package.sh` turns the Web build into a small folder for hosting.

Barlow Condensed is used under the SIL Open Font License. See `assets/fonts/OFL.txt`.
