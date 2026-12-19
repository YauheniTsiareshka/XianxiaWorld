extends RefCounted

const Gear = preload("res://spirit_equipment.gd")
const R = preload("res://town_resident.gd")
const Wildlife = preload("res://region_wildlife.gd")
const Abilities = preload("res://hero_abilities.gd")

var actor: R
var target: Variant
var hit: Callable
var duel: bool
var item: int
var copy: int
var slot: int
var point: Vector2
var heading := Vector2.UP
var returning := false
var age := 0.0
var carrying_heal := false

func _init(owner: R,enemy: Variant,id: int,index: int,order: int,origin: Vector2,on_hit: Callable,sparring: bool) -> void:
	actor = owner
	target = enemy
	hit = on_hit
	duel = sparring
	item = id
	copy = index
	slot = order
	point = origin

func advance(sim,delta: float) -> bool:
	var c: R.Cultivation = sim.hero if actor == null else actor.cultivation
	if c == null or c.hp <= 0 or (actor != null and not actor.alive) or c.gear.worn[item] <= copy:
		return true
	var home: Vector2 = sim.hero_point if actor == null else actor.point
	var destination: Vector2 = sim.resident_target_point(target)
	if not returning:
		if not destination.is_finite() or age >= Gear.RECOVERY or c.breaking_through() or home.distance_to(destination) > Gear.REACH \
				or (duel and actor != sim.duel_opponent) or not sim.society.bandit_strike_clear(home,destination):
			returning = true
		elif actor == null and (sim.current_cave() >= 0 or (target is R and not sim.hostile_to_hero(target))):
			returning = true
		elif actor != null and not hit.is_valid():
			returning = true
	if returning:
		destination = home
	var travel := Gear.SPEED * delta
	var distance := point.distance_to(destination)
	heading = point.direction_to(destination)
	point = point.move_toward(destination,travel)
	age += delta
	if travel < distance:
		return age > 5.0
	if returning:
		return arrive(c)
	returning = true
	carrying_heal = item in [Gear.CRANE,Gear.MIRROR] and (target is R or target is Wildlife.Beast or (target is Dictionary and target.type in ["northerner","spirit"]) or (target is StringName and target == &"hero"))
	var damage: float = Gear.POWER[item]
	if actor != null:
		sim.apply_npc_hit(actor,target,hit,duel,damage)
	elif target is StringName and target == &"training":
		sim.abilities.damage_target(maxf(1.0,damage-Abilities.TARGET_ABSORPTION))
	elif target is R:
		sim.region_damage({"type":"person","person":target},damage,true)
	elif target is Wildlife.Beast:
		sim.region_damage({"type":target.kind,"id":target.id},damage,true)
	elif target is Dictionary:
		sim.region_damage(target,damage,true)
	sim.record_combat_visual(home,destination,&"slash",0.0)
	heading = point.direction_to(home)
	point = point.move_toward(home,travel-distance)
	return point == home and arrive(c)

func arrive(c: R.Cultivation) -> bool:
	if carrying_heal and c.hp > 0.0:
		if item == Gear.MIRROR:
			c.qi = minf(c.max_qi(),c.qi+600.0)
		else:
			c.hp = minf(c.max_hp(),c.hp+Gear.HEAL)
		carrying_heal = false
	return true
