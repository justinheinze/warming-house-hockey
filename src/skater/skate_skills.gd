class_name SkateSkills
extends RefCounted
## Per-skater state. Roles stay with the jersey when a player switches.
enum Role { TWO_WAY, SNIPER, PLAYMAKER, SPEEDSTER, DANGLER, GRINDER }
const ROLES := ["TWO-WAY", "SNIPER", "PLAYMAKER", "SPEEDSTER", "DANGLER", "GRINDER"]
const FOCUS := ["Balanced on both sides of the puck", "Harder shots and tighter aim",
	"Longer leads and softer catches", "Faster starts, turns and top speed",
	"Quicker hands and safer dekes", "Stronger on the puck and in contact"]
enum Move { NONE, FAKE, TOE, LEGS, SPIN, LOOSE, TUCK, KICK, FAKE_SHOT }
const NAMES := ["", "SHOULDER FAKE", "TOE DRAG", "THROUGH THE LEGS", "SPIN-O-RAMA",
	"LOOSE PUCK", "ONE-HAND TUCK", "SKATE KICK", "FAKE SHOT"]
const LENGTH := [0.0, 0.34, 0.46, 0.55, 0.68, 0.42, 0.5, 0.45, 0.38]

var role := Role.TWO_WAY
var vision := false
var protect := false
var blocking := false
var dss := false
var energy := 1.0
var tired := false
var crossover := 0.0
var backstride := 0.0
var mohawk := 0.0
var move := Move.NONE
var progress := 0.0
var side := 1.0
var cooldown := 0.0
var lift := 0.0
var bump := 0.0
var bumped := 0.0
var stick_lock := 0.0
var defend := Vector2.ZERO
var pass_load := 0.0
var pass_held := false
var pass_lock: Skater
var note := ""
var note_time := 0.0
var shot := ""
var accuracy := 1.0
var aim_result := ""
var return_to: Skater
var return_time := 0.0
var cut_time := 0.0
var queued := ""
var queue_time := 0.0
## Remaining fraction AFTER contact. The separate swing clock ends at contact.
var shot_follow := 0.0
var shot_contact := Vector3.ZERO
var shot_angle := 0.0
var shot_side := 1.0
var curl_load := 0.0
var slap_swing := 0.0
var slap_peak := 0.0
var pass_kind := -1
var pass_follow := 0.0
var catch_recoil := 0.0
var bump_dir := Vector2.ZERO
var check_lunge := 0.0
var check_dir := Vector2.ZERO
var check_power := 1.0
var brace := 0.0
var _check_hit_done := false
var _side_step := 0.0


func notify(text: String, duration := 0.75) -> void:
	note = text
	note_time = duration


func clear_pass() -> void:
	pass_held = false
	pass_load = 0.0
	pass_lock = null


func reset_input() -> void:
	vision = false
	protect = false
	blocking = false
	dss = false
	defend = Vector2.ZERO
	clear_pass()
	curl_load = 0.0
	queued = ""
	queue_time = 0.0


func reset() -> void:
	reset_input()
	move = Move.NONE
	cooldown = 0.0
	lift = 0.0
	bump = 0.0
	bumped = 0.0
	stick_lock = 0.0
	crossover = 0.0
	backstride = 0.0
	mohawk = 0.0
	energy = 1.0
	tired = false
	return_to = null
	cut_time = 0.0
	note_time = 0.0
	note = ""
	shot_follow = 0.0
	shot_contact = Vector3.ZERO
	shot_angle = 0.0
	shot_side = 1.0
	slap_swing = 0.0
	slap_peak = 0.0
	pass_kind = -1
	pass_follow = 0.0
	catch_recoil = 0.0
	bump_dir = Vector2.ZERO
	check_lunge = 0.0
	check_dir = Vector2.ZERO
	check_power = 1.0
	brace = 0.0
	_check_hit_done = false


func start(s: Skater, trick: Move) -> void:
	if s.puck == null or cooldown > 0 or stick_lock > 0 or s.frozen or trick == Move.NONE:
		return
	s.cancel_charge()
	side = signf(s.deke) if absf(s.deke) > 0.3 else s.stick_side
	move = trick
	progress = 0.0
	_side_step = 0.0
	var duration := duration_for(trick)
	cooldown = duration + (0.06 if role == Role.DANGLER else 0.16)
	notify(NAMES[trick])
	# At speed a difficult move needs clean edges. Lose the puck along
	# the original path if the turn or contact upsets the skater.
	var unstable := s.scrape + bumped * 2.0 + maxf(0, s.velocity.length() - 7.0) * 0.16
	if trick in [Move.SPIN, Move.LEGS, Move.KICK, Move.TUCK] and unstable > (1.38 if role == Role.DANGLER else 0.92):
		s.puck.knock_loose(s.velocity * 0.85 + s.facing() * 2.5, s)
		s.lose_puck(0.35)
		notify("LOST EDGE")
		return
	if trick == Move.LOOSE:
		# A real free puck. The player must beat the defender to the other side.
		s.puck.knock_loose(s.velocity * 0.8 + s.facing() * 4.4 + s.facing().cross(Vector3.UP) * side * 2.2, s)
		s.lose_puck(0.26)


func duration_for(trick: Move) -> float:
	return LENGTH[trick] * (0.84 if role == Role.DANGLER else 1.0)


func start_brace(s: Skater) -> void:
	if s.puck == null or s.frozen or s.helpless() or brace > 0.0:
		return
	brace = 0.28


func tick(s: Skater, dt: float) -> void:
	cooldown = maxf(0, cooldown - dt)
	note_time = maxf(0, note_time - dt)
	stick_lock = maxf(0, stick_lock - dt)
	lift = maxf(0, lift - dt)
	bump = maxf(0, bump - dt)
	bumped = maxf(0, bumped - dt)
	brace = maxf(0, brace - dt)
	if shot_follow > 0.0:
		var duration := 0.40
		match shot:
			"SLAP", "ONE-TIMER", "CANNON": duration = 0.50
			"SNAP": duration = 0.31
			"FLIP": duration = 0.34
		shot_follow = maxf(0, shot_follow - dt / duration)
	pass_follow = maxf(0, pass_follow - dt * 4.0)
	catch_recoil = maxf(0, catch_recoil - dt * 6.0)
	cut_time = maxf(0, cut_time - dt)
	return_time -= dt
	if return_time <= 0:
		return_to = null
	queue_time -= dt
	if queue_time <= 0:
		queued = ""
	if check_lunge > 0.0:
		check_lunge = maxf(0.0, check_lunge - dt)
		if not _check_hit_done and s.puck == null and not s.frozen and not s.helpless():
			_try_check_impact(s)
	if s.intent_hustle and not tired and s.intent_move.length_squared() > 0.1 and not s.intent_brake and not vision:
		energy = maxf(0, energy - dt * 0.32 * (Arcade.DRAIN if Arcade.live != null else 1.0))
		if energy == 0:
			tired = true
	else:
		energy = minf(1, energy + dt * (0.14 if s.intent_hustle else 0.28))
		if energy >= 0.42:
			tired = false
	if move != Move.NONE:
		var prior := progress
		progress = minf(1, progress + dt / duration_for(move))
		if move == Move.SPIN:
			s.yaw += TAU * side * (smoothstep(0, 1, progress) - smoothstep(0, 1, prior))
		elif move in [Move.FAKE, Move.LOOSE, Move.TOE]:
			var step := -side * sin(PI * progress) * (2.2 if move == Move.LOOSE else 1.25)
			s.velocity += s.facing().cross(Vector3.UP) * (step - _side_step)
			_side_step = step
		if progress >= 1.0:
			if move in [Move.LEGS, Move.KICK]:
				s.deke = -side
			move = Move.NONE


func blade(base: Vector3) -> Vector3:
	var arc := sin(progress * PI)
	match move:
		Move.FAKE: return base.lerp(Vector3(-side * 0.96, 0, 0.83), arc)
		Move.TOE: return base.lerp(Vector3(side * 0.48, 0, 0.80), arc)
		Move.LEGS:
			# Pull back down the forehand side, thread between skates,
			# and exit on the opposite blade edge.
			var across := side * lerpf(-0.45, 1.02, smoothstep(0.14, 0.92, progress))
			return Vector3(across, 0, lerpf(base.z, 0.74, progress) - arc * 0.56)
		Move.SPIN: return base.lerp(Vector3(-side * 0.84, 0, 0.52), arc)
		Move.TUCK: return base.lerp(Vector3(-side * 1.18, 0, 0.95), arc)
		Move.KICK:
			var boot := Vector3(-side * 0.18, 0, 0.16)
			if progress < 0.44:
				return base.lerp(boot, smoothstep(0, 0.44, progress))
			return boot.lerp(Vector3(side * 1.02, 0, 0.69), smoothstep(0.44, 0.89, progress))
		Move.FAKE_SHOT: return base.lerp(Vector3(-side * 0.77, 0, 0.56), arc)
	return base


func shielded(s: Skater, opponent: Skater) -> bool:
	if not protect or s.puck == null:
		return false
	var toward := (opponent.global_position - s.global_position).normalized()
	return toward.dot((s.puck.global_position - s.global_position).normalized()) < -0.15


## EA NHL directional body check lunge: drives the shoulder forward along aim_2d
## and checks for physical contact throughout the lunge window.
func body_check(s: Skater, aim_2d: Vector2, power := 1.0) -> void:
	if s.frozen or s.puck != null or bump > 0 or lift > 0 or cooldown > 0 or s.helpless():
		return
	var dir := Vector3(aim_2d.x, 0.0, aim_2d.y)
	if dir.length_squared() < 0.04:
		dir = s.facing()
	else:
		dir = dir.normalized()
	check_dir = Vector2(dir.x, dir.z)
	check_power = clampf(power, 0.75, 1.35)
	check_lunge = 0.25
	_check_hit_done = false
	cooldown = 0.52
	bump = 0.25
	bump_dir = check_dir
	# Commit momentum into the check direction (high reward on contact, carry-through on whiff).
	var along := s.velocity.dot(dir)
	var boost := clampf(2.4 * check_power, 0.0, maxf(0.0, s.hustle_speed * 1.05 - along))
	s.velocity += dir * boost
	_try_check_impact(s)


func _try_check_impact(s: Skater) -> bool:
	var best: Skater
	var distance := Arcade.CHECK_REACH if Arcade.live != null else 1.28
	var aim := Vector3(check_dir.x, 0.0, check_dir.y)
	if aim.length_squared() < 0.01:
		aim = s.facing()
	else:
		aim = aim.normalized()
	for other in Skater.all:
		if other.team == s.team or other.frozen or other.down > 0.0 or other.ghost > 0.0:
			continue
		var offset := other.global_position - s.global_position
		offset.y = 0.0
		var d := offset.length()
		if d < distance and d > 0.001 and aim.dot(offset / d) > 0.05:
			best = other
			distance = d
	if best == null:
		return false
	_check_hit_done = true
	check_lunge = 0.0
	_deliver_hit(s, best, check_power)
	return true


func _deliver_hit(s: Skater, best: Skater, power := 1.0) -> void:
	if best.skills.shielded(best, s) and power < 1.15:
		return
	var delta := best.global_position - s.global_position
	delta.y = 0.0
	var normal := delta.normalized() if delta.length_squared() > 0.0001 else s.facing()
	# Reverse hit / shoulder brace: carrier drops shoulder and counters a light/medium hit.
	if best.skills.brace > 0.0 and best.puck != null and (Arcade.live == null or power < 1.25):
		var counter := 1.8 if best.skills.role == Role.GRINDER else 1.35
		s.velocity -= normal * counter
		s.skills.bumped = 0.24
		s.skills.bump_dir = Vector2(-normal.x, -normal.z)
		best.skills.notify("REVERSE HIT", 0.65)
		s.body_bumped.emit(best, counter * 0.6)
		if s.is_human:
			s.player.rumble(0.35, 0.45, 0.14)
		return
	var closing := (s.velocity - best.velocity).dot(normal)
	var impact := clampf(closing * 0.40 * power, 0.75, 3.3)
	if role == Role.GRINDER:
		impact *= 1.22
	if best.skills.role == Role.GRINDER:
		impact *= 0.65
	best.velocity += normal * impact
	s.velocity -= normal * impact * 0.52
	bump_dir = Vector2(normal.x, normal.z)
	best.skills.bump_dir = Vector2(normal.x, normal.z)
	best.skills.bumped = 0.28
	s.body_bumped.emit(best, impact)
	if s.is_human:
		s.player.rumble(0.22, clampf(impact * 0.16, 0.15, 0.52), 0.11)
	if best.is_human:
		best.player.rumble(0.3, clampf(impact * 0.22, 0.22, 0.65), 0.14)
	# Arcade: with enough behind it, they go down and the puck comes free.
	if Arcade.live != null and Arcade.live.body_check(s, best, normal, impact):
		return
	if impact < 2.25:
		return
	if best.puck != null and best._settle_time <= 0:
		best.puck.knock_loose(best.velocity * 0.55 + normal * 1.6, s)
		best.lose_puck(0.52)
		best.stripped.emit(s)


func contact(s: Skater, stick_lift: bool) -> void:
	if s.frozen or s.puck != null or bump > 0 or lift > 0 or cooldown > 0 or s.helpless():
		return
	var best: Skater
	var distance := 1.65 if stick_lift else 1.22
	if Arcade.live != null and not stick_lift:
		distance = Arcade.CHECK_REACH
	var aim := s.facing()
	if s.intent_move.length() > 0.3:
		aim = Vector3(s.intent_move.x, 0, s.intent_move.y).normalized()
	for other in Skater.all:
		if other.team == s.team or other.frozen or other.down > 0.0 or other.ghost > 0.0:
			continue
		var offset := other.global_position - s.global_position
		if offset.length() < distance and aim.dot(offset.normalized()) > 0.12:
			best = other
			distance = offset.length()
	if not stick_lift and best == null:
		return
	cooldown = 0.55
	if stick_lift:
		lift = 0.28
	else:
		bump = 0.25
	if best == null or best.skills.shielded(best, s):
		return
	var normal := (best.global_position - s.global_position).normalized()
	if stick_lift:
		if s.get_blade_position().distance_to(best.get_blade_position()) > 1.3:
			return
		best.skills.stick_lock = 0.36
		best.cancel_charge()
		notify("STICK LIFT")
		s.stick_lifted.emit(best)
		if best.puck != null and best._settle_time <= 0:
			best.puck.knock_loose(best.velocity * 0.55 + normal * 1.4, s)
			best.lose_puck(0.48)
			best.stripped.emit(s)
		return
	_deliver_hit(s, best, 1.0)
