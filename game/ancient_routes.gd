extends RefCounted

# Entrances and arrivals never coincide. One destination per region.
const CRANE := 17
const WINTER := 1
const MARCH := 2
const REST := 0.25
const CRANE_EXIT := Vector2(21312.12,80554.24)
const WINTER_EXIT := Vector2(41086.88,23514.13)
const EXITS := [
	{"region":CRANE,"point":CRANE_EXIT,"name":"Область Журавля · Забытый храм"},
	{"region":WINTER,"point":WINTER_EXIT,"name":"Вечная Зима · Ледяной алтарь"}
]

# Daily choice among foreign regions, without consecutive repeats. Does not
# consume world RNG and is identical after loading or opening the map.
static func select_exit(source: int,day: int,exits: Array=EXITS) -> Dictionary:
	var pool := []
	for dest in exits:
		if dest.region!=source:
			pool.append(dest)
	if pool.is_empty():
		return {}
	if pool.size()==1:
		return pool[0]
	if pool.size()==2:
		return pool[posmod(day+hash(source),2)]
	# Pick even days independently. For odd days exclude both neighbours.
	# This needs no daily history, even on a large time skip.
	var slot := posmod(hash([source,day]),pool.size())
	if day%2==0:
		return pool[slot]
	var left := posmod(hash([source,day-1]),pool.size())
	var right := posmod(hash([source,day+1]),pool.size())
	var options := []
	for i in pool.size():
		if i!=left and i!=right:
			options.append(pool[i])
	return options[posmod(hash([source,day,17]),options.size())]

static func march(origin: Vector2,gate: Vector2,age: float) -> Vector2:
	return origin.lerp(gate,clampf((age-REST)/(MARCH-REST),0.0,1.0))
