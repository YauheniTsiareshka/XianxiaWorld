extends RefCounted

# Per fighter, including the hero. All positions are in world metres.
const C = preload("res://cultivation_state.gd")
const F = preload("res://regional_factions.gd")
const TIMERS := ["dive","bastion","bastion_time","smoke","decoy","stun","wall","ancestors","gate"]
var dive := 0.0
var bastion := 0.0
var bastion_time := 0.0
var smoke := 0.0
var decoy := 0.0
var stun := 0.0
var wall := 0.0
var ancestors := 0.0
var gate := 0.0
var gate_point := Vector2.ZERO
var decoy_point := Vector2.ZERO
var wall_point := Vector2.ZERO
var retaliate := false
var world_ref: WeakRef
var owner_ref: WeakRef

func connect_world(world,actor=null) -> void:
	world_ref = weakref(world)
	owner_ref = weakref(actor) if actor != null else null

func world():
	return world_ref.get_ref() if world_ref else null

func owner():
	return owner_ref.get_ref() if owner_ref else null

func active() -> bool:
	return retaliate or dive > 0 or bastion_time > 0 or smoke > 0 or decoy > 0 or stun > 0 or wall > 0 or ancestors > 0 or gate > 0

func save_state() -> Dictionary:
	var state := {"gate_point":gate_point,"wall_point":wall_point,"decoy_point":decoy_point,"retaliate":retaliate}
	for key in TIMERS:
		state[key] = get(key)
	return state

func restore(data:Variant) -> bool:
	if not data is Dictionary or not data.get("retaliate",false) is bool:
		return false
	for key in TIMERS:
		var t:Variant = data.get(key,0.0)
		if not t is float or not is_finite(t) or t < 0 or t > (3000 if key=="bastion" else 8):
			return false
		set(key,t)
	for key in ["gate_point","wall_point","decoy_point"]:
		var p:Variant = data.get(key,Vector2.ZERO)
		if not p is Vector2 or not p.is_finite():
			return false
		set(key,p)
	retaliate = data.get("retaliate",false)
	return true

func consume_dive() -> float:
	if dive <= 0:
		return 0
	dive = 0
	return 350

func protect(damage:float) -> float:
	if smoke > 0 or damage <= 0:
		return 0
	if decoy > 0:
		decoy = 0
		return 0
	if bastion_time > 0:
		var used := minf(bastion,damage)
		bastion -= used
		damage -= used
	return damage

func movement(id:int,from:Vector2,to:Vector2) -> void:
	match C.ability_manual(id):
		C.FALCON:
			if C.ability_kind(id) == C.AbilityType.MOVEMENT:
				dive = 4
		C.OAK: displace(to,3.5,false)
		C.LESHY:
			if C.ability_kind(id) == C.AbilityType.ESCAPE:
				decoy = 4
				decoy_point = from
		C.PERUN:
			if C.ability_kind(id) == C.AbilityType.ESCAPE:
				displace(from,10,true)
		C.VELES:
			if C.ability_kind(id) == C.AbilityType.ESCAPE:
				smoke = 3

func start_field(id:int,point:Vector2) -> void:
	if C.ability_manual(id) == C.OAK:
		wall = 6
		wall_point = point
	elif C.ability_kind(id) == C.AbilityType.AREA:
		ancestors = 6
	else:
		gate = 8
		gate_point = point

func chain(point:Vector2,radius:float,damage:float) -> int:
	var w = world()
	return w.area_strike(point,radius,damage,owner(),5) if w else 0

func enemy(w,actor,p) -> bool:
	if not p.alive or p == actor:
		return false
	if actor == null:
		return p == w.duel_opponent if w.duel_opponent != null else w.hostile_to_hero(p)
	var fight = w.resident_fights.get(actor)
	if fight != null and fight.duel:
		return false
	return (fight != null and is_same(fight.target,p)) or (p.role == "Бандит" and actor.role != "Бандит") or w.society.factions.enemies(F.of(actor),F.of(p))

func facing_hero(w,actor) -> bool:
	if actor == null:
		return false
	var fight = w.resident_fights.get(actor)
	return fight != null and is_same(fight.target,&"hero")

func displace(point:Vector2,radius:float,thunder:bool) -> void:
	var w = world()
	var actor = owner()
	if w == null:
		return
	for p in w.residents.duplicate():
		if p.point.distance_to(point) > radius or not enemy(w,actor,p):
			continue
		if thunder:
			if p.cultivation == null:
				continue
			var combat = w.resident_fight(p).abilities
			combat.cancel()
			combat.lake.stun = 2
		else:
			var dir := point.direction_to(p.point)
			var landing:Vector2 = w.resident_teleport_landing(p.point,Vector2.UP if dir.is_zero_approx() else dir,4,p)
			w.move_teleporting_resident(p,landing)
	if facing_hero(w,actor) and point.distance_to(w.hero_point) <= radius:
		if thunder:
			w.abilities.cancel()
			w.abilities.lake.stun = 2
		else:
			var dir := point.direction_to(w.hero_point)
			var landing:Vector2 = w.teleport_landing(w.hero_point,Vector2.UP if dir.is_zero_approx() else dir,4)
			if landing.is_finite():
				w.hero_point = landing

static func siphon(c,victim,amount:float) -> void:
	if victim == null or victim == c or victim.hp <= 0:
		return
	var actual := minf(amount,minf(victim.qi,maxf(0,c.max_qi()-c.qi)))
	victim.qi -= actual
	c.qi += actual

func mark(c,target:Dictionary) -> void:
	var w = world()
	var actor = owner()
	if w == null:
		return
	if actor != null:
		var victim = w.resident_fights[actor].target
		if facing_hero(w,actor):
			siphon(c,w.hero,80)
		elif victim is F.Resident:
			siphon(c,victim.cultivation,80)
	elif target.has("person"):
		siphon(c,target.person.cultivation,80)
	elif target.get("type") == "northerner":
		siphon(c,w.provinces[w.Terrain.Winter.ID].people[target.id].cultivation,80)

func strike(w,actor,point:Vector2,c,bonus:float) -> void:
	if actor == null:
		if w.duel_opponent != null:
			if point.distance_to(w.duel_opponent.point) <= 12:
				w.region_damage({"type":"person","person":w.duel_opponent},c.attack()+bonus,true)
			return
		var target:Dictionary = w.region_target(point,12)
		if not target.is_empty():
			w.region_damage(target,c.attack()+bonus,true)
	elif w.resident_fights.has(actor):
		var fight = w.resident_fights[actor]
		if fight.target != null and point.distance_to(w.resident_target_point(fight.target)) <= 12:
			w.hit_resident_target(actor,fight,c.attack()+bonus)

func advance(dt:float,c,point:Vector2) -> void:
	dive = maxf(0,dive-dt)
	smoke = maxf(0,smoke-dt)
	decoy = maxf(0,decoy-dt)
	bastion_time = maxf(0,bastion_time-dt)
	stun = maxf(0,stun-dt)
	wall = maxf(0,wall-dt)
	var old_gate := ceili(gate)
	var old_warriors := ceili(ancestors)
	ancestors = maxf(0,ancestors-dt)
	gate = maxf(0,gate-dt)
	var response := retaliate
	retaliate = false
	if not response and old_gate == ceili(gate) and old_warriors == ceili(ancestors):
		return
	var w = world()
	var actor = owner()
	if w == null or c.hp <= 0:
		return
	if response:
		strike(w,actor,point,c,c.ability_power(C.ability_id(C.PERUN,C.AbilityType.DEFENCE)))
	for tick in old_warriors-ceili(ancestors):
		for side in [-1,1]:
			strike(w,actor,point+Vector2(side,0),c,c.ability_power(C.ability_id(C.VELES,C.AbilityType.AREA)))
	for tick in old_gate-ceili(gate):
		var amount:float = c.ability_power(C.ability_id(C.VELES,C.AbilityType.RITUAL))
		for p in w.residents:
			if gate_point.distance_to(p.point) <= 11 and enemy(w,actor,p):
				siphon(c,p.cultivation,amount)
		if actor == null and w.duel_opponent == null:
			for target in w.northern_markers(gate_point,11):
				siphon(c,w.provinces[w.Terrain.Winter.ID].people[target.id].cultivation,amount)
		if facing_hero(w,actor) and gate_point.distance_to(w.hero_point) <= 11:
			siphon(c,w.hero,amount)
