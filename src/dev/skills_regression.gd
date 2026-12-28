extends "res://src/dev/local_regression.gd"
## Input-level checks plus controlled drills for timing and puck physics.

func chord(code: Key) -> void:
	key(KEY_Z, true)
	await frames(2)
	await tap(code)
	key(KEY_Z, false)
	await frames(2)


func load_drill(type: SkillsRink.Drill) -> void:
	game.station = type
	game._start(game.Mode.TRAINING)
	await frames(6)


func run() -> void:
	while current_scene == null:
		await process_frame
	game = current_scene
	seed(68)
	await frames(15)
	await snap("title")
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(game.menu.page == Clubhouse.Page.PRACTICE, "practice hub opens")
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(game.menu.page == Clubhouse.Page.GUIDE, "field guide opens from practice")
	for i in 4:
		await snap("guide%d" % i)
		await tap(KEY_RIGHT)
	await tap(KEY_ESCAPE)
	await tap(KEY_UP)
	await tap(KEY_ENTER)
	check(game.menu.page == Clubhouse.Page.SKILLS, "skills menu opens")
	await snap("skills")
	check(game.roster.pro, "EA NHL Skill Stick is the default gamepad layout")
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	var toggled_classic: bool = not game.roster.pro
	await tap(KEY_LEFT)
	check(toggled_classic and game.roster.pro and game.roster.solo_role == SkateSkills.Role.SNIPER, "role and layout selection")
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	var h: Skater = game.human
	var p: Puck = game.puck
	check(game.training != null and h.shot_speed_max > 35, "sniper starts course")
	await snap("course")
	axis(0, JOY_AXIS_TRIGGER_LEFT, 1.0)
	axis(0, JOY_AXIS_LEFT_X, -1.0)
	await frames(25)
	check(h.skills.vision and h.velocity.x < -2 and h.facing().x > 0.9, "vision allows backwards skating")
	axis(0, JOY_AXIS_LEFT_X, 0)
	axis(0, JOY_AXIS_TRIGGER_LEFT, 0)
	await tap(KEY_R)
	h.skills.energy = 0.04
	key(KEY_SHIFT, true)
	key(KEY_D, true)
	await frames(12)
	check(h.skills.tired, "hustle exhausts the burst")
	key(KEY_SHIFT, false)
	key(KEY_D, false)
	await frames(94)
	check(not h.skills.tired and h.skills.energy > 0.42, "release to recover stamina")
	await tap(KEY_R)
	key(KEY_D, true)
	await frames(22)
	check(h.velocity.x > 4.0, "burst from standstill")
	key(KEY_S, true)
	await frames(5)
	check(absf(h.skills.crossover) > 0.2, "turn starts crossover")
	key(KEY_S, false)
	key(KEY_D, false)
	var rang := [0, 0, 0]
	var gates_left: int = SkillsRink.PATH.size() - game.training.gate
	var heard: Array[String] = []
	var relay_was: Callable = game.sound.relay
	game.sound.relay = func(key: String, _gain: float, _pitch: float, _at: Vector3) -> void: heard.append(key)
	game.training.gate_cleared.connect(func(_number: int) -> void: rang[0] += 1)
	game.training.rep_finished.connect(func(won: bool, record: bool) -> void:
		rang[1] += int(won)
		rang[2] += int(record))
	for pos in SkillsRink.PATH:
		h.teleport(pos, PI/2)
		await frames()
	check(game.training.score == 1 and game.training.best < INF, "six gates complete timed lap")
	check(rang[0] == gates_left - 1 and rang[1] == 1 and rang[2] == 0 and "chime" in heard,
		"each gate ticks and the finished lap rings the chime (%d gates, %d laps)" % [rang[0], rang[1]])
	game.sound.relay = relay_was
	await tap(KEY_ESCAPE)
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(paused and game.menu.page == Clubhouse.Page.GUIDE, "field guide while paused")
	await tap(KEY_ESCAPE)
	await tap(KEY_UP)
	await tap(KEY_ENTER)
	check(game.mode == game.Mode.ATTRACT and not InputMap.has_action("solo_skill_shoot"), "release pro bindings at title")
	await load_drill(SkillsRink.Drill.HANDS)
	h = game.human
	var moves := {KEY_K: SkateSkills.Move.TOE, KEY_J: SkateSkills.Move.LEGS,
		KEY_L: SkateSkills.Move.SPIN, KEY_F: SkateSkills.Move.TUCK, KEY_C: SkateSkills.Move.KICK,
		KEY_SPACE: SkateSkills.Move.FAKE_SHOT, KEY_I: SkateSkills.Move.LOOSE}
	for code in moves:
		await tap(KEY_R)
		await chord(code)
		check(h.skills.move == moves[code], SkateSkills.NAMES[moves[code]])
		if code == KEY_L:
			await frames(18)
			await snap("spin")
		await frames(45)
		if code != KEY_I:
			check(h.puck == p, "keeps puck through " + SkateSkills.NAMES[moves[code]])
		else:
			check(p.state == Puck.State.FREE, "loose deke releases puck")
	await tap(KEY_R)
	h.scrape = 1.0
	h.velocity = Vector3(10, 0, 0)
	h.skills.start(h, SkateSkills.Move.SPIN)
	check(p.carrier == null and h.skills.note == "LOST EDGE", "unstable spin loses the puck")
	await tap(KEY_R)
	await tap(KEY_Z)
	check(h.skills.move == SkateSkills.Move.FAKE, "shoulder fake")
	await tap(KEY_R)
	key(KEY_J, true)
	await frames(12)
	await tap(KEY_SPACE)
	check(h.skills.shot == "BACKHAND", "off-side shot")
	key(KEY_J, false)
	for length in [3, 16, 40]:
		await tap(KEY_R)
		key(KEY_SPACE, true)
		await frames(length)
		key(KEY_SPACE, false)
		await frames()
		check(h.skills.shot == {3:"SNAP", 16:"WRIST", 40:"SLAP"}[length], "timed " + h.skills.shot)
	await load_drill(SkillsRink.Drill.PASSING)
	h = game.human
	await snap("give")
	axis(0, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(36)
	check(h.skills.pass_load > 0.9 and not h.intent_hustle, "skill stick RT charges")
	axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(3)
	check(p.pass_target == game.training.partner and p.velocity.length() > 21, "power pass")
	for i in 120:
		if p.pass_target == h:
			break
		await frames(1)
	check(p.pass_target == h, "winger returns the pass")
	await tap(KEY_SPACE)
	await frames(50)
	check(h.skills.shot == "ONE-TIMER" and game.home.shots == 1, "receive and fire once")
	await tap(KEY_R)
	await hit(0, JOY_BUTTON_RIGHT_SHOULDER)
	check(p.velocity.y > 1.0 and p.pass_target != null, "saucer rises")
	await frames(41)
	check(game.training._sent, "saucer received")
	await tap(KEY_R)
	await chord(KEY_T)
	check(p.pass_bank and p.pass_target != null, "bank pass selected")
	await frames(110)
	check(game.training._sent, "bank reaches winger")
	await tap(KEY_R)
	await tap(KEY_E)
	for i in 120:
		if p.pass_target == h:
			break
		await frames(1)
	await tap(KEY_E)
	await frames(41)
	check(game.home.passes >= 2 and h.skills.note == "ONE TOUCH", "queued one-touch return")
	await load_drill(SkillsRink.Drill.TARGETS)
	await snap("target")
	h = game.human
	key(KEY_Q, true)
	key(KEY_A, true)
	await frames(18)
	await tap(KEY_SPACE)
	check(p.velocity.x > 0 and h.velocity.x < 0, "shoot toward goal while retreating")
	key(KEY_Q, false)
	key(KEY_A, false)
	await tap(KEY_R)
	var goal: Goal = game.home.target_goal
	p.place(goal.to_global(Vector3(0.05, 0, Goal.MOUTH_OFFSET)))
	p.shoot(-goal.front_normal() * 22, h)
	await frames()
	check(game.training.score == 1 and game.training.attempts == 1, "lit pocket scores once")
	await load_drill(SkillsRink.Drill.DEFENSE)
	h = game.human
	await snap("defense")
	key(KEY_G, true)
	await frames()
	p.place(h.global_position + Vector3(1.4, 0, 0))
	p.shoot(Vector3.LEFT * 23, game.training.partner)
	await frames(5)
	check(game.training.score == 1, "block stops a shot")
	key(KEY_G, false)
	await tap(KEY_R)
	var foe: Skater = game.training.partner
	foe.teleport(h.global_position + Vector3(1.35, 0, 0.1), -PI/2)
	p.place(foe.get_blade_position())
	p.attach(foe)
	h.skills.contact(h, true)
	check(foe.skills.stick_lock > 0 and p.carrier == null, "lift strips exposed puck")
	await tap(KEY_R)
	foe.teleport(h.global_position + Vector3.RIGHT, -PI/2)
	h.velocity = Vector3(9,0,0)
	h.skills.contact(h, false)
	check(foe.skills.bumped > 0 and foe.velocity.x > 0, "shoulder pressure")
	await tap(KEY_R)
	foe.teleport(h.global_position + Vector3.RIGHT, -PI/2)
	p.place(foe.global_position + Vector3.RIGHT * 0.6)
	p.attach(foe)
	foe.skills.protect = true
	h.skills.contact(h, true)
	check(foe.puck == p and foe.skills.stick_lock == 0, "shield on far side defeats a lift")
	game._title()
	await frames()
	game._lobby()
	await hit(3, JOY_BUTTON_A)
	await hit(4, JOY_BUTTON_A)
	await hit(3, JOY_BUTTON_DPAD_DOWN)
	await hit(4, JOY_BUTTON_DPAD_UP)
	await snap("lobby")
	await tap(KEY_ENTER)
	await tap(KEY_UP)
	await tap(KEY_ENTER)
	await frames(82)
	h = game.human
	check(h.skills.role == SkateSkills.Role.PLAYMAKER and game.away.skaters[0].skills.role == SkateSkills.Role.TWO_WAY, "lobby roles apply per skater")
	for brain in game._brains:
		brain.stand_down()
	p.place(h.get_blade_position())
	p.attach(h)
	axis(3, JOY_AXIS_TRIGGER_RIGHT, 1)
	axis(4, JOY_AXIS_TRIGGER_LEFT, 1)
	await frames(11)
	check(h.skills.pass_held and not h.skills.vision and game.away.skaters[0].skills.vision and unique_controls(), "two independent Skill Stick pads")
	axis(3, JOY_AXIS_TRIGGER_RIGHT, 0)
	axis(4, JOY_AXIS_TRIGGER_LEFT, 0)
	await frames()
	check(game.home.passes == 1 and unique_controls(), "one pass across control transfer")
	# Test the gameplay give-and-go with the normal AI, without a drill helper.
	game._title()
	game.roster.pro = false
	game._start(game.Mode.GAME)
	game._drop_puck()
	h = game.human
	var mate: Skater = game.home.skaters[1]
	h.teleport(Vector3(-7, 0, 0), PI/2)
	mate.teleport(Vector3(0, 0, 0), -PI/2)
	for other in Skater.all:
		if other != h and other != mate:
			other.frozen = true
	p.place(h.get_blade_position())
	p.attach(h)
	await chord(KEY_E)
	check(game.human == h and p.pass_target == mate, "give-and-go leaves the passer in control")
	for i in 100:
		if p.pass_target == h:
			break
		await frames(1)
	check(game.human == h and p.pass_target == h and game.home.passes == 2, "CPU makes a return pass")
	p.place(h.global_position + Vector3.RIGHT * 0.2)
	p.velocity = Vector3.LEFT * 34
	p.pass_target = h
	h._pickup_cooldown = 0.0
	h._try_pickup()
	check(p.carrier == null and h.skills.note == "BOBBLE", "overpowered reception bobbles")
	var enemy: Skater = game.away.skaters[1]
	enemy.frozen = false
	p.place(enemy.get_blade_position())
	p.pass_target = h
	p.velocity = Vector3.RIGHT * 10
	enemy._try_pickup()
	check(p.carrier == enemy, "opponent can intercept intended pass")
	# EA NHL Skill Stick & realistic skating mechanics checks.
	game._title()
	game.roster.pro = true
	game._start(game.Mode.GAME)
	game._drop_puck()
	await frames(6)
	for brain in game._brains:
		brain.stand_down()
	h = game.human
	h.teleport(Vector3(-4, 0, 0), PI * 0.5)
	p.place(h.get_blade_position())
	p.attach(h)
	# 1. R3 triggers Fake Slap Shot with the puck.
	await hit(0, JOY_BUTTON_RIGHT_STICK)
	check(h.skills.move == SkateSkills.Move.FAKE_SHOT, "EA NHL R3 executes fake slap shot with puck")
	await frames(40)
	# 2. LB cancels a charged RT pass.
	p.place(h.get_blade_position())
	p.attach(h)
	axis(0, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(12)
	var was_charging_pass: bool = h.skills.pass_held
	await hit(0, JOY_BUTTON_LEFT_SHOULDER)
	axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(4)
	check(was_charging_pass and not h.skills.pass_held and h.puck == p, "EA NHL LB cancels a charged RT pass")
	# 3. Forehand RS curl-load wrist shot + flick up to shoot.
	axis(0, JOY_AXIS_RIGHT_X, 1.0)
	await frames(16)
	axis(0, JOY_AXIS_RIGHT_X, 0.0)
	axis(0, JOY_AXIS_RIGHT_Y, -1.0)
	await frames(4)
	axis(0, JOY_AXIS_RIGHT_Y, 0.0)
	check(p.carrier == null and h.skills.shot in ["WRIST", "SNAP"], "EA NHL RS curl-load wrist shot fires on flick up")
	# Keep loose puck clear of the goal so the following defensive & skating checks stay in live play.
	p.place(Vector3(-12, 0, -6))
	p.velocity = Vector3.ZERO
	# 4. Defense: RB + RS engages Defensive Skill Stick; LB blocks; RS flick launches directional body check.
	await frames(12)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER, true)
	axis(0, JOY_AXIS_RIGHT_X, 0.9)
	await frames(6)
	check(h.skills.dss and h.skills.defend.length() > 0.5, "EA NHL RB+RS sweeps Defensive Skill Stick")
	axis(0, JOY_AXIS_RIGHT_X, 0.0)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER, false)
	await frames(4)
	pad(0, JOY_BUTTON_LEFT_SHOULDER, true)
	await frames(4)
	check(h.skills.blocking, "EA NHL LB drops into shot block on defense")
	pad(0, JOY_BUTTON_LEFT_SHOULDER, false)
	await frames(4)
	axis(0, JOY_AXIS_RIGHT_X, 1.0)
	await frames(4)
	axis(0, JOY_AXIS_RIGHT_X, 0.0)
	check(h.skills.check_lunge > 0.05, "EA NHL RS flick on defense launches committed body check lunge")
	await frames(25)
	# 5. Open-hip Mohawk carving under LT Vision + sideways stride & hockey-stop cut-back burst.
	h.teleport(Vector3(-4, 0, 0), PI * 0.5)
	p.place(h.get_blade_position())
	p.attach(h)
	h.velocity = Vector3(5.0, 0.0, 2.5)
	axis(0, JOY_AXIS_TRIGGER_LEFT, 1.0)
	axis(0, JOY_AXIS_LEFT_Y, 1.0)
	await frames(22)
	check(absf(h.skills.mohawk) > 0.25, "Vision lateral carving engages open-hip Mohawk stance")
	axis(0, JOY_AXIS_LEFT_Y, 0.0)
	axis(0, JOY_AXIS_TRIGGER_LEFT, 0.0)
	await frames(6)
	h.velocity = Vector3(7.0, 0.0, 0.0)
	pad(0, JOY_BUTTON_B, true)
	await frames(24)
	pad(0, JOY_BUTTON_B, false)
	axis(0, JOY_AXIS_LEFT_X, -1.0)
	await frames(6)
	check(h._cut_burst > 0.05, "hard hockey stop arms explosive cut-back burst out of the turn")
	axis(0, JOY_AXIS_LEFT_X, 0.0)

	game._title()
	game._start(game.Mode.FREE_SKATE)
	await frames(6)
	h = game.human
	p.place(h.get_blade_position())
	p.attach(h)
	await hit(0, JOY_BUTTON_A)
	check(h.skills.brace > 0.0 and not h.intent_brake, "A braces without braking")
	pad(0, JOY_BUTTON_LEFT_STICK)
	axis(0, JOY_AXIS_RIGHT_X, 1.0)
	await frames(5)
	check(h.skills.protect and not h.intent_hustle, "hustle and sideways stick shields the puck")
	pad(0, JOY_BUTTON_LEFT_STICK, false)
	axis(0, JOY_AXIS_RIGHT_X, 0.0)
	await frames(10)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER)
	await frames(6)
	check(p.carrier == h, "bumper waits for a possible dump")
	axis(0, JOY_AXIS_RIGHT_Y, -1.0)
	await frames(2)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER, false)
	axis(0, JOY_AXIS_RIGHT_Y, 0.0)
	check(h.skills.shot == "FLIP" and p.velocity.y > 4, "bumper then stick up dumps instead of saucer passing")
	await frames(5)
	p.place(Vector3(-9, 0, -6))
	axis(0, JOY_AXIS_RIGHT_Y, 1.0)
	await frames(10)
	check(h.skills.check_lunge == 0.0, "a full pull back loads without a backward hit")
	axis(0, JOY_AXIS_RIGHT_Y, -1.0)
	await frames(3)
	check(h.skills.check_lunge > 0.0 and h.skills.check_power > 1.0, "up completes a loaded shoulder check")
	axis(0, JOY_AXIS_RIGHT_Y, 0.0)
	await frames(12)
	# Holding B to body check on defense must not brake against its own forward lunge.
	h.teleport(Vector3(-4, 0, 0), PI * 0.5)
	h.velocity = Vector3(5.0, 0.0, 0.0)
	p.place(Vector3(-12, 0, -6))
	pad(0, JOY_BUTTON_B, true)
	await frames(4)
	check(h.skills.check_lunge > 0.05 and h._braking == 0.0 and h.velocity.x > 6.0,
		"B body check lunges cleanly without braking against itself")
	pad(0, JOY_BUTTON_B, false)
	await frames(32)
	# Holding RB charges saucer pass power higher than a quick tap.
	h.teleport(Vector3(-4, 0, 0), PI * 0.5)
	p.place(h.get_blade_position())
	p.attach(h)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER, true)
	await frames(2)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER, false)
	await frames(2)
	var quick_saucer := p.velocity.length()
	p.place(h.get_blade_position())
	p.attach(h)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER, true)
	await frames(22)
	pad(0, JOY_BUTTON_RIGHT_SHOULDER, false)
	await frames(2)
	check(p.velocity.length() > quick_saucer + 2.0 and p.velocity.y > 1.0,
		"holding RB charges stronger saucer pass than a quick tap (%.1f vs %.1f)" % [p.velocity.length(), quick_saucer])
	await frames(10)
	# Solo Skill Stick binds joypad controls to all connected devices (-1).
	check(InputMap.action_get_events("solo_skill_pad_rt").any(func(e: InputEvent) -> bool: return e.device == -1),
		"solo Skill Stick accepts any connected gamepad slot")
	h.teleport(Vector3.ZERO, 0.0)
	p.place(h.get_blade_position())
	p.attach(h)
	# A partial pull should stay there and never time out or fire. Deepen it
	# without releasing and move back through neutral to lower the stick.
	axis(0, JOY_AXIS_RIGHT_Y, 0.70)
	await frames(52)
	var partial := h.charge
	await frames(70)
	check(h.slap_wind and p.carrier == h and partial > 0.3 and partial < 0.75 and is_equal_approx(h.charge, partial),
		"holding a partial pull keeps the same windup (%.2f)" % partial)
	axis(0, JOY_AXIS_RIGHT_Y, 1.0)
	await frames(55)
	check(h.slap_wind and h.charge == 1.0 and p.carrier == h, "a deeper pull winds fully without firing")
	axis(0, JOY_AXIS_RIGHT_Y, 0.0)
	await frames(24)
	check(not h.is_charging() and not h.striking() and p.carrier == h, "resting at neutral lowers the stick without shooting")
	axis(0, JOY_AXIS_RIGHT_Y, 1.0)
	await frames(4)
	axis(0, JOY_AXIS_RIGHT_Y, -1.0)
	await frames(2)
	check(h.striking() and p.carrier == h, "fast down-up commits a compact slap shot")
	await frames(8)
	check(h.skills.shot == "SLAP" and p.carrier == null and h.skills.check_lunge == 0, "holding the release cannot launch an extra check")
	axis(0, JOY_AXIS_RIGHT_Y, 0.0)
	await frames()
	# The same seat can switch back to Classic in the middle of a skate.
	game.locker.controls.cycle(1)
	game._apply_controls()
	check(h.player.prefix == "" and not h.player.pro and not InputMap.has_action("solo_skill_shoot"), "changing to Classic releases the old solo bindings")
	game.locker.controls.cycle(1)
	game._apply_controls()
	p.place(h.get_blade_position())
	p.attach(h)
	pad(0, JOY_BUTTON_A)
	await frames(5)
	check(h.skills.pass_held and not h.intent_brake, "Hybrid A charges the pass")
	pad(0, JOY_BUTTON_A, false)
	await frames()
	game.locker.controls.cycle(1)
	game._apply_controls()
	p.place(h.get_blade_position())
	p.attach(h)
	axis(0, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(5)
	check(h.is_charging() and not h.skills.pass_held, "Bumper RT loads the shot")
	axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames()
	game.locker.controls.cycle(1)
	game._apply_controls()
	p.place(h.get_blade_position())
	p.attach(h)
	axis(0, JOY_AXIS_LEFT_Y, 1.0)
	await frames(5)
	check(h.slap_wind and h.intent_move.is_zero_approx(), "Southpaw pulls the left stick down to wind up")
	axis(0, JOY_AXIS_LEFT_Y, 0.0)

	await check_assists()
	print("SKILLS REGRESSION failures=", failed)
	quit(int(failed > 0))


func check_assists() -> void:
	game._title()
	game.locker.controls.reset_pad()
	game._apply_controls()
	await frames()
	var p: Puck = game.puck
	var settings := Controls.live
	for rules in [0, 1]:
		game._rules = rules
		game._start(game.Mode.GAME)
		game._drop_puck()
		for brain in game._brains:
			brain.stand_down()
		var h: Skater = game.human
		var mate: Skater = game.home.skaters[1]
		for other in Skater.all:
			if other != h and other != mate:
				other.frozen = true
				other.teleport(Vector3(-19, 0, -9), 0.0)
		h.teleport(Vector3(-6, 0, -3), PI / 2)
		mate.teleport(Vector3(-6, 0, 4), 0)
		p.place(h.get_blade_position())
		p.attach(h)
		h.intent_move = Vector2.RIGHT
		check((h.pick_pass_target() == mate) == (rules == 1), "only Arcade auto selects a full cross-ice pass, rules %d" % rules)
		settings.pass_assist = Controls.Assist.STRONG
		check(h.pick_pass_target() == mate, "Strong opens the cross-ice lane in either mode")
		settings.pass_assist = Controls.Assist.LIGHT
		check(h.pick_pass_target() == null, "Light allows playing the puck into open space")
		settings.pass_assist = Controls.Assist.AUTO
		mate.iced = 1.0
		check(h.pick_pass_target() == null, "no assist toward an iced teammate")
		mate.iced = 0.0
		h.intent_move = Vector2.UP
		check(h.pick_pass_target() == null, "no pass lock directly behind the stick")
		mate.teleport(Vector3(-2, 0, 4), PI)
		mate.velocity = Vector3(0, 0, -5)
		h.intent_move = Vector2.RIGHT
		var lead := h.pass_velocity(mate, 0.0, Skater.Pass.FLAT)
		check(h.pick_pass_target() == mate and lead.angle_to((mate.global_position - p.global_position).slide(Vector3.UP)) > 0.08,
			"rough direction selects and leads a crossing receiver")
		var seat := h.player
		Input.action_press(seat.prefix + "move_right")
		h.pass_puck()
		check(p.pass_target == mate and p.velocity.is_equal_approx(lead), "pass follows the preview at release")
		await frames(40)
		Input.action_release(seat.prefix + "move_right")
		check(p.carrier == mate and seat.skater == mate and game.home.completed == 1,
			"receiver gathers the pass and retains it with the original aim still held, rules %d" % rules)

		p.place(Vector3.ZERO)
		seat.control(h)
		var goal := h.team.target_goal
		h.teleport(goal.global_position - Vector3(10, 0, 0), PI / 2)
		p.place(h.get_blade_position())
		p.attach(h)
		h.intent_move = Vector2.RIGHT.rotated(deg_to_rad(29.0))
		var auto := h.aim_direction()
		check((h._shot_line(p.global_position, auto) == "ON LINE") == (rules == 1),
			"Auto gives Arcade the wider shot angle, rules %d" % rules)
		settings.shot_assist = Controls.Assist.LIGHT
		check(h.aim_direction().is_equal_approx(h._stick_direction()), "Light preserves a deliberate wide shot")
		settings.shot_assist = Controls.Assist.STRONG
		for side in [-1.0, 1.0]:
			h.intent_move = Vector2.RIGHT.rotated(side * deg_to_rad(20.0))
			var guided := h.aim_direction()
			check(guided.z * side > 0 and h._shot_line(p.global_position, guided) == "ON LINE",
				"steering chooses the requested opening")
		h.intent_move = Vector2.LEFT
		check(h.aim_direction() == Vector3.LEFT, "no assistance toward our own goal")
		p.place(Vector3(-9, 0, 0))
		p.attach(h)
		h.intent_move = Vector2.RIGHT.rotated(deg_to_rad(20.0))
		check(h.aim_direction().is_equal_approx(h._stick_direction()), "a wide shot from the other half stays wide")
		p.place(h.get_blade_position())
		p.attach(h)
		h.velocity = Vector3(0, 0, 5)
		h.scrape = 1.0
		h.skills.bumped = 0.28
		h.begin_charge()
		h.release_shot()
		check(h.skills.aim_result != "ON LINE", "a hard stop and contact can spoil a Strong assisted shot")
		h.scrape = 0.0
		h.skills.bumped = 0.0
		p.place(h.get_blade_position())
		p.attach(h)
		h.intent_move = Vector2.RIGHT.rotated(deg_to_rad(18.0))
		h.begin_charge(true)
		h.charge = 1.0
		h.release_shot()
		check(h.striking() and p.carrier == h, "assisted slap still waits for contact")
		await frames(10)
		check(p.carrier == null and p.velocity.x > 0 and h.skills.aim_result == "ON LINE",
			"moving slap keeps the selected opening through the downswing")
		settings.shot_assist = Controls.Assist.AUTO
		game._title()
