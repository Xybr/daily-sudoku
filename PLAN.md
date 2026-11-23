# Daily Sudoku (Godot 4.7) — Plan

## Goals
- A daily Sudoku game in 2D, Godot 4.7, GDScript only, no imported assets (Godot's default font, `StyleBoxFlat`s, `_draw`).
- Mouse and keyboard only for v1.
- Three daily puzzles: **Easy / Medium / Hard**. Each one comes from a seed built from the local date and the difficulty, so the same date always gives the same three puzzles.
- Each puzzle is timed, and each difficulty has its own **local** leaderboard (saved on this machine, with a player name).
- Clean, modern look in a light theme. Numbers must be easy to read. Window is 1280x720 with `canvas_items` stretch.

## Rules and behaviour (decided with the user)

### Board and selection
- 9x9 grid with thicker lines between the 3x3 boxes. Givens (starting digits) are drawn dark. Digits the player places are drawn in an accent blue. Wrong digits are drawn red.
- **Cell first**: clicking an empty or player-filled cell selects it. The selected cell's row, column and box get a faint tint, and the cell itself a stronger one.
- Clicking a **given** cell does not select it. It toggles the highlight for that cell's digit (same as clicking that digit on the pad).
- Clicking the selected cell again, pressing Esc, or clicking off the board **deselects**.
- Clicking a given while a cell is selected also clears the selection, so the next pad press can't fill a cell you aren't looking at.
- The keyboard cursor (arrows / WASD) may rest on givens. There, a digit toggles the highlight (the cursor stays put) and erase does nothing.
- Arrows resume from the last selected cell after a deselect (for example after typing a digit, which deselects). Only a game that has never had a selection starts at r5c5. Movement stops at the edges, with no wrapping.

### Number pad (the highlight toggle)
- On-screen pad with buttons 1-9 in a 3x3 layout. Each button shows how many of that digit are still missing (9 minus the correct ones on the board). The button is dimmed (still clickable) once all nine are placed.
- **No cell selected**: clicking digit *d* toggles the highlight for *d*. Every cell showing *d* (givens and correct entries) gets a strong highlight, and *d*'s pad button looks pressed. Clicking *d* again turns it off. Clicking a different digit moves the highlight to that digit (one highlight at a time).
- **Cell selected**: clicking digit *d* fills the cell with *d*, deselects the cell, and turns on *d*'s highlight. The next pad click is then a plain toggle.
- Keyboard works the same way: 1-9 (top row and numpad) fills the selected cell, or toggles the highlight when no cell is selected.
- The highlight also shows a wrong entry of *d*, drawn red on the highlight colour, so you can see the clash.
- Entering the digit a cell already holds is a no-op: no history and no penalty. The pad still deselects the cell and highlights the digit.
- Keys: arrows, WASD and Ctrl+Z repeat when held; digits, erase and Esc don't. Digits use the key's typed character, falling back to the physical top-row key on layouts such as AZERTY. WASD uses physical positions; Ctrl+Z uses the typed Z. Ctrl or Alt plus a digit is ignored.

### Entering, mistakes, erase, undo, hint
- A filled player cell can be overwritten by selecting it and entering another digit. Givens can never be changed.
- **Mistakes**: an entry that doesn't match the solution shows red at once and adds a **+30 s** penalty, once per wrong entry. It stays on the board until erased or overwritten. The mistake count is shown in the HUD.
- **Erase** (button, Delete or Backspace) clears the selected player cell.
- **Undo** (button, Ctrl+Z) reverts the last entry or erase, with no depth limit for the session. Undo never refunds a penalty, and undo can't reach past a hint.
- Penalties are charged once per (cell, wrong digit) pair. Putting the same wrong digit back into the same cell (after erase, overwrite or undo) doesn't add another penalty; a different wrong digit does.
- Erase keeps the selection, and undo leaves the selection as it is.
- A hint is an ordinary move in the undo history. It then raises the undo floor, so nothing before it can be undone, and no later move may touch a hinted cell.
- **Hint** (button, H): fills one cell with the correct digit for a **+60 s** penalty. It uses the selected cell if one is selected and it isn't already correct. Otherwise it picks the empty cell with the fewest candidates, choosing among ties with a deterministic per-puzzle RNG. A hinted cell is locked like a given but drawn in a distinct colour. The hint count is shown in the HUD.
- The puzzle is complete when every cell matches the solution. The timer stops, the board plays a short celebration, and the results screen appears.
- Once complete, the board is frozen: no selection, entries or undo. Clicking a cell or pressing a digit only toggles the highlight.

### Timer and pause
- The timer starts when the board first appears and counts real playing time only. **Score time = elapsed + 30 s × mistakes + 60 s × hints.** The HUD shows elapsed time, with penalties shown separately (e.g. `04:12  +1:00`).
- **Pause** (button, P or Space) stops the timer and **hides the board** behind a "Paused" overlay with a Resume button. The window losing focus pauses the game automatically.
- Times are shown as `mm:ss` (`h:mm:ss` from one hour).

### Daily flow, saving, leaderboard
- **Title screen**: today's date and three difficulty cards. Each card shows its state: *Not started*, *In progress — mm:ss*, or *Solved — mm:ss (rank #n)*. There is also a Leaderboard button.
- **Progress is saved** (`user://save.json`) after every move and on pause or quit: board state, elapsed time, mistakes, hints and undo history. Re-opening today's puzzle resumes it. A puzzle's date is fixed when it is started, so playing past midnight still finishes the earlier day's puzzle.
- A solved daily can't be replayed for a time. Its card opens a read-only view of the solved board.
- **Results screen**: final time with its breakdown (elapsed, mistakes × 30 s, hints × 60 s), a name field (remembers the last name used, max 12 chars), and Save. After saving, it shows the leaderboard for that day and difficulty with the new entry highlighted.
- **Leaderboard screen**: tabs for Easy / Medium / Hard, a date picker (previous/next day, defaults to today), and the top 10 for that date by score time (ties broken by fewer mistakes, then earlier finish). A second view, **All-time best**, shows the top 10 across all dates for the difficulty. Stored in `user://leaderboard.json`.

### Puzzle generation
- Seed = hash of `"YYYY-MM-DD:difficulty"` into a `RandomNumberGenerator`. Every random choice goes through that RNG (own Fisher-Yates; never the global RNG or `Array.shuffle()`), so a given date always produces the same puzzle.
- Steps: build a complete grid by randomized backtracking, then remove cells in RNG order, keeping each removal only if the puzzle still has **exactly one solution** (the solver stops counting at 2). Removal also stops at the clue floor for the difficulty.
- **Grading** uses a human-style logic solver with these techniques: naked single, hidden single, locked candidates (pointing/claiming), naked pair/triple, hidden pair/triple, X-wing.
  - **Easy**: solvable with singles only, 36–40 clues.
  - **Medium**: needs at least one of locked candidates or naked/hidden pairs (singles alone stall), and nothing harder than pairs. 29–34 clues.
  - **Hard**: 25–28 clues, and either needs triples or X-wing, or has at least **2 stall episodes**. A stall episode is a run of non-single steps between single placements, meaning a point where singles get stuck. This replaced an earlier "3 non-single steps" rule, which let one stuck point count as several. Must still be fully solvable with the technique set above, so the player never has to guess.
  - A shipped daily puzzle is never ungraded. A fallback puzzle shows and records its actual grade.
- If an attempt misses its grade, try again with the next RNG state, up to a bounded number of attempts. If none fit, take the closest attempt that has a unique solution. This stays deterministic.
- Generation runs on a `Thread` behind a "Preparing puzzle…" state. The generated puzzle is stored in the save file, so each one is generated once per date. Target: < 2 s per puzzle on desktop.

### Controls (keyboard + mouse)
| Action | Mouse | Keyboard |
|---|---|---|
| Select cell | click | arrows / WASD (selects r5c5 if none selected) |
| Deselect | click selected cell / off board | Esc |
| Fill / toggle highlight | pad button | 1-9, numpad 1-9 |
| Erase | Erase button | Delete / Backspace / 0 |
| Undo | Undo button | Ctrl+Z |
| Hint | Hint button | H |
| Pause / resume | Pause button | P / Space |
| Back to title | Back button | Esc when nothing is selected (saves; asks to confirm while timing) |

## Architecture
```
sudoku/
  project.godot             # 1280x720, canvas_items stretch, main scene res://scenes/main.tscn
  PLAN.md
  scenes/main.tscn          # Main: screen switcher (Title, Game, Results, Leaderboard)
  scenes/title.tscn, game.tscn, results.tscn, leaderboard.tscn
  scripts/
    sudoku_grid.gd          # static pure helpers: index<->row/col/box, peers, validity, candidates
    solver.gd               # backtracking solution counter (cap 2), bitmask-based
    logic_solver.gd         # human-technique solver -> grade report (techniques used, step counts)
    generator.gd            # seeded full-grid + dig-out + grading; pure given a seed
    daily.gd                # date string, seed derivation, difficulty params
    game_state.gd           # RefCounted model: puzzle, solution, entries, mistakes, hints, undo stack, highlight, selection, elapsed; signals; no nodes
    timer_clock.gd          # pausable elapsed-time accounting (testable with injected deltas)
    save_store.gd           # user:// JSON load/save for progress + settings (path injectable for tests)
    leaderboard.gd          # entries, sorting, top-N queries, persistence (path injectable)
    board_view.gd           # Control: draws grid, hit-testing, emits cell_clicked
    number_pad.gd           # Control: 9 buttons, toggle visuals, remaining counts
    game_screen.gd, title_screen.gd, results_screen.gd, leaderboard_screen.gd, main.gd
    theme.gd                # colours / sizes in one place
  tests/
    run_tests.gd            # same pattern as pong: runtime-loaded suites, watchdog, fail on any logged error
    test_util.gd, test_grid.gd, test_solver.gd, test_generator.gd, test_game_state.gd,
    test_clock.gd, test_save.gd, test_leaderboard.gd, test_board_input.gd, test_screens.gd
```
Rule: game logic (`game_state.gd` and everything below it) never touches nodes. Views only read state and send intents, so all the rules can be unit-tested headless.

## Stages (each passes through the gauntlet)
1. **Core logic**: project scaffold, test runner, grid helpers, solution counter, logic solver and grader, seeded generator, daily seed. Tests: known puzzles solve, uniqueness detected (a 2-solution grid reports 2), same seed gives an identical puzzle, different dates differ, each difficulty hits its clue range and grade over a sample of dates (e.g. 30 days × 3), generation time measured and reported.
2. **Playable board**: `GameState` (select, fill, overwrite, erase, undo, mistakes and penalties, highlight toggle rules, pad counts, completion), `BoardView` + `NumberPad` + game screen, all mouse and keyboard input from the table above. The game launches straight into today's Medium for now. Tests drive real input events.
3. **Timer, pause, hint, HUD**: `TimerClock`, pause overlay that hides the board, auto-pause on focus loss, hint rules, HUD layout (difficulty, time, penalties, mistakes, hints), completion celebration.
   - Notes from the Stage 2 review:
     - The pause gate belongs in `GameState`: a `paused` flag that every intent checks.
     - `GameState` holds `elapsed` as plain data, and the screen ticks a `TimerClock` into it.
     - The hint RNG is derived from the puzzle seed plus the hint count, so it stays deterministic across save and resume.
     - A hint pushes a `Move`, adds the cell to `hint_cells`, and sets `undo_floor = history.size()`.
     - Use `TimeFormat.format_time` for display.
     - Add Pause and Hint to the `Actions` row and the HUD lines to the `Hud` box in `game.tscn`.
4. **Daily flow and persistence**: title screen with three cards and states, generation thread with preparing state, save and resume, past-midnight rule, solved read-only view, results screen with name entry, leaderboard screen (per-day tabs, date stepping, all-time). Save files version-tagged, and corrupt or missing files handled safely.
5. **Polish**: dark theme toggle (saved), small animations (cell pop on fill, a wave on completion, a shake on a mistake), keyboard focus visuals, window resize check, export preset for Windows.

## Gauntlet method
Each stage runs this gauntlet before the next stage may start (same method as `../pong`):

1. **Builder** agent implements the stage against this plan.
2. **Three reviewers run in parallel**, each with one lens, each returning findings tagged `BLOCKER` / `MAJOR` / `MINOR`:
   - **Engine reviewer**: Godot 4.7 API correctness, GDScript 2.0 syntax and typing, scene and `project.godot` validity, anything that would fail to load or run, threading safety.
   - **Gameplay reviewer**: conformance to this plan and game feel. Sudoku correctness (uniqueness, grading honesty), highlight toggle rules, input edge cases, timer and penalty fairness, things that let the leaderboard time be gamed.
   - **Architecture reviewer**: readability, separation of logic from views, testability, and whether the next stage will slot in without rewrites.
3. **Fix**: the builder addresses every BLOCKER and MAJOR (MINORs at its discretion, and it says which it skipped).
4. **Gate**: one reviewer re-checks only the fixed findings. Pass = no open BLOCKER/MAJOR. Max two fix rounds; anything left goes to the user.
5. The gate also runs Godot headless (`D:\Games\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`, v4.7.2) from `C:\Users\mdyer\Dev\Godot`: `--headless --path sudoku --import`, `--headless --path sudoku --script res://tests/run_tests.gd`, and `--headless --path sudoku --quit-after 600`. Visual changes are also checked by rendering frames with `--write-movie` from a temporary harness (which must release every input it presses, and is deleted afterwards). All must exit 0 with no errors in the output.

## Status
- [x] Stage 2 — gate PASS after one fix round (364/364 tests). GameState is a node-free model with a cursor, an undo floor, hints stored as history moves, and to_dict/from_dict that replays the history to validate. BoardView, NumberPad and GameScreen bind and rebind safely, with a runtime Palette/UiTheme ready for Stage 5's dark mode. Fixes: the keyboard cursor continues from the last cell after a fill; highlight contrast is at least 4.16:1 for every digit colour; signals fire changed, then mistake_made, then completed, then move_made; digits fall back to the physical key. Note: the count on the active pad button is 4.16:1 (just under AA for small text).
- [x] Stage 1 — gate PASS after one fix round (156/156 tests; 157/157 with `--sample=30`). Over 200 days × 3 difficulties every puzzle was exact (no fallbacks), unique, logically solvable and sound. Generation: Easy ~5 ms, Medium avg 115 / max 531 ms, Hard avg 327 / max 1528 ms. Hard stalls: 2:153 3:33 4:6, plus 8 with one stall that need a triple or X-wing. Fixes: Hard graded by stall episodes rather than step count. Test runner watchdog now polls a deadline every frame, can run suites on threads and has a backup watchdog thread; a hang exits nonzero. `Puzzle` model in `puzzle.gd` with `date` and validated `to_dict`/`from_dict`. Generator has a `CancelToken`, `MAX_ATTEMPTS` 250, and never ships a puzzle the logic solver can't finish. `Daily.add_days` / `is_valid_date_string`. Renderer is `gl_compatibility`. Gate: `--sample=30` is the full sample; the default run is 10 days.
