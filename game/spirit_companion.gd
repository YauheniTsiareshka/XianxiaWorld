extends RefCounted

# A bound spirit assists its owner's attacks. The beast keeps its identity
# and cultivation when it returns to the wild or accepts a new contract.
const KINDS := ["wolf","bear","fox"]
const NAMES := [
	["Волчонок","Лунный волк","Волк небесной охоты"],
	["Медвежонок","Каменный медведь","Хранитель гор"],
	["Лисёнок","Духовная лисица","Девятихвостая лисица"]]
const COST := 100
const COOLDOWN := 3.0
const MAX_BOND := 60.0
const FIRST := 40.0
const FINAL := 125.0
var uid := 0
var born := 0
var hunts := 0
var spirit := 0.0
var species := -1
var bond := 0.0
var ready := 0.0
var direction := Vector2.RIGHT

func bind(c, kind:int) -> bool:
	if species >= 0 or kind < 0 or kind >= KINDS.size() or c.active_manual < 0 or c.qi < COST or c.hp <= 0 or c.breaking_through():
		return false
	c.qi -= COST
	species = kind
	return true

func grow(points:float) -> void:
	if species >= 0:
		bond = minf(MAX_BOND, bond + points)

func stage(_rank := 0) -> int:
	return 2 if spirit >= FINAL else int(spirit >= FIRST)

func cultivate(days:int,free:bool) -> void:
	var aptitude := 0.85 + posmod(hash(uid),36)*0.01
	var pace_bonus := 0.0 if free else 0.15 + bond / 200.0
	spirit = minf(FINAL,spirit+days*(aptitude+pace_bonus))

func title(rank:int) -> String:
	return NAMES[species][stage(rank)]

func pace(rank:int) -> int:
	return 0 if species < 0 else [5,3,9][species] + 4 * stage(rank)

func power(c) -> int:
	if species < 0:
		return 0
	return [70,95,45][species] * (1 + stage(c.rank)) + 8 * floori(bond) + 25 * c.manual_levels[c.LESHY] + 12 * c.manual_levels[c.PACT] + 120 * c.gear.worn[c.Equipment.FANG]

func assist(c, now:float, target:Vector2) -> int:
	if species < 0 or now < ready or c.hp <= 0 or not target.is_finite() or target.length_squared() > 144.0:
		return 0
	ready = now + COOLDOWN
	direction = target.normalized()
	grow(0.25)
	return power(c)

func save_state() -> Dictionary:
	return {"uid":uid,"born":born,"hunts":hunts,"spirit":spirit,"species":species,"bond":bond,"ready":ready}

func restore(data:Variant) -> bool:
	if not data is Dictionary or not data.get("species") is int or data.species < -1 or data.species >= KINDS.size():
		return false
	if not data.get("bond") is float or not is_finite(data.bond) or data.bond < 0 or data.bond > MAX_BOND:
		return false
	if not data.get("ready") is float or not is_finite(data.ready) or data.ready < 0:
		return false
	if not data.get("uid",0) is int or data.get("uid",0)<0:
		return false
	if not data.get("spirit",0.0) is float or not is_finite(data.get("spirit",0.0)) or data.get("spirit",0.0)<0 or data.get("spirit",0.0)>FINAL:
		return false
	if not data.get("born",0) is int or data.get("born",0)<0 or not data.get("hunts",0) is int or data.get("hunts",0)<0:
		return false
	born = data.get("born",0)
	hunts = data.get("hunts",0)
	uid = data.get("uid",0)
	spirit = data.get("spirit",0.0)
	species = data.species
	bond = data.bond
	ready = data.ready
	return true
