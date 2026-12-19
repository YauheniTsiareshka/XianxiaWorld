extends RefCounted

const R = preload("res://town_resident.gd")
const E = preload("res://sect_economy.gd")
const Village = preload("res://herbalist_village.gd")
const FIELD := "sect_gather"
const VILLAGE := "sect_purchase"
const LIMIT := 8

static func valid(g: Dictionary) -> bool:
	if g.kind not in [FIELD,VILLAGE]:
		return true
	return g.ids.size() <= 1 and g.get("herb") in [0,1,2] and g.get("units") is int and g.units >= 0 \
		and g.units <= LIMIT and (g.kind != VILLAGE or (g.herb in Village.HERBS and g.goal == Village.COUNTER)) \
		and (not g.success or (g.back and g.units > 0))

static func nearest(s,p: R,item: int) -> Dictionary:
	var best := INF
	var result := {}
	for plant in s.plants:
		if plant.city < 0 or not plant.ripe or plant.kind != item:
			continue
		var distance := p.point.distance_squared_to(plant.point)
		if distance < best:
			best = distance
			result = plant
	return result

static func dispatch(s,side: int,speaker: R) -> void:
	var w = s.campaigns
	if s.Pharmacy.brewer(s,side) == null or w.groups.any(func(g): return g.side == side and g.kind in [FIELD,VILLAGE] and not g.ids.is_empty()):
		return
	var item := -1
	var need := 0
	for i in [1,2,0]:
		var missing: int = s.economy.shortage(side,i)
		if missing > need:
			need = missing
			item = i
	if item == -1:
		return
	var team: Array = w.volunteers(s,side,1,speaker)
	if team.is_empty():
		return
	var b: Dictionary = s.economy.books[side]
	if item in Village.HERBS and need >= 4 and s.village.stock[item] >= 4 and s.village.elder(s) != null \
			and b.silver >= E.TRAVEL + 4 * Village.ASK[item]:
		w.issue(s,VILLAGE,side,Village.CITY,Village.COUNTER,team,6.0,item)
		return
	var plant := nearest(s,team[0],item)
	if not plant.is_empty():
		w.issue(s,FIELD,side,plant.city,plant.point,team,2.0,item)

static func advance(s,g: Dictionary,p: R) -> void:
	var w = s.campaigns
	var need: int = mini(LIMIT,s.economy.shortage(g.side,g.herb))
	if s.now < g.until and g.units < need and p.rival == null:
		if p.point.distance_to(g.goal) > 2.2:
			if p.path.is_empty():
				w.travel(s,p,g)
			return
		if g.kind == VILLAGE:
			var b: Dictionary = s.economy.books[g.side]
			var count := mini(need,mini(s.village.stock[g.herb],floori(float(b.silver)/Village.ASK[g.herb])))
			if count > 0 and s.village.elder(s) != null:
				var paid: int = s.village.sell(g.herb,count,b.silver,p.herbs)
				if paid > 0:
					b.silver -= paid
					b.purchases += paid
					g.units = count
		else:
			var plant := nearest(s,p,g.herb)
			if not plant.is_empty() and p.point.distance_to(plant.point) <= 2.2:
				s.Gathering.pick(s,p,plant)
				g.units += 1
				plant = nearest(s,p,g.herb)
			if g.units < need and not plant.is_empty() and p.point.distance_to(plant.point) < 120.0:
				g.goal = plant.point
				w.travel(s,p,g)
				return
	g.success = g.units > 0
	w.recall(s,g,"return")

# Goods travel in the disciple's bag, so a fatal encounter leaves them on site.
static func deliver(s,g: Dictionary,p: R) -> void:
	var units := mini(g.units,p.herbs[g.herb])
	g.success = units > 0
	if not g.success:
		return
	var b: Dictionary = s.economy.books[g.side]
	var reward := 0
	for i in units:
		if g.kind == FIELD:
			reward += s.economy.supply_merits(s,g.side,g.herb)
		b.herbs[g.herb] += 1
		p.herbs[g.herb] -= 1
	if g.kind == FIELD:
		b.gathered += units
		E.award(p,reward)
	else:
		b.village_units += units
	s.news_recorded.emit("%s · %s доставил травы · %s ×%d. Заслуги за поручение · +%d." % [
		p.faction,p.person_name,R.Market.HERB_NAMES[g.herb],units,reward+E.SERVICE],p,-1)
