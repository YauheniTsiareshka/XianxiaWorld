extends RefCounted

const Market = preload("res://region_market.gd")
const Gear = preload("res://spirit_equipment.gd")
const Mines = preload("res://metal_mines.gd")
const Trade = preload("res://city_specialties.gd")
const Forge = preload("res://forge_shops.gd")
const SOURCES := ["Алхимик","Кузница","Торговый двор"]
const BAGS := {&"manual":"scrolls",&"medicine":"medicines",&"pill":"pills",&"longevity":"longevity"}
static var SIZES := {"scrolls":Market.Cultivation.MANUALS.size(),"medicines":Market.MEDICINE_NAMES.size(),"pills":Market.Cultivation.PILLS.size(),
	"longevity":5,"artifacts":Gear.NAMES.size(),"ore":Mines.NAMES.size(),"wares":Trade.NAMES.size(),"herbs":4}

# Stock references exist only while quoting or removing goods. A caravan
# carries actual stack identities and frozen valuations, never store handles.
static func offer(rows: Array,source: int,stock,key,bag: String,index: int,name: String,price: int) -> void:
	if price>0 and stock[key]>0:
		rows.append({"source":source,"stock":stock,"key":key,"bag":bag,"index":index,"name":name,"price":price})

static func inventory(s,north,city: int) -> Array:
	var rows := []
	if city==0:
		for i in Market.CATALOG.size():
			var item: Dictionary=Market.CATALOG[i]
			offer(rows,0,s.market.stock[0],i,BAGS[item.kind],item.index,item.name,s.market.price_at(0,i))
		for id in Forge.menu(0):
			offer(rows,1,s.smithies.shelf[0],id,"artifacts",id,Gear.NAMES[id],Forge.price(0,id))
		for i in Trade.NAMES.size():
			offer(rows,2,s.specialties.stock[0],i,"wares",i,Trade.NAMES[i],Trade.ASK)
		for i in Mines.NAMES.size():
			offer(rows,2,s.mines.stock[0],i,"ore",i,Mines.NAMES[i],Mines.retail(0,i))
	else:
		var gate: int=north.crossing.GATES
		var town: Dictionary=north.accounts[gate]
		var depot: Dictionary=north.ecology.stores[gate]
		offer(rows,0,town,"pills","medicines",0,Market.MEDICINE_NAMES[0],100)
		offer(rows,0,depot.items,3,"longevity",0,Market.Alchemy.LIFE_NAMES[0],1500)
		for key in ["mirror","heart"]:
			if depot.has(key):
				var id := Gear.MIRROR if key=="mirror" else Gear.WINTER_HEART
				offer(rows,1,depot,key,"artifacts",id,Gear.NAMES[id],900 if id==Gear.MIRROR else 450)
		# Northern production uses bulk units. Four ore and one wood
		# make one forged lot, valued at the local input price.
		offer(rows,1,town.crafted,0,"wares",0,"Северный слиток",5*north.UNIT_PRICE)
		offer(rows,2,town.stock,0,"herbs",0,"Лечебные травы",north.UNIT_PRICE)
		offer(rows,2,town.stock,1,"ore",0,"Железная руда",north.UNIT_PRICE)
	return rows

static func survey(s,north,city: int) -> Dictionary:
	var cash: int=s.treasuries[0] if city==0 else north.accounts[north.crossing.GATES].silver
	var report := {"silver":cash,"stores":[0,0,0],"value":floori(cash*0.25),"guards":0}
	for row in inventory(s,north,city):
		var value: int=row.stock[row.key]*row.price
		report.stores[row.source]+=value
		report.value+=mini(3,row.stock[row.key])*row.price
	return report

static func seize(s,north,city: int,capacity: int) -> Array:
	var items := []
	var rows := inventory(s,north,city)
	rows.sort_custom(func(a,b):return a.price>b.price)
	# Take the best lot from each available store before filling spare space.
	for turn in 3:
		var visited := []
		for row in rows:
			if capacity<=0:
				return items
			if row.source in visited or row.stock[row.key]<=0:
				continue
			visited.append(row.source)
			row.stock[row.key]-=1
			items.append([row.source,row.bag,row.index,row.name,row.price])
			capacity-=1
	return items

static func valid(item: Variant) -> bool:
	return item is Array and item.size()==5 and item[0] is int and item[0]>=0 and item[0]<3 \
		and item[1] is String and SIZES.has(item[1]) and item[2] is int and item[2]>=0 and item[2]<SIZES[item[1]] \
		and item[3] is String and item[4] is int and item[4]>0

static func value(items: Array) -> int:
	var total := 0
	for item in items:
		total+=item[4]
	return total

static func deposit(store: Dictionary,items: Array) -> void:
	for item in items:
		var bag: String=item[1]
		if not store.has(bag):
			var stack := PackedInt32Array()
			stack.resize(SIZES[bag])
			store[bag]=stack
		store[bag][item[2]]+=1

# Only distribute items that can be used immediately. Failed equipment
# checks leave the exact same item in the store.
static func teach_and_equip(store: Dictionary,c) -> Array:
	var issued := []
	if c==null or c.breaking_through() or c.hp<=0:
		return issued
	if store.has("scrolls"):
		var best := -1
		var limit: int=c.MANUALS[c.active_manual].ceiling if c.active_manual>=0 else 0
		for i in store.scrolls.size():
			if store.scrolls[i]>0 and c.manual_levels[i]==0 and c.MANUALS[i].ceiling>limit:
				best=i
				limit=c.MANUALS[i].ceiling
		if best>=0 and c.learn_manual(best):
			store.scrolls[best]-=1
			c.select_manual(best)
			issued.append(c.MANUALS[best].name)
	if store.has("artifacts"):
		for i in store.artifacts.size():
			if store.artifacts[i]<=0:
				continue
			c.gear.owned[i]+=1
			if c.gear.equip(c,i):
				store.artifacts[i]-=1
				issued.append(Gear.NAMES[i])
				break
			c.gear.owned[i]-=1
	return issued

static func usable(store: Dictionary) -> bool:
	for key in ["artifacts","scrolls"]:
		if store.has(key):
			for n in store[key]:
				if n>0:
					return true
	return false
