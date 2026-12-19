extends Node2D

const Simulation = preload("res://world_simulation.gd")
const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const MeditationAura = preload("res://meditation_aura.gd")
const TownResident = preload("res://town_resident.gd")
const LakeFX=preload("res://lake_effects.gd")
const TINTS := [Color("89e0ad"), Color("94d9ff"), Color("69dedc"), Color("ff7734"), Color("96bff8"), Color("87de54"), Color("7ce3ba"), Color("ffc582"), Color("b497ff"), Color("ff3159"), Color("ffac60"), Color("7ea9ff"), Color("47e8ff"), Color("dd58fb"), Color("d4ac63"), Color("ffac51"), Color("ccf6ff"), Color("e6bd67"), Color("91e768"), Color("74baff"), Color("49efc0")]
const WAVE_TINT := Color("71eacb")
const ORB_TINT := Color("62cddd")
const ICE_FLIGHT_TIME := 0.40
const NPC_TRAVEL_EFFECTS := [&"npc_cast", &"npc_projectile", &"npc_teleport"]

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
		var point := shot.position() - origin
		var traveled := (shot.duration - shot.remaining) * shot.speed
		if shot.kind == HeroAbilities.ProjectileKind.BASIC_ATTACK:
			draw_orb(point, shot.direction, traveled, shot.remaining)
		elif shot.kind == HeroAbilities.ProjectileKind.WATER_WAVE:
			draw_water_wave(point, shot.direction, traveled, minf(1.0, shot.remaining * 12.0))
		else:
			draw_wave(point, shot.direction, 1.0 - shot.remaining / shot.duration, minf(1.0, shot.remaining * 12.0))
	if combat.wave_burst_remaining > 0.0:
		draw_spell_impact(combat.wave_burst_point - origin, combat.wave_burst_ability, combat.wave_burst_remaining / HeroAbilities.WAVE_BURST_DURATION)
	if combat.teleport_remaining > 0.0:
		draw_teleport(combat.teleport_from - origin, combat.teleport_to - origin, combat.teleport_ability,
			combat.teleport_remaining / HeroAbilities.TELEPORT_DURATION)
	if combat.basic_impact_remaining > 0.0:
		draw_spell_impact(combat.basic_impact_point - origin, -1, combat.basic_impact_remaining / HeroAbilities.BASIC_IMPACT_DURATION)
	var ice_target := combat.ice_target - origin
	if combat.ice_impact_remaining > 0.0:
		draw_spell_impact(ice_target, HeroAbilities.ICE_NEEDLE, combat.ice_impact_remaining / HeroAbilities.ICE_IMPACT_DURATION)
	if combat.beam_remaining > 0.0:
		var from := combat.beam_from - origin - Vector2(0.0, 0.9)
		var to := combat.beam_to - origin - Vector2(0.0, 0.9)
		var tint: Color = Color("f29d72") if combat.beam_ability < 0 else TINTS[Cultivation.ability_manual(combat.beam_ability)]
		tint.a = combat.beam_remaining / HeroAbilities.BEAM_DURATION
		if combat.beam_ability >= 0:
			draw_spell_impact(to, combat.beam_ability, tint.a)
		else:
			draw_line(from, to, Color(tint, tint.a * 0.35), 0.3, true)
			draw_line(from, to, tint, 0.08, true)
			draw_circle(to, 0.20, tint, false, 0.07, true)
	var hero := simulation.hero_point - origin
	if aim_ability >= 0 and aim_direction != Vector2.ZERO:
		draw_aim(hero)
	draw_defence(hero, combat)
	if combat.casting >= 0:
		draw_cast(hero, ice_target, combat.casting, simulation.hero.ability_prepare_time(combat.casting), combat.cast_remaining)
	if simulation.hero.breaking_through():
		draw_breakthrough_charge(hero, simulation.hero)
	for resident in visible_residents:
		draw_orbit(resident,resident.cultivation,resident.point-origin)
		if simulation.society.sect.active_lessons.has(resident):
			draw_lesson(resident, simulation.society.sect.active_lessons[resident])
		if simulation.resident_fights.has(resident):
			draw_defence(resident.point - origin, simulation.resident_fights[resident].abilities)
		if resident.cultivation != null and resident.cultivation.breaking_through():
			draw_breakthrough_charge(resident.point - origin, resident.cultivation)
	draw_region_combat()
	draw_orbit(null,simulation.hero,hero)
	for flight in simulation.flights:
		var spread := 0.0 if flight.slot == 0 else (0.36 if flight.slot == 1 else -0.36)
		draw_artifact(flight.point-origin+HeroAbilities.PROJECTILE_OFFSET+flight.heading.orthogonal()*spread,flight.heading,flight.item,true)

func draw_orbit(owner: TownResident,c: Cultivation,feet: Vector2) -> void:
	if c == null or c.gear.active_count == 0 or c.hp <= 0.0:
		return
	var slot := 0
	for id in Cultivation.Equipment.ACTIVE:
		for n in c.gear.worn[id]:
			var away := false
			for flight in simulation.flights:
				if flight.actor == owner and flight.item == id and flight.copy == n:
					away = true
					break
			var angle := simulation.elapsed * 1.65 + TAU * slot / c.gear.active_count
			slot += 1
			if not away:
				var pos := feet + Vector2(cos(angle)*0.86,-1.28+sin(angle)*0.32)
				draw_artifact(pos,Vector2.UP.rotated(cos(angle)*0.38),id,false)

func draw_artifact(p: Vector2,axis: Vector2,id: int,flying: bool) -> void:
	# Triangulate the small blade and wings near zero even after travelling kilometres.
	draw_set_transform(p)
	draw_local_artifact(axis, id, flying)
	draw_set_transform(Vector2.ZERO)

func draw_local_artifact(axis: Vector2, id: int, flying: bool) -> void:
	var p := Vector2.ZERO
	if id == Cultivation.Equipment.MIRROR:
		var r := 0.48 if flying else 0.36
		if flying:
			draw_line(p-axis*1.6,p,Color("75ecff88"),0.27,true)
		draw_circle(p,r,Color("296688"))
		draw_arc(p,r,0,TAU,24,Color("fcdfa0"),0.05,true)
		for i in 6:
			var ray := axis.rotated(i*TAU/6.0)
			draw_line(p,p+ray*r*0.86,Color("bbfaff"),0.05,true)
		draw_circle(p,r*0.3,Color.WHITE)
		return
	if id == Cultivation.Equipment.CRANE:
		draw_crane(p,axis if flying else Vector2.RIGHT,flying)
		return
	var tint: Color = [Color("64efe1"),Color("ffe49c"),Color("87baff"),Color("c598ff"),Color("ff8568")][id]
	var d := axis * (1.0 if flying else 0.72)
	var side := d.orthogonal()
	var tip := p+d*0.83
	var base := p-d*0.32
	if flying:
		draw_line(p-d*1.94,p,Color(tint,0.24),0.17,true)
		draw_line(p-d*1.37,p,Color(tint,0.73),0.05,true)
	draw_line(base,tip,Color(tint,0.28),0.31,true)
	draw_line(base-d*0.29,base,Color("3a2932"),0.1,true)
	draw_colored_polygon(PackedVector2Array([base-side*0.09,tip,base+side*0.09]),tint)
	draw_line(base,tip,Color.WHITE,0.041,true)
	draw_line(base-side*0.21,base+side*0.21,Color("ffce66"),0.077,true)
	draw_circle(base-d*0.29,0.064,tint)

func draw_crane(p: Vector2,axis: Vector2,flying: bool) -> void:
	var d := axis * (1.0 if flying else 0.76)
	var side := d.orthogonal()
	var span := 0.51 + 0.18 * sin(simulation.elapsed * (17.0 if flying else 6.0))
	if flying:
		draw_line(p-d*1.6,p,Color("65eace77"),0.18,true)
	for sign_value in [-1,1]:
		var wing: Vector2 = side * span * sign_value
		draw_colored_polygon(PackedVector2Array([p-d*0.42,p+d*0.16,p+wing-d*0.17,p+wing*0.5-d*0.32]),Color("fff9e0"))
		draw_line(p+wing-d*0.17,p+wing*0.5-d*0.32,Color("244b58"),0.075,true)
	draw_colored_polygon(PackedVector2Array([p-d*0.63,p+side*0.14,p+d*0.55,p-side*0.14]),Color("9eeddb"))
	draw_line(p+d*0.12,p+d*0.51,Color.WHITE,0.11,true)
	draw_line(p+d*0.51,p+d*0.72,Color("e9b55e"),0.05,true)
	draw_circle(p+d*0.51,0.09,Color("e34439"),true,-1.0,true)

func draw_lesson(mentor: TownResident, pupil: TownResident) -> void:
	var branch := mentor.cultivation.active_manual
	var start := mentor.point - origin - Vector2(0, 0.78)
	var end := pupil.point - origin - Vector2(0, 1.1)
	var axis := start.direction_to(end)
	var phase := fposmod(simulation.elapsed * 0.55 + branch * 0.28, 1.0)
	for i in 4:
		var t := phase - 0.055 * i
		if t <= 0.0:
			continue
		var p := start.lerp(end, t) + axis.orthogonal() * sin(t * TAU) * 0.24
		var glow := sin(t * PI) * (1.0 - i * 0.21)
		draw_circle(p, 0.27, Color(TINTS[branch], glow * 0.3))
		draw_mote(p, axis.rotated(t * PI), branch, 0.23 - 0.04 * i, glow)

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
		if cue.kind == &"npc_guard" and cue.has("actor"):
			# A broken curtain must disappear before its original duration expires.
			continue
		if not visible.has_point(to) and not visible.has_point(from):
			if cue.kind not in NPC_TRAVEL_EFFECTS or not from.is_finite() or not to.is_finite():
				continue
			var span := Rect2(from.min(to), (to - from).abs()).grow(1.0)
			if not span.intersects(visible):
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
			&"npc_cast", &"npc_projectile", &"npc_impact", &"npc_guard", &"npc_teleport":
				draw_npc_cue(cue.kind, int(cue.amount), from, to, age, float(cue.get("duration", 0.0)))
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

func draw_npc_cue(kind: StringName, ability: int, from: Vector2, to: Vector2, age: float, duration: float) -> void:
	if age < 0.0 or ability < -1 or ability >= Cultivation.ABILITY_LAYOUT.size():
		return
	var target := to + HeroAbilities.TARGET_OFFSET
	match kind:
		&"npc_cast":
			if ability < 0:
				return
			var preparation := duration if duration > 0.0 else float(Cultivation.ability_definition(ability).get("prepare", Simulation.STRIKE_WINDUP))
			if age < preparation:
				draw_cast(from, target, ability, preparation, preparation - age)
		&"npc_projectile":
			draw_npc_projectile(from, target, ability, age, duration)
		&"npc_impact":
			var lifetime := duration if duration > 0.0 else spell_impact_duration(ability)
			if age < lifetime:
				draw_spell_impact(target, ability, 1.0 - age / lifetime)
		&"npc_guard":
			var lifetime := duration if duration > 0.0 else 4.0
			if ability >= 0 and age < lifetime:
				draw_guard(to, ability, lifetime - age)
		&"npc_teleport":
			var lifetime := duration if duration > 0.0 else HeroAbilities.TELEPORT_DURATION
			if ability >= 0 and age < lifetime:
				draw_teleport(from, to, ability, 1.0 - age / lifetime)

func draw_npc_projectile(from: Vector2, target: Vector2, ability: int, age: float, duration: float) -> void:
	var start := from + HeroAbilities.PROJECTILE_OFFSET
	var length := start.distance_to(target)
	var speed := HeroAbilities.BASIC_ATTACK_SPEED if ability == -1 else HeroAbilities.WAVE_SPEED
	var lifetime := duration if duration > 0.0 else length / speed
	if age >= lifetime:
		return
	var progress := age / lifetime
	var point := start.lerp(target, progress)
	var direction := start.direction_to(target)
	var remaining := lifetime - age
	match ability:
		-1:
			draw_orb(point, direction, length * progress, remaining)
		HeroAbilities.QI_WAVE:
			draw_wave(point, direction, progress, minf(1.0, remaining * 12.0))
		Cultivation.WATER_ATTACK:
			draw_water_wave(point, direction, length * progress, minf(1.0, remaining * 12.0))

static func spell_impact_duration(ability: int) -> float:
	match ability:
		-1: return HeroAbilities.BASIC_IMPACT_DURATION
		Cultivation.ICE_NEEDLE: return HeroAbilities.ICE_IMPACT_DURATION
	return HeroAbilities.WAVE_BURST_DURATION

func draw_spell_impact(point: Vector2, ability: int, fade: float) -> void:
	if ability>=0 and Cultivation.ability_manual(ability) in Cultivation.LAKE_BOOKS:
		LakeFX.impact(self,point,ability,fade)
		return
	match ability:
		-1:
			draw_circle(point, lerpf(0.20, 0.53, 1.0 - fade), Color(ORB_TINT, fade * 0.85), false, 0.065, true)
			draw_circle(point, 0.22 * fade, Color("d4fbff", fade * 0.9), true, -1.0, true)
		HeroAbilities.QI_WAVE:
			draw_wave_burst(point, fade)
		Cultivation.ICE_NEEDLE:
			draw_ice_impact(point, fade)
		Cultivation.WATER_ATTACK:
			draw_ripples(point, fade, 1.08)
		_:
			if ability >= 0 and Cultivation.ability_kind(ability) == Cultivation.AbilityType.AREA:
				var radius: float = Cultivation.ability_definition(ability).range
				var school := Cultivation.ability_manual(ability)
				if school in Cultivation.NORTHERN:
					var hue: Color = TINTS[school]
					draw_circle(point,radius,Color(hue,fade*0.16))
					draw_arc(point,radius,0,TAU,96,Color(hue,fade),0.18,true)
					for i in 48:
						var arm := Vector2.from_angle(i*TAU/6.0)
						var t := float(1+i/6)/8.0
						if school==Cultivation.ECLIPSE:
							arm = arm.rotated(3.2*t+fade*2.7)
							t *= 0.25+fade*0.75
						var tip := point+arm*radius*t
						draw_line(tip,tip+arm.orthogonal()*fade,Color(hue,fade*0.7),0.14,true)
						draw_mote(tip,arm,school,0.87,fade)
					return
				draw_circle(point, radius, Color("8460ef", fade * 0.16))
				draw_arc(point, radius, 0, TAU, 80, Color("ddd2ff", fade), 0.12, true)
				for i in 36:
					var end := point + Vector2.from_angle(i * 2.4) * sqrt((i + 1) / 36.0) * radius
					draw_line(end, end + Vector2(0.9, -3.2) * fade, Color("b7aaff", fade * 0.74), 0.09, true)
					draw_mote(end, Vector2.UP, Cultivation.STAR, 0.58, fade)
			elif ability >= 0:
				draw_branch_burst(point, ability, fade)

# Embers, steel plates or paired leaves, shared by casts, guards and landings.
func draw_mote(p: Vector2, axis: Vector2, manual: int, size: float, opacity: float) -> void:
	var along := axis * size
	var across := along.orthogonal() * 0.48
	var tint: Color = TINTS[manual]
	match manual:
		Cultivation.FIRE:
			draw_circle(p, size * 0.9, Color(tint, opacity * 0.32))
			draw_colored_polygon(PackedVector2Array([p + along, p + across, p - along * 0.5, p - across]), Color(tint, opacity))
			draw_circle(p, size * 0.32, Color("ffec94", opacity))
		Cultivation.STEEL:
			var plate := PackedVector2Array([p - along * 0.66 - across, p + along * 0.64 - across,
				p + along, p + along * 0.64 + across, p - along * 0.66 + across])
			draw_colored_polygon(plate, Color(tint.darkened(0.35), opacity))
			draw_polyline(plate, Color("deefff", opacity), 0.045, true)
		Cultivation.FROST:
			draw_circle(p,size*0.8,Color(tint,opacity*0.2))
			draw_colored_polygon(PackedVector2Array([p+along,p+across*0.64,p-along,p-across*0.64]),Color(tint,opacity))
			draw_line(p-along,p+along,Color("eaffff",opacity),0.065,true)
		Cultivation.ECLIPSE:
			draw_circle(p,size*0.53,Color("280f48",opacity))
			draw_arc(p,size*0.62,axis.angle()-2.1,axis.angle()+2.1,16,Color(tint,opacity),0.11,true)
			draw_arc(p,size*0.46,axis.angle()-1.6,axis.angle()+1.6,12,Color("ffe0bc",opacity),0.04,true)
		Cultivation.STAR, Cultivation.CRIMSON:
			draw_circle(p, size * 0.72, Color(tint, opacity * 0.38))
			draw_line(p - along, p + along, Color(tint, opacity), 0.085, true)
			draw_line(p - across, p + across, Color("fff3be", opacity), 0.09, true)
			draw_circle(p, size * 0.26, Color("fff7ec", opacity))
		Cultivation.VINE:
			draw_colored_polygon(PackedVector2Array([p - along, p + across, p + along, p + along * 0.35 - across]), Color(tint, opacity))
			draw_line(p - along, p + along * 0.7, Color("eff6a2", opacity), 0.035, true)

func draw_branch_burst(p: Vector2, id: int, fade: float) -> void:
	var manual := Cultivation.ability_manual(id)
	var passive := Cultivation.ability_kind(id) == Cultivation.AbilityType.ESCAPE
	var radius := (1.55 if passive else 1.0) * (1.15 - fade * 0.9)
	var tint: Color = TINTS[manual]
	draw_circle(p, radius, Color(tint, fade * 0.28))
	draw_arc(p, radius, 0, TAU, 28, Color(tint, fade), 0.07, true)
	var count := 14 if passive else 8
	for i in count:
		var axis := Vector2.from_angle(TAU * i / count)
		draw_mote(p + axis * radius, axis, manual, 0.18 + fade * 0.22, fade)
		if passive and manual == Cultivation.VINE:
			draw_line(p, p + axis * radius * 0.73, Color("ff9fb2", fade), 0.14, true)

func draw_defence(feet: Vector2, combat: HeroAbilities) -> void:
	if combat.lake.active():
		LakeFX.fields(self,feet,combat.lake)
	if combat.guard_remaining > 0.0 and combat.guard_ability >= 0:
		draw_guard(feet, combat.guard_ability, combat.guard_remaining)
	if combat.counter_remaining > 0.0:
		var elapsed := Cultivation.COUNTER_SECONDS - combat.counter_remaining
		var center := feet - Vector2(0, 0.9)
		if elapsed < 0.25:
			draw_ice_impact(center, 1.0 - elapsed / 0.25)
		for i in 3:
			var axis := Vector2.from_angle(elapsed * 2.8 + TAU * i / 3)
			var tip := center + axis * Vector2(1.0, 0.62)
			draw_ice_shard(tip, axis.orthogonal(), 0.46, 0.095, minf(1.0, combat.counter_remaining * 4.0))

func draw_guard(feet: Vector2, ability: int, remaining: float) -> void:
	if Cultivation.ability_manual(ability) in Cultivation.LAKE_BOOKS:
		LakeFX.guard(self,feet-Vector2(0,0.83),ability,remaining)
		return
	var tint: Color = TINTS[Cultivation.ability_manual(ability)]
	var center := feet - Vector2(0.0, 0.83)
	if ability == Cultivation.ICE_GUARD:
		var edge := PackedVector2Array()
		for i in 6:
			var axis := Vector2.from_angle(PI / 6.0 + TAU * i / 6)
			var corner := center + axis * 1.15
			edge.append(corner)
			draw_ice_shard(corner + axis * 0.14, axis, 0.5, 0.105, 0.94)
		draw_colored_polygon(edge, Color(tint, 0.17))
		edge.append(edge[0])
		draw_polyline(edge, Color("c6f4ff"), 0.055, true)
		return
	draw_circle(center, 0.97, Color(tint, 0.14), true, -1.0, true)
	draw_arc(center, 0.97, 0.0, TAU, 28, Color(tint, 0.82), 0.065, true)
	var manual := Cultivation.ability_manual(ability)
	if manual in [Cultivation.STAR, Cultivation.CRIMSON, Cultivation.FROST, Cultivation.ECLIPSE] or manual in Cultivation.BRANCHES:
		for i in 12:
			var axis := Vector2.from_angle(TAU * i / 12 + remaining * (0.25 if manual == Cultivation.STEEL else 1.4))
			draw_mote(center + axis * 0.99, Vector2.UP if manual == Cultivation.FIRE else axis.orthogonal(), manual, 0.31, minf(1, remaining * 4))
	if ability == Cultivation.WATER_DEFENCE:
		draw_ripples(feet, 1.0 - fposmod(remaining * 1.6, 1.0), 1.1)

func draw_cast(feet: Vector2, target: Vector2, ability: int, preparation: float, remaining: float) -> void:
	if ability == HeroAbilities.ICE_NEEDLE:
		var flight := minf(ICE_FLIGHT_TIME, preparation * 0.8)
		draw_ice_volley(feet + HeroAbilities.PROJECTILE_OFFSET, target, 1.0 - remaining / flight)
	var progress := clampf(1.0 - remaining / preparation, 0.0, 1.0)
	var manual := Cultivation.ability_manual(ability)
	if manual in Cultivation.LAKE_BOOKS:
		LakeFX.cast(self,feet,target,ability,progress)
	if manual in [Cultivation.STAR, Cultivation.CRIMSON, Cultivation.FROST, Cultivation.ECLIPSE] or manual in Cultivation.BRANCHES:
		if Cultivation.ability_kind(ability) == Cultivation.AbilityType.AREA:
			var radius: float = Cultivation.ability_definition(ability).range
			draw_arc(feet, radius, -PI / 2, TAU * progress - PI / 2, 80, Color(TINTS[manual], 0.8), 0.09, true)
			for i in 12:
				var axis := Vector2.from_angle(i * TAU / 12.0 + progress)
				draw_mote(feet + axis * radius, axis, manual, 0.4, progress)
		var start := feet + HeroAbilities.PROJECTILE_OFFSET
		var tip := start
		if Cultivation.ability_kind(ability) == Cultivation.AbilityType.ATTACK:
			tip = start.lerp(target, smoothstep(0.32, 1.0, progress))
			var axis := start.direction_to(target)
			for i in 8:
				var t := (i + 1) / 8.0
				var trail := start.lerp(tip, t)
				if manual == Cultivation.VINE:
					trail += axis.orthogonal() * sin(TAU * t) * 0.55
					draw_line(start.lerp(tip, t - 0.125) + axis.orthogonal() * sin(TAU * (t - 0.125)) * 0.55, trail, Color("539646"), 0.08, true)
				if not axis.is_zero_approx():
					draw_mote(trail, axis.rotated(0.6 if i % 2 else -0.6), manual, t * 0.27, t)
		for i in 5:
			var radial := Vector2.from_angle(TAU * i / 5 + progress * PI)
			draw_mote(tip + radial * (0.63 - progress * 0.43), radial, manual, 0.14 + progress * 0.2, progress)
	draw_cast_bar(feet, progress, TINTS[Cultivation.ability_manual(ability)])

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

func draw_teleport(departure: Vector2, arrival: Vector2, ability: int, fade: float) -> void:
	if Cultivation.ability_manual(ability) in Cultivation.LAKE_BOOKS:
		LakeFX.travel(self,departure,arrival,ability,fade)
		return
	var tint: Color = TINTS[Cultivation.ability_manual(ability)]
	draw_line(departure, arrival, Color(tint, fade * fade * 0.48), 0.055, true)
	var manual := Cultivation.ability_manual(ability)
	if manual in [Cultivation.STAR, Cultivation.CRIMSON, Cultivation.FROST, Cultivation.ECLIPSE] or manual in Cultivation.BRANCHES:
		draw_branch_burst(departure, ability, fade)
		draw_branch_burst(arrival, ability, fade)
		var axis := departure.direction_to(arrival)
		if not axis.is_zero_approx():
			for i in 16:
				var at := departure.lerp(arrival, (i + 0.5) / 16.0)
				draw_mote(at + axis.orthogonal() * 0.32 * sin(i + fade * PI), axis, manual, 0.35, fade)
	elif ability == Cultivation.ICE_MOVEMENT:
		draw_ice_impact(departure, fade)
		draw_ice_impact(arrival, fade)
	else:
		draw_ripples(departure, fade, 1.04)
		draw_ripples(arrival, fade, 1.34 if ability == Cultivation.WATER_ESCAPE else 1.04)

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

func draw_orb(point: Vector2, direction: Vector2, traveled: float, remaining: float) -> void:
	var faded := minf(1.0, remaining * 25.0)
	for index in range(1, 4):
		var distance := index * 0.25
		if distance < traveled:
			var tail := point - direction * distance
			draw_circle(tail, 0.16 / sqrt(index), Color(ORB_TINT, faded * 0.35 / index), true, -1.0, true)
	draw_circle(point, 0.37, Color(ORB_TINT, faded * 0.22), true, -1.0, true)
	draw_circle(point, 0.23, Color(ORB_TINT, faded), true, -1.0, true)
	draw_circle(point + direction * 0.06, 0.13, Color("e4fcff", faded), true, -1.0, true)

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
