class_name DailyStatus
extends RefCounted
## What the title screen shows for one daily (date + difficulty slot), built
## from the save and the leaderboard. Plain data; no nodes.

enum State { NOT_STARTED, IN_PROGRESS, SOLVED }

var date: String = ""
var difficulty: int = Daily.Difficulty.EASY
var state: State = State.NOT_STARTED
## Score time so far (elapsed + penalties), whole seconds.
var score_s: int = 0
var elapsed_s: int = 0
var penalty_s: int = 0
## SOLVED only: the result is on the leaderboard.
var submitted: bool = false
## SOLVED and submitted: all-time rank for the difficulty (0 = not found,
## e.g. the leaderboard file was lost).
var rank: int = 0
## SOLVED from a leaderboard entry alone (no complete saved game to review).
var board_only: bool = false


static func build(store: SaveStore, board: Leaderboard, p_date: String, p_difficulty: int) -> DailyStatus:
	var s := DailyStatus.new()
	s.date = p_date
	s.difficulty = p_difficulty
	var entry: Leaderboard.Entry = board.find_daily(p_date, p_difficulty)
	var game: GameState = store.get_game(p_date, p_difficulty)
	if game == null or (entry != null and not game.is_complete()):
		if entry != null:
			# On the board but not in the save (lost, reset or pruned), or
			# saved unfinished (e.g. an older save restored): it was solved
			# here, so it counts as solved and can't be played again.
			s.state = State.SOLVED
			s.submitted = true
			s.score_s = entry.score_s
			s.elapsed_s = entry.elapsed_s
			s.penalty_s = entry.score_s - entry.elapsed_s
			s.rank = board.rank_of(entry, true)
			s.board_only = true
		return s
	s.state = State.SOLVED if game.is_complete() else State.IN_PROGRESS
	s.score_s = game.score_seconds()
	s.elapsed_s = game.elapsed_seconds()
	s.penalty_s = game.penalty_seconds()
	if s.state == State.SOLVED:
		s.submitted = store.is_submitted(p_date, p_difficulty) or entry != null
		if entry != null:
			s.rank = board.rank_of(entry, true)
	return s


## Dailies dated before `today` that still need the player: unfinished, or
## solved but not yet submitted. Most recent first, at most `limit`.
static func earlier_open(store: SaveStore, board: Leaderboard, today: String, limit: int) -> Array[DailyStatus]:
	var out: Array[DailyStatus] = []
	var all: Array[Array] = store.dailies()
	for i in range(all.size() - 1, -1, -1):
		var date: String = all[i][0]
		if date >= today:
			continue
		var s: DailyStatus = build(store, board, date, all[i][1])
		if s.state == State.IN_PROGRESS or (s.state == State.SOLVED and not s.submitted):
			out.append(s)
			if out.size() >= limit:
				break
	return out


## "In progress — 05:42" / "Solved — 05:42" / "Not started" (one line, for
## lists).
func status_text() -> String:
	match state:
		State.IN_PROGRESS:
			return "In progress — " + TimeFormat.format_time(score_s)
		State.SOLVED:
			return "Solved — " + TimeFormat.format_time(score_s)
	return "Not started"


## The status alone: "In progress" / "Solved" / "Not started" (the title
## card shows the time on its own line, time_text()).
func state_text() -> String:
	match state:
		State.IN_PROGRESS:
			return "In progress"
		State.SOLVED:
			return "Solved"
	return "Not started"


## The score time so far ("05:42"), or "" when not started.
func time_text() -> String:
	return "" if state == State.NOT_STARTED else TimeFormat.format_time(score_s)


## The line under the time: "+1:30 penalties" (in progress with penalties),
## "Result not saved" or "Rank #2 all-time" (solved); otherwise "".
func detail_text() -> String:
	match state:
		State.IN_PROGRESS:
			if penalty_s > 0:
				return "+%s penalties" % TimeFormat.format_time(penalty_s, true)
		State.SOLVED:
			if not submitted:
				return "Result not saved"
			return "Rank #%d all-time" % rank if rank > 0 else "On the leaderboard"
	return ""


## What a click on the card does: "Start" / "Resume" / "Save result" /
## "View".
func action_text() -> String:
	match state:
		State.IN_PROGRESS:
			return "Resume"
		State.SOLVED:
			return "View" if submitted else "Save result"
	return "Start"
