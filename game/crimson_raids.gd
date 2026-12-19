extends RefCounted

const F = preload("res://regional_factions.gd")
const R = preload("res://town_resident.gd")
const Economy = preload("res://sect_economy.gd")
const SIDE := F.CRIMSON
const SHOP := "shop_raid"
const ROAD := "intercept"
const LIMIT := 600
const RAID_RESERVE := 60 * 2 * Economy.TRAVEL
const JUNCTION := R.Town.Network.CENTRE

static func priority(s) -> bool:
	if not F.Roster.HAS_CRIMSON:
		return false
	var hostile := 0
	for city in F.Roster.CITY_COUNT:
		hostile += int(s.factions.enemies(SIDE,city))
	var b: Dictionary = s.economy.books[SIDE]
	return not b.closed and hostile > 0 and (hostile == F.Roster.CITY_COUNT or b.silver < RAID_RESERVE)

const SCOUT := "trade_scout"
const MEMORY := 12
const MAX_TEAMS := 2

static func scout(s,day: int,speaker: R) -> void:
	var w = s.campaigns
	if day % 4 != 3 or w.groups.any(func(g): return g.kind == SCOUT and not g.ids.is_empty()):
		return
	var team: Array = w.volunteers(s,SIDE,1,speaker)
	if team.is_empty():
		return
	for offset in F.Roster.CITY_COUNT:
		var city: int = (1 + floori(day/4.0) + offset) % F.Roster.CITY_COUNT
		if s.factions.enemies(SIDE,city) and s.business_keeper(city,1) != null:
			w.issue(s,SCOUT,SIDE,city,s.raid_objective(city,"shop")+Vector2.DOWN*2.0,team,3.0)
			return

static func valid_report(report: Variant) -> bool:
	if not report is Dictionary:
		return false
	for field in ["day","cash","guards","traders","escorts"]:
		if not report.get(field) is int or report[field] < 0:
			return false
	return true

static func observe(s,g: Dictionary,p: R) -> void:
	var w = s.campaigns
	if s.now >= g.until or not s.factions.enemies(SIDE,g.city) or p.rival != null:
		w.recall(s,g,"retreat")
		return
	var trader: R = s.closest_wildlife_person(p.point,22.0,func(m: R):
		if m.room >= 0 or not F.clear_path(s,p.point,m.point):
			return false
		return (m.task == &"merchant" and (m.market_city == g.city or m.merchant_destination == g.city)) or \
			(w.carries(w.duty.get(m,{}),s.all_people,m) and s.factions.enemies(SIDE,F.of(m))))
	if trader != null:
		var guard: R = w.escort(s,trader) if trader.task == w.TASK else s.escorts.get(trader)
		g.seen[s.all_people.find(trader)] = int(guard != null and guard.point.distance_to(trader.point) < 12)
	if p.point.distance_to(g.goal) > 12 or s.town.city_at(p.point) != g.city:
		if p.path.is_empty():
			w.travel(s,p,g)
		return
	var guards := 0
	for other: R in s.living:
		if other.home_city == g.city and (other.paid_guard or other.office == &"lord") and other.point.distance_to(g.goal) < 14:
			guards += 1
	var cash: int = s.business_cash(g.city)[1] if s.business_keeper(g.city,1) != null else 0
	g.report = {"cash":cash,"guards":guards,"traders":g.seen.size(),"escorts":g.seen.values().count(1),"day":s.last_day}
	g.success = true
	w.recall(s,g,"return")

static func report_home(s,g: Dictionary,p: R) -> void:
	var info: Dictionary = g.report
	s.campaigns.reports[g.city] = info.duplicate()
	s.news_recorded.emit("%s разведал %s. В торговом дворе %d серебра, защитников %d. Встречено караванов %d, с охраной %d." % [
		p.person_name,R.Town.DESTINATIONS[g.city],info.cash,info.guards,info.traders,info.escorts],p,-1)

static func dispatch(s,day: int,speaker: R) -> void:
	var w = s.campaigns
	var active := 0
	var occupied := {}
	for g in w.groups:
		if g.kind in [SHOP,ROAD] and not g.ids.is_empty():
			active += 1
			if not g.back:
				occupied[g.goal] = true
	if active >= MAX_TEAMS:
		return
	var b: Dictionary = s.economy.books[SIDE]
	var interval := 2 if b.silver < RAID_RESERVE else 3
	if (day-2) % interval != 0:
		return
	var turn := floori(float(day-2)/interval)
	var team: Array = w.volunteers(s,SIDE,2,speaker)
	if team.size() < 2:
		return
	var best := -INF
	var goal := Vector2.ZERO
	var city := -1
	var kind := ROAD
	# Without fresh reports alternate exploratory visits and road patrols.
	for offset in F.Roster.CITY_COUNT:
		var i: int = posmod(floori(turn/2.0) + offset, F.Roster.CITY_COUNT)
		if not s.factions.enemies(SIDE,i):
			continue
		var info: Dictionary = w.reports.get(i,{})
		var fresh: bool = not info.is_empty() and day-info.day <= MEMORY
		var yard: Vector2 = s.raid_objective(i,"shop")+Vector2.DOWN*2.0
		var value := 35.0 if turn%2 == 0 else 0.0
		if fresh:
			value = minf(LIMIT,info.cash*0.3)*0.75 - 100*info.guards
		if value > best and value > 2*Economy.TRAVEL and not occupied.has(yard) and not s.under_attack(i) and s.business_keeper(i,1) != null:
			best = value
			city = i
			goal = yard
			kind = SHOP
		var road: Vector2 = w.ROAD if i == 1 and turn%4 != 3 else JUNCTION
		var traffic := 30.0 if i == 1 else 25.0
		if fresh:
			traffic += 80 * (info.traders - info.escorts) - 10 * info.escorts
		if traffic > best and not occupied.has(road):
			best = traffic
			city = i
			goal = road
			kind = ROAD
	if city != -1:
		w.issue(s,kind,SIDE,city,goal,team,2.5 if kind == ROAD else 3.0)

static func valid(g: Dictionary) -> bool:
	if g.kind == SCOUT:
		if g.side != SIDE or g.ids.size() > 1 or not g.get("seen") is Dictionary:
			return false
		for id in g.seen:
			if not id is int or id < 0 or g.seen[id] not in [0,1]:
				return false
		if g.success and (not g.back or not valid_report(g.get("report"))):
			return false
	if g.kind in [SHOP,ROAD] and (g.side != SIDE or (g.success and not g.back)):
		return false
	if not g.has("haul"):
		return true
	var loot: Variant = g.haul
	return g.kind in [SHOP,ROAD] and g.success and g.back and loot is Dictionary \
		and loot.get("carrier") is int and loot.carrier in g.ids and loot.get("silver") is int \
		and loot.silver >= 0 and loot.silver <= LIMIT and Economy.valid_stack(loot.get("goods"),5) \
		and Economy.valid_stack(loot.get("plants"),4)

static func seize(s,g: Dictionary,p: R,city: int,amount: int,source: String,goods: PackedInt32Array,plants: PackedInt32Array) -> void:
	var share := floori(amount * 0.25)
	p.silver += share
	g.haul = {"silver":amount-share,"carrier":s.all_people.find(p),"goods":goods,"plants":plants}
	g.success = true
	s.campaigns.alerts[city] = s.last_day + 7
	s.campaigns.event.emit("seized",[p.person_name,source,amount])
	s.news_recorded.emit("Багровая Звезда · %s ограбил %s. Серебро %d, пилюли %d, травы %d." % [
		p.person_name,source,amount,goods[0]+goods[1]+goods[4],plants[0]+plants[1]+plants[2]],p,city)
	s.campaigns.recall(s,g,"return")

static func expedition(s,g: Dictionary,p: R,trader: R) -> bool:
	var cargo: Dictionary = s.campaigns.duty.get(trader,{})
	if not s.campaigns.carries(cargo,s.all_people,trader) or cargo.get("robbed",false) or not s.factions.enemies(g.side,cargo.side):
		return false
	var take := mini(LIMIT,floori(cargo.cash/3.0))
	var goods: PackedInt32Array = cargo.goods.duplicate()
	var plants: PackedInt32Array = cargo.plants.duplicate()
	for stack in [goods,plants]:
		for i in stack.size():
			stack[i] = ceili(stack[i]/3.0)
	if take == 0 and goods.count(0) == goods.size() and plants.count(0) == plants.size():
		return false
	for i in goods.size():
		cargo.goods[i] -= goods[i]
	for i in plants.size():
		cargo.plants[i] -= plants[i]
	cargo.cash -= take
	cargo.stolen = take
	cargo.robbed = true
	seize(s,g,p,cargo.city,take,"экспедицию · "+F.NAMES[cargo.side],goods,plants)
	return true

static func merchant(s,g: Dictionary,p: R,trader: R) -> bool:
	var take := mini(LIMIT,floori(trader.silver/3.0))
	var goods := PackedInt32Array([0,0,0,0,0])
	var plants := PackedInt32Array([0,0,0,0])
	goods[0] = ceili(trader.medicines[0]/3.0)
	for i in s.Freight.KINDS:
		plants[i] = ceili(trader.herbs[i]/3.0)
	if take == 0 and goods[0] == 0 and plants.count(0) == 4:
		return false
	trader.silver -= take
	trader.medicines[0] -= goods[0]
	for i in s.Freight.KINDS:
		trader.herbs[i] -= plants[i]
	trader.merchant_robbed = true
	seize(s,g,p,trader.merchant_destination,take,"караван · "+trader.person_name,goods,plants)
	return true

static func shop(s,g: Dictionary,speaker: R) -> void:
	if g.back or g.success:
		return
	var w = s.campaigns
	if s.now >= g.until or not s.factions.enemies(SIDE,g.city) or s.business_keeper(g.city,1) == null:
		w.recall(s,g,"return")
		return
	if g.ids.size() < 2:
		w.recall(s,g,"retreat")
		return
	var party: Array[R] = []
	for id in g.ids:
		var p: R = s.all_people[id]
		if p == speaker or p.rival != null:
			continue
		if s.town.city_at(p.point) == g.city and p.point.distance_to(g.goal) <= 4.0 and s.loot_reachable(p.point,g.goal):
			party.append(p)
		elif p.path.is_empty():
			w.travel(s,p,g)
	if party.size() < 2:
		return
	for guard: R in s.living:
		if (guard.paid_guard or guard.office == &"lord") and guard.home_city == g.city and guard.point.distance_to(g.goal) < 14:
			return
	var cash: PackedInt32Array = s.business_cash(g.city)
	var amount := mini(LIMIT, floori(cash[1]*0.3))
	if amount <= 0:
		w.recall(s,g,"return")
		return
	cash[1] -= amount
	seize(s,g,party[0],g.city,amount,"торговый двор · "+R.Town.CITY_NAMES[g.city],
		PackedInt32Array([0,0,0,0,0]),PackedInt32Array([0,0,0,0]))

static func unload(s,g: Dictionary,p: R) -> void:
	var loot: Dictionary = g.haul
	var b: Dictionary = s.economy.books[SIDE]
	if p.alive and not b.closed and p.point.distance_to(R.Town.CRIMSON_COURT) <= 22:
		s.economy.earn(SIDE,loot.silver)
		b.plunder += loot.silver
		b.deliveries += 1
		for i in 4:
			b.herbs[i] += loot.plants[i]
		for i in loot.goods.size():
			b.pills[i] += loot.goods[i]
		s.news_recorded.emit("Багровая Звезда · %s вернул добычу. В казну поступило %d серебра." % [p.person_name,loot.silver],p,-1)
	else:
		p.silver += loot.silver
		for i in loot.goods.size():
			p.medicines[i] += loot.goods[i]
		for i in 4:
			p.herbs[i] += loot.plants[i]
	g.erase("haul")
