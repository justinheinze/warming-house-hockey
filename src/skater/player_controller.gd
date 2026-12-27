class_name PlayerController
extends Node
## All input is scoped to the current seat. Queue first-touch actions only
## for the actual receiver, so a defender's poke never turns into a shot.
signal switch_requested

var _saucer_held := false
var _saucer_load := 0.0
var _stick_charge := false
var _neutral_time := 0.0
var _flick_ready := true
var _hit_ready := true
var _hit_load := 0.0
var _curl_load := 0.0
var _hustle_pump := 0.0
var _combo := false
var _wait_neutral := false
var _mod_time := 0.0
var _prefix := ""
# Seconds since each trigger was squeezed (arcade special).
var _lt_age := 9.0
var _rt_age := 9.0
## The controls of a player on another machine (online play), or null.
var _pad: NetPad
@onready var skater: Skater = get_parent() as Skater


func _ready() -> void:
	process_physics_priority = -10


func reset_buttons() -> void:
	_saucer_held = false
	_saucer_load = 0.0
	_stick_charge = false
	_neutral_time = 0.0
	_flick_ready = true
	_hit_ready = true
	_hit_load = 0.0
	_curl_load = 0.0
	_hustle_pump = 0.0
	_combo = false
	_wait_neutral = false
	_mod_time = 0.0
	_lt_age = 9.0
	_rt_age = 9.0


func held(action: String) -> bool:
	if _pad != null:
		return _pad.held(action)
	return Input.is_action_pressed(_prefix + action)


func hit(action: String) -> bool:
	if _pad != null:
		return _pad.hit(action)
	return Input.is_action_just_pressed(_prefix + action)


func released(action: String) -> bool:
	if _pad != null:
		return _pad.released(action)
	return Input.is_action_just_released(_prefix + action)


func _physics_process(dt: float) -> void:
	if not skater.is_human or skater.frozen:
		reset_buttons()
		return
	_prefix = skater.player.prefix
	_pad = skater.player.pad
	var pro := skater.player.pro
	var skill := skater.skills
	var mod := held("modifier")
	var has_puck := skater.puck != null
	# On EA NHL Skill Stick, LB acts as Deke Modifier with the puck and Shot Block without it.
	var deke_mod := mod and (has_puck or not pro)
	skater.intent_move = _pad.move if _pad != null else Input.get_vector(_prefix + "move_left", _prefix + "move_right", _prefix + "move_up", _prefix + "move_down", 0.2)
	var cam := get_viewport().get_camera_3d() as BroadcastCamera
	var direction := cam.orientation() if cam != null else 0
	if _pad == null:
		skater.intent_move = BroadcastCamera.ice_direction(skater.intent_move, direction)
	else:
		direction = _pad.orientation
	# EA NHL L3 hustle supports both holding L3 and pumping/clicking L3 for bursts.
	if pro and hit("hustle") and skater.intent_move.length() > 0.35 and not deke_mod:
		_hustle_pump = 0.34
	if skater.intent_move.length() < 0.25 or held("brake") or held("vision") or deke_mod:
		_hustle_pump = 0.0
	else:
		_hustle_pump = maxf(0.0, _hustle_pump - dt)
	skater.intent_hustle = (held("hustle") or _hustle_pump > 0.0) and not deke_mod
	skater.intent_brake = held("brake") and not deke_mod
	skater.intent_look = Vector2.ZERO
	skill.vision = held("vision")
	skill.protect = has_puck and not deke_mod and held("guard")
	skill.blocking = not has_puck and (held("guard") or (pro and (held("pad_y") or (mod and not hit("shoot")))))
	if Engine.get_physics_frames() == skater.control_frame:
		return
	var stick := _pad.stick if _pad != null else Input.get_vector(_prefix + "stick_left", _prefix + "stick_right", _prefix + "stick_up", _prefix + "stick_down", 0.22)
	if _wait_neutral:
		_wait_neutral = stick.length() > 0.3
		stick = Vector2.ZERO
	if skater.striking():
		skater.stick_input = 0.0
		return
	if pro and has_puck and not deke_mod and held("hustle") and absf(stick.x) > 0.48:
		skill.protect = true
		skater.intent_hustle = false
	skater.stick_input = stick.x if has_puck and not deke_mod else 0.0
	# EA NHL Defensive Skill Stick: hold RB + aim RS on defense to sweep the stick blade.
	skill.dss = not has_puck and pro and held("pad_rb") and not skill.blocking
	if not has_puck and not deke_mod:
		if pro:
			skill.defend = BroadcastCamera.ice_direction(stick, direction) if skill.dss else Vector2.ZERO
		else:
			skill.defend = BroadcastCamera.ice_direction(stick, direction)
	else:
		skill.defend = Vector2.ZERO
	if not has_puck or not skater.is_charging():
		_stick_charge = false
	if absf(stick.y) < 0.35:
		_flick_ready = true
	if stick.length() < 0.30:
		_hit_ready = true

	# Arcade: the special, when the team's meter is full.
	if Arcade.live != null and _special_pressed(dt, pro) and Arcade.live.use(skater):
		skater.cancel_charge()
		skater.intent_brake = false
		skill.pass_held = false
		skill.pass_load = 0.0
		return

	# EA NHL Pass Cancel: tap LB while holding RT to cancel a charged pass.
	if hit("modifier") and skill.pass_held:
		skill.pass_held = false
		skill.pass_load = 0.0
		skill.notify("CANCEL", 0.35)
		_combo = true
		_mod_time = 0.0
		return

	if hit("modifier") and (has_puck or not pro):
		_saucer_held = false
		_saucer_load = 0.0
		skater.cancel_charge()
		skill.pass_held = false
		skill.pass_load = 0.0
		_combo = false
		_mod_time = 0.0
	if deke_mod:
		_mod_time += dt
		if not _combo:
			_combo = _trick(stick, pro)
		if _combo and stick.length() > 0.4:
			_wait_neutral = true
			_flick_ready = false
		return
	if released("modifier") and not _combo and _mod_time > 0 and _mod_time < 0.3 and has_puck:
		skill.start(skater, SkateSkills.Move.FAKE)
	if skill.stick_lock > 0:
		return

	var flick := stick.y < -0.48 and _flick_ready
	if flick:
		_flick_ready = false
	var pass_press := hit("pass") or (pro and hit("pad_rt"))
	var shoot_press := hit("shoot") or flick

	# --------------------------------------------------------- WITHOUT PUCK --
	if not has_puck:
		_saucer_held = false
		_saucer_load = 0.0
		_curl_load = 0.0
		skill.curl_load = 0.0
		var incoming := skater._free_puck != null and skater._free_puck.pass_target == skater
		if incoming and (shoot_press or pass_press or stick.y > 0.55):
			var want_shot := shoot_press or stick.y > 0.55
			skill.queued = "shot" if want_shot else "pass"
			skill.queue_time = 0.70
			skill.notify("ONE-TIMER" if want_shot else "ONE TOUCH", 0.55)
		elif (pro and hit("pad_rt")) or hit("pass"):
			# EA NHL Skill Stick: RT switches player on defense (E on keyboard, A on Classic).
			switch_requested.emit()
		elif pro and (hit("pad_a") or hit("pad_x") or (mod and hit("shoot"))):
			# EA NHL Skill Stick: A (or X, or keyboard Z+Space) executes Stick Lift.
			skill.contact(skater, true)
		elif pro and hit("pad_rb"):
			# EA NHL Skill Stick: tap RB for Poke Check (hold RB + RS for Defensive Skill Stick).
			skater.poke()
		elif not pro and shoot_press:
			skater.poke()
		elif pro and hit("shoot") and not hit("pad_x"):
			# Keyboard Space still pokes cleanly while Skill Stick pad is active.
			skater.poke()
		elif pro and hit("pad_r3"):
			# EA NHL Skill Stick: R3 delivers a quick net-front shove.
			var shove_dir := skater.intent_move if skater.intent_move.length() > 0.25 else Vector2(skater.facing().x, skater.facing().z)
			skill.body_check(skater, shove_dir, 0.85)
		elif hit("brake"):
			skill.body_check(skater, skater.intent_move, 1.0)
		elif pro and not incoming and not skill.dss and not skill.blocking and _hit_ready:
			# Down winds up the shoulder. Only the upward stroke commits
			# the hit. The skating stick aims it in either camera view.
			if stick.y > 0.45:
				_hit_load = minf(1.0, maxf(0.45, _hit_load + dt * 3.0))
			elif flick or (_hit_load == 0.0 and absf(stick.x) > 0.68):
				_hit_ready = false
				var aim := skater.intent_move if flick else BroadcastCamera.ice_direction(stick, direction)
				skill.body_check(skater, aim, 1.0 + _hit_load * 0.35 if _hit_load > 0.0 else 0.80)
				_hit_load = 0.0
			else:
				_hit_load = maxf(0.0, _hit_load - dt * 3.0)
		else:
			_hit_load = 0.0
		return

	# ------------------------------------------------------------ WITH PUCK --
	_hit_load = 0.0
	# Curl wrist-shot load while holding the puck out on forehand/backhand (EA NHL curl & drag).
	if absf(stick.x) > 0.48 and stick.y < 0.42 and not skater.is_charging():
		_curl_load = minf(0.58, _curl_load + dt * 1.65)
	elif not flick:
		_curl_load = maxf(0.0, _curl_load - dt * 2.2)
	skill.curl_load = clampf(_curl_load / 0.58, 0.0, 1.0) if not skater.is_charging() else 0.0

	if pro and hit("pad_r3"):
		# EA NHL Skill Stick: R3 (Right Stick Click) performs a Fake Slap Shot!
		skill.start(skater, SkateSkills.Move.FAKE_SHOT)
		return
	if (pro and hit("pad_a")) or (not pro and hit("brake")):
		skill.start_brace(skater)
	# Wait for bumper release so holding it and flicking up can actually
	# dump the puck. Passing immediately on press consumed the chord.
	if pro and hit("pad_rb"):
		skater.cancel_charge()
		skill.pass_held = false
		skill.pass_load = 0.0
		_saucer_held = true
		_saucer_load = 0.2
	if _saucer_held:
		if flick:
			_saucer_held = false
			_saucer_load = 0.0
			skater.flip_puck()
		elif not held("pad_rb"):
			var power := _saucer_load
			_saucer_held = false
			_saucer_load = 0.0
			skater.pass_puck(power, Skater.Pass.SAUCER)
		else:
			_saucer_load = minf(0.85, _saucer_load + dt * 1.45)
		return
	if hit("sauce"):
		skater.pass_puck(0.2, Skater.Pass.SAUCER)
		return
	if pass_press:
		skater.cancel_charge()
		skill.pass_held = true
		skill.pass_load = 0.0
	if skill.pass_held:
		if not held("pass") and not (pro and held("pad_rt")):
			skater.pass_puck(skill.pass_load)
			skill.pass_held = false
		else:
			skill.pass_load = minf(1, skill.pass_load + dt * 1.85)
		return
	if hit("flip") or (pro and hit("pad_y")):
		skater.flip_puck()
		return
	# Hold the drawn position until the upward stroke. Sideways drift
	# during the pull must not turn a loaded slap shot into a backhand.
	if stick.y > 0.52 and (_stick_charge or not skater.is_charging()):
		skater.draw_stick(stick.y)
		_stick_charge = skater.is_charging()
		_curl_load = 0.0
	if _stick_charge:
		skater.stick_input = 0.0
		skill.protect = false
	if flick:
		_hit_ready = false
		if skater.is_charging():
			skater.release_shot()
		elif _curl_load > 0.14:
			skater.begin_charge(false)
			skater.release_shot(false, _curl_load)
		else:
			skater.begin_charge(false)
			skater.release_shot()
		_stick_charge = false
		_curl_load = 0.0
		skill.curl_load = 0.0
		return
	_neutral_time = _neutral_time + dt if _stick_charge and stick.y < 0.35 else 0.0
	if _neutral_time > 0.26:
		skater.cancel_charge()
		_stick_charge = false
	if hit("shoot"):
		skater.begin_charge(false)
	if released("shoot") and not _stick_charge:
		skater.release_shot()


## X on the keyboard (6 for the arrow keys), or both triggers squeezed together.
## On Skill Stick both triggers must arrive within 0.22s so holding Vision (LT)
## and tapping Pass (RT) never misfires. On Classic, squeezing the other trigger
## while already hustling (RT) or braking (LT) fires straight away.
func _special_pressed(dt: float, pro: bool) -> bool:
	_lt_age = 0.0 if hit("pad_lt") else _lt_age + dt
	_rt_age = 0.0 if hit("pad_rt") else _rt_age + dt
	var triggers := held("pad_lt") and held("pad_rt") and minf(_lt_age, _rt_age) == 0.0
	var both := triggers and (not pro or maxf(_lt_age, _rt_age) < 0.22)
	return hit("special") or both


func _trick(stick: Vector2, pro: bool) -> bool:
	var skill := skater.skills
	if hit("shoot"):
		if skater.puck == null:
			skill.contact(skater, true)
		else:
			skill.start(skater, SkateSkills.Move.FAKE_SHOT)
	elif hit("pass") or (pro and hit("pad_rt")) or (not pro and hit("pad_a")):
		skater.pass_puck(0.3, Skater.Pass.GIVE_GO)
	elif hit("sauce") or (pro and hit("pad_rb")) or (not pro and hit("pad_rt")):
		skater.pass_puck(0.6, Skater.Pass.BANK)
	elif not pro and hit("pad_rb"):
		skater.pass_puck(0.2, Skater.Pass.SAUCER)
	elif hit("flip") or hit("pad_y"):
		skill.start(skater, SkateSkills.Move.TUCK)
	elif hit("brake"):
		skill.start(skater, SkateSkills.Move.KICK)
	elif stick.length() > 0.58:
		if absf(stick.x) > absf(stick.y):
			skill.start(skater, SkateSkills.Move.SPIN if stick.x > 0 else SkateSkills.Move.LEGS)
		else:
			skill.start(skater, SkateSkills.Move.TOE if stick.y > 0 else SkateSkills.Move.LOOSE)
	else:
		return false
	return true
