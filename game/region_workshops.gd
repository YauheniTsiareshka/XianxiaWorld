extends RefCounted

const World = preload("res://world_data.gd")
const Gear = preload("res://spirit_equipment.gd")
const Loot = preload("res://beast_loot.gd")
const Mines = preload("res://metal_mines.gd")
const ORE := {0:2,1:3,2:4,3:5,4:6,Gear.CRANE:1,Gear.FEATHER:1,Gear.MIRROR:5,Gear.WINTER_HEART:3}
const COMMON := "Летающий меч"
# Local traditions belong to the region id, even on a different world seed.
# The two entries are the active artifact and the passive relic respectively.
const SPECIALTIES := {
	1:["Ледяное зеркало","Сердце зимы"],
	2:["Печать рассвета","Кольцо огненного дракона"],
	3:["Снежный колокол","Кристалл ясного разума"],
	4:["Посох дриады","Семя векового дуба"],
	5:["Лук ветров","Сапоги странствующего облака"],
	6:["Громовой барабан","Камень чистой ци"],
	7:["Чаша весны","Нефрит просветления"],
	8:["Небесная печать","Око горы"],
	9:["Флейта бамбука","Подвеска тишины"],
	10:["Веер девяти ветров","Пояс гибкой лозы"],
	11:["Каменная пагода","Панцирь чёрной черепахи"],
	12:["Знамя бури","Клык небесного волка"],
	13:["Цепи земли","Печать долголетия"],
	14:["Солнечный диск","Сердце феникса"],
	15:["Лампа миражей","Песочные часы"],
	16:["Туманная сеть","Роса безмолвия"],
	World.CRANE_REGION:[Gear.NAMES[Gear.CRANE],Gear.NAMES[Gear.FEATHER]],
	18:["Чаша прилива","Жемчужина духовного моря"],
	19:["Тыква тумана","Камень забвения"],
	20:["Жезл муссонов","Чешуя морского дракона"]
}
const FANGS := [Loot.Item.WOLF_FANG,Loot.Item.FOX_FANG,Loot.Item.BEAR_FANG]
const HIDES := [Loot.Item.WOLF_HIDE,Loot.Item.FOX_HIDE,Loot.Item.BEAR_HIDE]
const TEETH := {0:1,1:2,2:3,3:5,4:8,Gear.CRANE:1,Gear.FEATHER:0,Gear.MIRROR:0,Gear.WINTER_HEART:1}
const CORES := {0:0,1:0,2:1,3:2,4:4,Gear.CRANE:0,Gear.FEATHER:0,Gear.MIRROR:2,Gear.WINTER_HEART:1}
const PELTS := {Gear.CRANE:1,Gear.FEATHER:1,Gear.WINTER_HEART:2}

static func products(region: int) -> Array:
	return [COMMON]+SPECIALTIES[region] if SPECIALTIES.has(region) else []

static func special_items(region:int) -> Array[int]:
	var result:Array[int]=[]
	for name in SPECIALTIES.get(region,[]):
		var id:=Gear.NAMES.find(name)
		if id in ORE: result.push_front(id)
	return result

static func permitted(region: int,id: int) -> bool:
	if id < 0 or id >= Gear.NAMES.size():
		return false
	return SPECIALTIES.has(region) and (id < Gear.SWORDS or Gear.NAMES[id] in SPECIALTIES[region])

static func fangs(bag: PackedInt32Array) -> int:
	return bag[FANGS[0]]+bag[FANGS[1]]+bag[FANGS[2]]

static func hides(bag: PackedInt32Array) -> int:
	return bag[HIDES[0]]+bag[HIDES[1]]+bag[HIDES[2]]

static func requirements(id: int,bag: PackedInt32Array,ore: PackedInt32Array) -> String:
	var kind: int = Gear.STAGE[id]
	var parts := PackedStringArray(["%s  %d / %d" % [Mines.NAMES[kind],ore[kind],ORE[id]]])
	if TEETH[id] > 0:
		parts.append("Клыки  %d / %d" % [fangs(bag),TEETH[id]])
	if id in PELTS:
		parts.append("Шкуры  %d / %d" % [hides(bag),PELTS[id]])
	if CORES[id] > 0:
		parts.append("Ядра и эссенция  %d / %d" % [cores(bag),CORES[id]])
	return "     ".join(parts)

static func chance(c,id: int) -> int:
	if c == null or id not in TEETH or c.realm() < Gear.STAGE[id]:
		return 0
	return c.forging.success_percent(Gear.STAGE[id]+1,c.forge_level())

static func cores(bag:PackedInt32Array) -> int:
	return bag[Loot.Item.CORE]+(bag[Loot.Item.ESSENCE] if bag.size()>Loot.Item.ESSENCE else 0)

static func has_trophies(bag: PackedInt32Array,id: int) -> bool:
	return hides(bag) >= PELTS.get(id,0) and fangs(bag) >= TEETH[id] and cores(bag) >= CORES[id]

static func has_materials(bag: PackedInt32Array,id: int,ore: PackedInt32Array) -> bool:
	return id in ORE and ore[Gear.STAGE[id]] >= ORE[id] and has_trophies(bag,id)

static func ready_except_ore(region: int,c,bag: PackedInt32Array,id: int) -> bool:
	return permitted(region,id) and chance(c,id) > 0 and c.active_manual >= 0 \
			and c.hp > 0.0 and not c.breaking_through() and has_trophies(bag,id)

static func can_forge(region: int,c,bag: PackedInt32Array,id: int,ore: PackedInt32Array) -> bool:
	return ready_except_ore(region,c,bag,id) and ore[Gear.STAGE[id]] >= ORE[id]

static func forge(region: int,c,bag: PackedInt32Array,id: int,rng: RandomNumberGenerator,ore: PackedInt32Array) -> bool:
	return forge_into(region,c,bag,id,rng,ore,c.gear.owned) if c != null else false

# Materials, the crafter's experience and the finished item can belong to different people.
static func forge_into(region: int,c,bag: PackedInt32Array,id: int,rng: RandomNumberGenerator,ore: PackedInt32Array,output: PackedInt32Array) -> bool:
	if not can_forge(region,c,bag,id,ore):
		return false
	ore[Gear.STAGE[id]] -= ORE[id]
	consume(bag,FANGS,TEETH[id])
	consume(bag,HIDES,PELTS.get(id,0))
	consume(bag,[Loot.Item.CORE,Loot.Item.ESSENCE],CORES[id])
	if not c.forging.resolve(Gear.STAGE[id]+1,c.forge_level(),rng.randi_range(0,99)):
		return false
	output[id] += 1
	return true

static func consume(bag: PackedInt32Array,types: Array,amount: int) -> void:
	for kind in types:
		if amount == 0:
			break
		var used := mini(amount,bag[kind])
		bag[kind] -= used
		amount -= used

# Distant workshops use the regional supply model, one local batch per workday.
static func work(region: int,a: Dictionary) -> void:
	if a.pupils <= 0 or a.stock[0] < 1 or a.stock[1] < 1:
		return
	var menu := products(region)
	if menu.is_empty():
		return
	var next: int = (a.crafted[0]+a.crafted[1]+a.crafted[2]) % menu.size()
	a.stock[0] -= 1
	a.stock[1] -= 1
	a.crafted[next] += 1
