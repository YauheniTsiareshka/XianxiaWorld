extends RefCounted

const R = preload("res://town_resident.gd")
const F = preload("res://regional_factions.gd")
const Council = preload("res://sect_council.gd")
const C = R.Cultivation
const A = preload("res://alchemy.gd")
static var SIDES := F.Roster.sect_ids
const GRACE := 30
const TRAVEL := 12
const WALLET := 180
const TRADE := "sect_trade"
const MEDICINES := [0,1,4]

const TARGET := [8,16,12]
const COUNTERS := {"city_tribute":0,"tribute":0,"brewed":0,"brew_merits":0,"donated":0,"gathered":0,"village_units":0,"fees":0,"trips":0,"returned":0,"sales":0,"trade_cost":0,"spent_merits":0,"allowances":0}
const SERVICE := 10
signal dissolved(side: int)

var books := {}

func _init() -> void:
	for side in SIDES:
		var copies := C.empty_scrolls()
		for branch in C.BRANCHES:
			if side == F.BRANCHES:
				copies[branch] = 2
		books[side] = {"silver":F.Roster.SECTS[side-F.Roster.CITY_COUNT].silver,"unpaid":0,"closed":false,
			"herbs":PackedInt32Array([18,18,18,0]),"pills":PackedInt32Array([6,4,0,0,4]),"manuals":copies,
			"plunder":0,"deliveries":0,"raid_cost":0,"lost":0,"income":0,"wages":0,"travel":0,"purchases":0,"last_day":0}
		if side == F.CRIMSON:
			# The brewer's starting supplies belong to the sect.
			books[side].herbs = PackedInt32Array([32,32,32,0])
			books[side].pills = PackedInt32Array([9,4,0,0,7])
		books[side].merge(COUNTERS)
		if F.Roster.SECTS[side-F.Roster.CITY_COUNT].get("vacant",false):
			books[side].closed = true
			books[side].unpaid = GRACE
			books[side].herbs.fill(0)
			books[side].pills.fill(0)

static func valid_stack(stack: Variant,size: int) -> bool:
	if not stack is PackedInt32Array or stack.size() != size:
		return false
	for value in stack:
		if value < 0:
			return false
	return true

func restore(data: Variant, day: int) -> bool:
	if not data is Dictionary or data.size() != SIDES.size():
		return false
	for side in SIDES:
		var b: Variant = data.get(side)
		if b is Dictionary and b.get("manuals") is PackedInt32Array and b.manuals.size() in [C.FORGING,C.PACT,C.BOGATYR]:
			data = data.duplicate()
			b = b.duplicate(true)
			b.manuals.resize(C.MANUALS.size())
			data[side] = b
		if not b is Dictionary or not b.get("rebuilt",false) is bool or not b.get("closed") is bool or not valid_stack(b.get("herbs"),4) \
				or not valid_stack(b.get("pills"),5) or not valid_stack(b.get("manuals"),C.MANUALS.size()):
			return false
		for field in ["silver","unpaid","wages","income","purchases","travel","last_day","lost"]:
			if not b.get(field) is int or b[field] < 0:
				return false
		for field in ["plunder","deliveries","raid_cost"] + COUNTERS.keys():
			if not b.get(field,0) is int or b.get(field,0) < 0:
				return false
		if b.get("returned",0) > b.get("trips",0) or b.get("city_tribute",0) + b.get("tribute",0) + b.get("plunder",0) + b.get("fees",0) + b.get("sales",0) > b.income \
				or b.get("raid_cost",0) + b.get("trade_cost",0) > b.travel:
			return false
		if b.last_day > day or b.unpaid > GRACE or b.closed != (b.unpaid == GRACE):
			return false
	books = data.duplicate(true)
	for b in books.values():
		b.merge(COUNTERS)
		b.merge({"plunder":0,"deliveries":0,"raid_cost":0})
	return true

func status(side: int, groups: Array) -> String:
	var b: Dictionary = books[side]
	var text := "Казна · %d серебра" % b.silver
	if b.unpaid > 0:
		text += "\nКризис · %d из %d дней до распада" % [b.unpaid,GRACE]
	text += "\nДоходы · %d    Походы · %d    Закупки · %d" % [b.income,b.travel,b.purchases]
	text += "\nПродажи · %d    Рейсы · %d/%d    Расход · %d" % [b.sales,b.returned,b.trips,b.trade_cost]
	text += "\nДань Лунного Луга · %d    Дань городов · %d" % [b.tribute,b.city_tribute]
	text += "\nПоручения лордов · %d    Потрачено заслуг · %d" % [b.fees,b.spent_merits]
	if side == F.CRIMSON:
		text += "\nНабеги · доход %d    Расход %d    Итог %+d" % [b.plunder,b.raid_cost,b.plunder-b.raid_cost]
	var cash := 0
	var advances := 0
	for g in groups:
		if g.kind == TRADE and g.side == side and not g.ids.is_empty() and not g.get("settled",false):
			cash += int(g.cash)
			advances += WALLET
	text += "\nАвансы в пути · %d    У посланцев · %d    Потери в пути · %d" % [advances,cash,b.lost]
	text += "\nКроволист · %d    Мята · %d    Корень · %d" % [b.herbs[0],b.herbs[1],b.herbs[2]]
	text += "\nЛечение · %d    Ци · %d    Понимание · %d" % [b.pills[0],b.pills[1],b.pills[4]]
	text += "\nСварено · %d    Заслуги за варку · %d" % [b.brewed,b.brew_merits]
	text += "\nТравы · сбор %d    Сдали ученики %d    Лунный Луг %d" % [b.gathered,b.donated,b.village_units]
	for i in b.manuals.size():
		if b.manuals[i] > 0:
			text += "\n%s ×%d" % [C.MANUALS[i].name,b.manuals[i]]
	return text

func earn(side: int, amount: int) -> void:
	if amount > 0:
		books[side].silver += amount
		books[side].income += amount

func finance(side: int, kind: String, size: int) -> bool:
	var b: Dictionary = books[side]
	if b.closed:
		return false
	if kind in ["envoy","fruit_delivery","fruit_sale"]:
		return true
	var cost := size * TRAVEL
	if kind == TRADE and b.silver < WALLET + cost:
		return false
	if b.unpaid > 0 or b.silver < cost:
		return false
	b.silver -= cost
	b.travel += cost
	if kind == TRADE:
		b.trade_cost += cost
		b.trips += 1
	if kind in ["shop_raid","intercept","sabotage","trade_scout"]:
		b.raid_cost += cost
	return true

static func award(p: R, amount: int) -> void:
	if amount <= 0:
		return
	if p.merits == null:
		p.merits = R.Merits.new()
	p.merits.earned += amount
	p.merits.balance += amount
	if p.office == &"disciple":
		p.role = p.merits.title()

static func exchange(b: Dictionary, bag: PackedInt32Array, item: int, balance: int) -> int:
	var cost: int = R.Merits.MEDICINE_COSTS.get(item,0)
	if cost <= 0 or balance < cost or b.closed or b.pills[item] <= 0:
		return 0
	b.pills[item] -= 1
	bag[item] += 1
	b.spent_merits += cost
	return cost

static func shop(s, b: Dictionary, p: R, day: int) -> void:
	if p.merits == null or p.cultivation == null or p.cultivation.breaking_through() or p.rival != null:
		return
	var item := -1
	if p.injury().severity != 0 and p.medicines[0] == 0:
		item = 0
	elif p.cultivation.qi < 0.5 * p.cultivation.max_qi() and p.medicines[1] == 0:
		item = 1
	elif b.pills[4] > 0 and p.medicines[4] == 0 and p.cultivation.insight_day != day and p.cultivation.can_take_insight(day):
		item = 4
	if item >= 0:
		p.merits.balance -= exchange(b,p.medicines,item,p.merits.balance)
		if item == 4 and p.medicines[4] > 0:
			s.use_insight(p,day)

static func allowance(p: R) -> int:
	if p.office in [&"sect_head",&"crimson_head"]:
		return 0
	if p.office in [&"elder",&"crimson_elder"]:
		return 8
	return 5 if p.office in [&"crimson_brewer",&"mentor",&"smith"] else 2

func daily(s,day: int) -> void:
	for side in SIDES:
		var b: Dictionary = books[side]
		if b.closed or b.last_day >= day:
			continue
		b.last_day = day
		var members: Array[R] = []
		for p: R in s.living:
			if F.of(p) == side:
				members.append(p)
				var amount := allowance(p)
				award(p,amount)
				b.allowances += amount
		if s.factions.hero == side:
			if side == F.BRANCHES:
				s.orders.hero.earned += 2
				s.orders.hero.balance += 2
			else:
				s.pharmacy.balances[side] += 2
			b.allowances += 2
		# A penniless sect can still award merits but cannot fund an expedition.
		if b.silver < TRAVEL or members.is_empty():
			b.unpaid += 1
			if b.unpaid in [1,15,25]:
				s.event_recorded.emit("%s · кризис. До распада осталось %d дн." % [F.NAMES[side],GRACE-b.unpaid])
			if b.unpaid >= GRACE:
				disband(s,side,members)
				continue
		else:
			if b.unpaid > 0:
				s.event_recorded.emit("%s · кризис преодолён." % F.NAMES[side])
			b.unpaid = 0
		var master: R = s.Pharmacy.brewer(s,side)
		if master != null:
			for p: R in s.living:
				if p.rival != null or p.room >= 0:
					continue
				if F.of(p) == side:
					if p.task != &"campaign" and p.point.distance_to(Council.home(side)) <= 20.0:
						if p.task in [&"sect",&"crimson"] and p.office in [&"crimson_pupil",&"crimson_scout",&"disciple"]:
							donate(s,side,p)
						shop(s,b,p,day)
				elif p.point.distance_squared_to(master.point) <= 16.0 and p.cultivation != null and not s.factions.enemies(side,F.of(p)) and p.role != "Бандит" \
						and p.contract_city < 0 and p.task not in [&"merchant",&"campaign",&"brew_shop",&"deliver"]:
					var amount := buy_herbs(side,p.herbs)
					for item in [7,4]:
						var bid := rare_offer(s,side,item)
						var bag := p.life.goods if item == 7 else p.beast_materials
						var slot: int = 3 if item == 7 else s.Pharmacy.CORE
						if bid > 0 and bag[slot] > 0:
							bag[slot] -= 1
							amount += buy_rare(s,side,item)
					if amount > 0:
						p.silver += amount
						p.last_income_at = s.now
						s.event_recorded.emit("%s продал ингредиенты. %s заплатила за %d серебра." % [p.person_name,F.NAMES[side],amount])
			brew(s,master,b,day)
		if day % 15 == 0:
			copy_book(s,side,b)

func copy_book(s,side: int,b: Dictionary) -> void:
	if b.silver < 100:
		return
	var head: R = s.Pharmacy.head(s,side)
	if head == null:
		return
	var manuals := preload("res://sect_admission.gd").manuals(side)
	for book in manuals:
		if b.manuals[book] > 0 or (side == F.CRIMSON and head.scrolls[book] > 0):
			continue
		for p: R in s.living:
			if F.of(p) != side or p.cultivation.manual_levels[book] == 0 or p.point.distance_to(head.point) > 20:
				continue
			b.silver -= 100
			b.purchases += 100
			b.manuals[book] += 1
			return

func shortage(side: int,item: int) -> int:
	return maxi(0,TARGET[item] - books[side].herbs[item]) if item in [0,1,2] and not books[side].closed else 0

func donate(s,side: int,p: R) -> void:
	var b: Dictionary = books[side]
	if p.contract_city >= 0:
		return
	var reserve := 2 if p.cultivation != null and p.cultivation.alchemy_level() > 0 else 0
	if p.merits != null and p.merits.task == R.Merits.Task.HERBS:
		reserve += 1
	var reward := 0
	for item in 3:
		while p.herbs[item] > reserve:
			var price := supply_merits(s,side,item)
			if price <= 0:
				break
			p.herbs[item] -= 1
			b.herbs[item] += 1
			b.donated += 1
			reward += price
	if reward > 0:
		award(p,reward)
		s.event_recorded.emit("%s сдал лишние травы алхимику секты. Заслуги · +%d." % [p.person_name,reward])

static func credit_brew(master: R,b: Dictionary,points: int) -> void:
	b.brewed += 1
	b.brew_merits += points
	award(master,points)

static func brew(s,master: R,b: Dictionary,day: int) -> void:
	var c := master.cultivation
	if master.rival != null or c.injured or c.breaking_through():
		return
	var bag: PackedInt32Array = b.herbs.duplicate()
	bag.resize(9)
	var start := MEDICINES.find(4) if b.pills[4] <= 1 else day
	for i in MEDICINES.size():
		var id: int = MEDICINES[(start+i)%MEDICINES.size()]
		if b.pills[id] >= 10 or not c.alchemy.blocked(id,c.alchemy_level(),bag).is_empty():
			continue
		for j in 4:
			b.herbs[j] -= A.RECIPES[id][j]
		if c.alchemy.attempt(id,c.alchemy_level(),s.rng.randi_range(0,99)):
			b.pills[id] += 1
			credit_brew(master,b,6 if id == 4 else 3)
		return

func supply_merits(s,side: int,item: int) -> int:
	var b: Dictionary = books[side]
	if b.closed:
		return 0
	if item in [7,4]:
		var held: PackedInt32Array = s.pharmacy.stock[side]
		if held[8] <= 0 or held[item] >= s.Pharmacy.COST[item]:
			return 0
		return 60 if item == 7 else 90
	if item < 0 or item >= 3 or b.herbs[item] >= 40:
		return 0
	return R.Market.herb_bid(item,b.herbs[item]) + (3 if shortage(side,item) > 0 else 0)

func rare_offer(s,side: int,item: int) -> int:
	var b: Dictionary = books[side]
	if item not in [7,4] or supply_merits(s,side,item) <= 0:
		return 0
	var price := 600 if item == 7 else 900
	return price if b.silver >= price else 0

func buy_rare(s,side: int,item: int) -> int:
	var price := rare_offer(s,side,item)
	if price > 0:
		books[side].silver -= price
		books[side].purchases += price
		s.pharmacy.stock[side][item] += 1
	return price

func herb_offer(side: int,kind: int) -> int:
	var b: Dictionary = books[side]
	if b.closed or kind < 0 or kind >= 3 or b.herbs[kind] >= 30:
		return 0
	var price := R.Market.herb_bid(kind,b.herbs[kind])
	return price if b.silver >= price else 0

func buy_herbs(side: int,bag: PackedInt32Array) -> int:
	var b: Dictionary = books[side]
	if b.closed:
		return 0
	var total := 0
	for i in 3:
		while bag[i] > 0 and b.herbs[i] < 30:
			var price := herb_offer(side,i)
			if price <= 0:
				break
			b.silver -= price
			b.purchases += price
			total += price
			bag[i] -= 1
			b.herbs[i] += 1
	return total

# Route both the courier and following guards around the same end of the hall.
static func around_hall(origin: Vector2, path: PackedVector2Array) -> PackedVector2Array:
	var hall := R.Town.SECT_HALL
	var route := PackedVector2Array()
	for point in path:
		if minf(origin.y,point.y) < hall.end.y and maxf(origin.y,point.y) >= hall.end.y \
				and minf(origin.x,point.x) < hall.end.x and maxf(origin.x,point.x) > hall.position.x:
			var upper := origin if origin.y < hall.end.y else point
			var lane := hall.position.x-3.0 if upper.x < hall.get_center().x else hall.end.x+3.0
			var south := Vector2(lane,hall.end.y+3.0)
			var north := Vector2(lane,hall.position.y-3.0)
			if origin.y >= hall.end.y:
				route.append(south)
			if upper.y < hall.position.y:
				route.append(north)
			if origin.y < hall.end.y:
				route.append(south)
		route.append(point)
		origin = point
	return route

# A courier's purse and consignment remain separate from personal inventory.
static func valid_cargo(g: Dictionary) -> bool:
	return g.get("cash") is int and g.cash >= 0 and valid_stack(g.get("goods"),5) and valid_stack(g.get("plants"),4) \
		and g.get("spent") is int and g.spent >= 0 and g.get("sold") is int and g.sold >= 0 \
		and g.get("stolen",0) is int and g.get("stolen",0) >= 0 and g.get("robbed",false) is bool \
		and (g.get("robbed",false) or g.get("stolen",0) == 0) \
		and g.cash + g.spent + g.get("stolen",0) == WALLET + g.sold and g.ids.size() <= 3 \
		and g.get("settled",false) is bool and (not g.get("settled",false) or g.back)

func dispatch(s,day: int,speaker: R) -> void:
	if day % 7 != 3:
		return
	for side in SIDES:
		var b: Dictionary = books[side]
		if b.closed or b.silver < TRAVEL + WALLET or b.unpaid > 0:
			continue
		if s.campaigns.groups.any(func(g): return g.kind == TRADE and g.side == side):
			continue
		var city := -1
		var best := -1
		var buyer: R
		for i in F.Roster.CITY_COUNT:
			if s.factions.enemies(side,i):
				continue
			var clerk: R = s.office_holder(i,&"alchemist")
			if clerk == null:
				continue
			var value := 0
			for id in MEDICINES:
				if b.pills[id] > 3:
					value += s.market.pill_bid(i,id) * mini(3,b.pills[id]-3)
			for k in 3:
				if b.herbs[k] < 8 and s.market.herb_stock[i][k] > 4:
					value += 30
			if value > 0 and value > best:
				best = value
				city = i
				buyer = clerk
		if buyer == null:
			continue
		var value := WALLET
		for id in MEDICINES:
			value += clampi(b.pills[id]-3,0,3) * s.market.pill_bid(city,id)
		var danger: bool = s.campaigns.alerts.get(city,-1) >= day or s.news.dangerous(0,city,s.now) \
			or s.attack_sites.get(city,{}).get("until",0.0) > s.now
		var size := 3 if danger or value >= 500 else 2
		var team: Array = s.campaigns.volunteers(s,side,size,speaker)
		if team.size() < 2:
			continue
		s.campaigns.issue(s,TRADE,side,city,buyer.point+s.SHOP_COUNTER_OFFSET,team,4.0)

func load_cargo(g: Dictionary) -> void:
	var b: Dictionary = books[g.side]
	b.silver -= WALLET
	g.settled = false
	g.cash = WALLET
	g.goods = PackedInt32Array([0,0,0,0,0])
	g.plants = PackedInt32Array([0,0,0,0])
	g.spent = 0
	g.sold = 0
	for id in MEDICINES:
		g.goods[id] = clampi(b.pills[id]-3,0,3)
		b.pills[id] -= g.goods[id]

static func trade(s,g: Dictionary,p: R) -> void:
	var buyer: R = s.office_holder(g.city,&"alchemist")
	if s.now >= g.until or buyer == null or s.factions.enemies(g.side,g.city):
		s.campaigns.recall(s,g,"return")
		return
	g.goal = buyer.point + s.SHOP_COUNTER_OFFSET
	if p.point.distance_to(g.goal) > s.SHOP_COUNTER_REACH:
		if p.path.is_empty() or p.path[-1].distance_to(g.goal) > s.SHOP_COUNTER_REACH:
			s.campaigns.travel(s,p,g)
		return
	for id in MEDICINES:
		while g.goods[id] > 0:
			var paid: int = s.market.receive_pill(g.city,id,s.market.pill_bid(g.city,id))
			if paid <= 0:
				break
			g.goods[id] -= 1
			g.sold += paid
			g.cash += paid
	for k in 3:
		while s.market.herb_stock[g.city][k] > 4 and s.economy.books[g.side].herbs[k] + g.plants[k] < 12:
			var price := R.Market.herb_bid(k,s.market.herb_stock[g.city][k]) + 3
			if g.cash < price:
				break
			s.market.herb_stock[g.city][k] -= 1
			s.market.funds[g.city] += price
			g.cash -= price
			g.spent += price
			g.plants[k] += 1
	g.success = g.sold + g.spent > 0
	if g.success:
		s.news_recorded.emit("%s · %s · %s. Выручка %d, закупки %d." % [
			F.NAMES[g.side],p.person_name,R.Town.CITY_NAMES[g.city],g.sold,g.spent],p,g.city)
	s.campaigns.recall(s,g,"return")

func unload(g: Dictionary,p: R) -> void:
	var b: Dictionary = books[g.side]
	g.settled = true
	var returned: bool = p.alive and not b.closed
	if returned:
		b.silver += g.cash
		b.lost += g.get("stolen",0)
		b.purchases += g.spent
		b.income += g.sold
		b.sales += g.sold
		b.returned += 1
	else:
		b.lost += WALLET
		if not p.alive:
			return # The consignment goes on the ground after settling the personal estate.
		p.silver += g.cash
	var pills: PackedInt32Array = b.pills if returned else p.medicines
	var herbs: PackedInt32Array = b.herbs if returned else p.herbs
	for i in pills.size():
		pills[i] += g.goods[i]
	for i in herbs.size():
		herbs[i] += g.plants[i]

func disband(s,side: int,members: Array[R]) -> void:
	var b: Dictionary = books[side]
	if b.closed:
		return
	b.unpaid = GRACE
	b.closed = true
	s.factions.rule.dissolve(s,side)
	for p: R in s.living:
		if p.wanted_by.has(side):
			p.wanted_by.remove_at(p.wanted_by.find(side))
		var trial: bool = p.admission.pending() and p.admission.sect_name() == F.NAMES[side]
		if p not in members and not trial:
			continue
		s.campaigns.release(s,p)
		p.faction = &""
		p.office = &""
		p.admission = preload("res://sect_admission.gd").new()
		p.merits = null
		p.tint = Color.WHITE
		p.hunt_target = -1
		p.market_city = 0 if side == F.BRANCHES else 1
		p.mountain_id = -1
		s.leave_city(p)
	for g in s.campaigns.groups.duplicate():
		if g.side == side:
			for id in g.ids.duplicate():
				s.campaigns.release(s,s.all_people[id])
			s.campaigns.groups.erase(g)
	if side == F.BRANCHES:
		s.sect.members.clear()
		s.sect.formation.clear()
		s.orders.postings.clear()
		s.petitions.inbox.clear()
	if s.factions.hero == side:
		s.factions.hero = F.NONE
	dissolved.emit(side)
	for other in F.NAMES.size():
		s.factions.set_war(side,other,false)
	var cache: Dictionary = s.add_remains(Council.home(side),"Склад · " + F.NAMES[side],b.silver,b.manuals,PackedInt32Array([0,0,0,0]),b.pills,b.herbs)
	cache.bag = true
	s.smithies.empty_store(side,cache)
	cache.ore = s.mines.stock[side].duplicate()
	s.mines.stock[side].fill(0)
	cache.longevity[4] = s.pharmacy.stock[side][8]
	cache.longevity[3] = s.pharmacy.stock[side][7]
	cache.longevity[2] = s.pharmacy.pills[side]
	cache.beast_materials[s.Pharmacy.CORE] = s.pharmacy.stock[side][4]
	s.pharmacy.stock[side].fill(0)
	s.pharmacy.pills[side] = 0
	b.silver = 0
	b.herbs.fill(0)
	b.pills.fill(0)
	b.manuals.fill(0)
	s.event_recorded.emit("%s распалась. Имущество осталось во дворе." % F.NAMES[side])
