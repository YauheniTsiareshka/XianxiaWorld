extends RefCounted

const Resident = preload("res://town_resident.gd")
const F = preload("res://regional_factions.gd")
const Council = preload("res://sect_council.gd")
const Alchemy = preload("res://alchemy.gd")
const Loot = preload("res://beast_loot.gd")
const C = preload("res://cultivation_state.gd")
const PILL := Alchemy.LONGEVITY + 2
const REWARD := 500
const CORE := Loot.Item.CORE
const COST := Alchemy.RECIPES[PILL]
static var SIDES := F.Roster.sect_ids
const TASKS := ["fruit_delivery","ginseng", "core_hunt", "fruit_sale"]
enum Choice { DELIVER, HIDE, SELL, FLEE }

# Stores use the same material indices as a recipe. Only the stores survive a change of master.
var stock := {}
var pills := F.Roster.sect_counters()

func _init() -> void:
	for side in SIDES:
		stock[side] = F.Roster.ints(COST.size())

var balances := F.Roster.sect_counters()
var crimson_merits: int:
	get: return balances[F.CRIMSON]
	set(value): balances[F.CRIMSON] = value

func save_state() -> Dictionary:
	return {"stock":stock.duplicate(true), "pills":pills.duplicate(), "balances":balances.duplicate()}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("stock") is Dictionary or not data.get("pills") is Dictionary \
			or data.stock.size() != SIDES.size() or data.pills.size() != SIDES.size():
		return false
	var saved: Variant = data.get("balances",F.Roster.sect_counters())
	if not saved is Dictionary or saved.size() != SIDES.size():
		return false
	if not data.has("balances"):
		saved[F.CRIMSON] = data.get("crimson_merits")
	for side in SIDES:
		if not saved.get(side) is int or saved[side] < 0:
			return false
	if saved[F.BRANCHES] != 0:
		return false
	for side in SIDES:
		var bag: Variant = data.stock.get(side)
		if not bag is PackedInt32Array or bag.size() != COST.size() or not data.pills.get(side) is int or data.pills[side] < 0:
			return false
		for i in bag.size():
			if bag[i] < 0 or (COST[i] == 0 and bag[i] != 0):
				return false
		stock[side] = bag.duplicate()
		pills[side] = data.pills[side]
	balances = saved.duplicate()
	return true

static func teacher(p: Resident) -> bool:
	return p.office == &"crimson_brewer" or (p.person_name == "Су Жун" and F.of(p) == F.BRANCHES) \
		or (p.office == &"mentor" and F.of(p) > F.CRIMSON)

static func train(p: Resident) -> void:
	var c := p.cultivation
	c.manual_levels[C.ALCHEMY] = Alchemy.MIN_LEVEL[Alchemy.GRADES[PILL]-1]
	c.alchemy.learn(PILL)
	for id in [0,1,4]:
		c.alchemy.learn(id)

static func brewer(s, side: int) -> Resident:
	for p: Resident in s.living:
		if F.of(p) == side and teacher(p) and p.point.distance_to(Council.home(side)) <= 24.0:
			return p
	return null

static func head(s, side: int) -> Resident:
	for p: Resident in s.living:
		if F.of(p) == side and p.office in [&"sect_head",&"crimson_head"] and p.point.distance_to(Council.home(side)) <= 24.0:
			return p
	return null

static func greedy(p: Resident) -> bool:
	return posmod((p.person_name + "/greed").hash(),5) == 0

static func choice(p: Resident, day: int, roll: int) -> Choice:
	var pressure := p.life.desperation(day,p.cultivation)
	var risk := (30 if greedy(p) else 0) + roundi(60 * pressure)
	if roll >= risk:
		return Choice.DELIVER
	if roll < risk * 0.15:
		return Choice.FLEE
	if roll < risk * 0.55:
		return Choice.SELL
	return Choice.HIDE

static func reward(book: Resident.Merits, amount := REWARD) -> void:
	book.earned += amount
	book.balance += amount

func offer(s, p: Resident) -> bool:
	if p.task not in [&"sect",&"crimson"] or not p.pending_fruit() or p.rival != null:
		return false
	var side := F.of(p)
	if side not in SIDES or p.point.distance_to(Council.home(side)) > 24.0:
		return false
	var master := brewer(s,side)
	if master == null:
		return false
	s.campaigns.issue(s,"fruit_delivery",side,1,master.point,[p],1.0)
	return true

func handover(s, g: Dictionary, p: Resident) -> bool:
	var master := brewer(s,g.side)
	if master != null and p.point.distance_to(master.point) > s.LOOT_REACH:
		if p.path.is_empty() or p.path[-1].distance_to(master.point) > s.LOOT_REACH:
			s.set_route(p,PackedVector2Array([master.point]))
		p.activity = "Несёт плод долголетия алхимику"
		return true
	if master == null or p.life.goods[4] <= p.hidden_fruit:
		return false
	var decision := Choice.DELIVER
	if p.office in [&"disciple",&"crimson_pupil",&"crimson_scout"]:
		decision = choice(p,s.last_day,s.rng.randi_range(0,99))
	if decision == Choice.DELIVER:
		p.life.goods[4] -= 1
		stock[g.side][8] += 1
		if p.merits == null:
			p.merits = Resident.Merits.new()
		reward(p.merits)
		if p.office == &"disciple":
			p.role = p.merits.title()
		s.news_recorded.emit("%s передал плод долголетия алхимику %s · +500 заслуг." % [p.person_name,master.person_name],p,-1)
		return false
	g.success = false
	if decision == Choice.FLEE:
		var side: int = g.side
		s.campaigns.release(s,p)
		s.sect.members.erase(p.person_name)
		s.sect.formation.erase(p)
		p.deserted_sects.append(side)
		p.merits = null
		p.admission = preload("res://sect_admission.gd").new()
		p.office = &""
		p.faction = &""
		p.tint = Color.WHITE
		p.market_city = 1 if side == F.CRIMSON else 0
		s.leave_city(p)
		p.activity = "Бежит из секты с плодом долголетия"
		s.news_recorded.emit("%s · %s сбежал с плодом долголетия." % [F.NAMES[side],p.person_name],p,-1)
		return true
	p.hidden_fruit += 1
	if decision == Choice.SELL:
		var city := 1 if g.side == F.CRIMSON else 0
		var buyer: Resident = s.office_holder(city,&"alchemist")
		if buyer != null and s.market.herb_quote(city,7,1).count > 0:
			g.kind = "fruit_sale"
			g.city = city
			g.goal = buyer.point + s.SHOP_COUNTER_OFFSET
			g.until = s.now + 3.0 * s.DAY
			g.back = false
			p.activity = "Тайком несёт плод долголетия на продажу"
			s.route_to(p,g.goal,city)
			return true
	s.event_recorded.emit("%s скрыл плод долголетия от секты." % p.person_name)
	return false

func sell(s, g: Dictionary, p: Resident) -> void:
	var buyer: Resident = s.office_holder(g.city,&"alchemist")
	if buyer != null and s.now < g.until and p.hidden_fruit > 0:
		var counter: Vector2 = buyer.point + s.SHOP_COUNTER_OFFSET
		if p.point.distance_to(counter) > s.SHOP_COUNTER_REACH:
			if p.path.is_empty():
				s.route_to(p,counter,g.city)
			return
		var paid: int = s.market.receive_herbs(g.city,7,1)
		if paid > 0:
			p.life.goods[4] -= 1
			p.hidden_fruit -= 1
			p.silver += paid
			p.last_income_at = s.now
			s.event_recorded.emit("%s тайно продал плод долголетия за %d серебра." % [p.person_name,paid])
	s.campaigns.recall(s,g,"return")

func brew(s, side: int, master: Resident) -> bool:
	var c := master.cultivation
	var bag: PackedInt32Array = stock[side]
	if master.rival != null or c.injured or c.breaking_through() or not c.alchemy.blocked(PILL,c.alchemy_level(),bag).is_empty():
		return false
	for i in COST.size():
		bag[i] -= COST[i]
	var success := c.alchemy.attempt(PILL,c.alchemy_level(),s.rng.randi_range(0,99))
	if success:
		pills[side] += 1
		s.economy.credit_brew(master,s.economy.books[side],50)
	var result := "Пилюля небесного долголетия в хранилище" if success else "неудачная варка, плод долголетия утрачен"
	s.news_recorded.emit("%s · %s · %s." % [master.faction,master.person_name,result],master,-1)
	return success

static func eligible(life: Resident.Life, c: C) -> bool:
	return c != null and not c.breaking_through() and life.needs_pill(c) and life.gain(2,c) > 0 and life.goods[2] == 0

func award(s, side: int, leader: Resident) -> void:
	var best: Resident
	for p: Resident in s.living:
		if F.of(p) != side or p.point.distance_to(leader.point) > 24 or not eligible(p.life,p.cultivation):
			continue
		if best == null or p.life.last_day(p.cultivation) < best.life.last_day(best.cultivation) or \
				(p == leader and p.life.last_day(p.cultivation) == best.life.last_day(best.cultivation)):
			best = p
	if best != null:
		pills[side] -= 1
		best.life.goods[2] += 1
		s.news_recorded.emit("%s · по решению главы %s пилюлю небесного долголетия получает %s." % [leader.faction,leader.person_name,best.person_name],leader,-1)
		s.take_longevity(best)

func daily(s, day: int, speaker: Resident) -> void:
	for side in SIDES:
		if pills[side] > 0:
			var leader := head(s,side)
			if leader != null:
				award(s,side,leader)
		if stock[side][8] == 0:
			continue
		var master := brewer(s,side)
		if master == null:
			continue
		for p: Resident in s.living:
			if F.of(p) == side and p.task in [&"sect",&"crimson"] and p.point.distance_to(master.point) < 20.0:
				supply(side,p.life.goods,p.beast_materials)
		if not brew(s,side,master) and stock[side][8] > 0 and day % 3 == 0:
			expedition(s,side,speaker)

func supply(side: int, goods: PackedInt32Array, trophies: PackedInt32Array) -> int:
	var roots := mini(goods[3],maxi(0,COST[7] - stock[side][7]))
	var cores := mini(trophies[CORE],maxi(0,COST[4] - stock[side][4]))
	goods[3] -= roots
	trophies[CORE] -= cores
	stock[side][7] += roots
	stock[side][4] += cores
	return roots + cores

func expedition(s, side: int, speaker: Resident) -> void:
	for g in s.campaigns.groups:
		if g.side == side and g.kind in TASKS and not g.ids.is_empty():
			return
	var team: Array = s.campaigns.volunteers(s,side,1,speaker)
	if team.is_empty():
		return
	var p: Resident = team[0]
	if stock[side][7] < COST[7]:
		var closest := -1
		for i in range(1,s.grove.points.size()):
			if s.grove.ready[i] > s.last_day:
				continue
			if closest < 0 or p.point.distance_to(s.grove.points[i]) < p.point.distance_to(s.grove.points[closest]):
				closest = i
		if closest >= 0:
			s.campaigns.issue(s,"ginseng",side,1,s.grove.points[closest],team,4.0)
			return
	if stock[side][4] >= COST[4]:
		return
	# A scout is useful for gathering, but send the strongest available hunter after a core.
	for candidate: Resident in s.campaigns.volunteers(s,side,5,speaker):
		if candidate.strength() > p.strength():
			p = candidate
	var beast = s.wildlife.hunt_target(p.point,1400.0,func(b):
		return C.realm_of(b.rank) >= Loot.CORE_REALM and not b.berserk and s.town.city_at(b.point) < 0 \
			and p.health() + p.cultivation.qi >= b.attack() * (3 + ceilf((b.hp+b.qi)/(p.strength()*s.HUNT_DAMAGE))))
	if beast != null:
		s.campaigns.issue(s,"core_hunt",side,1,beast.point,[p],3.0)
		if s.campaigns.duty.has(p):
			p.hunt_target = beast.id
			p.hunt_until = s.now + 3.0 * s.DAY

func advance(s, g: Dictionary, p: Resident) -> void:
	if g.kind == "fruit_delivery":
		if s.now >= g.until or not handover(s,g,p):
			s.campaigns.release(s,p)
	elif g.kind == "fruit_sale":
		sell(s,g,p)
	elif g.kind == "core_hunt":
		if p.point.distance_to(g.goal) < 20.0 or p.path.is_empty() or s.now >= g.until:
			s.work_hunt(p,s.last_day)
	else:
		var site: int = s.grove.points.find(g.goal)
		if site <= 0 or s.now >= g.until or s.grove.ready[site] > s.last_day:
			s.campaigns.recall(s,g,"return")
		elif s.harvest_longevity(p,site):
			g.success = true
			s.campaigns.recall(s,g,"return")
		elif p.path.is_empty():
			s.campaigns.travel(s,p,g)

func return_supplies(s, g: Dictionary, p: Resident) -> void:
	if stock[g.side][8] == 0:
		return
	var amount := supply(g.side,p.life.goods,p.beast_materials)
	if amount > 0:
		s.news_recorded.emit("%s · %s доставил ингредиенты для пилюли долголетия ×%d." % [p.faction,p.person_name,amount],p,-1)

func info(s, side: int) -> String:
	var master := brewer(s,side)
	var name := master.person_name if master != null else "нет в обители"
	return "Алхимик · %s\n%s\nПилюль небесного долголетия в хранилище · %d" % [name,Alchemy.requirements(PILL,stock[side]),pills[side]]
