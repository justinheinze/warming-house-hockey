class_name FieldGuide
extends RefCounted
## Key order on every line: pad, WASD, arrows. The pad and WASD columns
## follow the Controls tab in Settings; the arrow-keys set is fixed.
static func pages(pro: bool, controls: Controls = null) -> Array:
	var set := controls if controls != null else Controls.new()
	# A key by the control it is on, and a pad button by the name the game uses for it.
	var k := func(action: String) -> String: return set.key_name(action)
	var b := func(id: String) -> String: return set.button_name(id)
	var mod_key: String = k.call("modifier")
	var mod_pad: String = b.call("lb")
	var hands := set.hands()
	return [
		["SKATING & DEFENSE",
			"CONTROLS|Gamepad    /    WASD    /    Arrow keys",
			"HUSTLE|%s   /   %s   /   Period      •      Hold or pump to burst" % [b.call("l3" if pro else "rt"), k.call("hustle")],
			"VISION  •  MOHAWK|%s   /   %s   /   U      •      Backskate, pivot & face play" % [b.call("lt" if pro else "l3"), k.call("vision")],
			"BODY CHECK|%s   /   %s   /   Slash      •      %s" % [
				"%s down then up or %s" % [hands, b.call("b")] if pro else b.call("b"), k.call("brake"), "Flick up to shove" if pro else "Lean into the check"],
			"PROTECT   /   BLOCK|%s   /   %s   /   O      •      Shield or block" % [
				"%s + %s sideways  /  %s" % [b.call("l3"), hands, mod_pad] if pro else b.call("r3"), k.call("guard")],
			"POKE  •  SKILL STICK|%s   /   %s   /   N      •      %s" % [
				b.call("rb" if pro else "x"), k.call("shoot"),
				"Tap to poke, hold + %s to sweep" % hands if pro else "Aim the blade with %s" % hands],
			"STICK LIFT|%s   /   %s + %s   /   B + N" % [
				"%s or %s" % [b.call("a"), b.call("x")] if pro else "%s + %s" % [mod_pad, b.call("x")], mod_key, k.call("shoot")],
			"SWITCH|%s   /   %s   /   M      •      Without the puck" % [b.call("rt" if pro else "a"), k.call("pass")]],
		["HANDS & FAKES",
			"MODIFIER|Hold %s   /   %s   /   B with the puck" % [mod_pad, mod_key],
			"SHOULDER FAKE|Tap %s   /   %s on its own" % [mod_pad, mod_key],
			"TOE DRAG|%s down   /   %s   /   0" % [hands, k.call("stick_down")],
			"THROUGH THE LEGS|%s left   /   %s   /   7" % [hands, k.call("stick_left")],
			"SPIN-O-RAMA|%s right   /   %s   /   9      •      Set your edges first" % [hands, k.call("stick_right")],
			"LOOSE PUCK|%s up   /   %s   /   8      •      Chase the puck down" % [hands, k.call("stick_up")],
			"ONE-HAND TUCK|%s   /   %s   /   Comma" % [b.call("y"), k.call("flip")],
			"SKATE KICK|%s   /   %s   /   Slash      •      Brace with %s" % [b.call("b"), k.call("brake"), b.call("a" if pro else "b")]],
		["MOVE THE PUCK",
			"CONTROLS|Gamepad    /    WASD    /    Arrow keys",
			"PASS|%s   /   %s   /   M      •      Hold for power, %s cancels" % [b.call("rt" if pro else "a"), k.call("pass"), mod_pad],
			"LEAD PASS|Aim toward a teammate or center for an open lane",
			"SAUCER|%s   /   %s   /   Y      •      Lift over a stick" % [
				b.call("rb") if pro else "%s + %s" % [mod_pad, b.call("rb")], k.call("sauce")],
			"BANK|%s + %s   /   %s + %s   /   B + Y      •      Off the side bank" % [
				mod_pad, b.call("rb" if pro else "rt"), mod_key, k.call("sauce")],
			"GIVE & GO|%s + %s   /   %s + %s   /   B + M      •      Skate for the return" % [mod_pad, b.call("rt" if pro else "a"), mod_key, k.call("pass")],
			"ONE TOUCH|Tap %s just before receiving a pass" % b.call("rt" if pro else "a"),
			"FLIP  •  DUMP|%s   /   %s   /   Comma      •      Watch the snowbanks" % [
				"%s or %s + %s up" % [b.call("y"), b.call("rb"), hands] if pro else b.call("y"), k.call("flip")]],
		["FINISHING",
			"WRIST  •  SNAP|Hold %s sideways & roll up, flick up, or tap %s / %s" % [hands, b.call("x"), k.call("shoot")],
			"SLAP SHOT|Hold %s down, pull farther for power, flick up (or hold %s / %s)" % [hands, b.call("x"), k.call("shoot")],
			"DEKE  •  CURL|%s left or right   /   %s or %s   /   7 or 9" % [hands, k.call("stick_left"), k.call("stick_right")],
			"BACKHAND|Hold the puck on the off side and roll %s up" % hands,
			"FAKE SLAP SHOT|%s   /   %s + %s   /   B + N" % [
				b.call("r3") if pro else "%s + %s" % [mod_pad, b.call("x")], mod_key, k.call("shoot")],
			"ONE-TIMER|Pull %s down or tap shoot as a pass arrives" % hands,
			"AIM|%s stick / movement picks a pocket. Tune assists in Settings" % ("Right" if set.swapped() else "Left")],
		["ARCADE RULES",
			"HOW|Game setup      •      RULES      •      ARCADE",
			"HEAT|Passes, shots, steals and hits fill your team's meter",
			"SPECIAL|%s + %s   /   %s   /   6      •      When the meter is full" % [b.call("lt"), b.call("rt"), k.call("special")],
			"BIG HIT|Body check with a run at them knocks them flat",
			"COLD SNAP   /   CANNON|Two-Way freezes them     •     Sniper's shot can't be stopped",
			"RALLY   /   JETS|Playmaker lifts the team     •     Speedster bowls them over",
			"GHOST   /   AVALANCHE|Dangler can't be touched     •     Grinder flattens them",
			"LONG SHOT|A goal from your own half counts double"]
	]
