# Northwind

A sled dog racing game for Steam Deck, PC, and Android. It uses Godot 4.7.2 and GDScript.

Phases 1 and 2 of the spec are built. Phase 1 is the race: one sled on a procedural forest trail. Phase 2 is the dogs: twelve individual dogs, teams of 4 to 10, positions, training, and bonding. There is no money, recruitment, or opponent yet.

## Play

Open the project in Godot 4.7.2 and press F5.

| Action | Keyboard | Gamepad / Steam Deck | Touch |
| --- | --- | --- | --- |
| Steer | A D or arrows | Left stick or D-pad | Drag on the left half |
| Hike | W | Right trigger or A | Hold HIKE |
| Brake | S | Left trigger or B | Hold BRAKE |
| Boost | Space | Right bumper | Hold BOOST |
| On by! | E | X | Tap ON BY when it appears |
| Camera | C | View | |
| Pause | Esc | Menu | Pause button |
| Restart | R | Y | From the pause menu |

The dogs trot without input. Hike makes them faster and costs stamina. Boost costs much more. Ease off on descents and let the dogs rest. The dogs follow gentle turns by themselves. Sharp turns need you.

Hares and foxes sit beside the trail. A dog that looks at one stops pulling. Call "On by!" to bring it back. Call early and fewer dogs look.

## The dogs

Every stat runs from 0 to 100, and 50 is average. A team of four average dogs drives like `data/standard_sled.tres`.

| Stat | What it does in a race |
| --- | --- |
| Strength | Pull, climbing, and deep snow. Counts most at team and wheel |
| Endurance | Stamina spent |
| Recovery | Stamina regained |
| Speed | Pace. The slowest dog holds the others back |
| Agility | Turning, mostly from swing and lead |
| Cold tolerance | Stamina spent on cold trails |
| Focus | Resistance to wildlife, and leading |
| Trail sense | How well a leader follows the trail. It only comes from racing |
| Bond | How fast a dog answers, and the pace it holds when tired |
| Temperament | Fiery dogs boost harder, tire faster, and look around more |

Each dog has one to three traits. `src/dogs/dog_traits.gd` lists them with their numbers. Breeds are in `src/dogs/dog_breeds.gd`, and positions are in `src/dogs/team_roles.gd`.

A race or a kennel day moves the calendar on. Racing teaches a dog what its position and its training focus need, up to that dog's own ceiling. Dogs that stay home rest.

The kennel is saved in `user://kennel.json` after every change. The last good copy is kept beside it.

## How it fits together

| Folder | Job |
| --- | --- |
| `src/course` | Makes a trail from a seed, checks it, and shapes the land around it |
| `src/dogs` | Dog profiles, the generator, positions, training, bonding, and the kennel rules. No nodes |
| `src/sim` | Sled physics, collisions, and tipping, and each dog's stamina and attention in a race. No nodes, so it runs headless |
| `src/world` | Turns the course into meshes |
| `src/actors` | Dogs, sled, and musher, with their animation |
| `src/race` | Race flow and camera |
| `src/ui` | Menus, the kennel screens, the race display, and touch controls |
| `src/core` | Input for all devices, saved best times, and the saved kennel |
| `data` | Sled tuning and dog looks. Edit these in the inspector |

All handling numbers are in `src/sim/sled_tuning.gd`. Override them in `data/standard_sled.tres`.

The game uses the Compatibility renderer on every platform. It is the fastest path on midrange phones, and it also runs in a browser.

## Test

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/dog_tests.gd
godot --headless --fixed-fps 60 --path . --script res://tests/flow_test.gd
```

The first test script generates 120 trails and validates each one. It then drives 8 full races with a computer driver. The second checks that every stat, trait, and position changes a race, and that the kennel saves and loads. The third walks through the real screens. `tests/feel_probe.gd` prints how the sled behaves under careless driving. `tests/capture.gd` saves screenshots.

## Build

`export_presets.cfg` has presets for Linux / Steam Deck, Windows, Web, and Android. `tools/playtest/package.sh` turns the Web build into a small folder for hosting.

Barlow Condensed is used under the SIL Open Font License. See `assets/fonts/OFL.txt`.
