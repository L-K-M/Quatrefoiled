# Quatrefoiled analysis

Use this backlog with the [rules](docs/RULES.md) and the [PR index](#pull-request-index). The gameplay baseline is `10b68e0` on Godot 4.7.2. The [integration notes](#integration-notes) cover overlapping proposals. Check what has landed before starting a related change.

## Where to start

| Goal | First change | How to check it |
| --- | --- | --- |
| Avoid input regressions | Give Settings rows stable IDs in `src/ui/screens.gd` and preserve focus on return. | Reorder two options. Change each with keyboard, mouse and gamepad, then reopen Settings. |
| Improve fairness | Reproduce same-tick top-outs in `tests/run_tests.gd` before changing `Round.step()`. | Rotate seat indices in the same fixture and compare ranks, points and cullet. |
| Make the hall readable on handhelds | Increase the minimum size of the seat and device labels. | At 1280×800 the second line is still hard to read in the combined preview. Check the smallest supported window and a physical Deck. |
| Reduce hitches | Measure four simultaneous clears, then coalesce duplicate view refreshes. | Compare p95, p99 and missed 16.67 ms frames at the same seed, resolution and refresh rate. |

## Design direction

Local players should identify their window, glance between the live piece and its target, and read the incoming attack while deciding where to drop. Keep the four arches, foil colors, warm stone, and projected light. Use dark lead and paper-colored text for interaction surfaces, and reserve the strong ruby, sapphire, emerald, and amber for seat and attack information. Retain Cinzel for names and headings and EB Garamond for short instructions. Give timers, controls, and scores heavier strokes and more size. Keep the hall theatrical at rest and let play cues monopolize movement during a match. Use aligned caption plates as the model for menu and HUD text, with a larger minimum size for gameplay numerals and sturdy focus markers.

## Competitive rules and input

- **Define same-tick top-outs and fair tide rows.** `Round._rise_tide()` draws a random hole per surviving seat. `Round.step()` ends the round on the penultimate elimination before later seats step. Decide how simultaneous top-outs rank and whether tide rows share a hole. Keep the two changes independently testable. Verify single top-outs and mirrored two-player fixtures across seat permutations. Also specify whether volleys and their recolours use the pre-tick or post-tick living seats, and whether shared placements score equal points. Verify transposed simultaneous lock-outs and volleys.
- **Preserve tactical swapping without stalling the clock (needs the designer’s call).**
  - `Player._swap()` respawns the other piece at the top (`player.gd:224`) and resets the gravity and lock timers, as often as you like.
  - Queued attacks only rise when a piece sets (`round.gd:139`, via `_after_lock`). Alternating swaps can therefore defer settled cullet indefinitely, until the tide arrives or the rivals have worn each other down.
  - Compare four rules in isolation.
    - Land ready cullet on a swap as well as on a set.
    - Allow one swap per set (classic hold).
    - Keep the fall and lock timers across a swap.
    - Prototype unlimited early-descent swaps, with less timer renewal near the ground.
  - Try retaining vertical progress and a per-placement lock budget, with a bounded fit search and no state change on a failed swap.
  - Test repeated swaps and a normal defensive swap in battle. Cover a late gravity tick, a grounded swap, rotation and a tall stack.
  - The documented rules change, so update the help after choosing the rule.
- **Buffer rotation and swap across shatters.** `Devices.poll()` samples held state at 60 Hz. Short taps can vanish between ticks and one held alias can mask another. #51 queues input events, but `Player.step()` still discards discrete actions during a shatter. Specify a short optional buffer for post-clear rotation and swap. Keep held movement in polling. Check rapid inputs across countdown, clear, pause, results and seat changes. Flush any pending presses where a menu button might otherwise reach play.
- **Decide how much of a piece shows at the top of the window.** There are two opposing findings, so pick one direction before implementing either.
  - **Keep active and ghost pieces out of the arch.** `Well.spawn()` can lift a piece into the hidden rows, and `WindowView._update_active()` can draw those cells into the previews.
    - The proposed ghost pane is clipped at the sill and springing band like the glass ([#11](https://github.com/L-K-M/Quatrefoiled/pull/11), [#29](https://github.com/L-K-M/Quatrefoiled/pull/29)). The active piece already was.
    - Add a deliberate top-out cue and keep a reliable four-cell silhouette despite the clip. Check both the logical cell list and the rendered pane.
    - Test each spawn shape near the ceiling, and a tide row during a blocked approach. The pane clip can hide part of an I, T or L while the ghost still shows.
    - For the near-top warning see [#22](https://github.com/L-K-M/Quatrefoiled/pull/22) (red danger glow).
  - **Reveal the hidden rows.**
    - T, S, Z, J and L spawn across rows 19–20, and row 20 is clipped by `clip_above = SPRING` (`window_view.gd:70`). A new piece therefore shows only its bottom row.
    - Glass pushed into the hidden rows 20–23 by cullet or the tide is invisible, so a player can top out without seeing why.
    - Fade the active piece and glass in rows 20–21 into the lower arch. Raise the previews to make room.
- **Plan bot moves from the actual pose.**
  - The search in `Bot._plan()` tests ideal drops from row 23. `poll()` tries clockwise turns then horizontal moves, which can get stuck retrying a blocked action.
  - First bound unsuccessful presses and fall back to a legal hard drop. Then evaluate executable plans using realistic spawn and kick rules.
  - Verify against seeded high-stack fixtures with fast gravity. Include a blocked lateral move, a rejected swap, a failed kick and a rising tide.
  - Track the four-bot tick budget for any reachable-state search. [#45](https://github.com/L-K-M/Quatrefoiled/pull/45) frees most of that budget (incremental scoring, one planner per tick).
  - Retain the regression tests from #45 for count-in, refused swaps and lock-outs above the visible well.
- **Reclaim a disconnected seat.** `Main._on_joy_changed()` hands control to a bot until the next lobby. Remember the seat and standings and offer rejoin at the next spawn or between rounds. Test real Bluetooth disconnect/reconnect, disconnect while paused, and identical controllers swapping device IDs. Give that window a temporary reconnect prompt and keep the other controller and keyboard seats attached. With [#53](https://github.com/L-K-M/Quatrefoiled/pull/53) a reconnected pad takes the lowest free number, usually its old one, under a new joypad id, so a name and number can suggest a seat. Ask the player to confirm when identical pads make identity ambiguous.
- **Put attack attribution in elimination events for replays.** Carry a culprit and attack tick in the rules state if replay or network code needs to reproduce who foiled a player. Define when distinct self-top-outs or the tide should clear attribution. Exercise the cutoff at several frame rates and through pause.
- **Clarify the match tiebreak.** `Match.standings()` chooses the latest round placement among tied cumulative scores. Show the rule beside tied scores, document it, and test an exact target tie after a come-from-behind round.
- **Preserve menu focus and control round advance.** Return to the invoking row after Settings or Help. Offer manual advance and show a countdown when auto-advance is on. Test rapid and held Space (hard drop) and gamepad A (turn) on menus opened during play. Preserve #37’s confirmations, #35’s final shatter, #52’s grace period and the occupied seats on return to the lobby.
- **Two and three glaziers.** `Round.setup(seed, count)` already accepts a count. Teach the lobby, hall, framing and results to use it. Test two, three and four players with bot fill, a disconnect, final scores and a rematch. Verify there are no phantom recipients for a volley. Allow a few hours for the first pass.

## Frame pacing and rendering

- **Measure the 60 fps target in representative play.**
  - A short 1440×810 four-bot Metal run gave a single 47 fps sample (21.27 ms/frame) under unmeasured concurrent load.
  - The Opus review measured whole-frame times, since Metal reports no GPU time to `viewport_get_measured_render_time_gpu`. The run used the M4 Max, a 1900×908 window and v-sync off.

    | Preset | Median frame time |
    | --- | --- |
    | Low | 1.6 ms |
    | Medium | 1.8 ms |
    | High | 4.4 ms (p99 8.8, max 21) |
    | Ultra | 5.0 ms |

    A later repeat on the same machine was pinned at 16.67 ms even on Low, so confirm that v-sync is really off before trusting a run.
  - Before [#45](https://github.com/L-K-M/Quatrefoiled/pull/45), median headless planning times on the M4 Max were 0.5, 1.0 and 1.3 ms for easy, normal and hard bots. A tick with four plans took up to 8.7 ms.
  - Add a fixed-seed benchmark for startup, the first shatter, heavy cullet, tide, and coincident bot plans.
    - Report p50, p95 and p99 and missed 16.67 ms budgets by preset on M4 and Deck, separating CPU and GPU.
    - Run cold startup and idle menus separately.
    - Record display refresh, renderer and render scale.
    - Repeat four simultaneous clears on AC and on battery, including shader warm-up and a crowded tray.
- **Start Low with its own render budget.**
  - `Stage._build_environment()` starts expensive effects enabled before settings apply. High combines SDFGI, SSIL, fog, SSR, SSAO, shadows and MSAA at render resolution. Initialize the chosen preset directly.
  - To scale 3D without shrinking the UI, [#50](https://github.com/L-K-M/Quatrefoiled/pull/50) uses MetalFX spatial on Metal and FSR elsewhere. Auto uses 60% of a 2× backing resolution.
    - A full-screen Retina frame may have about three times the pixels of the measured window. Measure on a base-chip Mac before estimating the benefit on its slower GPU.
    - 50% upscaled from a 1× 1080p screen looks soft and rings on the thin lead lines.
  - Check cold launch, preset switch, and Retina fullscreen.
  - Use the measured Deck result to choose a Linux default.
  - Measure SSR, SSAO and shadowed projectors independently on Medium. Confirm the characteristic floor light on Metal and Vulkan before dropping more effects.
  - If startup stalls, stage the expensive textures and synth audio where the engine allows, and verify time to a responsive menu. #42 already moves effect synthesis to a worker thread.
- **Coalesce board and projector updates.**
  - Clear, volley, cullet and spawn can refresh the same view repeatedly. Each `WindowView.refresh()` rewrites up to 200 pane instances, both thumbnails and a projector texture. Each refresh takes about 0.1–0.3 ms, with four at once on tide and shatter events.
  - Mark those independently dirty and submit at most once per render frame.
  - To avoid leaving the falling piece frozen at the top of the projection, [#12](https://github.com/L-K-M/Quatrefoiled/pull/12) rebuilds its 80×80 image every frame while a piece falls (cheap). If that ever costs too much, update selectively when its visible cells change.
  - Measure transform submissions and uploads, and compare shatter, spawn, tide, elimination and pause.
  - Verify that recolours and jolt survive refresh coalescing.
- **Trim full-frame work.**
  - FOILED switches `font_size` between 100, 150 and 200 (`window_view.gd:196`), which rasterises a new glyph set the first time each size is used. Scale the node instead, or import Cinzel as MSDF for the 3D labels.
  - `post.gdshader` reads the whole screen back every frame for a vignette and grain.
  - High combines MSAA 2× with FXAA. Test each alone and compare the thin lead lines.
  - The candles and the low sun cast shadows. Count the shadow-map passes per frame in a Metal capture before tuning them.
- **Cache landing geometry.** `WindowView._update_active()` recomputes collision distance and rewrites ghost matrices every rendered frame, even with the round paused. Cache by board revision and active pose while keeping fall interpolation independent. Confirm correct invalidation on swap, kick, cullet, tide and clearing. Avoid repeatedly writing hidden transforms for an inactive seat.
- **Reduce idle rendering.** Menus and paused rounds keep rendering and flickering. Budget a quiet ambient loop for title and lobby. Check held keys across focus changes, all-bot spectating, controller ownership and focus loss on the standings. Verify #40 restores the cap chosen in #50 and waits for an explicit resume.
- **Installable release quality.** Keep signed and notarized Mac builds reproducible using release credentials, with high-resolution app icon resource and versioned dmg. Keep Steam Deck and Windows export scripts sharing a build identifier. Exercise clean installs and one data-preserving upgrade per platform. Add headless rule/flow CI with pinned Godot and a fixed-seed sim smoke check.

## First match, accessibility, and macOS polish

- **Put each seat next to its arch.**
  - In the 1280×800 lobby the roster crosses two wells, join instructions arrive as a long sentence, and per-device hints stack at the bottom.
  - Put device, join or ready state, and a foil marker on each plaque. [#46](https://github.com/L-K-M/Quatrefoiled/pull/46) now puts the seat’s colour name on each plaque in that colour, with the device or bot under it.
  - #47 proposes device, join or ready state and foil markers in the lobby rows. Reserve space for individual controls by each arch and group the match controls.
  - Show an identifiable empty bot state, show the device’s join and leave controls, and retain one prominent Start action.
  - Check 960 px wide, four occupied seats, focus order, all actions, simultaneous join and long controller names.
- **Check Help at handheld size.** At 1280×800 on the baseline, Help lacks a visible heading and passages cross moving glass. Compare #14’s dark-glass panel, #47’s heading, spacing and heavier text and #49’s focus pull. Verify late-round contrast, handheld readability, semantic Control focus, keyboard-only navigation and VoiceOver. Include Low quality, where depth of field is off.
- **Give the mouse reliable adjustment targets.** `OptionList._gui_input()` treats almost the entire row, including its label, as a step based on value width. Give the arrows stable hit areas, hover states, and visible focus. Consider clamping volume at the ends so an extra click does not jump from 100% to mute. Check the same controls with mouse, keyboard and controller.
- **Show what is in play, what is in reserve, and who receives the attack.**
  - At 1440 px the two thumbnails have equal emphasis. Both are drawn at 60%, and the left one is the piece already falling. [#19](https://github.com/L-K-M/Quatrefoiled/pull/19) enlarges and brightens them and widens the gap.
  - Try a small lead bracket or size difference to mark live versus reserve (for example the waiting piece larger, the one in play smaller and dimmer), target identity by a pattern or short name, and a swap glyph matched to the input device.
  - For identifying humans and bots on the plaques see [#46](https://github.com/L-K-M/Quatrefoiled/pull/46).
  - Verify the active piece, ghost, preview and tray in strong-marks mode without relying on ruby/emerald hue differences, and test identical preview shapes without hue.
- **Keep a restored Mac window reachable.** #47 proposes remembered bounds, display and native menus. Clamp stale bounds to the current usable screen and keep the title bar accessible after an external display disappears. Keep standard chrome and Window actions. Use #21 or #23 for the initial fit when no saved position applies. Test Cmd-W, Cmd-Q, Command-comma, Retina fullscreen, the green button, unplugging a display and switching between active and inactive windows. Check that the in-game setting follows the actual mode (#20, #44).
- **Teach with a three-step workshop.**
  - Use preset wells to practice swap, targeting, and one defensive clear. Give each step a reset and a visible skip.
  - Check whether a new player can identify reserve, tray, target and tide without reading a full rules page.
  - The colour-routing rule is the heart of the game, and Help explains it in one paragraph. Animate a row finished with Sapphire glass and show its shards flying to the Sapphire window. Try one-line tips during the first match.
  - [#25](https://github.com/L-K-M/Quatrefoiled/pull/25) makes the rules reachable from pause and returns to pause. Add *How to play* to the lobby too, where new players actually are.
  - Add a controller reference and freeze gravity while introducing a move. Return to the lobby in one action.
- **Make input and motion settings practical.**
  - Add per-seat remapping (a Controls page) with conflict and rollover detection.
  - Let each layout set dead zone, initial repeat delay (DAS), repeat interval (ARR) and soft-drop speed.
  - Add a reduced-motion control that covers flashes, the FOILED pop, shard density and camera shake. Preserve static incoming-row cues.
  - Settings also lacks a reset to defaults and a text size.
  - Test both controller button conventions and a compact Mac keyboard. Include a compact keyboard preset without a number pad.
  - For layout-local key labels see [#33](https://github.com/L-K-M/Quatrefoiled/pull/33).
  - Distinguish eased stack rise from shake, and check candle and grain luminance over successive frames in reduced-effects and paused states.
- **Make the tray read as a threat.**
  - The current slivers are narrow, limited to 24, and distinguish attackers mostly by hue. It is the key defensive information in a versus game.
  - [#17](https://github.com/L-K-M/Quatrefoiled/pull/17) widens and brightens them, pulses the armed ones and adds a pending-row count. [#13](https://github.com/L-K-M/Quatrefoiled/pull/13) adds a “+N” label above the gauge when more than 24 rows wait.
  - Add a stable mark or shape per sender (see “Cullet could carry its sender’s colour” below), a fill that shows the 1.2 s grace running out, and a cue for what will land on the next set.
  - Test with all three rivals sending, the insertion cap, and a cancellation during the grace period.
- **Keep the board the largest readable element.**
  - At 1280×800 the gameplay capture has a substantial floor under the four wells, tiny brass labels and ghost lines under one screen pixel in places. Plaque text (Label3D at 56 px and 2.5 mm/px) is about 9 px tall there.
  - Preserve floor light as a material cue. Increase vertical use of the playfield and assign readability a minimum pixel size.
  - [#21](https://github.com/L-K-M/Quatrefoiled/pull/21) opens at 16:9, sets a minimum window size, and keeps the arches in frame at any aspect by holding the 16:9 vertical field above 16:9. #23 also frames from a stable play area. Check floor and arch clipping when resizing or restoring an ultrawide window.
  - Check 960×540, 1280×800, 16:9 and ultrawide at Retina and 1×.
- **Use the empty ledge for glanceable play information.** Keep the permanent seat marker from #46 and increase the score size. Add a short tray-ready cue near the seat itself. Move global tide announcements to the upper strip so they do not cover either inside well. Reserve the center for the pre-round countdown and results. Scope a simple render comparison before introducing new overlays.
- **Make seat marks work throughout the hall.**
  - Test the foil emblem, plaque, tray, callout and ghost with the marks enabled. Check grayscale and common colour-vision deficiency simulations against composited renders. Verify with players who rely on the setting.
  - The marks are faint unless *Strong marks* is on. Consider turning them on by default, or making the default stronger.
  - Ruby, Emerald and Amber are hard to tell apart with protanopia and deuteranopia. Test a tuned colour-blind palette alongside the marks.
- **FOILED covers the stack it is talking about (needs the designer’s call).** The banner and its dark band sit across rows 9–12 of the victim’s window for 0.8–2.8 s, which is usually where the stack is after cullet lands. Try showing it in the arch above the frame, or let it settle to 35% opacity after the pop.
- **Small polish.**
  - Cullet “lift” moves the panes but not the falling piece or its ghost (`window_view.gd:385`).
  - Film grain (0.03) shows as noise in the near-black hall. Compare a dark scene with grain reduced or off. Check that the hall retains texture and that a cullet lift keeps the ghost aligned with its landing.

## Smaller changes and acceptance checks

- **Persistent records and statistics.** `Match.history` records every round but nothing survives a quit. Write `user://records.cfg` after each match with rounds won per seat, best chain, most rows sent, fastest round and longest match, and add a title-screen Records screen. Play two matches and restart to verify persistence. A corrupt file falls back to empty. [#48](https://github.com/L-K-M/Quatrefoiled/pull/48) adds per-seat `rows`, `sent`, `broken` and `best_chain` totals to `Match`.
- **Per-seat bot difficulty and handicaps.**
  - `Settings.bot_level` is one global value. Store four levels, show a Bot level option on each empty seat row in `screens.gd::show_lobby`, and use them in `Main._start_round`.
  - A handicap could start a stronger player with a row of cullet. Check that the next round reapplies it without accumulating rows.
  - Verify that mixed Easy and Hard seats keep their level into the match.
- **An About screen.** Add the version and credits to the title menu, including the two font licences and the Unlicense. Check the bundle for `icon.svg`. Verify that Back returns to the title and the displayed version matches the release metadata.
- **Warn of an imminent top-out.** Build on #22’s warning at 15 stack rows or 8 queued rows. Pulse the arch quatrefoil more strongly on the last row and play a low bell for a human facing lethal ready cullet. Try lowering the nearest candle as the stack rises, guttering at danger and extinguishing it on elimination. Preserve a static cue with flashing reduced. Compare a seeded tall stack, a lethal tray and an empty well.
- **Extend attack feedback.** #55 covers volley size, chains and target outlines. Add four-row and Spotless callouts, with a gold glow and a choir chord for Spotless. When cullet lands, credit the attacker on their plaque with “+3 to Sapphire”. Check that two simultaneous attacks name the correct targets without covering either stack.
- **Identify a controller in the lobby.** Joining shows a device title but nothing ties it to a pad. [#53](https://github.com/L-K-M/Quatrefoiled/pull/53) adds the controller’s own name to the lobby hint (“Gamepad 1 (DualSense Wireless Controller)”). Flash the seat’s foil and pulse the pad on a button press before joining. Verify that a button on an unjoined pad highlights exactly that pad.
- **Names on the plaques.** Human seats show their device. Let a seat type a name of up to eight characters in the lobby. Keep the seat colour as the default name. With [#46](https://github.com/L-K-M/Quatrefoiled/pull/46) the first line is the colour name and the second, smaller line (`who_label`) names the device, so a typed name belongs on the second line. Verify that a name survives into the match and the results.
- **Show the next shapes.** Every glazier draws the same shapes in the same order, so the next few shapes are known even when their colours differ. Show three clear outlines in the arch. Verify that the outlines match the next draws for every seat.
- **Ghost of the last placement.** Draw a faint outline of where the previous piece landed for a moment, so a misdrop is obvious. Reuse `WindowView.ghost` with a second instance and the last locked cells. Verify that it appears after a lock and fades before the next.
- **The music follows the match.**
  - `Sfx` holds one four-chord pad.
  - Raise the level or add a fifth during the tide, and duck it briefly on a big shatter.
  - Add a synthesised bell that tolls for the tide, and an organ voice that joins as the round tightens.
  - Verify that the tide and a quad change the pad audibly.
- **A themed countdown.** The 3-2-1 is a bare number. Draw a quatrefoil ring that closes over the three seconds, or light each window’s foil in turn. [#38](https://github.com/L-K-M/Quatrefoiled/pull/38)’s resume count uses the same numerals and sound, so theme both. Verify that the countdown reads at a glance and ends on GO.
- **Linux default quality.** `Settings.default_quality()` returns Medium for every Linux, including desktops. Choose from the video adapter, or keep the Deck at Medium and desktops at High. Check the selected preset on desktop Linux and Deck against measured frame times.
- **A move on the locking tick is silent.** In `Main._sounds_of_play` a turn or move made on the tick a piece locks is swallowed, because the lock replaces the piece's pid before the watcher runs. Snapshot the human pieces' pose before `round.step` and attribute the move to the old piece. Verify that a turn on the locking tick still clicks. Low priority, cosmetic. ([#9](https://github.com/L-K-M/Quatrefoiled/pull/9) fixes the spawn-click half of this.)
- **Cullet could carry its sender’s colour.** Cullet panes are neutral dark grey. Blame shows only in the transient FOILED text. Add a parallel `cullet_from` array in `Well` (filled by `insert_cullet`, kept unique from `pids`) and mix a little of the sender’s colour into the pane in `glass.gdshader`. Also helps the tray bullet above. Verify that `run_tests` still sees unique pids per cullet pane.
- **Help needs a control table.** `screens.gd HELP` is prose. The four keyboard layouts and the gamepad map live only in the README and the lobby hint. Add a compact table (layout → keys) to the help body, using [#33](https://github.com/L-K-M/Quatrefoiled/pull/33)’s `Devices.key_label()` so the keys match the keyboard. Check at 960×540 that it fits without scrolling.
- **Restart round from pause.** The pause menu offers Restart match only. Add “Restart round” that starts a fresh round with the same seats and target. Check that earlier scores survive and the replayed round starts with empty wells and awards points only once. Give it the same second-press confirmation as [#37](https://github.com/L-K-M/Quatrefoiled/pull/37).
- **Frame-time overlay on F3.** A dev-only overlay (fps, ms, draw calls) behind F3. F11 is the full-screen key, in [#20](https://github.com/L-K-M/Quatrefoiled/pull/20) and [#44](https://github.com/L-K-M/Quatrefoiled/pull/44). Verify that it toggles and does not affect input.
- **Title menu column sits on the Sapphire window.** At 1920×1080 the centred menu list (660 px) overlaps the second window and the heading spans windows 2–3. It is readable over the dim, but a centre-column scrim or a slight left shift would tidy it. The menu is also a left-aligned column under a centred title. Check at 1280×800 and 1920×1080.
- **Results columns read as disconnected.** Rank name and points sit at opposite ends of the 660 px list. A mid-dot leader or a tighter value column would bind them. [#15](https://github.com/L-K-M/Quatrefoiled/pull/15) already tints rows with seat colours and adds stat rows. [#48](https://github.com/L-K-M/Quatrefoiled/pull/48) widens the results list to ±440 px and puts each glazier’s figures on a smaller detail line.
- **Give settings rows stable IDs.** `Screens._on_changed` matches rows by position, so any reorder silently rewires a setting. [#50](https://github.com/L-K-M/Quatrefoiled/pull/50) inserts two rows and renumbers the rest, which shows the risk. Give each settings row an ID and match on that. Reorder options and verify each still writes the right saved key.
- **`--foiled` does not hold a sped-up run (debug only).** `main.gd:130` freezes the round only when `--speed` is 1. Set `_speed = 0` whenever `--foiled` is given. Verify that `--foiled=... --speed=4` holds the FOILED frame.

## Prototypes

- **Restoration ledger.**
  - [#15](https://github.com/L-K-M/Quatrefoiled/pull/15) and [#48](https://github.com/L-K-M/Quatrefoiled/pull/48) propose per-seat figures (pieces placed, rows, cullet sent and broken, best chain) and seat colours on the results screen. Show them with the score gain on one line.
  - Save a small replay with seed, version, input edges and checkpoints. The round is a pure function of the seed and the per-tick pads, so the seven `Pad` bits per player per tick take about 25 KB for four players over two minutes at 60 Hz. Include any changes in seat ownership and settings that affect simulation.
  - Show the seed on the results, and offer “Watch the last round again”.
  - Check ranks, tray state and a board hash at each checkpoint before reconstructing the closing seconds. Use the recording to scrub to key rallies or to offer a rematch on the same bag.
  - Stable event ordering and buffered inputs ([#51](https://github.com/L-K-M/Quatrefoiled/pull/51)) are prerequisites for share codes.
  - Keep immediate rematch accessible.
- **Daily pattern.**
  - Give solo play a versioned seed with two explicit objectives, such as a spotless clear and a deflection before the tide. Sketch a stained-glass tracing of the finished challenge.
  - Keep it local until two machines reproduce the same outcome.
  - Try local personal bests in endless play, a solo *Vigil* (survive the tide) and a timed *Sprint*. Reuse the bag, tide and glass, with distinct, documented scoring.
- **Winning light impression.**
  - Briefly project the winning stack onto the floor and trace its foil into the image. Keep return immediate and provide a still under reduced motion.
  - Generate the effect from the final board with the existing panes and projector. Capture the panes before elimination discards the layout.
  - Offer an export of each player’s final window as a PNG (lead came and all), or an optional four-window composition with the name and seed.
  - For a longer victory sequence, have the candles flare as the champion’s quatrefoil glows white-hot, slow glass rain falls in their colour, and the organ resolves to a cadence.
- **The deciding shatter in slow motion.** When the second-to-last window goes, time slows to a third for a second while the camera eases toward the winner. Respect reduced motion.
- **The tide as light.** A cold blue line of light creeps up the walls as the tide rises, and the hall darkens a little with each tide row.
- **Shared-stream multiplayer first.** Validate a shared-stream setup and document controller assignment before adding netcode. Scope a native network mode around authoritative ticks, synchronization, reconnect, rematch and a measured latency target. Try LAN private matches first if native play earns interest, and preserve local multiplayer as the default.
- **Bell and lead.**
  - Try a quiet distinct bell per seat and a soft lead click on a successful swap.
  - Cue an armed tray with one directional cue, then let the stage fall quiet enough for inputs to remain audible.
  - Try a rising shimmer before cullet lands and a bell just before each tide row rises.
  - Test two simultaneous attacks and no-audio access. Use existing synth voices before adding assets.
- **Crack residue after a shatter.** Instead of a window going fully dark on elimination, freeze a faint cracked-glass overlay of its final pattern for the rest of the round. Reuse the cullet crack pattern in `glass.gdshader` on a static quad. Verify that a shattered window still shows its last layout, dimmed.
- **FOILED tints the lead.** For a second after a FOILED, let the window’s lead came glow in the attacker’s colour (a `came_tint` uniform in `glass.gdshader`). Verify that the rim matches the named attacker.
- **Shader-compile spinner.** First launch on Metal can hitch while shaders compile. Show a small spinning quatrefoil while the first frames cook. Relates to the pacing benchmark above. Measure time to first feedback on a cold launch and verify the indicator continues to move.

## Checks and evidence

Run from the project root with Godot 4.7.2. Check the console for script and signal errors even when the checks pass.

```sh
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/run_flow.gd
godot --headless --path . -s tests/sim.gd -- 3
```

- The baseline passed 270 rule checks and 15 flow checks. Metal captures on an M4 Max covered the lobby and Help at 1280×800, Settings at 960×720 and 960×540, a seeded four-bot game at 1440×810 and controlled attacks at 1280×800. A Mac window simulated Deck dimensions. Physical controller behavior, accessibility APIs and representative frame-time percentiles still need measurement.
- DeepSeek V4.1 Flash reviewed rules, view, UI, sound and tests, ran both suites and captured play and menus at 1280×720. Mistral Vibe reviewed all source, ran both suites and a balance simulation, checked SRS wall kicks and later recorded another set of proposed fixes.
- The Opus pass covered every script and shader (about 5,400 lines), the rules, all menus, a bot match and 1440×900 framing. It ran both suites and `tests/sim.gd -- 30`, measured planning and frame times and checked findings from GLM, Step 5 and Mistral Large 4.
- A separate preview combining the 24 Opus changes passed 303 rule checks and 145 flow checks, plus three rounds of each of four bot lineups. A 1280×800 Metal run went from lobby to play, Settings, pause and back to play. These counts include combined test fixtures. They do not describe any one PR.

### Regression notes

- The lobby retains seats after a match. Keep this behavior when adding rematches.
- Ordinary cullet lands inside `Player._after_lock()` before `spawn_active()` resets `lowest_py`. The tide lifts a live piece and its low-water mark together. If changing when cullet lands, test lock resets after both events before adding an offset to `lowest_py`.
- Preserve #27’s `test_kick_tables_srs`. The original J/L/S/T/Z and I tables used y-down positions in a y-up well, so a grounded T kicked down. The proposed correction negates the vertical SRS offsets.

## Integration notes

The preview used the changes listed under **Opus** below. Other overlaps come from the earlier review notes. Check the current diffs before merging.

- **Camera.** In #21 and #49 keep the resize connection and first `_frame_camera()` call in `Stage._build_camera()`, immediately after `make_current()`. Putting them in `set_menu_focus()` reconnects the signal on every frame. #23 also covers framing and #26’s outer walls.
- **Standings.** For #35, #48 and #52, pass both `honours` and `fresh` to `show_results()`. Wait for the 2 s final shatter before timing the 0.6 s grace. Gate clicks and key presses together. On return from pause use `fresh = false`. Keep one click handler across #5 and #48, and reconcile #15’s colours and stats.
- **Input.** Keep one lobby-only Enter guard from #36 and #41. In #38’s `_hold_for_resume()` call #51’s `Devices.flush()` once per device in place of polling. Drain the resume count before testing #41’s fast-forward. Preserve #33’s active keyboard labels and #53’s controller names in a single hint per device.
- **Settings.** Keep one native Settings item (#47, #56). If adopting #20, sync #44 to the new window mode and keep just one frame cap across #20 and #50. Merge the Settings row changes by meaning. Retain both #40’s idle pointer update and #41’s fast-forward hint after `_frame += 1`. Keep one copy of each input callback.
- **Rules.** Compare #1, #30 and #32 on chained and spotless singles. Test #2, #8, #30 and #45 together on high stacks and refused swaps. Compare #3, #6, #35 and #39 for the final FOILED attribution.
- **Presentation.** Reconcile ghost clipping in #11, #29 and #34, preserving the FOILED draw order. Check #12 with #34’s projector changes. Compare #10, #14, #47 and #49 behind the menus. Preserve #25’s rules and rematch paths with #37’s confirmation prompts. Combine #16 and #18 without doubling a vibration.
- **Sound.** Seat −1 means centre. Choose one implementation across #7, #31 and #42. The baseline routed global effects through Ruby by clamping −1 to 0. Check spawn and focus ticks with #9 and #28.

## Pull request index

These are proposals recorded on 11 December 2026. Use the backlog above for remaining work.

### Earlier reviews

| PR | Scope |
| --- | --- |
| [#1](https://github.com/L-K-M/Quatrefoiled/pull/1) | Single-clear bonuses |
| [#2](https://github.com/L-K-M/Quatrefoiled/pull/2) | Bot scoring |
| [#3](https://github.com/L-K-M/Quatrefoiled/pull/3) | Final top-out attribution |
| [#4](https://github.com/L-K-M/Quatrefoiled/pull/4) | Menu navigation |
| [#5](https://github.com/L-K-M/Quatrefoiled/pull/5) | Mouse-accessible results |
| [#6](https://github.com/L-K-M/Quatrefoiled/pull/6) | Recent cullet attribution |
| [#7](https://github.com/L-K-M/Quatrefoiled/pull/7) | A fifth hall-centre voice for GO, countdown and tide |
| [#8](https://github.com/L-K-M/Quatrefoiled/pull/8) | Reuse bot plan context. Fixed-seed output matched over 16 rounds. One local simulation fell from 9.7 s to 8.9 s. Measure frame pacing separately. |
| [#9](https://github.com/L-K-M/Quatrefoiled/pull/9) | Remove false movement clicks on spawn and synthesise menu sounds |
| [#10](https://github.com/L-K-M/Quatrefoiled/pull/10) | Matte lead inset for Settings |
| [#11](https://github.com/L-K-M/Quatrefoiled/pull/11) | Clip the landing ghost to the window |
| [#12](https://github.com/L-K-M/Quatrefoiled/pull/12) | Track falling pieces in the projected light |
| [#13](https://github.com/L-K-M/Quatrefoiled/pull/13) | Label overflow beyond 24 tray slivers |
| [#14](https://github.com/L-K-M/Quatrefoiled/pull/14) | Leaded dark-glass panels behind menus |
| [#15](https://github.com/L-K-M/Quatrefoiled/pull/15) | Per-seat round statistics and colours on results |
| [#16](https://github.com/L-K-M/Quatrefoiled/pull/16) | Controller rumble on cullet landing and shatter |
| [#17](https://github.com/L-K-M/Quatrefoiled/pull/17) | Wider, brighter tray slivers with a row count and armed pulse |
| [#18](https://github.com/L-K-M/Quatrefoiled/pull/18) | Controller rumble |
| [#19](https://github.com/L-K-M/Quatrefoiled/pull/19) | Larger and brighter preview with wider spacing |
| [#20](https://github.com/L-K-M/Quatrefoiled/pull/20) | Migrate the fullscreen flag to Windowed, Borderless and Fullscreen modes and add Vsync and a cap |
| [#22](https://github.com/L-K-M/Quatrefoiled/pull/22) | Pulse glass red near top-out |
| [#23](https://github.com/L-K-M/Quatrefoiled/pull/23) | Sizes the macOS window to the screen's free area at launch, frames ultrawide viewports from a stable play area instead of clipping the floor, and closes the outer arch walls. |
| [#24](https://github.com/L-K-M/Quatrefoiled/pull/24) | Pulse the round winner’s quatrefoil |
| [#25](https://github.com/L-K-M/Quatrefoiled/pull/25) | Offer a rematch at match end and the rules from pause |
| [#27](https://github.com/L-K-M/Quatrefoiled/pull/27) | Correct vertically mirrored SRS wall kicks |
| [#28](https://github.com/L-K-M/Quatrefoiled/pull/28) | Play `ui_move` on focus changes |
| [#30](https://github.com/L-K-M/Quatrefoiled/pull/30) | Fixes volley cancellation, lock-delay bookkeeping, cullet overflow and three bot mistakes. |
| [#31](https://github.com/L-K-M/Quatrefoiled/pull/31) | Keeps centre sounds on the hall-centre voice, adds spawn ticks and menu sounds, and builds synth voices off the main thread. |
| [#34](https://github.com/L-K-M/Quatrefoiled/pull/34) | Retunes the stained glass, table seams, ghost clipping and floor projectors for look and shader cost. |
| [#39](https://github.com/L-K-M/Quatrefoiled/pull/39) | Fixes FOILED attribution, adds a visual pause state, brass plaques, live quatrefoils and a KO beat. |
| [#47](https://github.com/L-K-M/Quatrefoiled/pull/47) | Polishes the cathedral UI panels, lobby seat rows, solo keyboard controls and macOS integration (Cmd-comma, native menus, remembered bounds). |
| [#55](https://github.com/L-K-M/Quatrefoiled/pull/55) | Floats “+N” / “CHAIN xN” callouts above the sending window, frames each target window in the sent colour, flares the candles on big volleys and eliminations, and leans the camera toward a foiled human. |

For #55, check a double for +2, a chain of two or more for its multiplier and each target for the sent colour. On large volleys, cullet landings, tide and eliminations, check all five candles for flame scale and light energy with reduced flashing on and off. Verify the short camera lean on a human’s cullet landing returns to centre and respects Screen shake.

### Opus

- [#21](https://github.com/L-K-M/Quatrefoiled/pull/21) opens the window at 16:9. On the test Mac, macOS squeezed the requested 1920×1080 window to 1900×908 (2.09:1). It now fits the largest 16:9 into 96% of the free area, uses a 960×540 minimum where possible and preserves custom sizes it can distinguish from a system clamp. Godot consumes `--resolution`, so an explicit size identical to the clamped default is ambiguous. If the window is still changing after one second, the game leaves it alone. Above 16:9 the camera keeps the vertical field of a 16:9 window, so the arch tips, quatrefoils and next pieces stay in frame and the HUD no longer covers them.
- [#26](https://github.com/L-K-M/Quatrefoiled/pull/26) closes the wall above the two outer bays (the black rectangles in the top corners).
- [#29](https://github.com/L-K-M/Quatrefoiled/pull/29) draws the scrim and the FOILED labels above the ghost, and clips the ghost at the springing line like the glass.
- [#32](https://github.com/L-K-M/Quatrefoiled/pull/32) lets a chained or spotless single’s own point break waiting cullet while still sending what the chain adds (`sent -= maxi(0, SINGLE_STAYS_HOME - cancelled)`), and re-cuts a shattered window’s glass only in living rivals’ colours, never clear.
- [#33](https://github.com/L-K-M/Quatrefoiled/pull/33) builds every key hint from the active keyboard layout (`DisplayServer.keyboard_get_label_from_physical`), so Keyboard B’s drop reads “-” on a Swiss keyboard.
- [#35](https://github.com/L-K-M/Quatrefoiled/pull/35) keeps the end of a round in view for 2 s before the standings cover it. Previously `_on_round_over()` cleared every FOILED and placing label at once, so the deciding window never showed who foiled it.
- [#36](https://github.com/L-K-M/Quatrefoiled/pull/36) stops Enter and keypad Enter from throwing a match away mid-play. The lobby’s start-key guard (`not _list.accept_enabled`) was never reset when the menus closed, so every match started from the lobby could be restarted by Enter. The key now works only while the lobby is open. #41 carries the identical one-line guard.
- [#37](https://github.com/L-K-M/Quatrefoiled/pull/37) makes Restart and Leave in the pause menu ask for a second press (`OptionList.add_confirm_action`, armed for 3 s), and corrects the Settings hint to “Left and right change a setting   Esc or B goes back”.
- [#38](https://github.com/L-K-M/Quatrefoiled/pull/38) resumes from pause after a 1.5 s count, and without pressing the button that closed the menu. Space used to hard-drop Keyboard A’s piece and gamepad A or B turned it.
- [#40](https://github.com/L-K-M/Quatrefoiled/pull/40) pauses a match on `NOTIFICATION_APPLICATION_FOCUS_OUT` (in play or between rounds), drops `Engine.max_fps` to 20 in the background and restores the previous cap with the focus, and hides the pointer after 1.5 s at rest during play.
- [#41](https://github.com/L-K-M/Quatrefoiled/pull/41) lets spectators hold Enter, keypad Enter or gamepad A for sixfold speed once no humans remain. It quiets minor effects during fast-forward.
- [#42](https://github.com/L-K-M/Quatrefoiled/pull/42) fixes four sound problems. Global sounds play on a non-positional pool instead of Ruby’s speakers. New sounds take a free voice at their window or reuse the oldest one. Move and turn clicks have their own voice so they no longer cut off shatters. Every effect is synthesised in float, peaks at 0.9 and fades over its last 8 ms. The 21 effects (about 250 ms of GDScript) are built on a `WorkerThreadPool` task instead of before the first frame.
- [#43](https://github.com/L-K-M/Quatrefoiled/pull/43) makes gamepad B in the lobby leave that pad’s own seat instead of emptying the lobby and returning to the title.
- [#44](https://github.com/L-K-M/Quatrefoiled/pull/44) adds F11, ⌘↩ and ⌃⌘F for full screen. It keeps the setting in step with the real window, debounced by 0.5 s because macOS reports the mode late.
- [#45](https://github.com/L-K-M/Quatrefoiled/pull/45) makes bot planning cheaper and spreads it out. Column heights and holes are surveyed once per plan and options are scored incrementally, and at most one bot plans per tick. Worst tick on the M4 Max went from 4.0–7.6 ms to 0.6–1.3 ms. Bots wait for the count-in to finish, discard stale plans after a refused swap and remember the refusal for the piece. They reject placements entirely above the visible well, which would lock them out before rows clear. `tests/bench_bot.gd` reproduces the timings.
- [#46](https://github.com/L-K-M/Quatrefoiled/pull/46) names each window’s colour on its plaque, in that colour, with the player or bot (“KEYBOARD A”, “BOT  NORMAL”) on a smaller second line.
- [#48](https://github.com/L-K-M/Quatrefoiled/pull/48) shows rows, cullet sent and cullet broken per glazier on the results, three match honours on the floor (most cullet sent, best defence, longest chain), and lets a mouse click continue.
- [#49](https://github.com/L-K-M/Quatrefoiled/pull/49) pulls the camera’s focus off the hall while a menu is open (far depth of field eased in over 0.35 s, off on Low).
- [#50](https://github.com/L-K-M/Quatrefoiled/pull/50) adds Render scale and Frame rate settings. Render scale is Auto, 100%, 75% or 50%, using MetalFX spatial on Metal and FSR elsewhere. Auto uses full resolution below 1.5× and otherwise takes the larger of 60% and the reciprocal of the display scale (two thirds at 150%) and is re-evaluated when the window changes screens. Frame rate is match display, 60 or 30. An open Settings screen updates the Auto label when the window moves to a screen with another scale.
- [#51](https://github.com/L-K-M/Quatrefoiled/pull/51) queues up to three taps per button, including aliases, with a separate tick for each. Triggers press above 0.6 and release below 0.4 in both event handling and polling. `Devices.flush()` clears pending presses on lobby entry, resume and round start. Polls still consume taps in menus.
- [#52](https://github.com/L-K-M/Quatrefoiled/pull/52) makes the results screens ignore confirms for 0.6 s after they open (wall clock). Space is Keyboard A’s hard drop and gamepad A turns, so a player still pressing them as a round ends used to skip the standings, and a double press at the target skipped the champion.
- [#53](https://github.com/L-K-M/Quatrefoiled/pull/53) numbers gamepads among those present (“Gamepad 1” after any number of reconnects, where joypad ids had made it “Gamepad 24”), ignores a repeated connect event for the same pad, and adds the controller’s own name to the lobby hint.
- [#54](https://github.com/L-K-M/Quatrefoiled/pull/54) uses smooth camera noise at about 8 Hz with the original amplitude. A vertical spring (stiffness 900, damping 30) limits repeated jolts to one strongest dip, about 0.02338 m. Both animation and prediction use fixed 1/240 s steps with interpolation for display. Screen shake scales the current offset immediately. After an hour, the first quiet frame resets the camera noise clock to preserve precision over long sessions.
- [#56](https://github.com/L-K-M/Quatrefoiled/pull/56) adds **Settings…** (⌘,) to the Mac application menu. The click and key callbacks open Settings from the title or pause a match first. Back returns to pause during play. Help, the lobby and an already open Settings screen stay put.
