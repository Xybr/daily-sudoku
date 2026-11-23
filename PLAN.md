# Daily Sudoku (Godot 4.7) — Plan

## Goals
- A daily Sudoku game in 2D, Godot 4.7, GDScript only, no imported assets (Godot's default font, `StyleBoxFlat`s, `_draw`).
- Mouse and keyboard only for v1.
- Three daily puzzles: **Easy / Medium / Hard**. Each one comes from a seed built from the local date and the difficulty, so the same date always gives the same three puzzles.
- Each puzzle is timed, and each difficulty has its own **local** leaderboard (saved on this machine, with a player name).
- Clean, modern look in a light theme, with a dark theme toggle (Stage 5). Numbers must be easy to read. Window is 1280x720 with `canvas_items` stretch and the `expand` aspect (Stage 5).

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
- **Hint** (button, H): fills one cell with the correct digit for a **+60 s** penalty. It uses the selected cell if one is selected, it isn't locked, and it isn't already correct. Otherwise it picks the empty-or-wrong cell with the fewest candidates, choosing among ties with a deterministic per-puzzle RNG. A hinted cell is locked like a given but drawn in a distinct colour. The hint count is shown in the HUD.
  - Candidates for the hint are counted from the givens and correct digits only. Wrong entries count as empty, so they can never make a cell look impossible, and the solution digit is always a candidate.
  - Tie-break RNG seed = FNV-1a of `"<puzzle seed>:hint:<hints so far>"`, so a resumed game gives the same hint.
  - A hint on a wrong cell replaces the wrong digit. The mistake and its +30 s stay.
  - After a hint nothing is selected, the hinted digit is highlighted (like a pad fill), and the keyboard cursor sits on the hinted cell.
  - No hints while paused or once complete. A hint that fills the last cell completes the puzzle.
- The puzzle is complete when every cell matches the solution. The timer stops, the board plays a short celebration, and the results screen appears.
  - Celebration: a tint wave sweeps the board diagonally from the top-left (0.8 s). Then a "Solved!" panel over the board shows Time, Mistakes n × 30 s, Hints n × 60 s and Total, with a Continue button (`SolvedPanel.continue_requested`, re-emitted by `GameScreen`). The panel is the "Solved!" moment; its Continue opens the results screen. Re-opening an already solved game shows the panel without the wave.
- Once complete, the board is frozen: no selection, entries, undo, hints or pause. Clicking a cell or pressing a digit only toggles the highlight. Completing clears the selection and the highlight.

### Timer and pause
- The timer starts when the board first appears and counts real playing time only. **Score time = elapsed + 30 s × mistakes + 60 s × hints.** The HUD shows elapsed time, with penalties shown separately (e.g. `04:12  +1:00`).
- **Pause** (button, P or Space) stops the timer and **hides the board** behind a "Paused" overlay with a Resume button. The window losing focus pauses the game automatically.
- Times are shown as `mm:ss` (`h:mm:ss` from one hour).
- Decisions (Stage 3):
  - `GameState.elapsed` holds the time. `GameScreen` measures **wall time** with a `TimerClock` (`Time.get_ticks_usec`, injectable for tests). It samples the clock every frame, and also on `GameState.timing_will_change`, which fires just before `paused` or completion flips. Each interval is charged to the run state at its **start**. So a stall with the board visible is charged in full, even when a focus-out pause, P or the completing move is handled before the next frame. Time counts only in PLAY, while the screen is visible and the game is neither paused nor complete. The first interval after `bind()` is skipped, because the board isn't on screen yet. `add_elapsed()` also refuses time while paused or complete, and refuses negative or non-finite values.
  - **Gap cap: 60 s.** No interval between samples is charged more than a minute, so an OS sleep that never sent a focus-out doesn't charge hours. A frozen board can therefore cost at most a minute, but it is never free.
  - Score time = whole elapsed seconds + 30 s × mistakes + 60 s × hints (`GameState.score_seconds()`).
  - Saved as `elapsed_ms` (whole milliseconds, an int that survives JSON exactly). The save format moved to version 2. Version 1 saves are rejected, not migrated, because no save was ever written before Stage 4.
  - Pause is a `GameState.paused` flag. Every intent is a no-op while it is set. Pause isn't saved, and a complete game can't be paused.
  - While paused, the board draws no tints or digits, and an opaque overlay ("Paused", Resume button, "or press P / Space") covers it and swallows clicks. The pad blanks its counts and shows no pressed or dimmed digit. Hint / Erase / Undo are disabled. The HUD Pause button reads "Resume".
  - Keys while paused: P and Space resume. Every other key, Esc included, does nothing. Esc never resumes (no surprise reveal) and never leaves; the Back button still works while paused. T (theme) also works while paused.
  - Auto-pause: `NOTIFICATION_APPLICATION_FOCUS_OUT` pauses. That notification is propagated to every node and is also sent on minimise. `WM_WINDOW_FOCUS_OUT` only reaches Window nodes. As a backup, a per-frame check pauses when a window that had focus has lost it or is minimised. A window that never had focus (headless, or a launch that didn't get focus) isn't auto-paused, and its time counts. Regaining focus doesn't resume.
  - HUD layout (right column): difficulty · date; a big time with the penalty beside it in red (`+1:30`, blank when 0) and the Pause button; "Mistakes: n" and "Hints: n". Below the pad: Hint, Erase, Undo (one pad column each).
  - **Save hook**: `GameScreen.save_requested` is the one place Stage 4 saves. It fires in PLAY only:
    - after every move (`move_made`; the completing move's `move_made` comes after `completed`, so this also covers completion);
    - on pause, and before `back_requested`;
    - on `NOTIFICATION_WM_CLOSE_REQUEST`;
    - every 2 s of play (whenever `floori(elapsed / 2)` grows; 10 s before the Stage 4 review).
    It never fires on `changed`. Each emission first charges the time so far.
  - **Review mode**: `bind(game, GameScreen.Mode.REVIEW)` is the read-only view of a solved daily.
    - The HUD shows "Solved · mm:ss" (the score time) in place of the time row, and hides the action row. There is no Solved panel or celebration.
    - No clock, no pause, no saves. The only intents are highlight toggles (cell click, pad, digit keys). Esc emits `back_requested`. `continue_requested` never fires, so a review can't add a second leaderboard entry.
  - **Start paused**: `bind(game, mode, start_paused)` pauses before anything is drawn or connected, so the board never flashes and no save is requested.
    - A game resumed by clicking its title card starts **unpaused**. The app always opens on the title screen, so nothing resumes automatically at launch.
  - Completing clears the highlight, so no pad key looks pressed on the Solved screen.
  - A hidden game screen ignores keys and focus loss. `bind()` called before `_ready` is applied in `_ready`. With no game bound, the pad is disabled.
  - Stage 4: the Back confirmation must pause the game first, so the board is hidden and the clock stops behind the dialog. Keep subwindows embedded (the default), so a confirm dialog doesn't take the application's focus.

### Daily flow, saving, leaderboard
- **Dates** follow the OS locale. US-style regions (`en_US`, `es_US`, US territories, the Philippines) show month first: "Monday, November 23, 2026", "Nov 23, 2026" in the game HUD, "Sun, Nov 22" in lists. Every other locale shows day first: "Monday 23 November 2026", "23 Nov 2026", "Sun 22 Nov". Puzzle seeds and saved files always use ISO `YYYY-MM-DD`. The test runner pins day first.
- **Title screen**: today's date and three difficulty cards. Each card shows its state: *Not started*, *In progress — mm:ss*, or *Solved — mm:ss (rank #n)*. There is also a Leaderboard button.
- **Progress is saved** (`user://save.json`) after every move and on pause or quit: board state, elapsed time, mistakes, hints and undo history. Re-opening today's puzzle resumes it. A puzzle's date is fixed when it is started, so playing past midnight still finishes the earlier day's puzzle.
- A solved daily can't be replayed for a time. Its card opens a read-only view of the solved board.
- **Results screen**: final time with its breakdown (elapsed, mistakes × 30 s, hints × 60 s), a name field (remembers the last name used, max 12 chars), and Save. After saving, it shows the leaderboard for that day and difficulty with the new entry highlighted.
- **Leaderboard screen**: tabs for Easy / Medium / Hard, a date picker (previous/next day, defaults to today), and the top 10 for that date by score time (ties broken by fewer mistakes, then earlier finish). A second view, **All-time best**, shows the top 10 across all dates for the difficulty. Stored in `user://leaderboard.json`.
- Decisions (Stage 4):
  - **One player per machine** (decided with the user): no profiles. The save holds one game per daily, and the leaderboard at most **one entry per daily** (date + slot). `Leaderboard.add()` refuses a second entry whatever its finish time. A daily already on the board is never generated or played again, even if its save record is gone (lost, reset, or pruned after the OS clock moved forward). Its card shows *Solved* with its rank, and clicking it opens that day's leaderboard. The per-day board therefore shows a single row; the all-time view is the real ranking.
  - `Main` is the screen switcher. One `GameScreen` is reused through `bind()`; it is unbound (`bind(null)`) whenever it is left. `bind()` now charges the outgoing clock (`_close_interval()`) first.
  - **Files**: `JsonFile` writes `<path>.tmp`, then renames it over the real file. A finished temp file found without the real file (a crash between the remove and the rename on Windows) is recovered and promoted, by both `read()` and `write()`. An **older** `version` is upgraded step by step through the store's `MIGRATIONS` table (`{from: Callable}`; empty for now), and the original is kept as `<path>.v<n>.bak`. A file that is not JSON or not an object, has a newer or invalid version, or can't be migrated is copied to `<path>.bad` (renamed there if the copy fails), and the app starts fresh. Bad records or entries are dropped, and the whole file is first copied to `.bad` (so, for example, a record in an old GameState format is never lost for good). Unknown keys are ignored. Numbers read from JSON must be whole and in range (times and counts at most 1e9; finish times at most 2^53), so a huge value can't wrap around and rank first. Typed checks only: no `==` between mixed JSON types. Nothing logs an error.
  - **Locked files** (fix round, Stage 5): every open, copy and rename is retried (5 attempts, 40 ms apart), because on Windows antivirus or cloud sync can hold a just-written file. A file that exists but still can't be opened is **UNREADABLE**: it is not backed up or touched, and its store (`SaveStore`, `Leaderboard`, `Settings`) becomes `read_only`, so `save_file()` refuses for the rest of the session and the only copy is never replaced by an empty one. The title then shows "Couldn't read your saved files — progress won't be saved this session." The game is still playable. Copies read and write the bytes instead of using `DirAccess.copy_absolute`, so a failed copy stays quiet.
  - **save.json** (version 1): one record per daily (`date`, `difficulty` slot, `game` = `GameState.to_dict()` including the puzzle, `submitted`, `finished_at`). A record is dropped if its game doesn't parse or belongs to another date or slot. `submitted` is only believed for a complete game. A new puzzle is saved as soon as it is generated, so each daily is generated once.
  - **Pruning**: on launch, records more than 30 days older than today are dropped, unfinished or not, so the file stays bounded. The leaderboard is never pruned.
  - **Leaderboard** entries: `{name, date, difficulty, score_s, elapsed_s, mistakes, hints, finished_at}`. Tabs and records use the **requested difficulty slot** (the card the player clicked), not the measured grade. They differ only for a generator fallback, which practically never happens. Order: score, then mistakes, then `finished_at`, then name (a total order). `finished_at` is the unix time of the save that first sees the game complete.
  - **One result per daily**: the save's `submitted` flag, Save disabled after one press, and `Leaderboard.add()` refusing a second entry for the daily. On Save: the finish time is saved first (if it wasn't yet), then the leaderboard entry. Only if that file was written is the daily marked `submitted`. Otherwise the results screen shows "Couldn't save the leaderboard. Try again." and re-enables Save. A daily with a board entry but no `submitted` flag (a crash in between) counts as submitted, and the flag is repaired. A REVIEW never submits.
  - **Title cards**: *Not started* · *In progress — score so far* (elapsed + penalties; the detail line splits it, e.g. "05:12 played + 0:30 penalties") · *Solved — score*, with "Rank #n all-time" once submitted, or "Result not saved · click to save". The rank is all-time, because a per-day board on one machine holds a single result per day. Clicking a card: Not started → generate; In progress → resume, unpaused; Solved and unsubmitted → results; Solved and submitted → REVIEW. Keys: 1 / 2 / 3, L for the leaderboard.
  - **Preparing** (`GenerationJob`: start / cancel / poll / stop): only one generation at a time. The card turns blue ("Preparing puzzle…") and the other cards are disabled. Clicking the card again, Esc, or opening the leaderboard cancels it at once (`CancelToken`; the thread is joined once it stops). Quitting or freeing Main cancels and joins the thread. Only today's dailies can be started. When the date changes, a preparation for the old day is cancelled, and a card click re-checks the date first.
  - **Past midnight**: a game keeps its puzzle's date (save record, leaderboard entry). The title re-reads today's date whenever it is shown and every second while it is up. Earlier dailies that are unfinished, or solved but unsubmitted, appear as an "Unfinished:" row (at most 3, newest first) until they are done or pruned.
  - **Back**: Esc with nothing selected, or the HUD Back button (top left). While timing it pauses first (the board is hidden, the clock stops, the game saves), then shows an in-scene `ConfirmPanel` ("Leave puzzle? Your progress and time are saved.") with Stay selected. Stay resumes, unless the game was already paused. Leave saves and returns to the title. Checkpoint saves now happen every **2 s** of play (was 10 s), so killing the process loses at most 2 s. Dialog keys: Left / Right / Tab / A / D move the choice, Enter / Space pick it, Esc = Stay. Every other key is swallowed. A solved game or a REVIEW leaves at once. Esc while paused still does nothing; the Back button works while paused.
  - **Results**: "Solved!", difficulty and date, `ResultBreakdown`, the name field (prefilled and selected, 12 characters, an empty name becomes "Player"), and Later / Save result. Enter saves and Esc = Later, even when the field isn't being edited (caught in `_input`). The subtitle shows the slot difficulty, as the tabs do. The `LineEdit` is the only focusable control in the game. It is focused on show and loses focus on save or hide, and the game screen is hidden and unbound meanwhile, so typed digits only go into the name. Later returns to the title, and the card still offers the save. After saving, the leaderboard opens on that day and difficulty with the new row highlighted; its Back returns to the title.
  - **Leaderboard keys**: Esc back, Left / Right day, 1 / 2 / 3 tabs, A all-time, plus Tab / Up / Down for tabs and [ ] / PgUp / PgDn for days (see Polish). Next is disabled at today. The all-time view adds a Date column. The empty state reads "No Medium results for <date>." If the highlighted result is below the top 10, a footer says "Your result: #n · name · time". Opened from the title, it shows the Easy tab, or the difficulty of the last result saved.

### Polish (Stage 5 decisions)
- **Settings file**: `user://settings.json` (`Settings`, version 1: `player_name`, `dark_mode`), read and written through `JsonFile` like the other files (missing = defaults; corrupt, newer or unmigratable = kept as `.bad`, defaults used; a field of the wrong type falls back to its default). `Main` loads it first in `_ready`, applies the palette, and only then creates the screens, so the first frame is already in the saved theme and a corrupt `save.json` can't reset the settings (path injectable: `Main.settings_path`).
  - The player name moved out of `save.json`. `SaveStore` reads an old `settings.player_name` into `legacy_player_name` and keeps writing it back until `Main` clears it. `Main` clears it only once `settings.json` is known to hold a name: either a successful settings write of the moved name, or a settings file that already had one (which wins). So a failed settings write never loses the name. A failed write of the theme setting logs a warning.
- **Dark theme**: `Palette.dark()` sets every field (a test checks no colour is left at its default, for both palettes). Peer tint #283245 (1.24:1 against the board, so the row / column / box reads), selected #2f3f5e, highlight #2c4670. Measured contrast (WCAG): digits on the plain board 7.3–13:1, on every tint at least 4.3:1 (wrong digit on the highlight; light theme stays ≥ 4.16:1); text 14.6:1 and muted text 7.8:1 on the background; HUD, pad, rows, panel and buttons ≥ 4.5:1; the pad count on the active button 4.2:1; the pause cover is opaque. `Palette.is_dark` tells the toggles which label to show.
  - **Toggle**: a "Dark mode" / "Light mode" button beside Leaderboard on the title, a "Dark" / "Light" button at the bottom left of the game screen (under Back), and the **T** key on the title and in the game (any mode, also while paused; not while the Back dialog is open). It applies at once (`UiTheme.set_palette`, every screen re-themes on `palette_changed`) and is saved straight away. It never touches the game or its timer.
  - `UiTheme.set_palette` also sets the renderer's default clear colour to the palette background (and `project.godot` starts it at the light background), so any area not covered by a screen matches the theme.
  - Boot splash: no image, light background (`application/boot_splash`). A dark-mode player sees one light frame at launch before `Main` applies the saved theme (accepted).
  - The game's theme button keeps the short "Dark" / "Light" labels (the 100 px slot under Back is too narrow for "Dark mode"); T does the same.
- **Window**: the stretch aspect is now **expand** (was keep). Checked by rendering 1280x720, 1920x1080, 1366x768, 1024x768 and 800x600. Reason: in the Compatibility renderer the letterbox bars of "keep" are always black, whatever the clear colour (verified by a screen capture), which looked wrong in the light theme. With expand, the canvas grows to the window's shape (e.g. 1280x960 at 4:3). Title and results are anchored full-rect and centred; the leaderboard is a 720 px tall block centred vertically (Back at its top left), so rows below don't move when a tab has fewer results. The game screen's fixed 1280x720 layout sits in a centred `Frame`. Backgrounds fill everything. Minimum window size 800x450 (`Main.MIN_WINDOW_SIZE`). Below 1280x720 everything scales down, and small text gets small at 800x600 (16 px hint lines draw at 10 px). Accepted rather than raising the minimum, so 800x600 screens still fit.
- **Animations** (visual only, real time; they never block input, change the state or touch the clock), drawn by `BoardView`:
  - **Pop**: the digit grows 1 → 1.15 → 1 (sine, 0.18 s) when a move adds a correct digit (a fill, an overwrite, the completing fill) and on a hint. It is drawn at a larger font size, not with a scale transform, so the glyph stays crisp. Re-entering a wrong digit that was already penalised doesn't animate.
  - **Shake**: the digit moves sideways, at most 4 px, 3 wobbles fading out over 0.25 s, on a penalised mistake (instead of the pop).
  - Driven by `mistake_made`, `hinted` and `move_made`, never by `changed`. Within one intent, `GameState` emits `mistake_made` / `hinted` before `move_made`. The cell they animate is remembered for that intent, so `move_made` doesn't pop it again. `move_made` pops only a new move: the history grew, and the last move added a digit that isn't wrong. Selecting, erasing and undo don't animate.
  - Only for `bind(game, PLAY)`; REVIEW never animates. Pausing drops every running animation, and nothing can start while paused (the board is hidden anyway).
  - The completion wave (0.8 s) is unchanged. The last fill pops while the wave starts.
- **Keyboard focus visuals** (drawn by the game, never Godot focus; every button keeps `focus_mode` NONE, and the results `LineEdit` is still the only focusable control):
  - **Title**: a ring in the selection-outline colour around the selected item (the three cards, any "Unfinished" buttons, Leaderboard, the theme button). Arrows move it to the nearest enabled item in that direction (Left/Right stay in the row). Tab / Shift+Tab step through the items in order and wrap. Disabled items are skipped (while preparing). Enter / Space press the item.
  - The ring is hidden whenever the title is shown. The first arrow, Tab, Enter or Space only shows it, where it was or on the first usable item; it never moves or presses anything. So a stray Enter never starts a puzzle. If the item under the ring has become disabled, Enter moves the ring to the next usable item. The ring redraws when the layout moves, not every frame. 1 / 2 / 3, L, T and Esc work as before. A hint line lists the keys.
  - **Leaderboard**: the active tab and the all-time toggle (active look) are the selection. Tab / Shift+Tab and Down / Up step the difficulty tab (wrapping). Left / Right, `[` / `]` and Page Up / Page Down step the day (these repeat when held). A toggles all-time, 1 / 2 / 3 pick a tab, Esc goes back. A hint line at the bottom lists the keys.
  - The game screen keeps its cell cursor, and the Back dialog keeps its selected-button look.
- **Carried Stage 4 minors**:
  - `JsonFile.back_up_bad` renames the original to `.bad` when the copy fails. A migration backup that can't be copied is renamed to `.v<n>.bak`. If the rename fails too, the file is UNREADABLE (or its store read-only), so the next write never overwrites the only copy. `JsonFile.fail_copies` and `fail_renames` are test seams.
  - A daily on the leaderboard whose saved game is unfinished (e.g. an older save restored) counts as **Solved**: the card shows its rank, and a click opens that day's leaderboard.
  - `poll_generation` re-reads the date before opening a finished puzzle. If midnight passed since the last check, the puzzle is dropped (not opened or saved) and the title shows the new day.
- **Windows export**: `export_presets.cfg` has a "Windows Desktop" preset (x86_64, release, PCK embedded, `tests/*` excluded, no rcedit resource changes, no icon) that exports to `../build/DailySudoku.exe`, outside the repo. `*.exe` and `*.pck` are also gitignored. The Steam editor ships the 4.7.2 templates (`editor_data/export_templates`, self-contained mode). Export: `--headless --path sudoku --export-release "Windows Desktop" ../build/DailySudoku.exe` (create `../build` first). On this machine Windows Application Control (Smart App Control) blocks newly built unsigned exes: the first export ran headless; re-exports are blocked from running until allowed or signed.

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
| Pause / resume | Pause button, Resume on the overlay | P / Space |
| Back to title | Back button (top left) | Esc when nothing is selected and not paused (pauses, saves, asks to confirm while timing) |
| Back dialog | Stay / Leave | Left / Right / Tab / A / D move the choice, Enter / Space pick, Esc = Stay |
| Results | Save result / Later | type the name; Enter saves, Esc = Later |
| Open a daily (title) | card | 1 / 2 / 3, or arrows / Tab to the card + Enter / Space |
| Move the title selection | — | arrows (nearest item), Tab / Shift+Tab (in order, wrapping) |
| Leaderboard (title) | Leaderboard button | L |
| Dark / light theme | theme button (title, game bottom left) | T (title, game) |
| Leaderboard: difficulty tab | tab buttons | 1 / 2 / 3, Tab / Shift+Tab, Down / Up |
| Leaderboard: day | ‹ › | Left / Right, [ / ], PgUp / PgDn |
| Leaderboard: all-time | All-time best | A |
| Back (leaderboard) | Back | Esc |

## Architecture
```
sudoku/
  project.godot             # 1280x720, canvas_items stretch, expand aspect, main scene res://scenes/main.tscn
  export_presets.cfg        # "Windows Desktop" -> ../build/DailySudoku.exe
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
    json_file.gd            # version-tagged JSON read (missing/corrupt/backup) and atomic write (temp + rename)
    save_store.gd           # user:// JSON load/save for progress (path injectable for tests)
    settings.gd             # user://settings.json: player name, dark mode (loaded first by Main)
    leaderboard.gd          # entries, sorting, top-N queries, persistence (path injectable)
    daily_status.gd         # title-card state of one daily (from the save + leaderboard)
    generation_job.gd       # the puzzle generation thread (start / cancel / poll / stop)
    key_input.gd            # shared key helpers (digit keys with the AZERTY fallback)
    confirm_panel.gd        # in-scene Stay / Leave dialog (not a Window)
    board_view.gd           # Control: draws grid, hit-testing, emits cell_clicked; celebration wave; pop / shake
    pause_overlay.gd        # Control: opaque "Paused" cover over the board with Resume
    solved_panel.gd         # PanelContainer: "Solved!" time breakdown + Continue (leads to the results screen)
    result_breakdown.gd     # VBox: Time / Mistakes / Hints / Total rows (Solved panel and results screen)
    number_pad.gd           # Control: 9 buttons, toggle visuals, remaining counts
    game_screen.gd, title_screen.gd, results_screen.gd, leaderboard_screen.gd, main.gd
                            # (title / results / leaderboard build their UI in code; their .tscn is a root + script)
    palette.gd              # Palette.light() / Palette.dark()
    theme.gd                # UiTheme: active palette (set_palette), sizes, button / panel styles
  tests/
    run_tests.gd            # same pattern as pong: runtime-loaded suites, watchdog, fail on any logged error
    test_util.gd, test_grid.gd, test_solver.gd, test_generator.gd, test_game_state.gd,
    test_clock.gd, test_save.gd, test_leaderboard.gd, test_board_input.gd, test_game_screen.gd, test_screens.gd,
    test_polish.gd          # Stage 5: settings, dark palette, toggle, animations, keyboard selection, layout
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
   - Notes from the Stage 4 review:
     - Keyboard focus visuals mean the game's own drawn selection (cards, dialog choice, tabs), not Godot focus. Only the results name field takes real focus.
     - Stretch aspect is currently "keep" (letterbox).
     - Settings (dark mode) need their own small file loaded before the screens' `_ready`, so a corrupt save can't reset them. Today the player name lives in `save.json`.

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
- [x] Stage 5 — gate PASS after one fix round (909/909 tests, 8 + 3 runs in a row; 910/910 with `--sample=30`). Follow-up fix (918/918; 919/919 with `--sample=30`): a corrupt, newer-version or partly dropped file that can't be backed up (copy and rename both fail) is reported UNREADABLE, or its store goes read-only, so it is never overwritten. A leftover `.tmp` with any valid version is promoted and then read like the real file: one from a newer build is kept as `.bad`, an older one is migrated, and one that can't be moved blocks writes. New test seam `JsonFile.fail_renames`. The rebuilt exe is blocked by Windows Application Control on this PC (the first Stage 5 build ran headless with exit 0). Fixes: locked files are UNREADABLE (retried, then read-only for the session, with a title warning), not CORRUPT; test temp cleanup retries; the legacy name is kept until settings are written; boot splash; dark peer tint; title ring reveal rules; no pop on a known wrong digit; crisp pop; leaderboard centred under expand. Settings file, dark theme and toggle (title, game, T), clear colour follows the theme, pop / shake animations, title keyboard ring, leaderboard keys, expand aspect with the game layout centred, min window 800x450, the carried Stage 4 minors, and the Windows export preset (exported and run headless once).
- [x] Stage 4 — gate PASS after one fix round (774/774 tests; 775/775 with `--sample=30`). One player per machine (user decision). Title screen with 3 cards and an Unfinished row. Puzzles generate on a GenerationJob thread, cancellable, joined on every path. Save and leaderboard files are version-tagged JSON: written via temp file and rename, upgraded step by step, with `.bad` backups for corrupt files. Autosaves every move, on pause, on back and close, and every 2 s. Back asks for confirmation, pausing first. The results screen has name entry. Leaderboard has per-day and all-time views and highlights your row. One entry per daily, enforced in Leaderboard.add and the card logic, so changing the OS clock can't replay a daily. Carried into Stage 5: settings get their own file before dark mode. If the `.bad` copy fails, rename the original. A puzzle that is saved unfinished but already on the board should be treated as Solved. `poll_generation` should re-check the date.
- [x] Stage 3 — gate PASS after one fix round (573/573 tests). The wall-clock TimerClock charges each interval by the run state at its start. The interval is flushed on `timing_will_change` before pause or completion, so a stall before focus-out, P or the final move is charged. A single gap is capped at 60 s, and the first interval after bind is skipped. Pause hides the board digits and pad counts. Focus loss auto-pauses (edge-triggered). Hint: +60 s, locked, sets the undo floor, deterministic tie-break. HUD shows time plus penalty. A 0.8 s celebration wave leads into the Solved panel (ResultBreakdown). For Stage 4: `GameScreen.save_requested` is the single autosave hook (moves, pause, back, close, 10 s checkpoints); `bind(game, mode, start_paused)` with PLAY and REVIEW modes. Carried into Stage 4: call `_close_interval()` before a rebind swaps the clock.
- [x] Stage 2 — gate PASS after one fix round (364/364 tests). GameState is a node-free model with a cursor, an undo floor, hints stored as history moves, and to_dict/from_dict that replays the history to validate. BoardView, NumberPad and GameScreen bind and rebind safely, with a runtime Palette/UiTheme ready for Stage 5's dark mode. Fixes: the keyboard cursor continues from the last cell after a fill; highlight contrast is at least 4.16:1 for every digit colour; signals fire changed, then mistake_made, then completed, then move_made; digits fall back to the physical key. Note: the count on the active pad button is 4.16:1 (just under AA for small text).
- [x] Stage 1 — gate PASS after one fix round (156/156 tests; 157/157 with `--sample=30`). Over 200 days × 3 difficulties every puzzle was exact (no fallbacks), unique, logically solvable and sound. Generation: Easy ~5 ms, Medium avg 115 / max 531 ms, Hard avg 327 / max 1528 ms. Hard stalls: 2:153 3:33 4:6, plus 8 with one stall that need a triple or X-wing. Fixes: Hard graded by stall episodes rather than step count. Test runner watchdog now polls a deadline every frame, can run suites on threads and has a backup watchdog thread; a hang exits nonzero. `Puzzle` model in `puzzle.gd` with `date` and validated `to_dict`/`from_dict`. Generator has a `CancelToken`, `MAX_ATTEMPTS` 250, and never ships a puzzle the logic solver can't finish. `Daily.add_days` / `is_valid_date_string`. Renderer is `gl_compatibility`. Gate: `--sample=30` is the full sample; the default run is 10 days.
