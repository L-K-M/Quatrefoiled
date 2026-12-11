# Quatrefoiled

A falling-glass contest for up to four players on one machine, in Godot 4.7.
Four glaziers each build a stained-glass window; rows you complete shatter
and fly to your rivals as cullet. The last window standing wins the round.

The rules are original: the colour of the glass you finish a row with decides
who gets the shards, you choose between two pieces at every turn, and a tide
of cullet ends every round. When a rival's cullet lands in your window, you
have been foiled, and the window says by whom. See [docs/RULES.md](docs/RULES.md).

The name is a pun. A quatrefoil is the four-lobed shape cut into a window's
tracery, one foil for each glazier, and every window carries one in its
glazier's colour. To be foiled is to be thwarted.

![A window that has just taken a rival's cullet](docs/screenshots/foiled.jpg)

![Four windows in the middle of a round](docs/screenshots/play.jpg)

## Run it

From this directory:

```
godot --path .
```

Godot 4.7.2 is what it was built and tested with. Choose Play, then take a seat with Space, /, N or Numpad 0 for keyboard
layouts A–D, or A on a gamepad. Use your swap button to leave your seat.
Bots fill the remaining windows. Start with all four seats empty to watch a bot match.

## Controls

| | Move | Soft drop | Turn / turn back | Hard drop | Swap |
| --- | --- | --- | --- | --- | --- |
| Keyboard A | A / D | S | W / Q | Space | E |
| Keyboard B | arrows | Down | Up / , | / | M |
| Keyboard C | J / L | K | I / U | N | H |
| Keyboard D | Numpad 4 / 6 | Numpad 5 | Numpad 8 / 7 | Numpad 0 | Numpad 9 |
| Gamepad | stick or D-pad | down | A / B | X, D-pad up or RT | Y or LT |

Menus: arrows or D-pad, Enter or A to confirm, Esc or B to go back. In the
lobby, Enter or Start begins the match. Esc, P or Start pauses a match. F11
toggles fullscreen (windowed or fullscreen). On a Mac, Command-comma
(Settings… in the application menu) opens Settings; during a match it pauses
first, and Back returns to the pause menu.

Four people on one keyboard depends on the keyboard: many report only a few
keys at once, so gamepads are the reliable way to play with four.

## Settings

Volume, effects, music, quality (Low to Ultra), window mode (windowed,
borderless, fullscreen), vsync, frame cap, render scale, screen shake,
reduced flashing, stronger glass marks and rumble. They are kept in
`user://quatrefoiled.cfg`. Render scale draws the hall at 100%, 75% or
50% of the window's resolution and scales it up (MetalFX on a Mac, FSR
elsewhere) while the menus stay sharp; Auto is 60% on a Retina screen and full
size on a 1x screen. Strong glass marks give each colour of glass its own
pattern, so the four can be told apart without relying on hue.

## Project layout

```
src/core/     rules, no nodes: defs, well, player, round, match, bot
src/game/     main loop, input devices, settings, synthesised sound
src/view/     the hall, the windows, glass shards, shaders
src/ui/       menus and the few words of the in-game display
tests/        rule tests and a bot-versus-bot balance run
```

```
godot --headless --path . -s tests/run_tests.gd     # rule checks
godot --headless --path . -s tests/run_flow.gd      # menu and controller checks
godot --headless --path . -s tests/sim.gd -- 40     # 40 rounds per line-up
```

## How the picture is made

Godot 4.7 has no scene-level ray tracing, and on the Mac this was built on
neither the Metal nor the Vulkan backend exposes ray-tracing pipelines. So
there is no hardware ray tracing here. What stands in for it:

- Each window's glass is drawn into a small texture and thrown into the hall
  by a spot light as a projector, so the coloured light on the floor is the
  window's own pattern, changed with every piece.
- Screen-space reflections, ambient occlusion and indirect lighting
  (SDFGI, which traces signed distance fields), and volumetric fog for the
  candle light.
- Glass panes are emissive with a hand-rolled texture, a lead came drawn in
  the shader, and per-pane corner jitter so that no two panes are quite
  square.
- All sound is synthesised at start-up; the project ships no audio files.

Quality Low keeps the glass, the candles and the bloom and turns off
everything that traces or scatters light; it is meant for handhelds.

## Development options

Passed after `--`:

| Option | Effect |
| --- | --- |
| `--demo` | start a bots-only match without menus |
| `--seed=N` | fix the round seed |
| `--speed=N` | run N game ticks per frame |
| `--skip=N` | simulate N ticks before the first frame |
| `--menu=title\|lobby\|help\|settings\|pause` | open a menu at start |
| `--shot=FILE --shot-frame=N` | save a screenshot at frame N and quit |
| `--shots=PREFIX --shot-frames=a,b,c` | save a screenshot at each listed frame |
| `--no-candles` | turn the candle lights off |
| `--tray=N` | put N rows of cullet in the first window's tray |
| `--foiled=seat:rows:from[,seat:rows:from]` | show a FOILED announcement on a window, with the round held still |

## Fonts

Cinzel and EB Garamond, both under the SIL Open Font License. Sources,
checksums and licence texts are in [assets/fonts/SOURCES.md](assets/fonts/SOURCES.md).

## Licence

The game's own code and art are released into the public domain under the
Unlicense: see [LICENSE](LICENSE). The fonts keep their own licences. If you
add third-party assets, list them here; the Unlicense covers only what was
written for this project.
