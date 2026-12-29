extends "res://src/dev/regression.gd"
## Dynamic two-booth Broadcast Announcer system: manifest validation, Voice bus,
## shuffled takes, mode/stage/pond/club pregame stitching, goal calls that follow
## the story of the game, calls for what happens between goals, talk for the
## quiet stretches, between-game bracket & career standings commentary,
## stat-reactive post-game recaps, what an online host passes on, HUD broadcast
## chyron, audio ducking, 0% silence, and global RNG isolation.
## godot --headless --fixed-fps 60 --path . --script src/dev/announcer_regression.gd --quit-after 6000
## Add -- --booth-seed=N to roll the booth's dice differently.

var ann: BroadcastAnnouncer


func frames(n: int = 3) -> void:
	for i in n:
		await process_frame


## The calls a sequence of lines is made of: each id without its take number.
func stems(ids: Array) -> Array:
	var out := []
	for id: Variant in ids:
		out.append(BroadcastAnnouncer.stem_of(str(id)))
	return out


## A goal `after` seconds of play after the one before it, and what was said.
func goal(ctx: Dictionary, after := 60.0) -> Array:
	ann._last_cat_ms.clear()
	ann._play_s += after
	ann.call_goal(ctx)
	return stems(ann.last_sequence())


## A goal that leaves the score at `home_score`-`away_score`, with nothing
## special about the shot.
func plain(home_score: int, away_score: int, by_home: bool, after := 60.0) -> Array:
	return goal({"home_score": home_score, "away_score": away_score, "points": 1, "scorer_home": by_home}, after)


## What the booth says about a play, once the moment it waits has passed.
func play(kind: String, ctx: Dictionary = {}, forced := false) -> String:
	var picked := ann.call_play(kind, ctx, forced)
	for i in 6:
		ann._process(0.1)
	return picked


## The booth with nothing to say and some quiet behind it.
func hush(quiet := 5.0) -> void:
	ann.stop()
	ann._quiet_s = quiet


func run() -> void:
	while current_scene == null:
		await process_frame
	game = current_scene
	seed(612)
	await frames(8)

	ann = game.announcer
	# The booth's dice are loaded the same way every run. Another roll: -- --booth-seed=7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--booth-seed="):
			ann._rng.seed = int(arg.trim_prefix("--booth-seed="))
	var hud: Hud = game.hud
	var sound: PondAudio = game.sound

	# ------------------------------------------- 1. Manifest & Voice bus --
	check(ann.line_count() >= 400, "manifest loads complete modular broadcast line bank (%d lines)" % ann.line_count())
	check(ann.rendered_count() == ann.line_count(),
		"all %d ElevenLabs voice clips are rendered and present (%d found)" % [ann.line_count(), ann.rendered_count()])
	var all_streams_ok := true
	for id: String in ann._lines.keys():
		var st := ann._load_stream(id)
		if st == null or st.get_length() < 0.5 or (st is AudioStreamMP3 and (st as AudioStreamMP3).loop):
			all_streams_ok = false
			break
	check(all_streams_ok, "every rendered broadcast clip imports cleanly as non-looping AudioStreamMP3 (> 0.5s)")
	var voice_bus := AudioServer.get_bus_index(BroadcastAnnouncer.VOICE_BUS)
	check(voice_bus > 0 and AudioServer.get_bus_send(voice_bus) == &"Master",
		"Voice bus routes straight to Master (bypassing Ice pause/replay filter)")
	check(ann.orphan_lines().is_empty(), "every line in the manifest is a take of a call the booth makes %s" % [ann.orphan_lines()])
	check(ann.silent_calls().is_empty(), "every call the booth makes has a line to say %s" % [ann.silent_calls()])
	var scores_ok := ann._score_line(9, 0) == "" and ann._score_line(8, 8) == ""
	for high in range(1, 9):
		for low in high:
			scores_ok = scores_ok and ann._score_line(high, low) == "score_%dto%d" % [high, low] \
				and ann._score_line(low, high) == "score_%dto%d" % [high, low]
	for level in range(1, 8):
		scores_ok = scores_ok and ann._score_line(level, level) == "score_tied%d" % level
	check(scores_ok, "the booth can read out every score up to eight goals, whoever leads")
	var fits := true
	var pairs_ok := true
	for id: String in ann._lines.keys():
		var line: Dictionary = ann._lines[id]
		fits = fits and str(line["text"]).length() <= 120 and ann._speakers.has(line["speaker"])
		if id.begins_with("banter_q_"):
			var reply := id.replace("banter_q_", "banter_a_")
			pairs_ok = pairs_ok and line["speaker"] == "dave" and ann._lines.has(reply) and ann._lines[reply]["speaker"] == "gordy"
	check(fits, "every line is short enough for its caption and spoken by somebody in the booth")
	check(pairs_ok, "every question Dave asks in a quiet stretch has Gordy's answer")

	# Takes of a call come round in a shuffled order, none twice in a pass.
	var takes: Array = ann._stems["banter"]
	var heard := {}
	var back_to_back := false
	var before := ""
	for i in takes.size() * 3:
		var id := ann._take("banter")
		back_to_back = back_to_back or id == before
		before = id
		if i < takes.size():
			heard[id] = true
	check(takes.size() >= 12 and heard.size() == takes.size() and not back_to_back,
		"all %d takes of a call are heard before any repeats, and never the same one twice running" % takes.size())
	check(ann._take("no_such_call") == "" and BroadcastAnnouncer.stem_of("goal_tie_2") == "goal_tie"
		and BroadcastAnnouncer.stem_of("special_cold_snap") == "special_cold_snap" and BroadcastAnnouncer.stem_of("score_3to1") == "score_3to1",
		"a take is told from its call by the number on the end of its name")

	# ------------------------------------------- 2. Global RNG isolation --
	seed(424242)
	var expected_r := randi()
	seed(424242)
	ann.call_pregame({"pond_id": Pond.Id.NOKOMIS, "home_club": 0})
	ann.call_goal({"one_timer": true, "home_score": 1, "away_score": 0, "points": 1, "scorer_home": true})
	ann.call_midgame(2, 2)
	hush()
	ann.call_play("steal", {"home": true})
	for i in 80:
		ann.tick_play(0.5, {"home_score": 1, "away_score": 0, "clock": 150.0, "length": 180.0, "pond_id": Pond.Id.NOKOMIS})
	ann.call_recap({"home_score": 4, "away_score": 2, "home_shots": 14})
	check(randi() == expected_r, "announcer uses private RNG and never perturbs global randi()")

	# ------------------------------------- 3. Dynamic pregame stitchers --
	ann.call_pregame({"pond_id": Pond.Id.BEMIDJI, "home_club": 0})
	var seq := stems(ann.last_sequence())
	check(seq.size() == 3 and seq[0] == "intro_solo_pond" and seq[2] == "color_intro_snow",
		"solo pond game on Lake Bemidji stitches pond opener + snow color line")

	ann.call_pregame({"arcade": true, "pond_id": Pond.Id.GULL, "home_club": 1})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_solo_arcade" and seq[2] == "color_intro_arcade",
		"solo arcade game stitches arcade opener + arcade color line")

	ann.call_pregame({"local_coop": true, "pond_id": Pond.Id.NOKOMIS, "home_club": 0})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_coop_same" and seq[2] == "color_intro_coop",
		"local co-op same-side stitches co-op opener + co-op color line")

	ann.call_pregame({"local_vs": true, "pond_id": Pond.Id.NOKOMIS, "home_club": 0})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_coop_vs" and seq[2] == "color_intro_vs",
		"local head-to-head stitches rivalry opener + couch vs color line")

	ann.call_pregame({"online": true, "online_players": 4, "pond_id": Pond.Id.ISLES, "home_club": 2})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_online_full" and seq[2] == "color_intro_online",
		"4-player online lobby stitches packed online intro + online color line")

	ann.call_pregame({"cup_stage": 0, "pond_id": Pond.Id.DULUTH, "home_club": 0})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_cup_qf" and seq[2] == "color_intro_cup",
		"Warming House Cup Quarterfinal stitches QF opener + tournament color")

	ann.call_pregame({"cup_stage": 1, "pond_id": Pond.Id.GULL, "home_club": 0})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_cup_sf" and seq[2] == "color_intro_cup",
		"Warming House Cup Semifinal stitches SF opener + tournament color")

	ann.call_pregame({"cup_stage": 2, "pond_id": Pond.Id.NOKOMIS, "home_club": 0})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_cup_final" and seq[2] == "color_intro_final",
		"Warming House Cup Final stitches Cup Final opener + high-stakes color")

	ann.call_pregame({"career_league": 2, "career_stage": Career.Stage.SEASON, "pond_id": Pond.Id.GUNFLINT, "home_club": 8})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_career_state" and seq[1] == "club_custom" and seq[2] == "color_intro_career",
		"Career State League with custom club spotlights custom club + league stakes")

	ann.call_pregame({"career_league": 1, "career_stage": Career.Stage.FINAL, "pond_id": Pond.Id.NOKOMIS, "home_club": 0})
	seq = stems(ann.last_sequence())
	check(seq[0] == "intro_career_final" and seq[2] == "color_intro_final",
		"Career League Final stitches championship opener + final color")

	# The middle line is the pond or either club, and the openers vary.
	var middles := {}
	var openers := {}
	for i in 40:
		ann.call_pregame({"pond_id": Pond.Id.DULUTH, "home_club": 3, "away_club": 7})
		middles[stems(ann.last_sequence())[1]] = true
		openers[ann.last_sequence()[0]] = true
	check(middles.size() == 3 and middles.has("pond_duluth") and middles.has("club_pines") and middles.has("club_iron"),
		"the introduction turns to the pond, the home club or the visitors %s" % [middles.keys()])
	check(openers.size() == ann._stems["intro_solo_pond"].size() and openers.size() >= 4,
		"every take of the opening line is used (%d)" % openers.size())

	# --------------------------------------- 4. Goal & midgame stitchers --
	ann.begin_game()
	check(goal({"long_double": true, "home_score": 2, "away_score": 0, "points": 2, "scorer_home": true})[0] == "goal_long_double",
		"long-shot double calls goal_long_double")

	# Cooldown blocks immediate goal spam, but the booth still knows the score.
	check(not ann.call_goal({"cannon": true, "home_score": 3, "away_score": 0, "points": 1, "scorer_home": true})
		and ann._score_home == 3, "goal cooldown prevents back-to-back voice spam")

	check(goal({"cannon": true, "home_score": 4, "away_score": 0, "points": 1, "scorer_home": true})[0] == "goal_cannon",
		"cannon shot calls goal_cannon")

	ann.begin_game()
	var shots := [
		goal({"one_timer": true, "home_score": 1, "away_score": 0, "points": 1, "scorer_home": true})[0],
		goal({"walkin": true, "home_score": 2, "away_score": 0, "points": 1, "scorer_home": true})[0],
		goal({"loose": true, "home_score": 3, "away_score": 0, "points": 1, "scorer_home": true})[0],
		goal({"feet": 82.0, "speed": 21.0, "home_score": 4, "away_score": 0, "points": 1, "scorer_home": true})[0],
		goal({"feet": 30.0, "speed": 31.0, "home_score": 5, "away_score": 0, "points": 1, "scorer_home": true})[0],
	]
	check(shots == ["goal_onetimer", "goal_walkin", "goal_loose", "goal_distance", "goal_blast"],
		"a one-timer, a walk-in, a loose puck, a long shot and a hard one each get their own call %s" % [shots])

	# A game told goal by goal: 1-0, 1-1, 1-2, 1-3, 2-3, 3-3, 4-3.
	ann.begin_game()
	var story := [plain(1, 0, true)[0], plain(1, 1, false)[0], plain(1, 2, false)[0]]
	var padded: String = plain(1, 3, false)[0]
	story.append_array([plain(2, 3, true)[0], plain(3, 3, true)[0], plain(4, 3, true)[0]])
	check(story == ["goal_opening", "goal_tie", "goal_lead", "goal_closer", "goal_comeback", "goal_comeback_lead"]
		and padded == "goal_run",
		"the first goal, a tying goal, a go-ahead goal, one back and a comeback are each called for what they are %s" % [story])
	ann.call_recap({"home_score": 4, "away_score": 3})
	check(stems(ann.last_sequence()) == ["recap_comeback", "recap_color_comeback"],
		"a game won from two goals down is remembered as a comeback")

	# Three straight, two in a hurry, a rout, and one back from a long way off.
	ann.begin_game()
	plain(1, 0, true)
	var second: String = plain(2, 0, true)[0]
	var streak := [plain(3, 0, true)[0], plain(4, 0, true, 5.0)[0], plain(5, 0, true)[0]]
	var far_back: String = plain(5, 1, false)[0]
	check(streak == ["goal_run", "goal_quick_two", "goal_blowout"] and far_back in ["goal_chip", "goal_snipe"]
		and second in ["goal_pad", "goal_snipe"],
		"three straight, two in a hurry and a rout are called as the lead grows %s" % [streak])

	# Goals traded in a hurry are answers.
	ann.begin_game()
	plain(1, 0, true)
	var reply_tie: String = plain(1, 1, false, 6.0)[0]
	var reply_lead: String = plain(2, 1, true, 6.0)[0]
	check(reply_tie in ["goal_tie", "goal_answer"] and reply_lead == "goal_answer",
		"a goal straight after one at the other end is called as an answer")

	# Late goals, and the game they win.
	ann.begin_game()
	plain(1, 0, true)
	var late_tie: String = goal({"home_score": 1, "away_score": 1, "points": 1, "scorer_home": false, "clock": 21.0, "length": 180.0})[0]
	var late_lead: String = goal({"home_score": 2, "away_score": 1, "points": 1, "scorer_home": true, "clock": 6.0, "length": 180.0})[0]
	check(late_tie == "goal_late_tie" and late_lead == "goal_late_lead", "a goal in the last half minute is called as a late one")
	ann.call_recap({"home_score": 2, "away_score": 1})
	check(stems(ann.last_sequence())[0] == "recap_late", "a game won in the last seconds is remembered that way")
	check(goal({"home_score": 2, "away_score": 2, "points": 1, "scorer_home": false, "clock": 20.0, "length": 60.0})[0] != "goal_late_tie",
		"a game too short to have a last minute has no late goals")

	# The overtime winner stands alone: the recap follows it at once.
	ann.begin_game()
	plain(1, 0, true)
	plain(1, 1, false)
	check(goal({"home_score": 1, "away_score": 2, "points": 1, "scorer_home": false, "overtime": true}) == ["goal_ot_winner"],
		"the overtime winner gets a call of its own")

	# A machine drawing somebody else's game may only be told the score.
	ann.begin_game()
	goal({"home_score": 0, "away_score": 1, "points": 1})
	var guessed_away := ann._last_goal_side == -1
	goal({"home_score": 1, "away_score": 1, "points": 1})
	check(guessed_away and ann._last_goal_side == 1 and stems(ann.last_sequence())[0] == "goal_tie",
		"told only the score, the booth works out who scored")

	# Whatever is said about a goal, it is Dave first, Gordy last if at all,
	# and any score read out is the right one.
	var shape_ok := true
	var saw_score := false
	var saw_tag := false
	var saw_gordy := false
	var lengths := {}
	for round in 12:
		ann.begin_game()
		var h := 0
		var a := 0
		for n in 8:
			var by_home := (n * 7 + round * 3) % 5 < 3
			if by_home:
				h += 1
			else:
				a += 1
			var how := {"home_score": h, "away_score": a, "points": 1, "scorer_home": by_home}
			if (n + round) % 3 == 0:
				how[["one_timer", "walkin", "loose"][(n + round) % 9 / 3]] = true
			goal(how, 9.0 + float((n * 11 + round * 5) % 40))
			var said := ann.last_sequence()
			lengths[said.size()] = true
			shape_ok = shape_ok and said.size() >= 1 and said.size() <= 3 and ann._lines[said[0]]["speaker"] == "dave"
			for i in said.size():
				var id: String = said[i]
				var gordy: bool = ann._lines[id]["speaker"] == "gordy"
				saw_gordy = saw_gordy or gordy
				shape_ok = shape_ok and (not gordy or i == said.size() - 1) and (i == 0 or not id.begins_with("goal_"))
				if id.begins_with("score_"):
					saw_score = true
					shape_ok = shape_ok and id == ann._score_line(h, a)
				saw_tag = saw_tag or id.begins_with("tag_")
	check(shape_ok and saw_score and saw_tag and saw_gordy and lengths.size() == 3,
		"a goal call is Dave's call, sometimes a short line or the score, sometimes Gordy to finish")

	ann.stop()
	ann.call_midgame(2, 2)
	seq = stems(ann.last_sequence())
	check(seq.size() == 2 and seq[0] == "mid_tied" and seq[1] in ["color_mid", "score_tied2"],
		"halfway check-in calls tied match state + Gordy color or the score")

	ann.stop()
	ann.call_final_minute(3, 2)
	var close_minute: String = stems(ann.last_sequence())[0]
	ann.stop()
	ann.call_final_minute(2, 2)
	var tied_minute: String = stems(ann.last_sequence())[0]
	ann.stop()
	ann.call_final_minute(5, 1)
	check(close_minute == "clock_one_min_close" and tied_minute == "clock_one_min_tied"
		and stems(ann.last_sequence())[0] == "clock_one_min_lead",
		"the final-minute call depends on whether it is tied, close or settled")

	ann.call_overtime()
	check(stems(ann.last_sequence()) == ["ot_start", "color_ot"], "overtime stitches Dave + Gordy sudden-death call")

	# ------------------------------------ 4b. Calls between the goals --
	ann.begin_game()
	hush()
	check(play("post") == "post" and stems(ann.last_sequence())[0] == "post_clang", "a shot off the post gets a call")
	hush()
	check(play("post") == "", "the same thing is not called twice in a row")
	check(play("bighit") == "", "two calls between goals are kept apart")
	ann._play_s += 8.0
	check(play("bighit") == "bighit" and stems(ann.last_sequence())[0] == "arcade_bighit", "a big hit gets a call")
	ann._play_s += 60.0
	var busy_with := ann.last_sequence()
	check(play("post") == "post" and ann.last_sequence() == busy_with,
		"a booth that is already talking lets a play go by, but the pick still stands for the other machines")
	hush(1.0)
	ann._play_s += 60.0
	check(play("post") == "post" and ann.last_sequence() == busy_with and not ann.has_active_line(),
		"the booth takes a breath after a line before calling a play")
	# A puck that goes in off the post is a goal, not a near miss.
	ann.begin_game()
	hush()
	var off_the_post := ann.call_play("post")
	check(off_the_post == "post" and ann.busy() and not ann.has_active_line()
		and plain(1, 0, true, 0.0)[0] == "goal_opening" and ann.last_sequence().size() >= 1 and not ann._held.size(),
		"a shot that goes in off the post is called as a goal and nothing else")
	for i in 8:
		ann._process(0.1)
	check(stems(ann.last_sequence())[0] == "goal_opening", "and the near miss is not called after it")
	# Gordy's replies to a play are not heard twice in a game.
	ann.begin_game()
	var replies := []
	for i in 40:
		hush()
		play("block", {}, true)
		if ann.last_sequence().size() == 2:
			replies.append(ann.last_sequence()[1])
	check(replies.size() == ann._stems["color_block"].size(), "Gordy says each of his lines about a block once a game %s" % [replies])
	hush()
	check(play("snow", {}, true) == "snow" and stems(ann.last_sequence())[0] == "snow",
		"a call passed on by an online host is made whatever the odds")
	hush()
	check(play("nonsense", {}, true) == "" and play("gain", {}, true) == "" and not ann.has_active_line(),
		"a call the booth does not know is ignored")

	# The last seconds of regulation are left to the countdown.
	ann.begin_game()
	ann.tick_play(3.0, {"clock": 6.0, "length": 180.0})
	hush()
	var in_countdown := play("post") == "" and play("steal", {}, true) == "" and not ann.busy()
	ann.tick_play(3.0, {"clock": 0.0, "length": 180.0, "overtime": true})
	hush()
	check(in_countdown and play("post") == "post", "nothing between goals is called in the last seconds, but overtime has no last seconds")

	# Shot after shot without a goal, and pass after pass, are noticed.
	ann.begin_game()
	hush()
	var built := []
	for i in 3:
		built.append(play("shot", {"home": true}))
	play("shot", {"home": false})
	for i in 3:
		built.append(play("shot", {"home": true}))
	check(built == ["", "", "", "", "", ""] and play("shot", {"home": true}) == "pressure"
		and stems(ann.last_sequence())[0] == "pressure", "four shots in a row from one club is called as pressure")
	ann.begin_game()
	hush()
	built = []
	for i in 3:
		built.append(play("pass", {"home": false}))
	play("gain", {"home": true})
	for i in 3:
		built.append(play("pass", {"home": false}))
	check(built == ["", "", "", "", "", ""] and play("pass", {"home": false}) == "passing"
		and stems(ann.last_sequence())[0] == "passing", "four passes in a row from one club is called as puck movement")

	# A special is called by its own name most of the time.
	var named := {}
	for title: String in Arcade.NAMES:
		for i in 10:
			hush()
			play("special", {"title": title}, true)
			named[stems(ann.last_sequence())[0]] = true
	check(named.size() == Arcade.NAMES.size() + 1 and named.has("arcade_special") and named.has("special_cold_snap"),
		"each of the %d specials has a call of its own" % Arcade.NAMES.size())

	# ------------------------------------- 4c. Filling the quiet stretches --
	var quiet := {"home_score": 0, "away_score": 0, "clock": 150.0, "length": 180.0, "overtime": false,
		"pond_id": Pond.Id.DULUTH, "arcade": false}
	ann.begin_game()
	ann.stop()
	var first_at := -1.0
	var spoken := []
	var twice := false
	var broken_pair := false
	var droughts := 0
	# Long enough for the booth to get through everything it has for this game.
	for i in 4000:
		var started := ann.tick_play(0.5, quiet)
		if started == "":
			continue
		if first_at < 0.0:
			first_at = ann._play_s
		for id: String in ann.last_sequence():
			twice = twice or id in spoken
			spoken.append(id)
		if started.begins_with("banter_q_"):
			broken_pair = broken_pair or ann.last_sequence() != [started, started.replace("banter_q_", "banter_a_")]
		droughts += int(started.begins_with("drought"))
		ann.stop()
	var kinds := {}
	for id: String in spoken:
		kinds[BroadcastAnnouncer.stem_of(id)] = true
	check(first_at >= 18.0 and first_at <= 27.0, "the booth lets a game breathe before filling the quiet (%.1f s)" % first_at)
	check(spoken.size() >= 10 and not twice, "nothing said to fill a quiet stretch is heard twice in a game (%d lines)" % spoken.size())
	check(not broken_pair and kinds.has("banter_q") and kinds.has("banter_a"), "a question from Dave is followed by Gordy's answer")
	check(droughts == 1 and kinds.has("drought_scoreless") and not kinds.has("drought"),
		"a long spell with no goals at all is remarked on once")
	check(kinds.has("banter_duluth") and kinds.has("banter") and not kinds.has("banter_arcade") and not kinds.has("banter_nokomis")
		and not kinds.has("banter_tied"), "the talk is about the pond being played on and the rules in force %s" % [kinds.keys()])

	ann.begin_game()
	plain(1, 0, true)
	ann.stop()
	quiet["home_score"] = 1
	quiet["arcade"] = true
	kinds = {}
	var said_in_all := 0
	for i in 4000:
		var started := ann.tick_play(0.5, quiet)
		if started != "":
			kinds[BroadcastAnnouncer.stem_of(started)] = true
			said_in_all += ann.last_sequence().size()
			ann.stop()
	check(kinds.has("banter_close") and kinds.has("banter_arcade") and kinds.has("drought") and not kinds.has("drought_scoreless"),
		"the talk follows the score, and arcade rules get a mention in an arcade game %s" % [kinds.keys()])
	var on_offer := 1
	for stem: String in ["banter", "banter_q", "banter_a", "banter_duluth", "banter_arcade", "banter_close"]:
		on_offer += (ann._stems[stem] as Array).size()
	check(said_in_all == on_offer, "a booth that runs out of things to say goes quiet instead of repeating itself (%d of %d)" % [said_in_all, on_offer])

	# Nothing is started while a line is playing, or right before a set call.
	ann.begin_game()
	ann.call_midgame(1, 1)
	var over_talk := false
	for i in 200:
		over_talk = over_talk or ann.tick_play(0.5, quiet) != ""
	check(not over_talk and ann._quiet_s == 0.0, "the booth does not talk over itself")
	ann.begin_game()
	ann.stop()
	quiet["clock"] = 96.0
	var stepped_on := false
	for i in 200:
		stepped_on = stepped_on or ann.tick_play(0.5, quiet) != ""
	quiet["clock"] = 64.0
	for i in 200:
		stepped_on = stepped_on or ann.tick_play(0.5, quiet) != ""
	check(not stepped_on, "the quiet before the halfway and final-minute calls is left for them")

	# The last half minute of a close game, once.
	ann.begin_game()
	ann.stop()
	quiet["clock"] = 29.0
	var pushes := []
	for i in 30:
		var started := ann.tick_play(0.5, quiet)
		if started != "":
			pushes.append(BroadcastAnnouncer.stem_of(started))
			ann.stop()
	check(pushes == ["clock_late"], "a close game gets one call for the last push %s" % [pushes])
	ann.begin_game()
	ann.stop()
	quiet["home_score"] = 4
	pushes = []
	for i in 30:
		pushes.append(ann.tick_play(0.5, quiet))
	check(pushes.count("") == pushes.size(), "a game that is settled gets none")

	# Overtime that will not end.
	ann.begin_game()
	ann.call_overtime()
	ann.stop()
	quiet["overtime"] = true
	pushes = []
	for i in 300:
		var started := ann.tick_play(0.5, quiet)
		if started != "":
			pushes.append(BroadcastAnnouncer.stem_of(started))
			ann.stop()
	check(pushes == ["ot_long"] and ann._ot_s >= 40.0, "a long overtime is remarked on once, and nothing else is")

	# ------------------------------------- 5. Between-game & recap calls --
	var cup := Cup.new(0)
	ann.call_between_cup(cup)
	check(stems(ann.last_sequence()) == ["between_cup_qf", "color_between"], "Cup QF bracket triggers between_cup_qf")
	cup.stage = 2
	ann.call_between_cup(cup)
	check(stems(ann.last_sequence())[0] == "between_cup_final", "Cup Final bracket triggers between_cup_final")
	cup.champion = 0
	cup.eliminated = false
	ann.call_between_cup(cup)
	check(stems(ann.last_sequence()) == ["between_cup_champ"], "Winning the Warming House Cup triggers champion celebration")

	var career := Career.begin(0, 0)
	ann.call_between_career(career)
	check(stems(ann.last_sequence())[0] == "between_career_open", "Fresh career standings triggers season opener line")
	career.stage = Career.Stage.SEMIFINAL
	ann.call_between_career(career)
	check(stems(ann.last_sequence())[0] == "between_career_sf", "Career playoff semifinal triggers SF bracket call")
	career.stage = Career.Stage.DONE
	career.league = 1
	ann.call_between_career(career)
	var season_end: String = stems(ann.last_sequence())[0]
	check(season_end == ("between_career_done_down" if career.relegated() else ("between_career_done_up" if career.promoted() else "between_career_done_stay")),
		"the end of a season is called for what it brought (%s)" % season_end)

	ann.begin_game()
	ann.call_recap({"home_score": 3, "away_score": 0, "home_passes": 10, "home_completed": 8})
	check(stems(ann.last_sequence()) == ["recap_shutout", "recap_color_passing"],
		"shutout with high pass accuracy stitches shutout + tape-to-tape color recap")

	ann.call_recap({"home_score": 5, "away_score": 4, "overtime": true, "online": true})
	check(stems(ann.last_sequence()) == ["recap_ot_win", "recap_color_online"],
		"online OT thriller stitches OT recap + online rematch sign-off")

	ann.call_recap({"home_score": 6, "away_score": 2, "arcade": true, "hits": 5})
	check(stems(ann.last_sequence()) == ["recap_shootout", "recap_color_physical"],
		"high-scoring physical Arcade match stitches barnburner + physical sign-off")

	ann.call_recap({"home_score": 1, "away_score": 4, "player_lost": true})
	check(stems(ann.last_sequence()) == ["recap_defeat", "recap_color_defeat"], "a game lost to the computer gets a kind word")
	ann.call_recap({"home_score": 7, "away_score": 1})
	check(stems(ann.last_sequence()) == ["recap_blowout", "recap_color_blowout"], "a rout is called a rout")
	ann.call_recap({"home_score": 4, "away_score": 2, "arcade": true, "doubles": 2})
	check(stems(ann.last_sequence())[1] == "recap_color_doubles", "long shots for two are what Gordy remembers of an arcade game")
	ann.call_recap({"home_score": 3, "away_score": 2, "home_steals": 6})
	check(stems(ann.last_sequence()) == ["recap_thriller", "recap_color_steals"], "a game won on takeaways is remembered for them")
	ann.call_recap({"home_score": 2, "away_score": 4, "home_shots": 11, "away_shots": 6})
	check(stems(ann.last_sequence())[1] == "recap_color_outshot", "a club that was outshot and won gets its due")
	ann.call_recap({"home_score": 3, "away_score": 2, "overtime": true})
	check(stems(ann.last_sequence()) == ["recap_ot_win", "recap_color_ot"], "an overtime game is remembered for the overtime")

	# -------------------------- 6. Live match, chyron, ducking & 0% mute --
	ann.stop()
	ann._last_cat_ms.clear()
	game._start(game.Mode.GAME)
	await frames(8)
	check(ann.is_speaking() and hud.chyron_visible() and hud.chyron_text() != "",
		"starting a live match triggers pregame broadcast and displays HUD chyron")
	check(sound.voice_ducking, "active announcer engages PondAudio voice ducking")

	# Halfway & final-minute triggers inside _game_tick.
	game._drop_puck()
	ann.stop()

	# The match keeps the booth's clock, and tells it what happens on the ice.
	var played: float = ann._play_s
	await frames(30)
	check(ann._play_s > played + 0.3 and ann._play_s < played + 0.7 and ann._quiet_s > 0.3,
		"the booth follows a live game as it is played")
	hush()
	game._on_puck_banked(20.0, true)
	for i in 6:
		ann._process(0.1)
	check(stems(ann.last_sequence())[0] == "post_clang" and ann.is_speaking(), "a hard shot off the post in a live game gets its call")
	hush()
	game.phase = game.Phase.GOAL
	game._on_puck_banked(20.0, true)
	game.phase = game.Phase.PLAY
	check(not ann.busy(), "nothing is called once the whistle has gone")

	# What an online host passes on is made into a call, with nothing taken on trust.
	hush()
	ann._last_cat_ms.clear()
	game.net_event(NetSession.Fx.BOOTH, ["goal", {"walkin": true, "home_score": 0, "away_score": 1, "points": 1,
		"scorer_home": false, "clock": 120.0, "length": 180.0, "speed": 0.0, "feet": 12.0, "overtime": false, "loose": false}])
	check(stems(ann.last_sequence())[0] == "goal_walkin" and ann._score_away == 1 and game._net_goal_called,
		"a goal the host's booth describes is called the same way on every machine")
	var after_host := ann.last_sequence()
	ann._last_cat_ms.clear()
	game.net_event(NetSession.Fx.GOAL, [Vector3(20.0, 0.0, 0.0)])
	check(ann.last_sequence() == after_host and not game._net_goal_called, "and it is called once, not twice")
	hush()
	game.net_event(NetSession.Fx.BOOTH, ["steal", {"home": true}])
	for i in 6:
		ann._process(0.1)
	check(stems(ann.last_sequence())[0] == "steal", "a play the host's booth picked is called on every machine")
	hush()
	game.net_event(NetSession.Fx.BOOTH, ["special", {"title": 7, "home_score": "nine", "speed": INF, "extra": [1, 2]}])
	game.net_event(NetSession.Fx.BOOTH, ["shout", {}])
	game.net_event(NetSession.Fx.BOOTH, [3, {}])
	game.net_event(NetSession.Fx.BOOTH, ["goal"])
	for i in 6:
		ann._process(0.1)
	var cleaned: Dictionary = game._net_booth({"cannon": 1, "home_score": 900, "away_score": -4, "speed": NAN, "feet": 50.0,
		"title": "COLD SNAP\n" + "x".repeat(200), "scorer_home": true, "junk": "x"})
	check(stems(ann.last_sequence())[0] == "arcade_special"
		and cleaned == {"home_score": 255, "away_score": 0, "feet": 50.0, "title": "COLD SNAP" + "x".repeat(15), "scorer_home": true},
		"nonsense from another machine is cut down to what a booth can use")
	hush()
	ann.begin_game()
	game.clock = 89.5
	await frames(4)
	check(game._called_halfway and ann.last_sequence()[0].begins_with("mid_"),
		"crossing halfway mark in regulation triggers halfway check-in")

	# A booth in the middle of a goal call is given a moment to finish it.
	ann.queue_sequence(["goal_tie_1", "color_goal_1"], 2, true)
	game.clock = 59.5
	await frames(4)
	var waited: bool = not game._called_one_min
	ann.stop()
	await frames(4)
	check(waited and game._called_one_min and ann.last_sequence()[0].begins_with("clock_one_min"),
		"crossing 60 seconds left triggers final-minute commentary, once the booth is free")
	game._called_one_min = false
	ann.queue_sequence(["goal_tie_1", "color_goal_1"], 2, true)
	game.clock = 53.5
	await frames(4)
	check(game._called_one_min, "and it is not held back for long")

	# Post-game finish triggers dynamic recap on Results screen.
	game.home.score = 4
	game.away.score = 1
	game.home.shots = 15
	game._finish()
	await frames(4)
	check(game.menu.page == Clubhouse.Page.RESULTS and ann.is_speaking()
		and stems(ann.last_sequence())[0] == "recap_dominant" and hud.chyron_visible(),
		"finishing a match triggers dynamic post-game recap with visible chyron on Results")

	# Turning announcers to 0% silences booth, hides chyron, and suppresses future calls.
	ann.apply_volume(0.0)
	await frames(4)
	check(not ann.is_speaking() and not hud.chyron_visible() and not sound.voice_ducking,
		"setting announcers to 0% stops speech, hides chyron, and releases audio ducking")
	check(not ann.call_overtime() and not hud.chyron_visible(),
		"announcer volume at 0% suppresses new calls and captions")
	ann.apply_volume(1.0)

	print("ANNOUNCER REGRESSION failures=", failed)
	quit(1 if failed else 0)
