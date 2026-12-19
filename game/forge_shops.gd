extends RefCounted

const Roster = preload("res://crane_settlements.gd")

const Craft = preload("res://region_workshops.gd")
const Gear = Craft.Gear
const Loot = Craft.Loot
const Mines = Craft.Mines
const Town = Mines.Town
const F = preload("res://regional_factions.gd")
const R = preload("res://town_resident.gd")
const C = preload("res://cultivation_state.gd")
const BASIC := [0,Gear.CRANE,Gear.FEATHER]
const SECT := [0,Gear.CRANE,Gear.FEATHER,1]
const SILVER := {0:180,Gear.CRANE:220,Gear.FEATHER:150}
const MERITS := {0:24,Gear.CRANE:30,Gear.FEATHER:20,1:54}
const FEES := [30,75,180,450,1000]
const POINTS := [5,12,30,75,160]
const MATERIAL_LIMIT := 12
# Largest shortfall for a waiting customer per grade. Re-evaluated at the next daily market.
var requests: Array[PackedInt32Array] = []
var shelf: Array[PackedInt32Array] = []
var materials: Array[PackedInt32Array] = []

static func menu(side: int) -> Array:
	return BASIC if side < Roster.CITY_COUNT else SECT

func _init() -> void:
	for side in Roster.COUNT:
		requests.append(Roster.ints(5,0))
		var goods := Gear.empty()
		for id in menu(side):
			goods[id] = 1
		shelf.append(goods)
		var bag := Loot.empty()
		bag[Loot.Item.WOLF_FANG] = 4
		bag[Loot.Item.WOLF_HIDE] = 2
		materials.append(bag)

func save_state() -> Dictionary:
	return {"requests":requests.duplicate(true),"shelf":shelf.duplicate(true),"materials":materials.duplicate(true)}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("shelf") is Array or not data.get("materials") is Array:
		return false
	if data.shelf.size() != Roster.COUNT or data.materials.size() != Roster.COUNT:
		return false
	var wanted_ore: Variant = data.get("requests",requests)
	if not wanted_ore is Array or wanted_ore.size() != Roster.COUNT:
		return false
	for side in Roster.COUNT:
		if not Mines.valid(wanted_ore[side],5,0,6):
			return false
		requests[side] = wanted_ore[side].duplicate()
		var goods: Variant = data.shelf[side]
		if Gear.valid(goods):
			goods = Gear.load_stack(goods)
		var bag: Variant = Loot.restore_stack(data.materials[side])
		if not Mines.valid(goods,Gear.NAMES.size(),0,1) or not Mines.valid(bag,Loot.NAMES.size(),0,MATERIAL_LIMIT):
			return false
		for id in goods.size():
			if goods[id] and id not in menu(side):
				return false
		shelf[side] = goods.duplicate()
		materials[side] = bag.duplicate()
	return true

func empty_store(side: int,cache: Dictionary) -> void:
	for id in shelf[side].size():
		cache.artifacts[id] += shelf[side][id]
	for item in materials[side].size():
		cache.beast_materials[item] += materials[side][item]
	requests[side].fill(0)
	shelf[side].fill(0)
	materials[side].fill(0)

static var NAMES := Roster.city_values("smith")

static func train(p: R,sect: bool) -> void:
	p.office = &"smith"
	p.role = "Кузнец секты" if sect else "Кузнец"
	if p.cultivation == null:
		p.cultivation = C.new(10,1.0,false)
		p.cultivation.traits = p.traits
		p.cultivation.injury = p.mortal_injury
		p.cultivation.gear.owned = p.stored_artifacts
		p.stored_artifacts = Gear.empty()
	var c := p.cultivation
	c.learn_manual(C.FORGING)
	c.manual_levels[C.FORGING] = maxi(c.manual_levels[C.FORGING],mini(10,c.rank))
	c.select_manual(C.FORGING)
	c.gear.auto_equip(c)

static func appoint(s,side: int) -> R:
	if s.economy.books[side].closed:
		return null
	var next: R
	for p: R in s.living:
		if F.of(p) != side or p.cultivation == null:
			continue
		if p.office == &"smith":
			if p.cultivation.forge_level() == 0:
				train(p,true)
			return p
		if p.office not in [&"disciple",&"crimson_pupil"] or p.task not in [&"sect",&"crimson"] or p.rival != null \
				or not p.path.is_empty() or p.cultivation.breaking_through() or (p.merits != null and p.merits.task >= 0):
			continue
		if next == null or p.cultivation.rank > next.cultivation.rank:
			next = p
	if next != null:
		train(next,true)
		s.event_recorded.emit("%s · %s становится кузнецом секты." % [F.NAMES[side],next.person_name])
	return next

static func smith(s,side: int) -> R:
	var master: R
	if side < 0 or side >= Roster.COUNT:
		return null
	if side < Roster.CITY_COUNT:
		master = s.office_holder(side,&"smith")
		if master != null and (master.room != master.home_room or master.room < 0):
			return null
	elif not s.economy.books[side].closed:
		for p: R in s.living:
			if p.office == &"smith" and F.of(p) == side and p.task in [&"sect",&"crimson"] and p.point.distance_to(Roster.court(side)) <= 24.0:
				master = p
				break
	if master == null or master.cultivation == null or master.cultivation.forge_level() == 0 or master.rival != null or master.cultivation.hp <= 0 or master.cultivation.breaking_through():
		return null
	return master

static func fee(side: int,id: int) -> int:
	return (FEES if side < Roster.CITY_COUNT else POINTS)[Gear.STAGE[id]]

static func price(side: int,id: int) -> int:
	return (SILVER if side < Roster.CITY_COUNT else MERITS).get(id,0)

# Orders are derived from missing items so deliveries, purchases and failed attempts
# immediately change demand without creating duplicate requests across saves.
func shortage(s,side: int,kind: int) -> int:
	var need := requests[side][kind]
	for id in menu(side):
		if shelf[side][id] == 0 and Gear.STAGE[id] == kind:
			need += Craft.ORE[id]
	return maxi(0,need-s.mines.stock[side][kind])

func wanted(s,side: int) -> int:
	for kind in 2:
		if shortage(s,side,kind) > 0 and s.mines.bid(side,kind) > 0:
			return kind
	return -1

func announce(s,side: int,id: int) -> void:
	var kind: int = Gear.STAGE[id]
	var amount := shortage(s,side,kind)
	if amount > 0:
		s.event_recorded.emit("%s · заказ кузницы · %s ×%d." % [F.NAMES[side],Mines.NAMES[kind],amount])

# Return -1 for a refused transaction, 0 for a paid failure and 1 for delivery.
func trade(s,side: int,id: int,custom: bool,c: C,bag: PackedInt32Array,ore: PackedInt32Array,wallet: int) -> int:
	if c == null or c.hp <= 0 or c.breaking_through():
		return -1
	var master := smith(s,side)
	if master == null or master.cultivation == c or not Craft.permitted(s.region_at(master.point),id):
		return -1
	var cost := fee(side,id) if custom else price(side,id)
	if cost <= 0 or wallet < cost:
		return -1
	var made := true
	if custom:
		if not Craft.can_forge(s.region_at(master.point),master.cultivation,bag,id,ore):
			return -1
		made = Craft.forge_into(s.region_at(master.point),master.cultivation,bag,id,s.rng,ore,c.gear.owned)
	else:
		if shelf[side][id] == 0:
			return -1
		shelf[side][id] -= 1
		c.gear.owned[id] += 1
		announce(s,side,id)
	if side < Roster.CITY_COUNT:
		if custom:
			master.silver += cost
		else:
			s.mines.funds[side] += cost
	else:
		s.economy.books[side].spent_merits += cost
		if custom:
			s.Economy.award(master,cost)
	var result := ("заказ готов" if made else "неудачная ковка") if custom else "продано с витрины"
	s.event_recorded.emit("%s · %s · «%s»." % [master.person_name,result,Gear.NAMES[id]])
	return int(made)

func reserved_import(side: int) -> int:
	if side >= Roster.CITY_COUNT:
		return 0
	var missing := 0
	for id in BASIC:
		if shelf[side][id] == 0:
			missing += 1
	return missing

func restock(s,side: int,master: R) -> void:
	for id in menu(side):
		if shelf[side][id] > 0 or not Craft.ready_except_ore(s.region_at(master.point),master.cultivation,materials[side],id):
			continue
		var kind: int = Gear.STAGE[id]
		var missing: int = Craft.ORE[id]-s.mines.stock[side][kind]
		# A finished ingot or a stone replaces one unit of common ore in a shop batch.
		if missing > 1:
			continue
		if kind == 0 and s.specialties.forge_supply(s,side):
			s.mines.stock[side][kind] += 1
		elif missing > 0:
			continue
		var made := Craft.forge_into(s.region_at(master.point),master.cultivation,materials[side],id,s.rng,s.mines.stock[side],shelf[side])
		if made:
			if side < Roster.CITY_COUNT:
				var pay := mini(fee(side,id),s.mines.funds[side])
				s.mines.funds[side] -= pay
				master.silver += pay
			else:
				s.Economy.award(master,fee(side,id))
		else:
			announce(s,side,id)
		s.event_recorded.emit("%s · %s · «%s»." % [master.person_name,"пополнил витрину" if made else "неудача для витрины",Gear.NAMES[id]])

func offer_trophy(side: int,item: int,count: int) -> void:
	materials[side][item] = mini(MATERIAL_LIMIT,materials[side][item]+count)

func supply_sect(side: int,bag: PackedInt32Array) -> int:
	var reward := 0
	for types in [Craft.FANGS,Craft.HIDES]:
		var remaining := (4-Craft.fangs(materials[side])) if types == Craft.FANGS else (2-Craft.hides(materials[side]))
		for item in types:
			if remaining <= 0:
				break
			var count := mini(remaining,bag[item])
			bag[item] -= count
			materials[side][item] += count
			remaining -= count
			reward += count * (3 if types == Craft.FANGS else 5)
	return reward

static func desired(p: R,id: int) -> bool:
	var c := p.cultivation
	if c.gear.owned[id] or c.realm() < Gear.STAGE[id]:
		return false
	if id < Gear.SWORDS:
		for sword in range(id,Gear.SWORDS):
			if c.gear.owned[sword] > 0:
				return false
	return id != Gear.CRANE or c.consciousness()-c.gear.used >= Gear.COST[id]

static func priorities(side: int) -> Array:
	return [0,Gear.FEATHER,Gear.CRANE] if side < Roster.CITY_COUNT else [1,0,Gear.FEATHER,Gear.CRANE]

# A complete set of trophies is worth keeping when the customer can afford
# the whole order including any missing ore. Consider this before ready goods.
static func recipe(s,side: int,p: R) -> int:
	var c := p.cultivation
	if c == null or c.breaking_through() or p.rival != null or p.office == &"smith" or (side >= Roster.CITY_COUNT and p.merits == null):
		return -1
	if not Craft.fangs(p.beast_materials) and not Craft.hides(p.beast_materials):
		return -1
	var master := smith(s,side)
	if master == null:
		return -1
	var budget: int = p.silver-100 if side < Roster.CITY_COUNT else p.merits.balance-5
	var waiting := -1
	for id in priorities(side):
		if not desired(p,id) or not Craft.has_trophies(p.beast_materials,id) or Craft.chance(c,id) > 0 or Craft.chance(master.cultivation,id) <= 0:
			continue
		var kind: int = Gear.STAGE[id]
		var missing := maxi(0,Craft.ORE[id]-p.ore[kind])
		if budget < fee(side,id)+missing*Mines.retail(side,kind):
			continue
		if s.mines.stock[side][kind] >= missing:
			return id
		if waiting < 0:
			waiting = id
	return waiting

static func surplus(bag: PackedInt32Array,keep: int) -> PackedInt32Array:
	var extra := bag.duplicate()
	if keep >= 0:
		Craft.consume(extra,Craft.FANGS,Craft.TEETH[keep])
		Craft.consume(extra,Craft.HIDES,Craft.PELTS.get(keep,0))
	return extra

func donate_extra(side: int,p: R,keep: int) -> int:
	if keep < 0:
		return supply_sect(side,p.beast_materials)
	var extra := surplus(p.beast_materials,keep)
	var before := extra.duplicate()
	var reward := supply_sect(side,extra)
	for i in extra.size():
		p.beast_materials[i] -= before[i]-extra[i]
	return reward

# Return the recipe whose ingredients must be kept while waiting for ore.
func shop(s,side: int,p: R) -> int:
	var c := p.cultivation
	var city := side < Roster.CITY_COUNT
	if c == null or p.rival != null or c.breaking_through() or p.office == &"smith" or (not city and p.merits == null):
		return -1
	var wallet := p.silver if city else p.merits.balance
	var id := recipe(s,side,p)
	var custom := id >= 0
	if custom:
		var kind: int = Gear.STAGE[id]
		var missing := maxi(0,Craft.ORE[id]-p.ore[kind])
		if missing > s.mines.stock[side][kind]:
			requests[side][kind] = maxi(requests[side][kind],missing)
			return id
		# Stock, cost and master were checked together before spending anything.
		if missing > 0:
			if requests[side][kind] == missing:
				requests[side][kind] = 0
			for n in missing:
				wallet -= s.mines.buy(side,kind,p.ore,wallet)
			if not city:
				s.economy.books[side].spent_merits += missing*Mines.retail(side,kind)
			s.event_recorded.emit("%s докупает руду · %s ×%d." % [p.person_name,Mines.NAMES[kind],missing])
	else:
		for item in priorities(side):
			if desired(p,item) and shelf[side][item] > 0 and wallet >= price(side,item)+(100 if city else 5):
				id = item
				break
	if id < 0:
		return -1
	var result := trade(s,side,id,custom,c,p.beast_materials,p.ore,wallet)
	if result >= 0:
		wallet -= fee(side,id) if custom else price(side,id)
		if custom:
			s.event_recorded.emit("%s заказывает у кузнеца «%s» · %s." % [p.person_name,Gear.NAMES[id],"успех" if result else "неудача"])
		if result:
			c.gear.auto_equip(c)
	if city:
		p.silver = wallet
	else:
		p.merits.balance = wallet
	return -1

func needs_trophies(side: int) -> bool:
	var teeth := 0
	var hides := 0
	for id in menu(side):
		if shelf[side][id] == 0:
			teeth += Craft.TEETH[id]
			hides += Craft.PELTS.get(id,0)
	return teeth > Craft.fangs(materials[side]) or hides > Craft.hides(materials[side])

func hunt_supplies(s,speaker: R) -> void:
	for side in Roster.COUNT:
		if not needs_trophies(side) or smith(s,side) == null:
			continue
		if side < Roster.CITY_COUNT:
			if s.living.any(func(p): return p.home_city == side and p.task in [&"hunt",&"hunt_trade",&"hunt_home"]):
				continue
			for p: R in s.living:
				if p != speaker and p.managed and p.cultivation != null and p.path.is_empty() and p.room < 0 \
						and p.injury().severity == 0 and not p.admission.pending() and s.available_for_office(p,side) and s.start_hunt(p):
					break
			continue
		if s.campaigns.groups.any(func(g): return g.side == side and g.kind == "forge_hunt" and not g.ids.is_empty()):
			continue
		for p: R in s.campaigns.volunteers(s,side,4,speaker):
			if p.hunt_until > s.now:
				continue
			var beast = s.wildlife.hunt_target(p.point,600.0,func(b):
				return not b.berserk and s.town.city_at(b.point) < 0 and p.health()+p.cultivation.qi >= \
					b.attack()*(3+ceilf((b.hp+b.qi)/(p.strength()*s.HUNT_DAMAGE))))
			if beast == null:
				continue
			s.campaigns.issue(s,"forge_hunt",side,1,beast.point,[p],3.0)
			if s.campaigns.duty.has(p):
				p.hunt_target = beast.id
				p.hunt_until = s.campaigns.duty[p].until
			break

func daily(s) -> void:
	var masters := []
	for side in Roster.COUNT:
		requests[side].fill(0)
		if side >= Roster.CITY_COUNT:
			appoint(s,side)
		var master := smith(s,side)
		masters.append(master)
	for p: R in s.living:
		var side := F.of(p)
		if side < 0 or side >= Roster.COUNT or masters[side] == null or p == masters[side] or p.cultivation == null or p.rival != null:
			continue
		if side < Roster.CITY_COUNT:
			if p.task in [&"merchant",&"campaign"] or p.contract_city >= 0 or s.town.city_at(p.point) != side:
				continue
		elif p.task not in [&"sect",&"crimson"] or p.point.distance_to(Roster.court(side)) > 20.0:
			continue
		var keep := shop(s,side,p)
		if side >= Roster.CITY_COUNT and p.cultivation.forge_level() == 0:
			s.Economy.award(p,donate_extra(side,p,keep))
	# Fill gaps after the daily shopping round so the newly forged items remain on display.
	for side in masters.size():
		if masters[side] != null:
			restock(s,side,masters[side])
