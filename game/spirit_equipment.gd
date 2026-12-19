extends RefCounted

# Item ids are stable save keys. Counts include equipped copies.
const LIMIT := [10,30,60,120,250]
const SLOTS := 3
const RELICS := 2
const SWORDS := 5
const CRANE := 13
const FEATHER := 14
const HEAL := 15
const MIRROR := 15
const WINTER_HEART := 16
const FANG := 17
const ACTIVE := [4,3,MIRROR,2,1,0,CRANE]
const COST := {0:10,1:20,2:40,3:75,4:140,CRANE:10,MIRROR:55}
const QI := {0:35,1:400,2:1200,3:3200,4:7600,CRANE:60,MIRROR:1850}
const POWER := {0:85,1:1100,2:3300,3:8200,4:19000,CRANE:60,MIRROR:4800}
const REACH := 14.0
const SPEED := 18.0
const RECOVERY := 2.0
const JADE := 5
const BOOTS := 6
const RING := 7
const SHELL := 8
const PEARL := 9
const HEART := 10
const CRYSTAL := 11
const SPRING := 12
const CAPACITY_BONUS := {CRYSTAL:15,FEATHER:10}
const NAMES := ["Летящий журавль","Меч рассвета","Меч грозовой тучи","Меч звёздной реки","Меч небесного свода",
	"Нефрит просветления","Сапоги странствующего облака","Кольцо огненного дракона","Панцирь чёрной черепахи",
	"Жемчужина духовного моря","Сердце феникса","Кристалл ясного разума","Камень чистой ци",
	"Духовный журавль","Перо белого журавля","Ледяное зеркало","Сердце зимы","Клык лунного стража"]
const STAGE := [0,1,2,3,4,0,0,1,2,2,1,0,0,0,0,2,1,0]
const EFFECT := ["+10% к познанию от практики","+15% к скорости передвижения","+500 к атаке","+300 к поглощению",
	"+10 000 к запасу ци","+300 к здоровью","+15 к духовному сознанию","+20% к восстановлению ци при практике"]

var owned := empty()
var worn := empty()
var active_count := 0
var swords: int:
	get: return active_count-worn[CRANE]-worn[MIRROR]
var relics := 0
var used := 0
var ready_at := 0.0

static func empty() -> PackedInt32Array:
	var stack := PackedInt32Array()
	stack.resize(NAMES.size())
	return stack

static func valid(stack: Variant) -> bool:
	if not stack is PackedInt32Array or stack.size() not in [CRANE,15,17,NAMES.size()]:
		return false
	for count in stack:
		if count < 0:
			return false
	return true

static func load_stack(stack: PackedInt32Array) -> PackedInt32Array:
	var result := stack.duplicate()
	result.resize(NAMES.size())
	return result

static func description(id: int) -> String:
	if id == FANG:
		return "+120 к совместному удару духовного зверя"
	if id == WINTER_HEART:
		return "+220 к поглощению · защита от двух ступеней холода"
	if id == FEATHER:
		return "+%d к духовному сознанию" % CAPACITY_BONUS[id]
	if id not in ACTIVE:
		return EFFECT[id-SWORDS]
	var text := "Урон %d · Ци %d за вылет · Сознание %d\nF — полёт · 1 ци на 10 м" % [POWER[id],QI[id],COST[id]]
	if id == MIRROR:
		text += "\nВозвращает владельцу до 600 ци после попадания по живой цели."
	if id == CRANE:
		text += "\nПосле удара по живой цели при возвращении лечит владельца на %d здоровья." % HEAL
	return text

static func find_at(site: int,seed_value: int) -> int:
	# One item per unlooted manual site, with varied finds across new worlds.
	var pool := [0,1,0,2,JADE,BOOTS,RING,SHELL,PEARL,HEART,CRYSTAL,SPRING]
	return pool[posmod(site+seed_value,pool.size())]

func capacity(c) -> int:
	return LIMIT[c.realm()] - c.yin_cost + 2 * c.manual_levels[c.VELES] + c.forge_consciousness() + CAPACITY_BONUS[CRYSTAL]*worn[CRYSTAL] + CAPACITY_BONUS[FEATHER]*worn[FEATHER]

func blocked(c,id: int) -> String:
	if id < 0 or id >= NAMES.size() or owned[id] <= worn[id]:
		return "Нет свободного экземпляра"
	if c.active_manual < 0:
		return "Сначала изучи технику культивации"
	if c.realm() < STAGE[id]:
		return "Требуется · " + c.STAGES[STAGE[id]]
	if id in ACTIVE:
		if active_count >= SLOTS:
			return "Все места для артефактов заняты"
		if used+COST[id] > capacity(c):
			return "Не хватает духовного сознания"
	elif worn[id] > 0 or relics >= RELICS:
		return "Сними одну из реликвий" if worn[id] == 0 else "Реликвия уже надета"
	return ""

func equip(c,id: int) -> bool:
	if not blocked(c,id).is_empty():
		return false
	worn[id] += 1
	if id in ACTIVE:
		active_count += 1
		used += COST[id]
	else:
		relics += 1
	return true

func remove(c,id: int) -> bool:
	if id < 0 or id >= worn.size() or worn[id] == 0:
		return false
	if id in CAPACITY_BONUS and used > capacity(c)-CAPACITY_BONUS[id]:
		return false
	worn[id] -= 1
	if id in ACTIVE:
		active_count -= 1
		used -= COST[id]
	else:
		relics -= 1
	c.qi = minf(c.qi,c.max_qi())
	c.hp = minf(c.hp,c.max_hp())
	return true

func reset_slots() -> void:
	worn.fill(0)
	active_count = 0
	relics = 0
	used = 0

func auto_equip(c) -> void:
	reset_slots()
	# Fit the strongest available flights first, freeing unnecessary capacity slots.
	for id in [CRYSTAL,FEATHER]:
		equip(c,id)
	for id in ACTIVE:
		for n in mini(SLOTS,owned[id]):
			if not equip(c,id):
				break
	for id in [FEATHER,CRYSTAL]:
		if worn[id] > 0 and used <= capacity(c)-CAPACITY_BONUS[id]:
			worn[id] = 0
			relics -= 1
	if c.companion.species >= 0:
		equip(c,FANG)
	for id in [WINTER_HEART,SHELL,RING,PEARL,HEART,JADE,BOOTS,SPRING,CRYSTAL,FEATHER]:
		equip(c,id)
	c.hp = minf(c.hp,c.max_hp())
	c.qi = minf(c.qi,c.max_qi())

func summary() -> String:
	var titles := PackedStringArray()
	for id in worn.size():
		if worn[id] > 0:
			titles.append(NAMES[id] + (" ×%d" % worn[id] if worn[id] > 1 else ""))
	return ", ".join(titles)

func save_state() -> Dictionary:
	return {"owned":owned.duplicate(),"worn":worn.duplicate(),"ready_at":ready_at}

func restore(data: Variant,c) -> bool:
	if not data is Dictionary or not valid(data.get("owned")) or not valid(data.get("worn")) \
			or not data.get("ready_at") is float or not is_finite(data.ready_at) or data.ready_at < 0.0:
		return false
	owned = load_stack(data.owned)
	ready_at = data.ready_at
	reset_slots()
	# Relics can grant capacity even when their save id precedes a new artifact.
	for active in [false,true]:
		for id in data.worn.size():
			if (id in ACTIVE) != active:
				continue
			if data.worn[id] > SLOTS:
				return false
			for n in data.worn[id]:
				if not equip(c,id):
					return false
	return true
