extends RefCounted

const Roster = preload("res://crane_settlements.gd")

const Town = preload("res://region17_town.gd")
const NAMES := ["Железная руда","Духовное железо","Звёздное серебро","Небесный мифрил","Изначальный адамант","Необработанный духовный камень"]
const ROMAN := ["I","II","III","IV","V","◇"]
const TINT := [Color("c99874"),Color("7dd5bb"),Color("d9e8ff"),Color("a7a4ff"),Color("ffd46d"),Color("42eaca")]
const TITLES := ["Железный уступ","Чёрная жила","Серебряный склон","Облачная штольня","Багровая глубина","Нефритовая жила",
	"Медный кряж","Лунная россыпь","Лазурный карьер","Северный перевал"]
# Sites 3, 4 and 9 serve the sects. The northern schools share a pass.
const POINTS := [Vector2(24654,85496),Vector2(33342,70883),Vector2(21658,77817),
	Vector2(20045,71623),Vector2(27142,65658),Vector2(21638,77818),
	Vector2(24480,76235),Vector2(30420,69445),Vector2(26190,80860),Vector2(21900,69500)]
static var COURTS := Roster.SECTS.map(func(s): return s.court)
const LIMITS := [
	[75,94,98,99,100], [45,85,96,99,100], [36,61,92,98,100],
	[36,66,84,98,100], [38,62,81,91,100],
	[], [68,91,97,99,100], [20,32,41,47,50], [42,73,91,98,100], [35,58,77,94,100],
]
const BASE := [12,25,55,120,250,12]
const MERIT := [2,4,8,16,32,2]
const ROUGH := 5
const VEIN := 5
const ROYALTY := 3
const TERM := 12
const RESERVE := 12
var owners := Roster.ints(POINTS.size(),-1)
var sites := Roster.ints(Roster.COUNT,-1)
var last_auction := 0
const SECONDS := 5.0
const TASKS := [&"mine_trip",&"mine_return"]
const JOB_SIZE := 3
# Stock and shifts belong to employers. Ore reserves belong to physical sites.
var stock: Array = []
var funds := Roster.ints(Roster.CITY_COUNT,1500)
var remaining := Roster.ints(POINTS.size(),RESERVE)
var shift_day := Roster.ints(Roster.COUNT,-1)
var finish := PackedFloat64Array()
var today := -1

func _init() -> void:
	finish.resize(Roster.COUNT)
	for side in Roster.COUNT:
		assert(Roster.mine(side) >= 0 and Roster.mine(side) < POINTS.size(), "Invalid mine for " + Roster.keys[side])
		stock.append(empty())
		sites[side] = Roster.mine(side)
		if owners[sites[side]] < 0 and (Roster.city(side) or not Roster.SECTS[side-Roster.CITY_COUNT].get("vacant",false)):
			owners[sites[side]] = side
		if Roster.city(side) and Roster.CITIES[side].has("vein"):
			owners[Roster.CITIES[side].vein] = side

static func empty() -> PackedInt32Array:
	return PackedInt32Array([0,0,0,0,0,0])

static func valid(bag: Variant,size := 6,low := 0,high := 1000000000) -> bool:
	if not bag is PackedInt32Array or bag.size() != size:
		return false
	for count in bag:
		if count < low or count > high:
			return false
	return true

func save_state() -> Dictionary:
	return {"owners":owners.duplicate(),"sites":sites.duplicate(),"auction":last_auction,
		"stock":stock.duplicate(true),"funds":funds.duplicate(),"remaining":remaining.duplicate(),
		"shift_day":shift_day.duplicate(),"finish":finish.duplicate(),"today":today}

# Five grades of metal in pre-crystal inventories.
static func unpack(bag: Variant,extra := 0) -> Variant:
	if bag is PackedInt32Array and bag.size() == ROUGH:
		bag = bag.duplicate()
		bag.append(extra)
	return bag

func restore(data: Variant,day: int) -> bool:
	if not data is Dictionary or not data.get("today") is int or data.today < -1 or data.today > day:
		return false
	if not data.has("owners") and data.get("stock") is Array:
		data = data.duplicate(true)
		data.remaining = unpack(data.get("remaining"),RESERVE)
		for i in data.stock.size():
			data.stock[i] = unpack(data.stock[i])
	if data.has("owners"):
		if not valid(data.owners,POINTS.size(),-1,Roster.COUNT-1) or not valid(data.get("sites"),Roster.COUNT,0,POINTS.size()-1):
			return false
		if not data.get("auction") is int or data.auction < 0 or data.auction > maxi(0,day):
			return false
		for side in Roster.COUNT:
			if data.sites[side] != Roster.mine(side) and not (Roster.city(side) and data.sites[side] == Roster.CITIES[side].get("vein",-1)):
				return false
		owners = data.owners.duplicate()
		sites = data.sites.duplicate()
		last_auction = data.auction
	if not valid(data.get("funds"),Roster.CITY_COUNT) or not valid(data.get("remaining"),POINTS.size(),0,RESERVE) or not valid(data.get("shift_day"),Roster.COUNT,-1,day):
		return false
	if not data.get("stock") is Array or data.stock.size() != Roster.COUNT or not data.get("finish") is PackedFloat64Array or data.finish.size() != Roster.COUNT:
		return false
	for i in Roster.COUNT:
		if not valid(data.stock[i],NAMES.size(),0,24 if i < Roster.CITY_COUNT else 12) or not is_finite(data.finish[i]) or data.finish[i] < 0:
			return false
	today = data.today
	stock = data.stock.duplicate(true)
	funds = data.funds.duplicate()
	remaining = data.remaining.duplicate()
	shift_day = data.shift_day.duplicate()
	finish = data.finish.duplicate()
	return true

func refresh(day: int) -> void:
	if day <= today:
		return
	today = day
	remaining.fill(RESERVE)

static func nearby(point: Vector2,reach: float) -> int:
	for i in POINTS.size():
		if point.distance_squared_to(POINTS[i]) <= reach*reach:
			return i
	return -1

static func grade(site: int,roll: int) -> int:
	if site == VEIN or (site == 7 and roll >= 50):
		return ROUGH
	for i in 5:
		if roll < LIMITS[site][i]:
			return i
	return -1

func extract(site: int,bag: PackedInt32Array,rng: RandomNumberGenerator) -> int:
	if remaining[site] <= 0:
		return -1
	var kind := grade(site,rng.randi_range(0,99))
	remaining[site] -= 1
	bag[kind] += 1
	return kind

# Local posts pay more when supplies are scarce. Sect depots settle in merits.
func bid(side: int,kind: int) -> int:
	if kind == ROUGH and (not Roster.city(side) or Roster.CITIES[side].get("product",-1) != 1):
		return 0
	var held: int = stock[side][kind]
	if held >= (24 if side < Roster.CITY_COUNT else 12):
		return 0
	if side >= Roster.CITY_COUNT:
		return MERIT[kind]
	var price := ceili(BASE[kind] * (1.5 if held < 4 else (1.0 if held < 12 else 0.6)))
	return price if funds[side] >= price else 0

static func retail(side: int,kind: int) -> int:
	return MERIT[kind]+1 if side >= Roster.CITY_COUNT else 2*BASE[kind]

func ask(side: int,kind: int) -> int:
	return retail(side,kind) if stock[side][kind] > 0 else 0

func sell(side: int,kind: int,bag: PackedInt32Array) -> int:
	var price := bid(side,kind)
	if price == 0 or bag[kind] <= 0:
		return 0
	bag[kind] -= 1
	stock[side][kind] += 1
	if side < Roster.CITY_COUNT:
		funds[side] -= price
	return price

func buy(side: int,kind: int,bag: PackedInt32Array,wallet: int) -> int:
	var price := ask(side,kind)
	if price == 0 or wallet < price:
		return 0
	bag[kind] += 1
	stock[side][kind] -= 1
	if side < Roster.CITY_COUNT:
		funds[side] += price
	return price

static func home(p) -> int:
	var side := Roster.sect_id(p.faction)
	return side if side >= 0 else p.home_city

func accessible(s,side: int,site: int) -> bool:
	return owners[site] < 0 or side < 0 or not s.factions.enemies(side,owners[site])

func title(site: int) -> String:
	if Roster.sect(owners[site]):
		return "%s · %s" % [TITLES[site],Roster.sect_names[owners[site]-Roster.CITY_COUNT]]
	return TITLES[site] if owners[site] < 0 else "%s · %s" % [TITLES[site],Roster.CITIES[owners[site]].name]

# Lords compete for collection rights. Stagger contracts and leave guard wages untouched.
func auction(s,day: int) -> void:
	if day <= last_auction:
		return
	last_auction = day
	for site in POINTS.size():
		if not Roster.city(owners[site]) or day < TERM or (day-site)%TERM != 0:
			continue
		var winner := owners[site]
		var best := 0
		for city in Roster.CITY_COUNT:
			if s.office_holder(city,&"lord") == null:
				continue
			var spare: int = s.treasuries[city]-s.GUARD_WAGE*s.guard_count(city)*s.FURNACE_RESERVE_DAYS
			var local: bool = Roster.mine(city) == site or Roster.CITIES[city].get("vein",-1) == site
			var interest := 20 + posmod(hash([day,site,city]),35) + (18 if local else 0)
			var bid_value := mini(floori(spare*0.1),interest)
			if bid_value > best:
				best = bid_value
				winner = city
		if best <= 0:
			continue
		s.treasuries[winner] -= best
		# The licence finances the local mine's purchases from workers.
		for city in Roster.CITY_COUNT:
			if Roster.mine(city) == site or Roster.CITIES[city].get("vein",-1) == site:
				funds[city] += best
				break
		owners[site] = winner
		s.news_recorded.emit("Торги · %s получает права на «%s» на %d дней за %d серебра." % [Roster.CITIES[winner].name,TITLES[site],TERM,best],s.office_holder(winner,&"lord"),winner)

func recruit(s,day: int,hour: float,speaker) -> void:
	if hour < 8.0 or hour >= 16.0 or shift_day.count(day) == shift_day.size():
		return
	var busy := {}
	for p in s.living:
		if p.task in TASKS:
			busy[home(p)] = true
	for side in Roster.COUNT:
		if shift_day[side] == day or busy.has(side):
			continue
		var wanted: int = s.smithies.wanted(s,side)
		var raw: int = s.Specialties.input_kind(side)
		if raw >= 0 and stock[side][raw] < 8 and bid(side,raw) > 0 and (wanted < 0 or day%2 == 0):
			wanted = raw
		var site: int = Roster.CITIES[side].vein if wanted == ROUGH else Roster.mine(side)
		if wanted < 0 or remaining[site] < JOB_SIZE or not accessible(s,side,site):
			continue
		if side < Roster.CITY_COUNT and s.trading_post_keeper(side) == null:
			continue
		if side >= Roster.CITY_COUNT and s.economy.books[side].closed:
			continue
		var candidate = null
		var best := INF
		for p in s.living:
			if p == speaker or home(p) != side or p.mountain_id >= 0 or p.rival != null or not p.path.is_empty() \
					or p.paid_guard or p.den_order >= 0 or p.contract_city >= 0 or p.admission.pending() or p.guard_defending \
					or p.injury().severity != 0 or (p.cultivation != null and p.cultivation.breaking_through()):
				continue
			if side < Roster.CITY_COUNT:
				if not s.available_for_office(p,side) or p.room >= 0 or p.oath.serving():
					continue
			elif p.office not in [&"disciple",&"crimson_pupil"] or p.task not in [&"sect",&"crimson"] \
					or s.campaigns.duty.has(p) or (p.merits != null and p.merits.task >= 0) or p.point.distance_to(Roster.court(side)) > 25.0:
				continue
			var score: float = p.silver if side < Roster.CITY_COUNT else (p.merits.balance if p.merits != null else 0)
			if score < best:
				best = score
				candidate = p
		if candidate != null:
			sites[side] = site
			shift_day[side] = day
			finish[side] = 0.0
			candidate.task = &"mine_trip"
			candidate.activity = "Шахта «%s» · заказ на %s" % [TITLES[sites[side]],NAMES[wanted]]
			s.route_to(candidate,POINTS[sites[side]],-1)

func work(s,p,day: int) -> void:
	var side := home(p)
	if side < 0 or day > shift_day[side]+1:
		release(p,side)
		return
	if p.task == &"mine_trip":
		if not accessible(s,side,sites[side]):
			p.path.clear()
			p.path_index = 0
			p.task = &"mine_return"
			p.activity = "Закрыта шахта · возвращается"
			return
		if p.point.distance_to(POINTS[sites[side]]) > 3.2:
			if p.path.is_empty():
				s.route_to(p,POINTS[sites[side]],-1)
			return
		p.path.clear()
		p.path_index = 0
		p.activity = "Добывает руду · " + TITLES[sites[side]]
		if finish[side] == 0.0:
			finish[side] = s.now+SECONDS*JOB_SIZE
		if s.now < finish[side]:
			return
		var amount := 0
		var owner := owners[sites[side]]
		var charge := owner >= 0 and (Roster.city(side) or side != owner)
		for i in JOB_SIZE:
			if charge and (funds[side] if Roster.city(side) else s.economy.books[side].silver) < ROYALTY:
				break
			if extract(sites[side],p.ore,s.rng) >= 0:
				if charge:
					if Roster.city(side):
						funds[side] -= ROYALTY
					else:
						s.economy.books[side].silver -= ROYALTY
					s.factions.rule.earn(s,owner,ROYALTY)
				amount += 1
		s.event_recorded.emit("%s · %s · добыто руды ×%d." % [p.person_name,TITLES[sites[side]],amount])
		p.task = &"mine_return"
		p.activity = "Несёт руду на склад"
	var target: Vector2
	if side < Roster.CITY_COUNT:
		var keeper = s.trading_post_keeper(side)
		if keeper == null:
			release(p,side)
			return
		target = keeper.point + Vector2.DOWN*3
	else:
		target = Roster.court(side)
	if p.point.distance_to(target) > 3.0:
		if p.path.is_empty():
			s.route_to(p,target,side if side < Roster.CITY_COUNT else -1)
		return
	# Keep only what the miner can use in an affordable order with their trophies.
	var plan: int = s.smithies.recipe(s,side,p)
	var pay := 0
	for kind in NAMES.size():
		var keep: int = s.Workshops.ORE[plan] if plan >= 0 and s.Workshops.Gear.STAGE[plan] == kind else 0
		for n in maxi(0,p.ore[kind]-keep):
			var paid := sell(side,kind,p.ore)
			if paid == 0:
				break
			pay += paid
	if pay > 0:
		if side < Roster.CITY_COUNT:
			p.silver += pay
			p.last_income_at = s.now
		else:
			s.Economy.award(p,pay)
		s.event_recorded.emit("%s сдаёт руду · +%d %s." % [p.person_name,pay,"серебра" if side < Roster.CITY_COUNT else "заслуг"])
	if plan >= 0:
		s.smithies.shop(s,side,p)
	release(p,side)

static func release(p,side: int) -> void:
	p.task = (&"crimson" if side == Roster.CRIMSON else &"sect") if Roster.sect(side) else (&"idle" if p.managed else &"")
	p.path.clear()
	p.path_index = 0
	p.activity = "Закончил смену в шахте"
