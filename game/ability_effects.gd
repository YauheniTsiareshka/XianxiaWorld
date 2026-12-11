extends Node2D

const Simulation = preload("res://world_simulation.gd")
const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const MeditationAura = preload("res://meditation_aura.gd")
const TownResident = preload("res://town_resident.gd")
const TINTS := [Color("89e0ad"), Color("94d9ff"), Color("69dedc")]
const WAVE_TINT := Color("71eacb")
const ORB_TINT := Color("62cddd")
const ICE_FLIGHT_TIME := 0.40
const DUEL_CHARGE_SECONDS := Simulation.STRIKE_WINDUP * 0.40

var simulation: Simulation
var origin := Vector2.ZERO
var show_target := false
var aim_ability := -1
var aim_direction := Vector2.ZERO
var visible_residents: Array[TownResident] = []

func _draw() -> void:
	if simulation == null:
		return
	var combat := simulation.abilities
	if show_target:
		draw_target(HeroAbilities.TARGET_POINT - origin, combat)
	for shot in combat.projectiles:
		if shot.kind == HeroAbilities.ProjectileKind.BASIC_ATTACK:
			draw_orb(shot)
		elif shot.kind == HeroAbilities.ProjectileKind.WATER_WAVE:
			draw_water_wave(shot.position() - origin, shot.direction, (shot.duration - shot.remaining) * shot.speed, minf(1.0, shot.remaining * 12.0))
		else:
			draw_wave(shot.position() - origin, shot.direction, 1.0 - shot.remaining / shot.duration, minf(1.0, shot.remaining * 12.0))
	if combat.wave_burst_remaining > 0.0:
		var point := combat.wave_burst_point - origin
		var fade := combat.wave_burst_remaining / HeroAbilities.WAVE_BURST_DURATION
		if combat.wave_burst_ability == Cultivation.WATER_ATTACK:
			draw_ripples(point, fade, 1.08)
		else:
			draw_wave_burst(point, fade)
	if combat.teleport_remaining > 0.0:
		draw_teleport(combat)
	if combat.basic_impact_remaining > 0.0:
		var fade := combat.basic_impact_remaining / HeroAbilities.BASIC_IMPACT_DURATION
		var point := combat.basic_impact_point - origin
		draw_circle(point, lerpf(0.20, 0.53, 1.0 - fade), Color(ORB_TINT, fade * 0.85), false, 0.065, true)
		draw_circle(point, 0.22 * fade, Color("d4fbff", fade * 0.9), true, -1.0, true)
	var ice_target := combat.ice_target - origin
	if combat.ice_impact_remaining > 0.0:
		draw_ice_impact(ice_target, combat.ice_impact_remaining / HeroAbilities.ICE_IMPACT_DURATION)
	if combat.beam_remaining > 0.0:
		var from := combat.beam_from - origin - Vector2(0.0, 0.9)
		var to := combat.beam_to - origin - Vector2(0.0, 0.9)
		var tint: Color = Color("f29d72") if combat.beam_ability < 0 else TINTS[Cultivation.ability_manual(combat.beam_ability)]
		tint.a = combat.beam_remaining / HeroAbilities.BEAM_DURATION
		draw_line(from, to, Color(tint, tint.a * 0.35), 0.3, true)
		draw_line(from, to, tint, 0.08, true)
		draw_circle(to, 0.20, tint, false, 0.07, true)
	var hero := simulation.hero_point - origin
	if aim_ability >= 0 and aim_direction != Vector2.ZERO:
		draw_aim(hero)
	if combat.guard_remaining > 0.0:
		var tint: Color = TINTS[Cultivation.ability_manual(combat.guard_ability)]
		draw_circle(hero - Vector2(0.0, 0.83), 0.97, Color(tint, 0.14), true, -1.0, true)
		draw_arc(hero - Vector2(0.0, 0.83), 0.97, 0.0, TAU, 28, Color(tint, 0.82), 0.065, true)
		if combat.guard_ability == Cultivation.WATER_DEFENCE:
			draw_ripples(hero, 1.0 - fposmod(combat.guard_remaining * 1.6, 1.0), 1.1)
	if combat.casting >= 0:
		var tint: Color = TINTS[Cultivation.ability_manual(combat.casting)]
		var preparation := simulation.hero.ability_prepare_time(combat.casting)
		var fraction := clampf(1.0 - combat.cast_remaining / preparation, 0.0, 1.0)
		if combat.casting == HeroAbilities.ICE_NEEDLE:
			var flight := minf(ICE_FLIGHT_TIME, preparation * 0.8)
			draw_ice_volley(hero + HeroAbilities.PROJECTILE_OFFSET, ice_target, 1.0 - combat.cast_remaining / flight)
		draw_cast_bar(hero, fraction, tint)
	if simulation.hero.breaking_through():
		draw_breakthrough_charge(hero, simulation.hero)
	for resident in visible_residents:
		if resident.cultivation != null and resident.cultivation.breaking_through():
			draw_breakthrough_charge(resident.point - origin, resident.cultivation)
	draw_region_combat()

func draw_breakthrough_charge(feet: Vector2, cultivator: Cultivation) -> void:
	var colors := MeditationAura.colors_for_realm(cultivator.realm())
	var progress := cultivator.breakthrough_charge(simulation.elapsed)
	var center := feet - Vector2(0, 0.65)
	var radius := lerpf(1.70, 0.20, smoothstep(0.0, 1.0, progress))
	var strength := smoothstep(0.0, 0.20, progress)
	for index in 12:
		var angle := TAU * index / 12.0 + progress * TAU * 1.15
		var width := radius * (1.0 if index % 2 == 0 else 0.76)
		var point := center + Vector2.from_angle(angle) * Vector2(width, width * 0.64)
		var tail := center + Vector2.from_angle(angle - 0.30) * Vector2(width + 0.18, (width + 0.18) * 0.64)
		var tint: Color = colors[index % 2]
		draw_line(tail, point, Color(tint, strength * 0.25), 0.11, true)
		draw_line(tail.lerp(point, 0.55), point, Color(tint, strength * 0.72), 0.038, true)
		draw_circle(point, 0.036 + progress * 0.025, Color(tint.lightened(0.34), strength), true, -1.0, true)
	var core := smoothstep(0.35, 1.0, progress)
	draw_circle(center, 0.15 + core * 0.21, Color(colors[0], core * 0.27), true, -1.0, true)
	draw_circle(center, 0.055 + core * 0.08, Color(colors[1], core * 0.87), true, -1.0, true)

func draw_breakthrough_release(feet: Vector2, realm: int, age: float, success: bool) -> void:
	var progress := clampf(age / (Simulation.COMBAT_VISUAL_LIFETIME if success else 0.47), 0.0, 1.0)
	if progress >= 1.0:
		return
	var colors := MeditationAura.colors_for_realm(realm)
	var tint: Color = colors[0]
	var light: Color = colors[1]
	var center := feet - Vector2(0, 0.65)
	var spread := 1.0 - pow(1.0 - progress, 2.4)
	var fade := pow(1.0 - progress, 1.65)
	if success:
		var flash := pow(1.0 - progress, 5.0)
		draw_circle(center, 0.44 + spread * 0.92, Color(tint, flash * 0.47), true, -1.0, true)
		draw_circle(center, 0.23 + spread * 0.45, Color(light, flash * 0.86), true, -1.0, true)
		for ring in 2:
			var radius := 0.43 + spread * (2.05 - ring * 0.74)
			var points := PackedVector2Array()
			for index in 33:
				points.append(feet + Vector2.from_angle(TAU * index / 32.0) * Vector2(radius, radius * 0.51))
			draw_polyline(points, Color(tint, fade * (0.82 - ring * 0.34)), 0.063, true)
	for index in (18 if success else 10):
		var angle := index * 2.39996
		var radius := 0.25 + spread * (1.18 + (index % 5) * 0.24) * (1.0 if success else 0.43)
		var direction := Vector2.from_angle(angle) * Vector2(1.0, 0.63)
		var spark := center + direction * radius - Vector2(0, progress * 0.29)
		if success:
			draw_line(spark - direction * (0.18 + 0.21 * fade), spark, Color(tint, fade * 0.71), 0.052, true)
		draw_circle(spark, 0.025 + fade * (0.036 if success else 0.018), Color(light, fade * (0.96 if success else 0.52)), true, -1.0, true)

func draw_region_combat() -> void:
	var extent := get_viewport_rect().size / maxf(scale.x, 1.0)
	var visible := Rect2(-position / scale, extent).grow(2.0)
	for cue in simulation.combat_visuals:
		var from: Vector2 = cue.from - origin
		var to: Vector2 = cue.to - origin
		if not visible.has_point(to) and not visible.has_point(from):
			continue
		var age := simulation.elapsed - float(cue.at)
		match cue.kind:
			&"breakthrough_success", &"breakthrough_failed":
				draw_breakthrough_release(to, int(cue.amount), age, cue.kind == &"breakthrough_success")
			&"windup":
				if age < Simulation.STRIKE_WINDUP:
					var charge := clampf(age / Simulation.STRIKE_WINDUP, 0.05, 1.0)
					var tint := Color("f6a66f")
					draw_arc(from, 0.46, -PI * 0.5, TAU * charge - PI * 0.5, 24, tint, 0.073, true)
					draw_line(from, from.move_toward(to, 0.94), Color(tint, charge * 0.72), 0.10, true)
			&"duel_cast":
				if simulation.duel_opponent != null and age < Simulation.STRIKE_WINDUP:
					draw_duel_cast(from, simulation.hero_point - origin, int(cue.amount), age)
			&"duel_impact":
				var ability := int(cue.amount)
				var duration := HeroAbilities.ICE_IMPACT_DURATION if ability == Cultivation.ICE_NEEDLE else HeroAbilities.WAVE_BURST_DURATION
				var fade := 1.0 - age / duration
				if fade > 0.0:
					var point := to + HeroAbilities.TARGET_OFFSET
					match ability:
						HeroAbilities.QI_WAVE:
							draw_wave_burst(point, fade)
						Cultivation.ICE_NEEDLE:
							draw_ice_impact(point, fade)
						Cultivation.WATER_ATTACK:
							draw_ripples(point, fade, 1.08)
			&"slash", &"pulse":
				var alpha := maxf(0.0, 1.0 - age / 0.23)
				if alpha <= 0.0:
					continue
				if cue.kind == &"pulse":
					var shoulder := Vector2(0, -0.85)
					draw_line(from + shoulder, to + shoulder, Color("78dbed", alpha * 0.75), 0.17, true)
					draw_line(from + shoulder, to + shoulder, Color("defdff", alpha), 0.056, true)
				else:
					var direction := from.direction_to(to)
					var center := to - direction * 0.5 - Vector2(0, 0.73)
					draw_arc(center, 0.68, direction.angle() - 0.9, direction.angle() + 0.9, 20, Color("f9c99e", alpha), 0.10, true)
			&"impact", &"hero_impact", &"qi_impact", &"hero_qi_impact":
				var qi: bool = cue.kind == &"qi_impact" or cue.kind == &"hero_qi_impact"
				var player: bool = cue.kind == &"hero_impact" or cue.kind == &"hero_qi_impact"
				draw_damage(to, float(cue.amount), age, player, qi)

func draw_duel_cast(from: Vector2, to: Vector2, ability: int, age: float) -> void:
	if age < DUEL_CHARGE_SECONDS:
		draw_cast_bar(from, age / DUEL_CHARGE_SECONDS, TINTS[Cultivation.ability_manual(ability)])
		return
	var start := from + HeroAbilities.PROJECTILE_OFFSET
	var target := to + HeroAbilities.TARGET_OFFSET
	var progress := clampf((age - DUEL_CHARGE_SECONDS) / (Simulation.STRIKE_WINDUP - DUEL_CHARGE_SECONDS), 0.0, 1.0)
	var point := start.lerp(target, progress)
	var direction := start.direction_to(target)
	match ability:
		HeroAbilities.QI_WAVE:
			draw_wave(point, direction, progress, 1.0)
		Cultivation.ICE_NEEDLE:
			draw_ice_volley(start, target, progress)
		Cultivation.WATER_ATTACK:
			draw_water_wave(point, direction, start.distance_to(point), 1.0)

func draw_damage(feet: Vector2, amount: float, age: float, player: bool, qi: bool) -> void:
	var flash := maxf(0.0, 1.0 - age / 0.22)
	if flash > 0.0:
		var impact := feet - Vector2(0, 0.93)
		var tint := Color("7eddf4" if qi else "ff9178", flash * 0.8)
		draw_arc(impact, 0.24 + age * 0.9, 0, TAU, 22, tint, 0.067, true)
	var font := ThemeDB.fallback_font
	var font_size := 17 if player else 13
	var value := ("−%.0f ци" if qi else "−%.0f ХП") % amount
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var opacity := clampf((Simulation.COMBAT_VISUAL_LIFETIME - age) * 3.2, 0.0, 1.0)
	var label_offset := Vector2(-width * 0.5, -16.0 if qi else 0.0)
	draw_set_transform(feet - Vector2(0, 1.72 + age * 1.15), 0.0, Vector2.ONE / scale)
	draw_string_outline(font, label_offset, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color("17232b", opacity))
	var ink := Color("9fe4f8" if qi else ("ff9f87" if player else "ffe1b9"), opacity)
	draw_string(font, label_offset, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
	draw_set_transform(Vector2.ZERO)

func draw_aim(feet: Vector2) -> void:
	var is_wave := aim_ability == HeroAbilities.QI_WAVE
	var tint: Color = WAVE_TINT if is_wave else TINTS[Cultivation.ability_manual(aim_ability)]
	var start := feet + HeroAbilities.PROJECTILE_OFFSET if is_wave else feet
	var end := start + aim_direction * simulation.hero.ability_range(aim_ability)
	draw_dashed_line(start, end, Color(tint, 0.70), 0.059, 0.28, true, true)
	if is_wave:
		draw_circle(end, 0.14, tint, false, 0.046, true)
	else:
		for side in [-1, 1]:
			draw_line(end, end - aim_direction.rotated(side * 0.54) * 0.55, tint, 0.08, true)

func draw_teleport(combat: HeroAbilities) -> void:
	var departure := combat.teleport_from - origin
	var arrival := combat.teleport_to - origin
	var fade := combat.teleport_remaining / HeroAbilities.TELEPORT_DURATION
	var tint: Color = TINTS[Cultivation.ability_manual(combat.teleport_ability)]
	draw_line(departure, arrival, Color(tint, fade * fade * 0.48), 0.055, true)
	if combat.teleport_ability == Cultivation.ICE_MOVEMENT:
		draw_ice_impact(departure, fade)
		draw_ice_impact(arrival, fade)
	else:
		draw_ripples(departure, fade, 1.04)
		draw_ripples(arrival, fade, 1.34 if combat.teleport_ability == Cultivation.WATER_ESCAPE else 1.04)

func draw_ripples(point: Vector2, fade: float, size: float) -> void:
	var tint: Color = TINTS[2]
	for index in 3:
		var radius := size * lerpf(0.42, 1.2, 1.0 - fade) * (1.0 - index * 0.21)
		var ring := PackedVector2Array()
		for segment in 33:
			var offset := Vector2.from_angle(segment * TAU / 32.0) * radius
			offset.y *= 0.55
			ring.append(point + offset)
		draw_polyline(ring, Color(tint.lightened(index * 0.12), fade * (0.87 - index * 0.12)), 0.072, true)

func draw_water_wave(point: Vector2, direction: Vector2, traveled: float, fade: float) -> void:
	for index in 3:
		var offset := index * 0.46
		if offset > traveled:
			break
		var crest := PackedVector2Array()
		for segment in range(-9, 10):
			var span := segment / 9.0
			crest.append(point + direction * (0.48 * (1.0 - span * span) - offset) + direction.orthogonal() * span * (0.7 + index * 0.13))
		draw_polyline(crest, Color(TINTS[2], fade * 0.31), 0.24, true)
		draw_polyline(crest, Color("d3ffff", fade * (1.0 - index * 0.23)), 0.075, true)

func draw_cast_bar(feet: Vector2, progress: float, tint: Color) -> void:
	var zoom := maxf(scale.x, 1.0)
	var width := roundf(clampf(zoom * 1.9, 36.0, 76.0))
	var border := Rect2(-width * 0.5, 6.0, width, 7.0)
	var track := border.grow(-1.0)
	var filled := roundf(track.size.x * progress)
	draw_set_transform(feet, 0.0, Vector2.ONE / zoom)
	draw_rect(border.grow(1.0), Color("0d161aeb"))
	draw_rect(border, Color("7d8270"))
	draw_rect(track, Color("17242c"))
	if filled > 0.0:
		draw_rect(Rect2(track.position, Vector2(filled, track.size.y)), tint.darkened(0.16))
		draw_rect(Rect2(track.position, Vector2(filled, 1.0)), tint.lightened(0.17))
	draw_set_transform(Vector2.ZERO)

func draw_orb(shot: HeroAbilities.Projectile) -> void:
	var point := shot.position() - origin
	var faded := minf(1.0, shot.remaining * 25.0)
	var traveled := (shot.duration - shot.remaining) * shot.speed
	for index in range(1, 4):
		var distance := index * 0.25
		if distance < traveled:
			var tail := point - shot.direction * distance
			draw_circle(tail, 0.16 / sqrt(index), Color(ORB_TINT, faded * 0.35 / index), true, -1.0, true)
	draw_circle(point, 0.37, Color(ORB_TINT, faded * 0.22), true, -1.0, true)
	draw_circle(point, 0.23, Color(ORB_TINT, faded), true, -1.0, true)
	draw_circle(point + shot.direction * 0.06, 0.13, Color("e4fcff", faded), true, -1.0, true)

func draw_wave(point: Vector2, forward: Vector2, progress: float, opacity: float) -> void:
	var side := forward.orthogonal()
	var half_width := lerpf(0.55, 0.91, progress)
	var front := PackedVector2Array()
	var inner := PackedVector2Array()
	for index in range(17):
		var u := index / 8.0 - 1.0
		var curve := 1.0 - u * u
		var edge := point + side * u * half_width + forward * (0.50 * curve)
		front.append(edge)
		if index > 0 and index < 16:
			inner.append(edge - forward * (0.26 * curve))
	for trail in [2, 1]:
		var echo := PackedVector2Array()
		for p in front:
			echo.append(p - forward * (0.30 * trail))
		draw_polyline(echo, Color(WAVE_TINT, opacity * 0.20 / trail), 0.095, true)
	draw_polyline(front, Color(WAVE_TINT, opacity * 0.23), 0.29, true)
	inner.reverse()
	var crescent := front.duplicate()
	crescent.append_array(inner)
	draw_colored_polygon(crescent, Color(WAVE_TINT, opacity * 0.85))
	draw_polyline(front, Color("d5ffea", opacity), 0.062, true)

func draw_wave_burst(point: Vector2, opacity: float) -> void:
	var size := lerpf(0.24, 0.95, 1.0 - opacity)
	draw_arc(point, size, 0.0, TAU, 22, Color(WAVE_TINT, opacity * 0.78), 0.06, true)
	for index in range(7):
		var ray := Vector2.from_angle(index * TAU / 7.0 + 0.31)
		draw_line(point + ray * size * 0.66, point + ray * size * 1.23, Color("ccffe8", opacity), 0.047, true)

func draw_ice_volley(from: Vector2, target: Vector2, time: float) -> void:
	var forward := (target - from).normalized()
	var side := forward.orthogonal()
	for lane in range(-1, 2):
		var delay := (lane + 1) * 0.12
		var progress := clampf((time - delay) / (1.0 - delay), 0.0, 1.0)
		var spread := 0.20 * (1.0 - progress) + 0.53 * sin(progress * PI)
		var tip := from.lerp(target, progress) + side * lane * spread
		var extension := clampf((time - delay + 0.60) / 0.60, 0.0, 1.0)
		if extension <= 0.0:
			continue
		var heading := (target - from - side * lane * 0.23).normalized()
		draw_ice_shard(tip, heading, lerpf(0.24, 0.89, extension), lerpf(0.035, 0.085, extension), extension)

func draw_ice_impact(point: Vector2, fade: float) -> void:
	var radius := lerpf(0.15, 0.72, 1.0 - fade)
	draw_circle(point, 0.34 * fade, Color("b0ebff", 0.39 * fade), true, -1.0, true)
	for index in 7:
		var direction := Vector2.from_angle(index * TAU / 7.0 + 0.30)
		var length := 0.12 + (index % 3) * 0.045
		draw_ice_shard(point + direction * radius, direction, length, 0.036, fade)

func draw_ice_shard(tip: Vector2, direction: Vector2, length: float, half_width: float, opacity: float) -> void:
	var ridge := tip - direction * length * 0.56
	var bevel := direction.orthogonal() * half_width
	var tail := tip - direction * length
	var bright := ridge - bevel
	var shadow := ridge + bevel
	draw_colored_polygon(PackedVector2Array([tip, bright, tail, shadow]), Color("163f63", opacity))
	draw_colored_polygon(PackedVector2Array([tip, ridge, tail, shadow]), Color("4caedd", opacity))
	draw_colored_polygon(PackedVector2Array([tip, bright, tail, ridge]), Color("d0f7ff", opacity))
	draw_line(tip, ridge, Color("ffffff", opacity * 0.90), 0.025, true)

func draw_target(point: Vector2, combat: HeroAbilities) -> void:
	var pole := Color("493426")
	var wood := Color("a57547") if combat.target_hp > 0.0 else Color("705c4b")
	draw_circle(point, 0.49, Color("221a156c"))
	draw_rect(Rect2(point + Vector2(-0.15, -1.72), Vector2(0.30, 1.72)), pole)
	var head := point - Vector2(0.0, 1.10)
	draw_circle(head, 0.57, pole, true, -1.0, true)
	draw_circle(head, 0.49, wood, true, -1.0, true)
	draw_arc(head, 0.34, 0.0, TAU, 20, Color("e1a97b"), 0.09, true)
	draw_circle(head, 0.13, Color("713d32"), true, -1.0, true)
	if combat.response_remaining > 0.0:
		draw_arc(head, 0.63, -PI * 0.5, TAU * combat.response_remaining - PI * 0.5, 22, Color("f4b77a"), 0.07, true)
	var zoom := maxf(scale.x, 1.0)
	draw_set_transform(point - Vector2(0.0, 1.92), 0.0, Vector2.ONE / zoom)
	var font := ThemeDB.fallback_font
	var caption := "Учебная мишень" if combat.target_hp > 0.0 else "Мишень восстанавливается"
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var baseline := Vector2(-width * 0.5, -12.0)
	draw_string_outline(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color("17242c"))
	draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("f0e2c6"))
	draw_rect(Rect2(-24.0, -6.0, 48.0, 4.0), Color("36231d"))
	draw_rect(Rect2(-24.0, -6.0, 48.0 * combat.target_hp / HeroAbilities.TARGET_HP, 4.0), Color("e49d6e"))
	draw_set_transform(Vector2.ZERO)
