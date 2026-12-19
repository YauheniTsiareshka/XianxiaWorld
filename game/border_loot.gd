extends RefCounted

# A traveller's pack stays separate from the northern supply caravan's cash.
const Specialties = preload("res://city_specialties.gd")
const Mines = preload("res://metal_mines.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Mountains = preload("res://mountain_sites.gd")
const C = preload("res://cultivation_state.gd")
const Market = preload("res://region_market.gd")
var packs := {}
var depot := {}
var delivered := 0
var taken := 0
var recovered := 0
var imports := 0

static func merge(target: Dictionary, loot: Dictionary) -> void:
	for key in loot:
		if key=="silver":
			target.silver=target.get("silver",0)+loot.silver
		elif loot[key] is PackedInt32Array:
			if not target.has(key):
				target[key]=loot[key].duplicate()
			else:
				for i in loot[key].size():
					target[key][i]+=loot[key][i]

func seize(s,nid: int,body: Dictionary) -> void:
	if body.is_empty() or not s.has_loot(body):
		return
	var index: int=s.remains.rfind(body)
	if index<0:
		return
	if not packs.has(nid):
		packs[nid]={}
	merge(packs[nid],s.take_remains_loot(index))
	taken+=1

func home(north,p: Dictionary) -> void:
	if not packs.has(p.id):
		return
	var loot: Dictionary=packs[p.id]
	packs.erase(p.id)
	delivered+=1
	north.accounts[p.home].silver+=loot.silver
	imports+=loot.silver
	loot.silver=0
	north.accounts[p.home].pills+=loot.medicines[0]
	loot.medicines[0]=0
	if north.land.sites[p.home].kind=="секта":
		var stores: Dictionary=north.crossing.siege.depots[1]
		for key in ["artifacts","scrolls"]:
			if not loot.has(key) or loot[key].count(0)==loot[key].size():
				continue
			if not stores.has(p.home):
				stores[p.home]={}
			merge(stores[p.home],{key:loot[key]})
			loot[key].fill(0)
	merge(depot,loot)

func release(s,p: Dictionary,point: Vector2) -> Dictionary:
	var c: C=p.cultivation
	var body: Dictionary=s.add_remains(point,p.name,0,C.empty_scrolls(),c.pills,
		PackedInt32Array(),PackedInt32Array([0,0,0,0]))
	body.artifacts=c.gear.owned.duplicate()
	body.longevity=p.life.goods.duplicate()
	body.rank=c.rank
	body.technique=c.technique_name()
	c.gear.reset_slots()
	c.gear.owned.fill(0)
	c.pills.fill(0)
	p.life.goods.fill(0)
	if packs.has(p.id):
		merge(body,packs[p.id])
		packs.erase(p.id)
		recovered+=1
	return body

func save_state() -> Dictionary:
	return {"packs":packs.duplicate(true),"depot":depot.duplicate(true),"delivered":delivered,"taken":taken,"recovered":recovered,"imports":imports}

func restore(data: Dictionary,north) -> bool:
	for k in ["delivered","taken","recovered","imports"]:
		if not data.get(k) is int or data[k]<0:
			return false
	if not data.get("packs") is Dictionary or not data.get("depot") is Dictionary:
		return false
	var sizes := {"wares":Specialties.empty().size(),"ore":Mines.empty().size(),
		"artifacts":C.Equipment.empty().size(),"scrolls":C.MANUALS.size(),"pills":C.PILLS.size(),
		"medicines":Market.MEDICINE_NAMES.size(),"herbs":Market.HERB_NAMES.size(),
		"beast_materials":BeastLoot.empty().size(),"spirit_herbs":Mountains.empty_stock().size(),"longevity":5}
	if data.delivered+data.recovered+data.packs.size()>data.taken or data.depot.get("silver",0)!=0:
		return false
	for id in data.packs:
		if not north.crossing.explorers.has(id) or not data.packs[id] is Dictionary or data.packs[id].is_empty():
			return false
	data = data.duplicate()
	data.packs = data.packs.duplicate()
	for id in data.packs:
		data.packs[id] = C.expand_loot(data.packs[id])
	data.depot = C.expand_loot(data.depot)
	for bag in data.packs.values()+[data.depot]:
		if bag.is_empty():
			continue
		if bag.size()!=sizes.size()+1 or not bag.get("silver") is int or bag.silver<0:
			return false
		for k in sizes:
			if not bag.get(k) is PackedInt32Array or bag[k].size()!=sizes[k]:
				return false
			for n in bag[k]:
				if n<0:
					return false
	packs=data.packs.duplicate(true)
	depot=data.depot.duplicate(true)
	delivered=data.delivered
	taken=data.taken
	recovered=data.recovered
	imports=data.imports
	return true
