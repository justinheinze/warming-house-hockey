class_name Skater
extends CharacterBody3D
## One pond hockey skater.
##
## Movement is an edge model rather than "walk with momentum". Velocity is split
## into the part along the skates (glides almost freely) and the part across them
## (edges bite and kill it). Turning the body therefore carves, and swinging it
## against the direction of travel is a hockey stop. Nothing is scripted: stops,
## carves and drifts all fall out of the numbers below, so tune them here.
##
## A controller (player input, AI or the demo pilot) only writes the intent_*
## variables and calls the shot methods. This script never reads input itself.

signal puck_gained
signal shot_taken(speed: float)
signal pass_made(to: Skater)
## Emitted on the skater who just had the puck poked away.
signal stripped(by: Skater)
signal poked
signal body_bumped(victim: Skater, impact: float)
signal stick_lifted(victim: Skater)
signal shot_blocked(speed: float)
signal caught_puck(speed: float, was_pass: bool)
signal puck_bobbled(speed: float)
signal stride_pushed(power: float)

## Every skater currently on the ice.
static var all: Array[Skater] = []
## Isolated match simulation RNG so audio, VFX and UI never perturb gameplay.
static var sim_rng := RandomNumberGenerator.new()

@export_group("Skating")
## Top speed in m/s while skating normally.
@export var cruise_speed := 7.6
## Top speed in m/s while holding hustle.
@export var hustle_speed := 10.2
## Acceleration from a standstill, m/s². Fades out as top speed approaches.
@export var stride_accel := 10.0
## Speed lost per second while striding (fraction).
@export var glide_drag := 0.11
## Speed lost per second while coasting with no input (fraction).
@export var coast_drag := 0.16
## How fast the body can turn at a standstill, rad/s.
@export var turn_rate_standing := 7.5
## How fast the body can turn at full hustle speed, rad/s.
@export var turn_rate_top_speed := 2.15
## Turn rate multiplier when the stick is pulled against the direction of travel.
@export var pivot_boost := 1.95

@export_group("Edges")
## How quickly sideways slide is killed, per second. Higher = more on rails.
@export var edge_grip := 12.5
## The most sideways force the edges can hold, m/s². Ask for more and the skates break loose.
@export var edge_hold := 27.0
## Share of speed kept through a clean carve, 0..1. Lower = turns cost more speed.
@export_range(0.0, 1.0) var carve_retention := 0.86
## Deceleration of a hockey stop, m/s².
@export var stop_decel := 16.0

@export_group("Puck")
## +1 shoots right, -1 shoots left.
@export var stick_side := 1.0
@export var pickup_radius := 0.8
## A puck moving faster than this (relative to the skater) can't be picked up cleanly.
@export var catch_speed := 18.0
@export var shot_speed_min := 13.0
@export var shot_speed_max := 33.0
## Seconds of holding shoot to reach full power.
@export var charge_time := 0.6
@export var pass_speed := 13.0
## How close a poke check has to get to the puck to knock it loose.
@export var poke_reach := 0.7
## Shots within this many degrees of a goal mouth are pulled toward it.
@export var aim_assist_cone_deg := 13.0
@export_range(0.0, 1.0) var aim_assist_strength := 0.85

@export_group("Look")
@export var jersey_color := Color(0.72, 0.09, 0.11)
@export var trim_color := Color(0.95, 0.93, 0.86)
@export var sock_color := Color(0.72, 0.09, 0.11)
## The club's hat for this skater, unless they picked a colour of their own.
@export var toque_color := Color(0.12, 0.2, 0.42)
## Which of the jersey's stripes take the trim colour (Team.KITS).
@export var kit := 0
## The skater's own face and gear. Set before the skater enters the tree, or
## change it afterwards and call restyle().
var look := SkaterLook.new()

var skills := SkateSkills.new()
var practice := false
var _start_time := 0.0
var _stop_armed := false
var _cut_burst := 0.0
var _turn_velocity := 0.0
var _braking := 0.0
var _stride := 0.0
var _prev_stride := 0.0
var pose_reset := 0
var slap_wind := false
## A committed downswing can still be interrupted by losing possession.
const DOWNSWING := 8.0 / 60.0
var _charge_limit := 1.0
var _strike_velocity := Vector3.ZERO
var _strike_point := Vector3.ZERO

var stick_input := 0.0
var deke := 0.0
var celebrating := false
var celebrate_style := 0
var number := 0

## The side this skater plays for.
var team: Team
var player: LocalPlayer
var is_human: bool:
	get: return player != null
## Physics frame on which the player took over this skater. Button presses on
## that same frame belong to the skater they just left.
var control_frame := -1
## Held still for a puck drop.
var frozen := false
## Scales top speed and acceleration. Used to make computer skaters weaker or stronger.
var speed_scale := 1.0

# Arcade rules only (src/game/arcade.gd). Every one of these stays at zero in a
# game played by pond rules.
## Seconds left flat on the ice after a big hit, and how long this fall lasts in all.
var down := 0.0
var down_length := 1.0
## Which way they went over, across the ice (x, z).
var fall := Vector2.ZERO
## Seconds left frozen in a block of ice.
var iced := 0.0
## Just back on their skates: can't be flattened again for a moment.
var steady := 0.0
## Seconds left of a special: can't be touched, flat out, the team's burst of
## speed, and a loaded cannon waiting for the next shot.
var ghost := 0.0
var jets := 0.0
var rally := 0.0
var cannon := 0.0

# Intent: written by a controller every physics tick.
var intent_move := Vector2.ZERO  ## x = toward screen right (+X), y = toward the camera (+Z)
var intent_hustle := false
var intent_brake := false
## Where to face while standing still (same axes as intent_move). Zero = don't care.
var intent_look := Vector2.ZERO

# State that the visual, camera and HUD read.
var yaw := 0.0
var puck: Puck
var charge := 0.0            ## 0..1 while winding up a shot
var thrust := 0.0            ## 0..1 how hard the skater is striding
var scrape := 0.0            ## 0..1 how hard the skates are shaving the ice
var accel := Vector3.ZERO    ## smoothed acceleration, drives body lean

var _charging := false
var _windup := 0.0
var _follow := 0.0
var _dribble := 0.0
var _pickup_cooldown := 0.0
var _poke_time := 0.0
var _settle_time := 0.0
var _poke_cooldown := 0.0
var _prev_pos := Vector3.ZERO
var _prev_yaw := 0.0
var _free_puck: Puck

## Online play. On every machine but the host a skater is a PUPPET, put in
## place by the host's snapshots and never moving itself, except the one this
## machine's player controls: that one is PREDICTED, skating here straight away
## from the player's own controls and steered back to wherever the host says
## it really is. Only skating is predicted. The puck stays the host's.
enum Net { NONE, PUPPET, PREDICTED }
var net_mode := Net.NONE
## True while the last few ticks are being skated again after a correction.
var replaying := false
## How far the drawn skater is from the real one, eased away so a correction
## never shows as a jump.
var render_offset := Vector3.ZERO
var render_turn := 0.0


func set_role(role: SkateSkills.Role) -> void:
	skills.role = role
	match role:
		SkateSkills.Role.SNIPER:
			shot_speed_max *= 1.10
			aim_assist_strength = 0.94
			charge_time *= 0.9
			edge_hold *= 0.94
		SkateSkills.Role.PLAYMAKER:
			catch_speed *= 1.22
			pickup_radius *= 1.1
			shot_speed_max *= 0.94
		SkateSkills.Role.SPEEDSTER:
			stride_accel *= 1.17
			hustle_speed *= 1.09
			turn_rate_top_speed *= 1.12
			catch_speed *= 0.92
		SkateSkills.Role.DANGLER:
			edge_hold *= 1.13
			shot_speed_max *= 0.93
		SkateSkills.Role.GRINDER:
			poke_reach *= 1.18
			stop_decel *= 1.13
			hustle_speed *= 0.94


func _ready() -> void:
	collision_layer = Layers.SKATERS
	# Skaters don't block each other like walls; they nudge apart (see _separate).
	collision_mask = Layers.SKATER_WALLS | Layers.GOALS
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	yaw = rotation.y
	_prev_pos = global_position
	_prev_yaw = yaw
	add_to_group(&"skaters")


func _enter_tree() -> void:
	all.append(self)


## Show a change to the look, number or colours on the model.
func restyle() -> void:
	(get_node("Visual") as SkaterVisual).apply_look()


func _exit_tree() -> void:
	all.erase(self)
	if puck != null:
		puck.release()


func _physics_process(dt: float) -> void:
	_prev_pos = global_position
	_prev_yaw = yaw
	_prev_stride = _stride
	_pickup_cooldown = maxf(0.0, _pickup_cooldown - dt)
	_poke_cooldown = maxf(0.0, _poke_cooldown - dt)
	_settle_time = maxf(0.0, _settle_time - dt)
	if net_mode == Net.NONE and skills.protect and puck != null and absf(stick_input) < 0.2:
		var closest := 4.0
		stick_input = stick_side
		for foe in all:
			var delta := foe.global_position - global_position
			if foe.team != team and delta.length() < closest:
				closest = delta.length()
				stick_input = -1.0 if delta.dot(facing().cross(Vector3.UP)) > 0 else 1.0
	if net_mode == Net.NONE:
		deke = move_toward(deke, stick_input if puck != null else 0.0, dt * (12.0 if skills.role == SkateSkills.Role.DANGLER else 8.0))
	if frozen:
		velocity = Vector3.ZERO
		thrust = 0.0
		_turn_velocity = 0.0
		scrape = 0.0
		accel = Vector3.ZERO
		return
	if Arcade.live != null and _tick_arcade(dt):
		return

	skills.tick(self, dt)
	var wish := Vector3(intent_move.x, 0.0, intent_move.y)
	# On an automatic switch, the old pass direction is still held. Coast
	# on the receiver's line until the player steers, brakes or takes the pass.
	if is_human and _free_puck != null and _free_puck.pass_target == self and _free_puck.inherited_aim != Vector2.ZERO:
		# A controller earlier in the tick can still have its last CPU input.
		var switching := Engine.get_physics_frames() == control_frame
		var steering := intent_move.normalized().dot(_free_puck.inherited_aim) < 0.95
		if not switching and (intent_brake or steering):
			_free_puck.inherited_aim = Vector2.ZERO
		elif _free_puck.pass_age < 0.55:
			wish = Vector3.ZERO
	var wish_len := minf(wish.length(), 1.0)
	var has_wish := wish_len > 0.05
	var wish_dir := wish.normalized() if has_wish else Vector3.ZERO

	var vel := Vector3(velocity.x, 0.0, velocity.z)
	var speed := vel.length()
	var vel_dir := vel / speed if speed > 0.01 else Vector3.ZERO
	var braking := intent_brake and skills.check_lunge <= 0.0
	# Stick pulled against travel: pivot hard and scrub speed (the hockey stop).
	var reversing := has_wish and speed > 2.0 and wish_dir.dot(vel_dir) < -0.35

	# Set the edges progressively. A digital direction change should not
	# instantly apply full turn rate or snap to a stop at the new heading.
	var heading := yaw
	var rate := turn_rate_standing
	if skills.move == SkateSkills.Move.SPIN:
		_turn_velocity = 0.0
	elif striking() and _strike_velocity.length_squared() > 0.01:
		# Square hips and shoulders cleanly into the committed shot line during the downswing.
		heading = atan2(_strike_velocity.x, _strike_velocity.z)
		rate = 9.5
	elif skills.check_lunge > 0.0 and skills.check_dir.length_squared() > 0.01:
		# Commit torso and edges into the directional body check lunge.
		heading = atan2(skills.check_dir.x, skills.check_dir.y)
		rate = 10.5
	elif skills.vision:
		var focus := Vector3(team.attack_dir, 0, 0)
		if puck == null and _free_puck != null:
			focus = _free_puck.global_position - global_position
		if Vector2(focus.x, focus.z).length() > 0.2:
			heading = atan2(focus.x, focus.z)
		rate = 9.0
	elif has_wish:
		# Tight at a walk, a wide arc at speed: the rate falls away quickly.
		# Easing off hustle or gliding into a turn grants sharper NHL edge agility.
		var speed_t := pow(clampf(speed / hustle_speed, 0.0, 1.0), 0.55)
		rate = lerpf(turn_rate_standing * 1.24, turn_rate_top_speed, speed_t)
		if not intent_hustle or wish_len < 0.72:
			rate *= 1.16
		if reversing:
			rate *= pivot_boost
		heading = atan2(wish_dir.x, wish_dir.z)
	elif intent_look.length_squared() > 0.01 and speed < 2.0:
		heading = atan2(intent_look.x, intent_look.y)
		rate = turn_rate_standing * 0.5
	var error := angle_difference(yaw, heading)
	if absf(error) > PI - 0.06 and absf(_turn_velocity) > 0.1:
		error = signf(_turn_velocity) * absf(error)
	# Roll into a turn and back out of it. Snapping straight to the full
	# rate reads as a twitch, most of all on a keyboard's eight directions.
	var wanted_turn := clampf(error * 10.0, -rate, rate)
	_turn_velocity = lerpf(_turn_velocity, wanted_turn, 1.0 - exp(-dt * (24.0 if reversing else 13.0)))
	yaw += _turn_velocity * dt
	_braking = 0.0 if skills.check_lunge > 0.0 else move_toward(_braking, float(braking), dt * (15.0 if braking else 24.0))

	var fwd := facing()
	var right := fwd.cross(Vector3.UP)
	var v_f := vel.dot(fwd)   # speed along the skates
	var v_l := vel.dot(right) # speed across the skates

	# Track hard stops & cut-backs so exploding out of a stop triggers fresh first-3-stride power.
	if (reversing or _braking > 0.35) and speed > 3.2:
		_stop_armed = true
	_cut_burst = maxf(0.0, _cut_burst - dt)
	if _stop_armed and has_wish and not reversing and not intent_brake and speed < 2.6:
		_stop_armed = false
		_start_time = 0.0
		_cut_burst = 0.42
	elif not has_wish and speed < 0.8:
		_stop_armed = false

	# Stride: push along the skates, with less left to give near top speed.
	var top := (hustle_speed if intent_hustle and not skills.tired else cruise_speed) * speed_scale
	# Free skaters without the puck pump both arms and skate slightly faster than puck carriers.
	var free_pace := 1.04 if puck == null else (0.96 if absf(deke) > 0.5 else 1.0)
	top *= free_pace
	# Arcade skaters are quicker, and much quicker during a rally or on jets.
	var surge := 1.0
	if Arcade.live != null:
		surge = Arcade.live.pace(self)
		top *= surge
	if skills.protect or skills.blocking:
		top *= 0.74
	elif skills.dss:
		top *= 0.86
	var lateral := wish_dir.dot(right)
	var cross_target := 0.0
	if has_wish and not reversing and not braking and not skills.vision and speed > 2.2:
		cross_target = signf(lateral) * smoothstep(0.15, 0.68, absf(lateral))
	skills.crossover = move_toward(skills.crossover, cross_target, dt * 6.5)
	skills.backstride = move_toward(skills.backstride, 1.0 if skills.vision and v_f < -0.1 else 0.0, dt * 6.0)
	# Open-hip NHL mohawk carving when holding Vision while moving laterally/diagonally at speed.
	var want_mohawk := 0.0
	if skills.vision and not braking and speed > 2.4 and absf(v_l) > 1.4:
		want_mohawk = signf(v_l) * smoothstep(1.4, 4.6, absf(v_l))
	skills.mohawk = move_toward(skills.mohawk, want_mohawk, dt * 7.5)
	if speed < 0.6:
		_start_time = 0.0
	if has_wish:
		_start_time += dt
	var burst := 1.0 + 0.62 * (1.0 - smoothstep(0.0, 0.86, _start_time))
	if _cut_burst > 0.0:
		burst *= 1.15
	top *= 1.0 + absf(skills.crossover) * 0.08
	var effort := 0.0
	if skills.vision and not braking:
		# Momentum-preserving NHL backwards C-cuts and open-hip mohawk glides.
		var backward_part := clampf(-wish_dir.dot(fwd), 0.0, 1.0)
		var vision_cap := top * lerpf(0.86, 0.79, backward_part)
		var desired_vel := wish_dir * wish_len * vision_cap
		var c_cut_accel := stride_accel * speed_scale * (1.18 if speed < 3.0 else 0.96) * surge
		var skate := vel.move_toward(desired_vel, c_cut_accel * dt)
		v_f = skate.dot(fwd)
		v_l = skate.dot(right)
		effort = wish_len * (0.65 + 0.35 * clampf(desired_vel.distance_to(vel) / 4.5, 0.0, 1.0))
	elif has_wish and not braking and skills.move != SkateSkills.Move.SPIN:
		var align := maxf(0.0, fwd.dot(wish_dir))
		# Feather the stick for a controlled glide, keeping existing momentum.
		top *= lerpf(0.34, 1.0, wish_len)
		# Aim slightly past the top speed so that, after glide drag, the skater
		# settles at exactly cruise_speed / hustle_speed.
		var ceiling := top / maxf(0.2, 1.0 - glide_drag * top / stride_accel)
		var headroom := clampf(1.0 - v_f / ceiling, 0.0, 1.0)
		var push := sqrt(wish_len) * align * headroom
		if striking():
			push = 0.0
		elif _charging:
			push *= lerpf(0.48, 0.16, charge) if slap_wind else 0.58
		# Rhythmic stride-coupled propulsion: each skate push drives forward surge.
		var stride_pulse := 0.82 + 0.36 * absf(sin(_stride)) if speed > 2.0 else 1.05
		var free_accel := 1.06 if puck == null else 1.0
		v_f += stride_accel * speed_scale * free_accel * push * burst * stride_pulse * (1.0 + absf(skills.crossover) * 0.54) * dt * surge * surge
		effort = wish_len * align * (0.45 + 0.55 * headroom)
	thrust = lerpf(thrust, effort, 1.0 - exp(-dt * (10.0 if effort > thrust else 7.0)))
	# One full cycle contains a push from each skate. Advance on the fixed
	# physics clock so display refresh and movie capture cannot change cadence.
	if thrust > 0.01:
		# Quick short steps off the mark, then long strides with a glide in
		# each one. Hustling and crossing over need quicker foot recovery.
		var step_before := floori(_stride / PI)
		var cadence := lerpf(1.56, 0.91, smoothstep(0.8, 6.5, speed)) * (0.89 + 0.20 * thrust)
		cadence += 0.18 * absf(skills.crossover)
		if intent_hustle and not skills.tired:
			cadence += 0.245
		_stride += dt * TAU * cadence * smoothstep(0.02, 0.32, thrust)
		if floori(_stride / PI) > step_before and thrust > 0.18 and not intent_brake and skills.backstride < 0.5 and not replaying:
			stride_pushed.emit(clampf(thrust * (1.25 if intent_hustle and not skills.tired else 1.0), 0.2, 1.25))


	# Glide.
	v_f *= exp(-(glide_drag if has_wish else coast_drag) * dt)
	if v_f < 0.0 and not skills.vision and skills.move != SkateSkills.Move.SPIN:
		v_f = move_toward(v_f, 0.0, stop_decel * 0.6 * dt)

	# Edges: kill sideways slide, up to what the edges can hold.
	var before := Vector2(v_f, v_l).length()
	var slip := absf(v_l) / maxf(before, 0.5)
	var scrubbing := (reversing and not skills.vision) or braking
	var hold := stop_decel if scrubbing else edge_hold
	if (skills.vision or skills.move == SkateSkills.Move.SPIN) and not braking:
		hold = 0
	var bite := clampf(v_l * (1.0 - exp(-edge_grip * dt)), -hold * dt, hold * dt)
	v_l -= bite
	# A clean carve hands most of that speed back along the skates.
	if v_f > 0.0 and not scrubbing:
		var lost := before - Vector2(v_f, v_l).length()
		v_f += lost * carve_retention * (1.0 - smoothstep(0.45, 0.9, slip))

	if _braking > 0 or (reversing and not skills.vision):
		var sp := Vector2(v_f, v_l).length()
		if sp > 0.0:
			var pressure := maxf(_braking, 0.42 if reversing and not skills.vision else 0.0)
			var keep := maxf(0.0, sp - pressure * stop_decel * dt) / sp
			v_f *= keep
			v_l *= keep

	var scrape_target := smoothstep(2.6, 6.0, absf(v_l)) * (0.18 if skills.vision else 1.0)
	if braking:
		scrape_target = maxf(scrape_target, smoothstep(0.5, 4.0, speed))
	scrape = lerpf(scrape, scrape_target, 1.0 - exp(-14.0 * dt))

	if skills.move == SkateSkills.Move.SPIN:
		velocity = vel * exp(-0.55 * dt)
	else:
		velocity = fwd * v_f + right * v_l
	move_and_slide()
	_separate(dt)
	velocity.y = 0.0
	global_position.y = 0.0
	rotation.y = yaw
	accel = accel.lerp((velocity - vel) / dt, 1.0 - exp(-12.0 * dt))

	# Stick. Online, the stick and the puck are the host's business.
	if net_mode != Net.NONE:
		return
	if striking():
		if puck == null or skills.stick_lock > 0.0:
			cancel_charge()
		else:
			skills.slap_swing = maxf(0.0, skills.slap_swing - dt / DOWNSWING)
			if skills.slap_swing < 0.0001:
				_strike(_strike_velocity)
	if _charging:
		charge = minf(_charge_limit, charge + dt / charge_time)
		if charge >= 0.58 and deke * stick_side >= -0.35:
			slap_wind = true
	else:
		slap_wind = false
	_windup = lerpf(_windup, charge, 1.0 - exp(-18.0 * dt))
	_follow = move_toward(_follow, 0.0, dt * 4.0)
	_dribble += dt * 10.0 * clampf(speed / 4.0, 0.35, 1.0)
	if _poke_time > 0.0:
		_poke_time -= dt
		_try_strip()
	elif skills.dss and puck == null and skills.defend.length() > 0.25:
		_try_dss_deflect()
	_try_pickup()


## Flat on the ice or frozen solid: can't skate, shoot or pick the puck up.
func helpless() -> bool:
	return down > 0.0 or iced > 0.0


## Arcade: count the timers down. True while the skater is out of the play, in
## which case they only slide to a stop.
func _tick_arcade(dt: float) -> bool:
	ghost = maxf(0.0, ghost - dt)
	jets = maxf(0.0, jets - dt)
	rally = maxf(0.0, rally - dt)
	cannon = maxf(0.0, cannon - dt)
	steady = maxf(0.0, steady - dt)
	if not helpless():
		return false
	down = maxf(0.0, down - dt)
	iced = maxf(0.0, iced - dt)
	if not helpless():
		steady = Arcade.STEADY_SECONDS
	cancel_charge()
	skills.reset_input()
	thrust = 0.0
	scrape = 0.0
	_turn_velocity = 0.0
	_poke_time = 0.0
	var before := velocity
	velocity = Vector3.ZERO if iced > 0.0 else velocity * exp(-1.7 * dt)
	move_and_slide()
	velocity.y = 0.0
	global_position.y = 0.0
	rotation.y = yaw
	accel = accel.lerp((velocity - before) / dt, 1.0 - exp(-12.0 * dt))
	return true


## Unit vector the skater is facing.
func facing() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Where the stick blade sits, in the skater's own space (+Z forward, -X right).
func blade_local() -> Vector3:
	# During a slap shot windup, keep the carried puck sitting cleanly on the
	# forehand tee spot out in front while the visual stick whips high behind!
	if ((_charging and slap_wind) or striking()) and puck != null:
		return skills.blade(Vector3(-stick_side * 0.52, 0.0, 0.94))
	var side := 0.48 + 0.16 * _windup + 0.08 * skills.curl_load
	if puck != null and not _charging:
		side += sin(_dribble) * 0.085
	var reach := 1.10 - 0.46 * _windup - 0.14 * skills.curl_load * (1.0 - absf(deke) * 0.5) + 0.32 * _follow
	var across := lerpf(-stick_side * side, -signf(deke) * 1.02, absf(deke))
	if skills.protect and puck != null:
		reach *= 0.72
		across = -deke * 0.88
	if puck == null and (skills.defend.length() > 0.3 or skills.dss):
		var direction := Vector3(skills.defend.x, 0, skills.defend.y) if skills.defend.length() > 0.2 else facing()
		var dss_reach := 1.50 if (_poke_time > 0 or skills.dss) else 1.15
		return Basis(Vector3.UP, -yaw) * direction.normalized() * dss_reach
	return skills.blade(Vector3(across, 0.0, reach - absf(deke) * 0.32))


func get_blade_position() -> Vector3:
	return global_position + Basis(Vector3.UP, yaw) * blade_local()


## Position and heading smoothed between physics ticks, for drawing.
func render_position() -> Vector3:
	return _prev_pos.lerp(global_position, Engine.get_physics_interpolation_fraction()) + render_offset


func render_stride() -> float:
	return lerpf(_prev_stride, _stride, Engine.get_physics_interpolation_fraction())


func render_yaw() -> float:
	return lerp_angle(_prev_yaw, yaw, Engine.get_physics_interpolation_fraction()) + render_turn


## Online: let a correction fade out of the picture. Once a frame.
func ease_render(dt: float) -> void:
	if render_offset != Vector3.ZERO:
		render_offset *= exp(-11.0 * dt)
		if render_offset.length_squared() < 0.000004:
			render_offset = Vector3.ZERO
	if render_turn != 0.0:
		render_turn *= exp(-11.0 * dt)
		if absf(render_turn) < 0.002:
			render_turn = 0.0


func is_charging() -> bool:
	return _charging


func striking() -> bool:
	return skills.slap_swing > 0.0


## Latch the deepest pull so crossing neutral on the way up preserves power.
func draw_stick(depth: float) -> void:
	var limit := lerpf(0.35, 1.0, smoothstep(0.52, 0.94, depth))
	if not _charging:
		begin_charge(true)
		_charge_limit = limit
	else:
		_charge_limit = maxf(_charge_limit, limit)


func begin_charge(slap := false) -> void:
	if _charging or striking() or skills.stick_lock > 0 or frozen or helpless():
		return
	_charging = true
	_charge_limit = 1.0
	charge = 0.0
	slap_wind = slap


func release_shot(one_timer := false, bonus_power := 0.0) -> void:
	if not _charging:
		return
	var was_slap := slap_wind
	var raw_charge := charge
	var power := clampf(maxf(charge, bonus_power), 0.0, 1.0)
	_charging = false
	slap_wind = false
	charge = 0.0
	if puck == null:
		return
	var raw := _shot_input()
	var origin := puck.global_position
	var level := _assist(true)
	var line := _shot_opening(origin, raw)
	var pull := _shot_pull(line, raw, level)
	var dir := raw.slerp(line.normalized(), pull) if pull > 0 else raw
	var speed := lerpf(shot_speed_min, shot_speed_max, power)
	var backhand := not was_slap and deke * stick_side < -0.35
	skills.shot = "WRIST"
	if one_timer:
		skills.shot = "ONE-TIMER"
		skills.slap_peak = 0.96
		speed = shot_speed_max * 0.94
	elif backhand:
		skills.shot = "BACKHAND"
		speed *= 0.78
	elif was_slap or power >= 0.76:
		skills.shot = "SLAP"
		speed = maxf(speed, lerpf(shot_speed_min + 7.0, shot_speed_max, maxf(power, 0.52)))
		# A fast down-up gesture is still a slap shot, with a shorter backswing.
		skills.slap_peak = 0.45 + 0.55 * raw_charge
	elif power < 0.2:
		skills.shot = "SNAP"
		speed = maxf(speed, shot_speed_max * 0.56)
	var across := absf(velocity.dot(dir.cross(Vector3.UP)))
	var load := scrape * 0.4 + across * 0.032 + maxf(0, velocity.length() - 6) * 0.04
	load += (1.0 - facing().dot(dir)) * 0.12 + skills.bumped
	if backhand or power >= 0.76:
		load += 0.085
	if skills.role == SkateSkills.Role.SNIPER:
		load *= 0.64
	skills.accuracy = clampf(1.0 - load, 0.25, 1.0)
	# Arcade: everything leaves the stick harder, and a loaded cannon goes
	# dead straight at full power however it was struck.
	var loaded := cannon > 0.0
	if loaded:
		skills.shot = "CANNON"
		skills.accuracy = 1.0
		skills.slap_peak = 0.45 + 0.55 * raw_charge
		speed = maxf(speed, shot_speed_max) * Arcade.CANNON_POWER
	elif Arcade.live != null:
		speed *= Arcade.SHOT_POWER
	# Repeatable drift toward the direction of travel rewards setting the edges.
	if is_human:
		var bias := -1.0 if velocity.dot(dir.cross(Vector3.UP)) > 0 else 1.0
		var drift := bias * (1.0 - skills.accuracy) * 0.063
		if pull > 0 and level >= Controls.Assist.STANDARD:
			# A clean stride benefits most. A bump or hard stop still spoils the release.
			drift *= 1.0 - pull * skills.accuracy * (0.70 if level == Controls.Assist.STRONG else 0.38)
		dir = dir.rotated(Vector3.UP, drift)
	skills.shot_side = -1.0 if backhand and not loaded and not one_timer else 1.0
	var shot_velocity := dir * (speed + maxf(0.0, velocity.dot(dir)) * 0.4)
	if was_slap and not one_timer and not backhand:
		# Commit the actual line (including skating error) at release. The
		# blade can travel a metre sideways before a slap shot makes contact.
		_strike_point = Vector3.ZERO
		if pull > 0.5 and absf(dir.x) > 0.1:
			_strike_point = origin + dir * (line.x / dir.x)
		_strike_velocity = shot_velocity
		skills.shot_follow = 0.0
		skills.slap_swing = 1.0
		return
	_strike(shot_velocity)


func _strike(shot_velocity: Vector3) -> void:
	if _strike_point != Vector3.ZERO:
		var to := (_strike_point - puck.global_position).slide(Vector3.UP)
		if to.x * shot_velocity.x > 0 and to.angle_to(shot_velocity) < deg_to_rad(25.0):
			shot_velocity = to.normalized() * shot_velocity.length()
		_strike_point = Vector3.ZERO
	var loaded := skills.shot == "CANNON"
	if loaded:
		cannon = 0.0
	skills.slap_swing = 0.0
	_follow = 1.0
	_launch(shot_velocity)
	if loaded and Arcade.live != null:
		Arcade.live.fire_cannon(self)


enum Pass { FLAT, SAUCER, BANK, GIVE_GO }


func _assist(shooting: bool) -> Controls.Assist:
	if not is_human:
		return Controls.Assist.LIGHT
	var level := Controls.Assist.AUTO
	if player.pad != null:
		level = player.pad.assist(shooting) as Controls.Assist
	elif Controls.live != null:
		level = Controls.live.shot_assist if shooting else Controls.live.pass_assist
	if level == Controls.Assist.AUTO:
		return Controls.Assist.STRONG if Arcade.live != null else Controls.Assist.STANDARD
	return level


func pass_puck(power := 0.0, kind := Pass.FLAT) -> void:
	if puck == null or skills.stick_lock > 0:
		return
	pass_to(pick_pass_target(kind), power, kind)


## A null receiver plays the puck into space along the stick.
func pass_to(mate: Skater, power := 0.0, kind := Pass.FLAT) -> void:
	if puck == null or mate == self or skills.stick_lock > 0:
		return
	_follow = 0.6
	skills.pass_kind = kind
	skills.pass_follow = 1.0
	var p := puck
	var level := _assist(false)
	var launch := pass_velocity(mate, power, kind)
	if kind == Pass.SAUCER:
		skills.notify("SAUCER")
	elif kind == Pass.BANK:
		skills.notify("BANK")
	elif kind == Pass.GIVE_GO and mate != null:
		mate.skills.return_to = self
		mate.skills.return_time = 2.5
		skills.cut_time = 2.5
		skills.notify("GIVE & GO")
	_launch(launch, true)
	if mate != null:
		p.pass_target = mate
		p.pass_assist = level
		p.pass_bank = kind == Pass.BANK
		pass_made.emit(mate)


## Preview and release share the same path. Once launched the puck is free.
func pass_velocity(mate: Skater, power: float, kind: int) -> Vector3:
	if mate == null:
		var raw := _stick_direction()
		var pace := pass_speed + power * 8 + maxf(0.0, velocity.dot(raw)) * 0.4
		if kind == Pass.BANK:
			raw.z += 1.3 if global_position.z >= 0 else -1.3
		return raw.normalized() * pace + Vector3.UP * (3.3 if kind == Pass.SAUCER else 0.0)
	var origin := puck.global_position
	var dist := origin.distance_to(mate.global_position)
	var speed := clampf(9.0 + dist * 0.75, 11.0, 19.0) + clampf(power, 0, 1) * 7.0
	var touch := skills.role == SkateSkills.Role.PLAYMAKER
	var travel := minf(1.2, dist / speed) * (1.0 if touch else 0.84)
	var level := _assist(false)
	if level >= Controls.Assist.STANDARD and kind != Pass.BANK:
		# Crisp taps, same top speed. Solve twice for a moving receiver, allowing
		# for the puck slowing on the ice and the receiver coasting between strides.
		speed += (2.4 if level == Controls.Assist.STRONG else 1.2) * (1.0 - power)
		for i in 2:
			var run := origin.distance_to(mate.global_position + mate.velocity * travel)
			var pace := speed - (0.5 * puck.ice_friction * travel if kind != Pass.SAUCER else 0.0)
			travel = minf(1.45, run / pace)
		if not touch:
			travel *= 1.0 - mate.coast_drag * travel * 0.5
	var lead := mate.global_position + mate.velocity * travel
	lead.x = clampf(lead.x, -puck.rink_half.x + 0.6, puck.rink_half.x - 0.6)
	lead.z = clampf(lead.z, -puck.rink_half.y + 0.6, puck.rink_half.y - 0.6)
	var dir := lead - origin
	dir.y = 0
	var arc := 0.0
	if kind == Pass.SAUCER:
		arc = minf(3.8, puck.gravity * dir.length() / speed * 0.46)
	elif kind == Pass.BANK:
		# Unfold the path at the nearer bank. Snow slows the normal
		# component more than the tangential one on the second leg.
		var wall := (1.0 if origin.z + lead.z >= 0 else -1.0) * (puck.rink_half.y - Puck.RADIUS)
		dir.z = wall - origin.z + (wall - lead.z) * 0.92 / maxf(puck.restitution, 0.1)
		speed = maxf(22.0, speed + 5.0)
	return dir.normalized() * speed + Vector3.UP * arc


## Aim at the jersey. Rank the teammates inside the cone by direction,
## distance and how open their lanes will be.
func pick_pass_target(kind := Pass.FLAT) -> Skater:
	if team == null:
		return null
	var level := _assist(false)
	var cone := 52.0
	if level >= Controls.Assist.STANDARD:
		cone = 105.0 if level == Controls.Assist.STRONG else 78.0
	var dir := _stick_direction()
	var aimed := intent_move.length() > 0.35
	var best: Skater
	var best_score := INF
	var origin := puck.global_position if puck != null else global_position
	for mate in team.skaters:
		if mate == self or mate.frozen or mate.helpless() or mate.skills.stick_lock > 0:
			continue
		var to := (mate.global_position - global_position).slide(Vector3.UP)
		var dist := to.length()
		if dist < 1.2 or dist > 34.0:
			continue
		var angle := dir.angle_to(to)
		if aimed and angle > deg_to_rad(cone):
			continue
		var score := angle + dist * 0.009 if aimed else angle * 0.32 + dist * 0.036
		if kind != Pass.BANK and (not aimed or level >= Controls.Assist.STANDARD):
			var lane := mate.global_position + mate.velocity * minf(dist / 17.0, 1.0) - origin
			var risk := _lane_risk(origin, lane, kind == Pass.SAUCER)
			# Let a decisive stick override coverage. Neutral prefers an open lane.
			score += risk * (smoothstep(0.0, 0.38, angle) * 0.58 if aimed else 1.65)
		if skills.pass_held and mate == skills.pass_lock and level >= Controls.Assist.STANDARD:
			score -= 0.14
		if score < best_score:
			best_score = score
			best = mate
	return best


func _lane_risk(origin: Vector3, lane: Vector3, saucer: bool) -> float:
	var risk := 0.0
	var length_sq := maxf(0.01, lane.length_squared())
	for foe in all:
		if foe.team == team or foe.frozen or foe.helpless():
			continue
		var offset := foe.global_position - origin
		var along := clampf(offset.dot(lane) / length_sq, 0.0, 1.0)
		var gap := (offset - lane * along).length()
		var cover := 1.0 - smoothstep(0.55, 1.6, gap)
		if saucer and along > 0.15 and along < 0.78:
			cover *= 0.2
		risk = maxf(risk, cover)
	return risk


## Jab the stick at the puck. Knocks it off an opponent's stick if it connects.
func poke() -> void:
	if puck != null or _poke_cooldown > 0.0 or frozen or skills.stick_lock > 0 or helpless():
		return
	_poke_time = 0.2
	_poke_cooldown = 0.5
	_follow = 1.0
	poked.emit()


## Called on a skater who has just lost the puck: they can't grab it straight back.
func lose_puck(recover_seconds: float) -> void:
	if skills.move != SkateSkills.Move.LOOSE:
		skills.move = SkateSkills.Move.NONE
	skills.clear_pass()
	_pickup_cooldown = maxf(_pickup_cooldown, recover_seconds)
	cancel_charge()


func cancel_charge() -> void:
	skills.slap_swing = 0.0
	_strike_velocity = Vector3.ZERO
	_strike_point = Vector3.ZERO
	_charging = false
	slap_wind = false
	charge = 0.0


## Put the skater somewhere instantly (faceoffs).
func teleport(to: Vector3, new_yaw: float) -> void:
	skills.reset()
	pose_reset += 1
	_turn_velocity = 0
	_braking = 0
	_stride = 0
	_prev_stride = 0
	thrust = 0
	scrape = 0
	intent_brake = false
	intent_hustle = false
	_start_time = 0
	_stop_armed = false
	_cut_burst = 0.0
	slap_wind = false
	_charge_limit = 1.0
	_strike_velocity = Vector3.ZERO
	_strike_point = Vector3.ZERO
	_poke_time = 0
	_poke_cooldown = 0
	_pickup_cooldown = 0
	_settle_time = 0
	_follow = 0
	_windup = 0
	global_position = Vector3(to.x, 0.0, to.z)
	yaw = new_yaw
	rotation.y = yaw
	velocity = Vector3.ZERO
	accel = Vector3.ZERO
	_prev_pos = global_position
	_prev_yaw = yaw
	deke = 0.0
	stick_input = 0.0
	celebrating = false
	_charging = false
	charge = 0.0
	intent_move = Vector2.ZERO
	down = 0.0
	iced = 0.0
	steady = 0.0
	ghost = 0.0
	jets = 0.0
	rally = 0.0
	cannon = 0.0


## Flip the puck high. It clears the snowbanks, so aim it down the ice.
func flip_puck() -> void:
	if puck == null or skills.stick_lock > 0:
		return
	_follow = 0.8
	skills.shot = "FLIP"
	skills.shot_side = 1.0
	skills.accuracy = 1.0
	_launch(_shot_input() * 10.0 + Vector3.UP * 6.5)


func _shot_input() -> Vector3:
	var dir := _stick_direction()
	return facing() if skills.vision and dir.dot(facing()) <= 0.05 else dir


## Select the opening nearest the stick, from the front of the goal only.
## Practice allows either end. AI and deliberate dumps keep their own aim.
func _shot_opening(origin: Vector3, dir: Vector3) -> Vector3:
	if not is_human or team == null:
		return Vector3.ZERO
	var goal := team.target_goal
	if practice and dir.x * team.attack_dir < 0:
		goal = team.own_goal
	if goal == null or (origin - goal.global_position).dot(goal.front_normal()) < 0.5:
		return Vector3.ZERO
	var offset := goal.global_basis.z * Goal.MOUTH_OFFSET
	var center := (goal.global_position - origin).slide(Vector3.UP)
	var left := center + offset
	var right := center - offset
	return left if dir.dot(left.normalized()) >= dir.dot(right.normalized()) else right


func _shot_pull(line: Vector3, dir: Vector3, level: Controls.Assist) -> float:
	if line == Vector3.ZERO:
		return 0.0
	var angle := rad_to_deg(dir.angle_to(line))
	if level == Controls.Assist.LIGHT:
		return aim_assist_strength if angle < aim_assist_cone_deg else 0.0
	var strong := level == Controls.Assist.STRONG
	var distance_fade := smoothstep(7.5, 23.5, line.length())
	var cone := lerpf(42.0 if strong else 26.0, aim_assist_cone_deg, distance_fade)
	var center := 0.970 if strong else 0.956
	if skills.role == SkateSkills.Role.SNIPER:
		center = lerpf(center, 1.0, 0.5)
	# Ease out at the edge so steering wide for a rebound stays possible.
	var strength := lerpf(center, aim_assist_strength, distance_fade)
	return strength * (1.0 - smoothstep(cone * 0.62, cone, angle))


## The same guided line as the release, before skating and contact error.
func aim_direction() -> Vector3:
	var raw := _shot_input()
	var origin := puck.global_position if puck != null else get_blade_position()
	var level := _assist(true)
	var line := _shot_opening(origin, raw)
	var pull := _shot_pull(line, raw, level)
	return raw.slerp(line.normalized(), pull) if pull > 0 else raw


## The stick direction if it is held over, otherwise where the skater faces.
func _stick_direction() -> Vector3:
	var wish := Vector3(intent_move.x, 0.0, intent_move.y)
	if wish.length() > 0.35:
		return wish.normalized()
	return facing()


func _launch(puck_velocity: Vector3, is_pass := false) -> void:
	var p := puck
	if not is_pass:
		skills.shot_contact = to_local(p.global_position).slide(Vector3.UP)
		# On a one-timer the pass may enter the pickup circle right beside the skates;
		# keep the visual contact point in front of the lead skate so the stick sweeps through cleanly.
		if skills.shot == "ONE-TIMER":
			skills.shot_contact.z = maxf(skills.shot_contact.z, 0.72)
		skills.shot_angle = angle_difference(yaw, atan2(puck_velocity.x, puck_velocity.z))
		skills.shot_follow = 1.0
	if not is_pass and is_human:
		skills.aim_result = _shot_line(p.global_position, puck_velocity)
	_pickup_cooldown = 0.4
	p.shoot(puck_velocity, self, is_pass)
	if not is_pass:
		shot_taken.emit(puck_velocity.length())


## Project the release onto the goal face. Deflections can change the result.
func _shot_line(origin: Vector3, speed: Vector3) -> String:
	if absf(speed.y) > 0.2:
		return "AIRBORNE"
	if absf(speed.x) < 0.1:
		return "WIDE"
	var goal := team.target_goal
	if practice and speed.x * team.attack_dir < 0:
		goal = team.own_goal
	var travel := (goal.global_position.x - origin.x) / speed.x
	if travel < 0 or speed.dot(goal.front_normal()) >= 0:
		return "OFF ANGLE"
	var gap := absf(absf(origin.z + speed.z * travel - goal.global_position.z) - Goal.MOUTH_OFFSET)
	var clearance := gap - (Goal.MOUTH_WIDTH * 0.5 - Puck.RADIUS)
	if clearance <= 0:
		return "ON LINE"
	if clearance > 2.5:
		return "WIDE"
	return "%d CM WIDE" % ceili(clearance * 100)


func _try_pickup() -> void:
	if puck != null or _pickup_cooldown > 0.0 or skills.stick_lock > 0:
		return
	if _free_puck == null:
		_free_puck = get_tree().get_first_node_in_group(&"puck") as Puck
		if _free_puck == null:
			return
	var p := _free_puck
	if p.state != Puck.State.FREE or p.global_position.y > 0.5:
		return
	if p.reserved_team != null and p.reserved_team != team:
		return
	# Nobody blocks or catches a cannon shot from the other side.
	if p.blaze >= 1.0 and p.last_touch != null and p.last_touch.team != team:
		return
	var pp := Vector2(p.global_position.x, p.global_position.z)
	var blade := get_blade_position()
	var to_blade := pp.distance_to(Vector2(blade.x, blade.z))
	var to_feet := pp.distance_to(Vector2(global_position.x, global_position.z))
	if skills.blocking and to_feet < 1.12 and p.velocity.length() > 5 and p.last_touch != self:
		var normal := (p.global_position - global_position).slide(Vector3.UP).normalized()
		if normal.length_squared() > 0.5 and p.velocity.dot(normal) < 0:
			var incoming := p.velocity.length()
			p.knock_loose(p.velocity.bounce(normal) * 0.37, self)
			_pickup_cooldown = 0.18
			skills.notify("BLOCK")
			shot_blocked.emit(incoming)
			if team != null:
				team.count("blocks")
			if is_human:
				player.rumble(0.35, 0.64, 0.17)
			return
	if p.global_position.y > 0.21:
		return
	# A rally gives the whole team softer hands; Vision squared to the play widens interceptions.
	var reach := pickup_radius * (Arcade.RALLY_HANDS if rally > 0.0 else 1.0)
	if skills.vision and p.last_touch != null and p.last_touch.team != team:
		reach *= 1.18
	var intended := p.pass_target == self
	var feet_reach := 0.55
	var hands := 0.0
	if intended and p.pass_assist >= Controls.Assist.STANDARD:
		hands = 1.0 if p.pass_assist == Controls.Assist.STRONG else 0.55
		reach += hands * 0.34
		feet_reach += hands * 0.34
	if to_blade > reach and to_feet > feet_reach:
		return
	var closing := (p.velocity - velocity).length()
	# Don't vacuum up a teammate's pass while it is travelling to its target.
	if not intended and p.pass_target != null and p.pass_target.team == team and p.velocity.length() > 4:
		return
	var limit := catch_speed
	if intended:
		limit *= 1.52 + hands * 0.18 - 0.25 * scrape - 0.14 * float(facing().dot(p.velocity.normalized()) > 0.55)
	if closing < limit:
		var action := skills.queued if intended else ""
		skills.queued = ""
		skills.catch_recoil = clampf(closing / 16.0, 0.15, 1.0)
		p.attach(self)
		_settle_time = 0.28 if intended else 0.4
		puck_gained.emit()
		caught_puck.emit(closing, intended)
		if action == "shot":
			begin_charge()
			release_shot(true)
			if team != null:
				team.count("one_timers")
		elif action == "pass":
			pass_puck(0.3)
			skills.notify("ONE TOUCH")
	elif intended:
		p.knock_loose(p.velocity * 0.42 + velocity * 0.2, self)
		_pickup_cooldown = 0.19
		skills.notify("BOBBLE")
		puck_bobbled.emit(closing)
	elif to_feet < 0.45:
		# Too hot to handle: it glances off the skates.
		var incoming := p.velocity.length()
		var away := (p.global_position - global_position)
		away.y = 0.0
		p.velocity = p.velocity.bounce(away.normalized()) * 0.35
		p.last_touch = self
		shot_blocked.emit(incoming * 0.7)


func _try_strip() -> void:
	if _free_puck == null:
		return
	var p := _free_puck
	var victim := p.carrier
	if victim == null or victim == self or (team != null and victim.team == team):
		return
	if victim._settle_time > 0.0 or victim.skills.shielded(victim, self) or victim.ghost > 0.0:
		return
	var blade := get_blade_position()
	var flat := Vector2(p.global_position.x, p.global_position.z)
	var near_blade := flat.distance_to(Vector2(blade.x, blade.z)) < poke_reach
	var near_body := flat.distance_to(Vector2(global_position.x, global_position.z)) < 0.9
	if not near_blade and (not near_body or skills.defend.length() > 0.3):
		return
	var scatter := Vector3(sim_rng.randf_range(-0.7, 0.7), 0.0, sim_rng.randf_range(-0.7, 0.7))
	var dir := (facing() + scatter).normalized()
	p.knock_loose(dir * sim_rng.randf_range(3.5, 6.0) + velocity * 0.5, self)
	victim.lose_puck(0.7)
	victim.stripped.emit(self)
	_pickup_cooldown = 0.12
	_poke_time = 0.0


## Active Defensive Skill Stick sweep (RB + RS): deflects loose pucks or
## exposed carries that pass across the extended stick blade.
func _try_dss_deflect() -> void:
	if _free_puck == null or _poke_cooldown > 0.0:
		return
	var p := _free_puck
	if p.global_position.y > 0.42:
		return
	var blade := get_blade_position()
	var flat := Vector2(p.global_position.x, p.global_position.z)
	if flat.distance_to(Vector2(blade.x, blade.z)) > 0.52:
		return
	if p.state == Puck.State.CARRIED:
		var victim := p.carrier
		if victim == null or victim == self or (team != null and victim.team == team):
			return
		if victim._settle_time > 0.0 or victim.skills.shielded(victim, self) or victim.ghost > 0.0:
			return
		var sweep := Vector3(skills.defend.x, 0.0, skills.defend.y).normalized()
		p.knock_loose(sweep * 4.5 + velocity * 0.4, self)
		victim.lose_puck(0.55)
		victim.stripped.emit(self)
		poked.emit()
		_poke_cooldown = 0.42
		_pickup_cooldown = 0.12
	elif p.state == Puck.State.FREE and p.last_touch != null and p.last_touch.team != team and p.velocity.length() > 5.0:
		var sweep := Vector3(skills.defend.x, 0.0, skills.defend.y).normalized()
		p.knock_loose(p.velocity * 0.30 + sweep * 3.8, self)
		poked.emit()
		skills.notify("DEFLECT", 0.55)
		_poke_cooldown = 0.35


## Skaters who overlap are eased apart instead of colliding like walls, so a
## crowd around the puck never locks up.
func _separate(dt: float) -> void:
	var push := Vector3.ZERO
	for other in all:
		if other == self:
			continue
		var away := global_position - other.global_position
		away.y = 0.0
		var dist := away.length()
		if dist < 0.9 and dist > 0.001:
			push += away / dist * (0.9 - dist)
	if push != Vector3.ZERO:
		global_position += push * 7.0 * dt
	# A defender skating alongside the carrier can seal the inside lane
	# and steer them toward the bank without a full hit.
	if puck != null:
		for other in all:
			if other.team == team or not other.skills.vision or skills.shielded(self, other):
				continue
			var away := global_position - other.global_position
			var gap := away.length()
			if gap < 0.01 or gap > 1.25:
				continue
			var normal := away / gap
			var closing := (other.velocity - velocity).dot(normal)
			if closing > 0.0:
				var force := 4.0 if skills.role == SkateSkills.Role.GRINDER else 7.0
				velocity += normal * minf(3.0, closing) * dt * force * (1 - smoothstep(0.75, 1.25, gap))
