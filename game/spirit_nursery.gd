extends RefCounted

# Both the continuous and daily simulations use one litter and contract lifecycle.
const Companion = preload("res://spirit_companion.gd")
const INTERVAL := 18
const NEST_DAYS := 4
const SEARCH_RADIUS := 650.0
const REACH := 2.8
var sites: Array[Dictionary] = []
var nursery := {}
signal second_bond(c)

static func seeks_cub(c,draw:int) -> bool:
	return draw<16 and c.active_manual>=0 and c.hp>0 and not c.injured and not c.breaking_through() \
		and c.can_bond() and c.qi>=Companion.COST

func species(i:int) -> int:
	return (i + sites[i].litter) % Companion.KINDS.size()

func born(_i:int,_b:Companion) -> void:
	pass

func roam(_i:int,_b:Companion,_today:int) -> void:
	pass

func birth(i:int,day:int) -> void:
	var b := Companion.new()
	b.species = species(i)
	b.born = day
	nursery[i] = b
	born(i,b)

func leave(i:int,b:Companion) -> void:
	nursery.erase(i)
	sites[i].cub_day = b.born + INTERVAL
	sites[i].litter += 1

func advance_litters(today:int,previous:int) -> void:
	for i in sites.size():
		if not nursery.has(i):
			if today < sites[i].cub_day:
				continue
			birth(i,today)
		var b:Companion = nursery[i]
		b.cultivate(maxi(0,today-maxi(previous,b.born)),true)
		if today-b.born>=NEST_DAYS:
			leave(i,b)
			roam(i,b,today)

func tame(c,i:int,day:int) -> bool:
	if not nursery.has(i):
		return false
	var b:Companion = nursery[i]
	if day<b.born or day>=b.born+NEST_DAYS or not c.bond_with(b):
		return false

	leave(i,b)
	if c.second_companion.species>=0:second_bond.emit(c)
	return true
