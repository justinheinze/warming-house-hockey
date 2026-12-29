class_name BroadcastAnnouncer
extends Node
## Two-person Minnesota pond hockey broadcast booth (Dave Play-by-Play +
## Gordy Color Analyst). Stitches pre-rendered ElevenLabs clips (generated via
## tools/generate_announcer.py) into pregame intros, goal calls that follow the
## story of the game, calls for what happens between goals (steals, blocks,
## pucks lost in the snow, long spells of passing or shooting), talk for the
## quiet stretches, between-game bracket and standings lines, and post-game
## recaps. Falls back to timed captions when a clip has not been rendered or
## there is no sound device.
##
## Every line is one entry in manifest.json. Lines whose ids differ only by a
## number on the end ("goal_tie", "goal_tie_2", "goal_tie_3") are takes of the
## same call: the booth works through them in a shuffled order before any is
## heard again, so adding a take to the manifest is all it needs to be used.

signal line_started(speaker: String, text: String, color: Color)
signal line_finished

const VOICE_BUS := &"Voice"
const MANIFEST_PATH := "res://audio/announcer/manifest.json"
const AUDIO_DIR := "res://audio/announcer/"

const POND_KEYS := ["nokomis", "isles", "gull", "bemidji", "duluth", "gunflint"]
const CLUB_KEYS := [
	"club_loons", "club_walleyes", "club_gales", "club_pines",
	"club_ravens", "club_foxes", "club_drifters", "club_iron",
]

## Things that happen between goals. For each: the call, how many seconds must
## pass before the same kind is called again, how often it is called at all,
## and the analyst's follow-up with how often that is added.
const PLAY := {
	"post": ["post_clang", 22.0, 1.0, "color_post", 0.4],
	"block": ["block", 20.0, 0.6, "color_block", 0.35],
	"steal": ["steal", 24.0, 0.4, "color_steal", 0.3],
	"snow": ["snow", 25.0, 0.75, "color_snow", 0.45],
	"bump": ["bump", 28.0, 0.5, "", 0.0],
	"passing": ["passing", 40.0, 1.0, "", 0.0],
	"pressure": ["pressure", 45.0, 1.0, "", 0.0],
	"bighit": ["arcade_bighit", 18.0, 1.0, "", 0.0],
	"special": ["arcade_special", 18.0, 1.0, "", 0.0],
	"heat": ["arcade_heat", 30.0, 0.6, "", 0.0],
}
## The booth leaves this long after its last word before calling one of those,
## and this long between any two of them (both in seconds of play).
const PLAY_GAP_S := 2.5
const PLAY_SPACING_S := 7.0
## A call between goals is held back for a moment, so that a puck that goes in
## off the post is called as a goal and nothing else.
const PLAY_DELAY_S := 0.45
## With no more than this left in regulation they are left to the countdown.
const PLAY_LAST_S := 8.0
## Goals this close together (seconds of play) are an answer or two in a hurry.
const QUICK_GOAL_S := 22.0
## A regulation goal with no more than this on the clock is a late one.
const LATE_S := 30.0
## Shots this hard (m/s) or from this far (feet) get a call of their own.
const BLAST_SPEED := 29.0
const DISTANCE_FEET := 70.0
## This many completed passes, or shots without a goal, in a row get a call.
const PASS_RUN := 4
const SHOT_RUN := 4
const SHOT_RUN_GAP_S := 14.0
## Seconds of play without a goal before the booth remarks on it.
const DROUGHT_S := 70.0
## What a goal means, as the short line said after a call about the shot.
const TAGS := {
	"opening": "tag_opening", "tie": "tag_tie", "lead": "tag_lead", "closer": "tag_closer",
	"pad": "tag_pad", "quick_two": "tag_pad", "run": "tag_pad", "blowout": "tag_pad",
}
## Every call the booth can make. A line in the manifest that is a take of
## none of these is never heard, and the announcer test says so. The score
## read-outs ("score_3to1", "score_tied2") are looked up by name instead.
const STEMS := [
	"intro_solo_pond", "intro_solo_arcade", "intro_coop_same", "intro_coop_vs", "intro_online", "intro_online_full",
	"intro_cup_qf", "intro_cup_sf", "intro_cup_final",
	"intro_career_park", "intro_career_city", "intro_career_state", "intro_career_sf", "intro_career_final",
	"pond_nokomis", "pond_isles", "pond_gull", "pond_bemidji", "pond_duluth", "pond_gunflint",
	"club_loons", "club_walleyes", "club_gales", "club_pines", "club_ravens", "club_foxes", "club_drifters",
	"club_iron", "club_custom",
	"color_intro_pond", "color_intro_arcade", "color_intro_coop", "color_intro_vs", "color_intro_online",
	"color_intro_cup", "color_intro_final", "color_intro_career", "color_intro_snow", "color_intro_night",
	"goal_snipe", "goal_onetimer", "goal_walkin", "goal_long_double", "goal_cannon", "goal_loose", "goal_blast",
	"goal_distance", "goal_opening", "goal_tie", "goal_lead", "goal_answer", "goal_quick_two", "goal_run",
	"goal_pad", "goal_blowout", "goal_closer", "goal_chip", "goal_comeback", "goal_comeback_lead",
	"goal_late_lead", "goal_late_tie", "goal_ot_winner",
	"tag_opening", "tag_tie", "tag_lead", "tag_closer", "tag_pad", "tag_answer",
	"color_goal", "color_goal_onetimer", "color_goal_walkin", "color_goal_long", "color_goal_blast",
	"color_goal_loose", "color_goal_answer", "color_goal_run", "color_goal_blowout", "color_goal_tie",
	"color_goal_comeback", "color_goal_late",
	"post_clang", "color_post", "block", "color_block", "steal", "color_steal", "snow", "color_snow", "bump",
	"passing", "pressure", "drought", "drought_scoreless",
	"arcade_bighit", "arcade_special", "arcade_heat", "special_cold_snap", "special_cannon", "special_rally",
	"special_jets", "special_ghost", "special_avalanche",
	"banter", "banter_q", "banter_a", "banter_arcade", "banter_tied", "banter_close", "banter_lead",
	"banter_nokomis", "banter_isles", "banter_gull", "banter_bemidji", "banter_duluth", "banter_gunflint",
	"mid_tied", "mid_close", "mid_control", "color_mid",
	"clock_one_min_tied", "clock_one_min_close", "clock_one_min_lead", "clock_late",
	"ot_start", "color_ot", "ot_long",
	"between_cup_qf", "between_cup_sf", "between_cup_final", "between_cup_champ", "between_cup_out",
	"between_career_open", "between_career_top", "between_career_chase", "between_career_stretch",
	"between_career_sf", "between_career_final", "between_career_done_up", "between_career_done_champ",
	"between_career_done_stay", "between_career_done_down", "color_between",
	"recap_cup_champ", "recap_ot_win", "recap_comeback", "recap_late", "recap_thriller", "recap_defeat",
	"recap_shutout", "recap_blowout", "recap_shootout", "recap_dominant", "recap_solid",
	"recap_color_online", "recap_color_defeat", "recap_color_comeback", "recap_color_ot", "recap_color_physical",
	"recap_color_doubles", "recap_color_blowout", "recap_color_passing", "recap_color_shots",
	"recap_color_steals", "recap_color_defense", "recap_color_outshot", "recap_color_classic",
]

var volume := 1.0
var muted := false
var enabled := true

var _voice_bus := -1
var _player: AudioStreamPlayer
var _speakers := {}
var _lines := {}
## The takes of each call, and the ones not yet heard on this pass through them.
var _stems := {}
var _bags := {}
var _stream_cache := {}
var _queue: Array[Dictionary] = []
var _current: Dictionary = {}
var _current_priority := -1
var _remaining := 0.0
var _gap := 0.0
var _rng := RandomNumberGenerator.new()
var _last_pick := {}
var _last_cat_ms := {}
var _has_audio_output := false
var _last_sequence: Array[String] = []

## The story of the game being played, which begin_game() starts afresh.
## Sides are +1 for the home club and -1 for the visitors.
var _play_s := 0.0             ## seconds of play so far
var _quiet_s := 0.0            ## seconds of play since the booth last spoke
var _banter_wait := 22.0       ## how long a quiet spell runs before somebody fills it
var _score_home := 0
var _score_away := 0
var _last_goal_s := -1000.0    ## when the last goal went in, in seconds of play
var _last_goal_side := 0
var _run_side := 0             ## who has scored the last goals, and how many in a row
var _run_len := 0
var _behind_home := 0          ## the most each club has trailed by since it last drew level
var _behind_away := 0
var _rally_home := false       ## it came back from two or more down to level, and has not led since
var _rally_away := false
var _worst_home := 0           ## the most each club has trailed by all game
var _worst_away := 0
var _late_winner := 0          ## whose goal broke a tie in the last seconds, if it still stands
var _drought_from_s := 0.0
var _said_drought := false
var _said_late := false
var _said_ot_long := false
var _ot_s := 0.0
var _shots_side := 0           ## whose shots have gone unanswered, how many, and when the last was
var _shots_run := 0
var _shots_last_s := 0.0
var _pass_side := 0            ## whose passes have connected in a row, and how many
var _pass_run := 0
var _play_last := {}           ## when each kind of call between goals was last made
var _held: Array[String] = []  ## a call between goals that is about to be made
var _held_s := 0.0
var _clock_left := INF         ## seconds left in regulation, as last told
var _said := {}                ## lines for the quiet stretches already used this game


func _ready() -> void:
	# Announcers stay audible across Pause, Settings audition, Bracket, Standings and Results.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--script" in OS.get_cmdline_args():
		_rng.seed = 202607
	else:
		_rng.seed = Time.get_ticks_usec() ^ 0x5A3C19
	_setup_bus()
	_load_manifest()
	_has_audio_output = AudioServer.get_driver_name() != "Dummy" or OS.has_feature("movie")
	if _has_audio_output:
		_player = AudioStreamPlayer.new()
		_player.bus = VOICE_BUS
		add_child(_player)
		_player.finished.connect(_on_stream_finished)


func _setup_bus() -> void:
	_voice_bus = AudioServer.get_bus_index(VOICE_BUS)
	if _voice_bus < 0:
		_voice_bus = AudioServer.bus_count
		AudioServer.add_bus(_voice_bus)
		AudioServer.set_bus_name(_voice_bus, VOICE_BUS)
		AudioServer.set_bus_send(_voice_bus, &"Master")


func _load_manifest() -> void:
	_speakers.clear()
	_lines.clear()
	_stems.clear()
	_bags.clear()
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var raw := FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return
	var data := parsed as Dictionary
	var spk: Variant = data.get("speakers")
	if spk is Dictionary:
		for key: String in (spk as Dictionary).keys():
			var entry: Variant = (spk as Dictionary)[key]
			if entry is Dictionary:
				var d := entry as Dictionary
				_speakers[key] = {
					"name": str(d.get("name", key.to_upper())),
					"role": str(d.get("role", "")),
					"color": Color(str(d.get("color", "#7fd4ff"))),
				}
	var list: Variant = data.get("lines")
	if list is Array:
		for item: Variant in (list as Array):
			if not (item is Dictionary):
				continue
			var d := item as Dictionary
			var id := str(d.get("id", ""))
			if id == "":
				continue
			_lines[id] = {
				"id": id,
				"speaker": str(d.get("speaker", "dave")),
				"category": str(d.get("category", "")),
				"text": str(d.get("text", "")),
			}
			var stem := stem_of(id)
			if not _stems.has(stem):
				_stems[stem] = []
			(_stems[stem] as Array).append(id)


## The call a line is a take of: its id without a number on the end.
static func stem_of(id: String) -> String:
	var cut := id.rfind("_")
	if cut > 0 and cut < id.length() - 1 and id.substr(cut + 1).is_valid_int():
		return id.substr(0, cut)
	return id


func _process(dt: float) -> void:
	var step := minf(dt, 0.1)
	if not _held.is_empty():
		_held_s -= step
		if _held_s <= 0.0:
			var ids := _held
			_held = []
			queue_sequence(ids, 0, false)
	if not _current.is_empty():
		if _remaining > 0.0:
			_remaining -= step
			if _remaining <= 0.0:
				_finish_current()
		return
	if _gap > 0.0:
		_gap -= step
		if _gap > 0.0:
			return
	if not _queue.is_empty():
		_start_next()


func _on_stream_finished() -> void:
	if not _current.is_empty():
		_finish_current()


func _finish_current() -> void:
	if _player != null and _player.playing:
		_player.stop()
	_current.clear()
	_remaining = 0.0
	if _queue.is_empty():
		_current_priority = -1
		line_finished.emit()
	else:
		_gap = 0.06


func _start_next() -> void:
	if _queue.is_empty():
		return
	if volume <= 0.01:
		stop()
		return
	var entry: Dictionary = _queue.pop_front()
	_current = entry
	_quiet_s = 0.0
	var spk_key: String = str(entry.get("speaker", "dave"))
	var spk: Dictionary = _speakers.get(spk_key, {"name": spk_key.to_upper(), "color": Color("7fd4ff")})
	var text: String = str(entry.get("text", ""))
	var stream := _load_stream(str(entry.get("id", "")))
	var words := maxi(1, text.split(" ", false).size())
	var est := clampf(float(words) / 2.95 + 0.45, 1.45, 4.2)
	if _player != null and stream != null:
		_player.stream = stream
		_player.volume_linear = 0.0 if muted else clampf(volume * 0.94, 0.0, 1.0)
		_player.play()
		var length := stream.get_length()
		_remaining = (length + 0.35) if length > 0.05 else est
	else:
		_remaining = est
	line_started.emit(str(spk.get("name", "DAVE")), text, spk.get("color", Color("7fd4ff")) as Color)


func _load_stream(id: String) -> AudioStream:
	if _stream_cache.has(id):
		return _stream_cache[id] as AudioStream
	var stream: AudioStream = null
	var mp3 := AUDIO_DIR + id + ".mp3"
	var ogg := AUDIO_DIR + id + ".ogg"
	var wav := AUDIO_DIR + id + ".wav"
	if ResourceLoader.exists(mp3):
		stream = load(mp3) as AudioStream
	elif FileAccess.file_exists(mp3):
		stream = AudioStreamMP3.load_from_file(mp3)
	elif ResourceLoader.exists(ogg):
		stream = load(ogg) as AudioStream
	elif FileAccess.file_exists(ogg):
		stream = AudioStreamOggVorbis.load_from_file(ogg)
	elif ResourceLoader.exists(wav):
		stream = load(wav) as AudioStream
	_stream_cache[id] = stream
	return stream


# ------------------------------------------------------------------ public API --

func line_count() -> int:
	return _lines.size()


func rendered_count() -> int:
	var count := 0
	for id: String in _lines.keys():
		var mp3 := AUDIO_DIR + id + ".mp3"
		var ogg := AUDIO_DIR + id + ".ogg"
		if ResourceLoader.exists(mp3) or FileAccess.file_exists(mp3) \
				or ResourceLoader.exists(ogg) or FileAccess.file_exists(ogg):
			count += 1
	return count


func is_speaking() -> bool:
	return not _current.is_empty() and not muted and volume > 0.01


func has_active_line() -> bool:
	return not _current.is_empty()


## In the middle of saying something, or about to say the rest of it.
func busy() -> bool:
	return not _current.is_empty() or not _queue.is_empty() or not _held.is_empty()


func current_line() -> Dictionary:
	return _current


func last_sequence() -> Array[String]:
	return _last_sequence.duplicate()


func apply_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	if volume <= 0.01:
		stop()
	elif _player != null and _player.playing:
		_player.volume_linear = 0.0 if muted else clampf(volume * 0.94, 0.0, 1.0)


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	if _player != null and _player.playing:
		_player.volume_linear = 0.0 if muted else clampf(volume * 0.94, 0.0, 1.0)


func stop(clear_queue := true) -> void:
	var had := not _current.is_empty()
	if clear_queue:
		_queue.clear()
		_held = []
	_current.clear()
	_current_priority = -1
	_remaining = 0.0
	_gap = 0.0
	if _player != null and _player.playing:
		_player.stop()
	if had:
		line_finished.emit()


func shutdown() -> void:
	enabled = false
	muted = true
	stop(true)
	set_process(false)
	if _player != null:
		_player.stop()
		_player.stream = null


func queue_sequence(ids: Array[String], priority := 1, clear_first := false) -> bool:
	if not enabled or volume <= 0.01 or ids.is_empty():
		return false
	var resolved: Array[Dictionary] = []
	for id in ids:
		if _lines.has(id):
			resolved.append((_lines[id] as Dictionary).duplicate())
	if resolved.is_empty():
		return false
	var busy := not _current.is_empty() or not _queue.is_empty()
	if priority <= 0 and busy:
		return false
	if busy and priority < _current_priority and not clear_first:
		return false
	if clear_first or (busy and priority > _current_priority):
		stop(true)
	_current_priority = maxi(_current_priority, priority)
	_last_sequence.clear()
	for entry in resolved:
		_last_sequence.append(str(entry["id"]))
		_queue.append(entry)
	if _current.is_empty() and _gap <= 0.0:
		_start_next()
	return true


func audition() -> bool:
	var prev_enabled := enabled
	enabled = true
	var ok := queue_sequence(["intro_solo_pond_1"], 2, true)
	enabled = prev_enabled
	return ok


# --------------------------------------------------------------- pick helpers --

## The next take of a call. Every take is heard once, in a shuffled order,
## before any of them comes round again.
func _take(stem: String) -> String:
	var all: Array = _stems.get(stem, [])
	if all.is_empty():
		return ""
	if all.size() == 1:
		return str(all[0])
	var bag: Array = _bags.get(stem, [])
	if bag.is_empty():
		bag = all.duplicate()
		for i in range(bag.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var held: Variant = bag[i]
			bag[i] = bag[j]
			bag[j] = held
		# The take heard last does not open the new pass.
		if str(bag.back()) == str(_last_pick.get(stem, "")):
			bag.push_front(bag.pop_back())
	var id := str(bag.pop_back())
	_bags[stem] = bag
	_last_pick[stem] = id
	return id


## A take that has not been used yet this game, or "" once they all have.
func _fresh(stem: String) -> String:
	var all: Array = _stems.get(stem, [])
	# Twice round is enough to see every take, wherever the shuffle had got to.
	for i in all.size() * 2:
		var id := _take(stem)
		if not _said.has(id):
			_said[id] = true
			return id
	return ""


func _roll(chance: float) -> bool:
	return _rng.randf() < chance


## The lines to say, without the gaps where a call had nothing to offer.
func _seq(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in ids:
		if str(id) != "":
			out.append(str(id))
	return out


## The score read out, when it is one the booth has a line for.
func _score_line(home_score: int, away_score: int) -> String:
	var high := maxi(home_score, away_score)
	var low := mini(home_score, away_score)
	var id := ("score_tied%d" % high) if high == low else ("score_%dto%d" % [high, low])
	return id if _lines.has(id) else ""


func _cooldown_ok(category: String, min_ms: int) -> bool:
	var now := Time.get_ticks_msec()
	var prev := int(_last_cat_ms.get(category, -100000))
	if now - prev < min_ms:
		return false
	_last_cat_ms[category] = now
	return true


func _club_stem(club_index: int) -> String:
	if club_index >= 0 and club_index < CLUB_KEYS.size():
		return CLUB_KEYS[club_index]
	return "club_custom"


## Lines no call can reach, and calls with nothing to say. Both are empty when
## the manifest and STEMS agree.
func orphan_lines() -> Array[String]:
	var out: Array[String] = []
	for id: String in _lines.keys():
		if stem_of(id) not in STEMS and not id.begins_with("score_"):
			out.append(id)
	return out


func silent_calls() -> Array[String]:
	var out: Array[String] = []
	for stem: String in STEMS:
		if not _stems.has(stem):
			out.append(stem)
	return out


# ------------------------------------------------------------ the game's story --

## A new game: forget the last one's score, streaks and what was talked about.
func begin_game() -> void:
	_play_s = 0.0
	_quiet_s = 0.0
	_banter_wait = _rng.randf_range(18.0, 26.0)
	_score_home = 0
	_score_away = 0
	_last_goal_s = -1000.0
	_last_goal_side = 0
	_run_side = 0
	_run_len = 0
	_behind_home = 0
	_behind_away = 0
	_rally_home = false
	_rally_away = false
	_worst_home = 0
	_worst_away = 0
	_late_winner = 0
	_drought_from_s = 0.0
	_said_drought = false
	_said_late = false
	_said_ot_long = false
	_ot_s = 0.0
	_shots_side = 0
	_shots_run = 0
	_shots_last_s = 0.0
	_pass_side = 0
	_pass_run = 0
	_play_last.clear()
	_held = []
	_clock_left = INF
	_said.clear()


# ---------------------------------------------------------- dynamic stitchers --

## Dynamic 3-clip pregame broadcast intro tailored to mode, stakes, pond, and club.
func call_pregame(ctx: Dictionary) -> bool:
	begin_game()
	var cup_stage: int = int(ctx.get("cup_stage", -1))
	var career_league: int = int(ctx.get("career_league", -1))
	var career_stage: int = int(ctx.get("career_stage", 0))
	var online: bool = bool(ctx.get("online", false))
	var online_players: int = int(ctx.get("online_players", 2))
	var local_coop: bool = bool(ctx.get("local_coop", false))
	var local_vs: bool = bool(ctx.get("local_vs", false))
	var arcade: bool = bool(ctx.get("arcade", false))
	var pond_id: int = int(ctx.get("pond_id", 0))
	var home_club: int = int(ctx.get("home_club", 0))
	var away_club: int = int(ctx.get("away_club", -1))

	# 1. Play-by-Play Mode / Tournament / Career stakes opener (Dave)
	var opener := "intro_solo_pond"
	if cup_stage == 2:
		opener = "intro_cup_final"
	elif cup_stage == 1:
		opener = "intro_cup_sf"
	elif cup_stage == 0:
		opener = "intro_cup_qf"
	elif career_league >= 0:
		if career_stage == Career.Stage.FINAL:
			opener = "intro_career_final"
		elif career_stage == Career.Stage.SEMIFINAL:
			opener = "intro_career_sf"
		else:
			var leagues: Array[String] = ["intro_career_park", "intro_career_city", "intro_career_state"]
			opener = leagues[clampi(career_league, 0, leagues.size() - 1)]
	elif online:
		opener = "intro_online_full" if online_players >= 4 else "intro_online"
	elif local_vs:
		opener = "intro_coop_vs"
	elif local_coop:
		opener = "intro_coop_same"
	elif arcade:
		opener = "intro_solo_arcade"

	# 2. The pond, or one of the two clubs (Dave). A club from the Team
	# Builder is always the one introduced.
	var middle := "pond_" + str(POND_KEYS[posmod(pond_id, POND_KEYS.size())])
	var spotlight := _rng.randf()
	if home_club >= CLUB_KEYS.size() or spotlight < 0.3:
		middle = _club_stem(home_club)
	elif spotlight < 0.5 and away_club >= 0:
		middle = _club_stem(away_club)

	# 3. Color Analyst banter (Gordy)
	var color_line := "color_intro_pond"
	if cup_stage == 2 or (career_league >= 0 and career_stage == Career.Stage.FINAL):
		color_line = "color_intro_final"
	elif cup_stage >= 0:
		color_line = "color_intro_cup"
	elif career_league >= 0:
		color_line = "color_intro_career"
	elif online:
		color_line = "color_intro_online"
	elif local_vs:
		color_line = "color_intro_vs"
	elif local_coop:
		color_line = "color_intro_coop"
	elif arcade:
		color_line = "color_intro_arcade"
	elif pond_id == Pond.Id.BEMIDJI:
		color_line = "color_intro_snow"
	elif pond_id == Pond.Id.ISLES or pond_id == Pond.Id.GUNFLINT:
		color_line = "color_intro_night"

	return queue_sequence(_seq([_take(opener), _take(middle), _take(color_line)]), 1, true)


## The analyst's reply to a call about how a goal was scored, or what it meant.
const HOW_COLOUR := {
	"goal_onetimer": "color_goal_onetimer", "goal_walkin": "color_goal_walkin",
	"goal_long_double": "color_goal_long", "goal_distance": "color_goal_long",
	"goal_cannon": "color_goal_blast", "goal_blast": "color_goal_blast", "goal_loose": "color_goal_loose",
}
const STORY_COLOUR := {
	"answer": "color_goal_answer", "run": "color_goal_run", "blowout": "color_goal_blowout",
	"tie": "color_goal_tie",
}


## A goal. Dave calls the biggest thing about it: an overtime winner, a late
## or come-from-behind goal, then the kind of shot, then what it does to the
## score. A short line or the score may follow, and Gordy often has a word.
func call_goal(ctx: Dictionary) -> bool:
	var home_score: int = int(ctx.get("home_score", 0))
	var away_score: int = int(ctx.get("away_score", 0))
	var points: int = maxi(1, int(ctx.get("points", 1)))
	# A machine drawing somebody else's game is not always told who scored.
	var scorer_home: bool = bool(ctx["scorer_home"]) if ctx.has("scorer_home") \
		else home_score - _score_home >= away_score - _score_away
	var overtime: bool = bool(ctx.get("overtime", false))
	var clock: float = float(ctx.get("clock", -1.0))
	var length: float = float(ctx.get("length", 0.0))
	var side := 1 if scorer_home else -1
	var mine := home_score if scorer_home else away_score
	var theirs := away_score if scorer_home else home_score
	var margin := mine - theirs
	var first := mine - points + theirs == 0
	var tied := margin == 0
	var took_lead := margin - points <= 0 and margin > 0
	var was_behind: int = _behind_home if scorer_home else _behind_away
	var rallied: bool = _rally_home if scorer_home else _rally_away
	var came_back := was_behind >= 2 and tied
	var quick := _last_goal_side != 0 and _play_s - _last_goal_s <= QUICK_GOAL_S
	var answer := quick and _last_goal_side == -side
	var again := quick and _last_goal_side == side
	var run := (_run_len + 1) if _run_side == side else 1
	var late := not overtime and length >= 90.0 and clock >= 0.0 and clock <= LATE_S

	# The story moves on whether or not this goal gets a call.
	_score_home = home_score
	_score_away = away_score
	_last_goal_s = _play_s
	_last_goal_side = side
	_run_side = side
	_run_len = run
	_worst_home = maxi(_worst_home, away_score - home_score)
	_worst_away = maxi(_worst_away, home_score - away_score)
	_behind_home = 0 if home_score >= away_score else maxi(_behind_home, away_score - home_score)
	_behind_away = 0 if away_score >= home_score else maxi(_behind_away, home_score - away_score)
	_rally_home = scorer_home and came_back
	_rally_away = not scorer_home and came_back
	_late_winner = side if late and took_lead else 0
	_drought_from_s = _play_s
	_said_drought = false
	_shots_run = 0
	_pass_run = 0
	_held = []
	if not _cooldown_ok("goal", 5200):
		return false

	var story := "pad"
	if first:
		story = "opening"
	elif tied:
		story = "tie"
	elif took_lead:
		story = "lead"
	elif margin == -1:
		story = "closer"
	elif margin < -1:
		story = "chip"
	elif run == 3:
		story = "run"
	elif again:
		story = "quick_two"
	elif margin >= 4:
		story = "blowout"

	var how := ""
	if bool(ctx.get("long_double", false)):
		how = "goal_long_double"
	elif bool(ctx.get("cannon", false)):
		how = "goal_cannon"
	elif bool(ctx.get("one_timer", false)):
		how = "goal_onetimer"
	elif bool(ctx.get("walkin", false)):
		how = "goal_walkin"
	elif bool(ctx.get("loose", false)):
		how = "goal_loose"
	elif float(ctx.get("feet", 0.0)) >= DISTANCE_FEET:
		how = "goal_distance"
	elif float(ctx.get("speed", 0.0)) >= BLAST_SPEED:
		how = "goal_blast"

	var drama := ""
	if overtime:
		drama = "goal_ot_winner"
	elif late and took_lead:
		drama = "goal_late_lead"
	elif late and tied:
		drama = "goal_late_tie"
	elif came_back:
		drama = "goal_comeback"
	elif took_lead and (was_behind >= 2 or rallied):
		drama = "goal_comeback_lead"

	var said: Array = []
	var colour := ""
	if drama != "":
		said.append(_take(drama))
		# The recap follows an overtime winner at once.
		if overtime:
			return queue_sequence(_seq(said), 2, true)
		colour = "color_goal_late" if late else "color_goal_comeback"
		if _roll(0.4):
			said.append(_score_line(home_score, away_score))
	elif how != "":
		said.append(_take(how))
		var tag := "tag_answer" if answer and not first else str(TAGS.get(story, ""))
		var after := _rng.randf()
		if tag != "" and after < 0.5:
			said.append(_take(tag))
		elif after < 0.8:
			said.append(_score_line(home_score, away_score))
		colour = str(HOW_COLOUR.get(how, ""))
	else:
		var call := "goal_" + story
		if answer and (story in ["lead", "closer", "chip"] or (story == "tie" and _roll(0.5))):
			call = "goal_answer"
			story = "answer"
		elif story in ["pad", "chip"] and _roll(0.5):
			call = "goal_snipe"
		said.append(_take(call))
		if _roll(0.35):
			said.append(_score_line(home_score, away_score))
		colour = str(STORY_COLOUR.get(story, ""))

	var seq := _seq(said)
	if _roll(0.65 if seq.size() == 1 else 0.4):
		var reply := _take(colour) if colour != "" and _roll(0.55) else ""
		seq.append(reply if reply != "" else _take("color_goal"))
	return queue_sequence(seq, 2, true)


## Something happened between goals: "post", "block", "steal", "snow", "bump",
## "bighit", "special" or "heat", or one of the things the booth only keeps
## count of ("shot", "pass", "gain"), which become "pressure" and "passing".
## Returns the kind chosen for a call, or "". An online host passes that on so
## every booth makes the call; `forced` is how the others are told.
func call_play(kind: String, ctx: Dictionary = {}, forced := false) -> String:
	if not forced:
		kind = _follow_play(kind, ctx)
	if not PLAY.has(kind) or _clock_left <= PLAY_LAST_S:
		return ""
	var rule: Array = PLAY[kind]
	if not forced:
		if _play_s - float(_play_last.get(kind, -1000.0)) < float(rule[1]) \
				or _play_s - float(_play_last.get("", -1000.0)) < PLAY_SPACING_S or not _roll(float(rule[2])):
			return ""
		_play_last[kind] = _play_s
		_play_last[""] = _play_s
	# Each booth only speaks if it has had nothing to say for a moment.
	if not busy() and _quiet_s >= PLAY_GAP_S:
		var stem := str(rule[0])
		if kind == "special":
			var named := "special_" + str(ctx.get("title", "")).to_lower().replace(" ", "_")
			if _stems.has(named) and _roll(0.65):
				stem = named
		var said: Array = [_take(stem)]
		# Gordy's follow-ups are few, so none is heard twice in a game.
		if str(rule[3]) != "" and _roll(float(rule[4])):
			said.append(_fresh(str(rule[3])))
		_held = _seq(said)
		_held_s = PLAY_DELAY_S
	return kind


## Keep count of shots and passes, and turn a run of either into a call.
func _follow_play(kind: String, ctx: Dictionary) -> String:
	var side := 1 if bool(ctx.get("home", true)) else -1
	match kind:
		"shot":
			if side != _shots_side or _play_s - _shots_last_s > SHOT_RUN_GAP_S:
				_shots_side = side
				_shots_run = 0
			_shots_run += 1
			_shots_last_s = _play_s
			_pass_run = 0
			if _shots_run < SHOT_RUN:
				return ""
			_shots_run = 0
			return "pressure"
		"pass":
			if side != _pass_side:
				_pass_side = side
				_pass_run = 0
			_pass_run += 1
			if _pass_run < PASS_RUN:
				return ""
			_pass_run = 0
			return "passing"
		"gain":
			if side != _pass_side:
				_pass_side = side
				_pass_run = 0
			return ""
		"steal", "snow":
			_pass_run = 0
	return kind


## Every frame of live play. When the booth has been quiet it finds something
## to say: a last push, a long overtime, a spell without a goal, or small talk
## about the pond, the rules or the score. Returns the line it started with.
func tick_play(dt: float, ctx: Dictionary) -> String:
	_play_s += dt
	_clock_left = INF if bool(ctx.get("overtime", false)) else float(ctx.get("clock", INF))
	if busy():
		_quiet_s = 0.0
		return ""
	_quiet_s += dt
	if not enabled or volume <= 0.01:
		return ""
	var home_score: int = int(ctx.get("home_score", 0))
	var away_score: int = int(ctx.get("away_score", 0))
	var gap := absi(home_score - away_score)
	var clock: float = float(ctx.get("clock", 0.0))
	var length: float = float(ctx.get("length", 0.0))
	if bool(ctx.get("overtime", false)):
		_ot_s += dt
		if not _said_ot_long and _ot_s >= 40.0 and _quiet_s >= 5.0:
			_said_ot_long = true
			return _fill([_take("ot_long")], 0)
		return ""
	if not _said_late and length >= 90.0 and clock <= LATE_S and clock > 14.0 and gap <= 1 and _quiet_s >= 1.5:
		_said_late = true
		return _fill([_take("clock_late")], 1)
	# The last seconds belong to the countdown, and the halfway and
	# final-minute calls are not talked over.
	if clock <= 22.0 or _quiet_s < 6.0 or (clock > 60.0 and clock <= 71.0) \
			or (length >= 120.0 and clock > length * 0.5 and clock <= length * 0.5 + 11.0):
		return ""
	if not _said_drought and _play_s - _drought_from_s >= DROUGHT_S:
		_said_drought = true
		return _fill([_fresh("drought_scoreless" if home_score + away_score == 0 else "drought")], 0)
	if _quiet_s < _banter_wait:
		return ""
	_banter_wait = _rng.randf_range(22.0, 34.0)
	_quiet_s = 0.0
	return _fill(_banter(ctx, home_score, away_score), 0)


func _fill(ids: Array, priority: int) -> String:
	var seq := _seq(ids)
	if seq.is_empty() or not queue_sequence(seq, priority, false):
		return ""
	return seq[0]


## Small talk for a quiet stretch, none of it heard twice in a game: the pond
## they are on, the rules, how the score stands, a question for Gordy, or
## something about pond hockey.
func _banter(ctx: Dictionary, home_score: int, away_score: int) -> Array:
	var pond_id: int = int(ctx.get("pond_id", -1))
	var gap := absi(home_score - away_score)
	var picks: Array = [["banter", 5.0], ["banter_q", 2.0]]
	if pond_id >= 0 and pond_id < POND_KEYS.size():
		picks.append(["banter_" + str(POND_KEYS[pond_id]), 3.0])
	if bool(ctx.get("arcade", false)):
		picks.append(["banter_arcade", 2.0])
	if home_score + away_score > 0:
		picks.append(["banter_tied" if gap == 0 else ("banter_close" if gap == 1 else "banter_lead"), 3.0])
	while not picks.is_empty():
		var total := 0.0
		for pick: Array in picks:
			total += float(pick[1])
		var at := _rng.randf() * total
		var chosen := picks.size() - 1
		for i in picks.size():
			at -= float(picks[i][1])
			if at <= 0.0:
				chosen = i
				break
		var stem := str(picks[chosen][0])
		picks.remove_at(chosen)
		var id := _fresh(stem)
		if id == "":
			continue
		if stem == "banter_q":
			return [id, id.replace("banter_q_", "banter_a_")]
		return [id]
	return []


## Halfway-mark check-in, with the score or a note from Gordy.
func call_midgame(home_score: int, away_score: int) -> bool:
	var diff := absi(home_score - away_score)
	var call := _take("mid_tied" if diff == 0 else ("mid_close" if diff == 1 else "mid_control"))
	var score := _score_line(home_score, away_score)
	var second := score if score != "" and _roll(0.45) else _take("color_mid")
	return queue_sequence(_seq([call, second]), 0, false)


## Final-minute regulation tension call, sometimes with the score.
func call_final_minute(home_score: int, away_score: int) -> bool:
	var diff := absi(home_score - away_score)
	var said: Array = [_take("clock_one_min_tied" if diff == 0 else ("clock_one_min_close" if diff == 1 else "clock_one_min_lead"))]
	if _roll(0.5):
		said.append(_score_line(home_score, away_score))
	return queue_sequence(_seq(said), 1, false)


## Sudden-death overtime kickoff (Dave + Gordy).
func call_overtime() -> bool:
	_ot_s = 0.0
	_said_ot_long = false
	return queue_sequence(_seq([_take("ot_start"), _take("color_ot")]), 2, true)


## Between-game Warming House Cup bracket commentary.
func call_between_cup(cup: Cup) -> bool:
	if cup == null:
		return false
	if cup.champion >= 0:
		return queue_sequence(_seq([_take("between_cup_champ" if not cup.eliminated else "between_cup_out")]), 1, true)
	var stages: Array[String] = ["between_cup_qf", "between_cup_sf", "between_cup_final"]
	var call := _take(stages[clampi(cup.stage, 0, stages.size() - 1)])
	return queue_sequence(_seq([call, _take("color_between")]), 1, true)


## Between-game Career league standings & playoff commentary.
func call_between_career(career: Career) -> bool:
	if career == null:
		return false
	if career.stage == Career.Stage.DONE:
		var done := "between_career_done_stay"
		if career.champion() == career.club and career.league == Career.LEAGUES.size() - 1:
			done = "between_career_done_champ"
		elif career.promoted():
			done = "between_career_done_up"
		elif career.relegated():
			done = "between_career_done_down"
		return queue_sequence(_seq([_take(done)]), 1, true)
	var call := "between_career_chase"
	if career.stage == Career.Stage.FINAL:
		call = "between_career_final"
	elif career.stage == Career.Stage.SEMIFINAL:
		call = "between_career_sf"
	elif career.played == 0:
		call = "between_career_open"
	elif career.played >= Career.GAMES - 2:
		call = "between_career_stretch"
	elif career.place(career.club) <= Career.PLAYOFF_SPOTS:
		call = "between_career_top"
	return queue_sequence(_seq([_take(call), _take("color_between")]), 1, true)


## Dynamic post-game recap (Dave verdict + Gordy stat-reactive analysis).
func call_recap(ctx: Dictionary) -> bool:
	var home_score: int = int(ctx.get("home_score", 0))
	var away_score: int = int(ctx.get("away_score", 0))
	var ot: bool = bool(ctx.get("overtime", false))
	var cup_champ: bool = bool(ctx.get("cup_champ", false))
	var online: bool = bool(ctx.get("online", false))
	var arcade: bool = bool(ctx.get("arcade", false))
	var hits: int = int(ctx.get("hits", 0))
	var doubles: int = int(ctx.get("doubles", 0))
	# People against the computer, and the computer won.
	var player_lost: bool = bool(ctx.get("player_lost", false))
	var home_won := home_score >= away_score
	var win_shots: int = int(ctx.get("home_shots" if home_won else "away_shots", 0))
	var lose_shots: int = int(ctx.get("away_shots" if home_won else "home_shots", 0))
	var win_passes: int = int(ctx.get("home_passes" if home_won else "away_passes", 0))
	var win_completed: int = int(ctx.get("home_completed" if home_won else "away_completed", 0))
	var win_steals: int = int(ctx.get("home_steals" if home_won else "away_steals", 0))
	var loser_score := away_score if home_won else home_score
	var diff := absi(home_score - away_score)
	# What the booth saw of the game, if it followed it to this score.
	var followed := home_score + away_score > 0 and _score_home == home_score and _score_away == away_score
	var comeback := followed and (_worst_home if home_won else _worst_away) >= 2
	var late := followed and not ot and _late_winner == (1 if home_won else -1)

	var lead := "recap_solid"
	if cup_champ:
		lead = "recap_cup_champ"
	elif ot:
		lead = "recap_ot_win"
	elif comeback:
		lead = "recap_comeback"
	elif late:
		lead = "recap_late"
	elif diff == 1:
		lead = "recap_thriller"
	elif player_lost:
		lead = "recap_defeat"
	elif home_score == 0 or away_score == 0:
		lead = "recap_shutout"
	elif diff >= 5:
		lead = "recap_blowout"
	elif home_score + away_score >= 8:
		lead = "recap_shootout"
	elif diff >= 3:
		lead = "recap_dominant"

	var color_line := "recap_color_classic"
	if online:
		color_line = "recap_color_online"
	elif player_lost:
		color_line = "recap_color_defeat"
	elif comeback:
		color_line = "recap_color_comeback"
	elif ot:
		color_line = "recap_color_ot"
	elif arcade and hits >= 4:
		color_line = "recap_color_physical"
	elif arcade and doubles >= 2:
		color_line = "recap_color_doubles"
	elif diff >= 5:
		color_line = "recap_color_blowout"
	elif win_passes >= 6 and float(win_completed) / float(win_passes) >= 0.65:
		color_line = "recap_color_passing"
	elif win_shots >= 12:
		color_line = "recap_color_shots"
	elif win_steals >= 5:
		color_line = "recap_color_steals"
	elif loser_score <= 1:
		color_line = "recap_color_defense"
	elif lose_shots >= win_shots + 4:
		color_line = "recap_color_outshot"

	return queue_sequence(_seq([_take(lead), _take(color_line)]), 2, true)
