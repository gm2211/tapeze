# Rail reproduction harness

Plays taps, swipes and circles at the backspace rail in a simulator and checks
each one against what the keyboard read. The keyboard side is
`tapezeKeyboard/TouchProbe.swift`, compiled only into debug builds; it writes
JSON lines to `touchprobe.jsonl` in the app group.

1. Install a debug build of Tapeze, add the keyboard in Settings, open a text
   field and bring the keyboard up. `make-hosts.sh` builds small host apps.
2. `xcodegen` in this folder, build, then start the driver and leave it
   running. It takes commands as files from a shared folder:
   `TEST_RUNNER_RAILREPRO_DIR=<dir> xcodebuild test -project RailRepro.xcodeproj -scheme RailRepro -destination id=<udid>`
3. `RAILREPRO_DIR=<dir> SIMD=<udid> python3 rail.py matrix …` (`--help`).

| Screen | Arguments |
|---|---|
| iPhone 18 Pro, portrait | `--x 370 --ys 540 610 680 --maxx 399` |
| iPad Pro 11, portrait | `--x 795 --ys 930 990 1060 --maxx 831` |
| Duo folded, portrait | `--off 7 --x 410 --ys 370 440 520 --maxx 462` |
| Duo unfolded, landscape | `--display 3 --native landscape3 --off 75 --x 820 --ys 410 470 530 --maxx 873` |

Things that cost time:

- On the Duo, a stroke goes to the outer display unless it names display 3,
  and is reported as played even when that display is off.
- Stroke points 8ms apart all arrive in one instant. Use steps of 40ms.
- `XCUIDevice.hinge` fails on this runtime; fold from outside the test.
- XCUITest's own `tap` and `activate` can wait a minute for an app to go idle.
  Use `stroke` and `simctl launch` instead.
- Backspacing in an empty new reminder closes the keyboard. Type first.
