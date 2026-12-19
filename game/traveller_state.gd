extends RefCounted

# A traveller has one portable identity. Local roster indices are kept only
# for presentation, routes and the social references belonging to that roster.
const Training=preload("res://npc_cultivation.gd")
const C=Training.C
const Life=Training.Life
const Mines=preload("res://metal_mines.gd")
const Loot=preload("res://beast_loot.gd")
const Mountains=preload("res://mountain_sites.gd")
const BAGS=["scrolls","breakthrough_pills","medicines","herbs","spirit_herbs","ore","wares","beast_materials"]

static func valid_bags(bag:Variant) -> bool:
	if not bag is Dictionary:return false
	if bag.is_empty():return true
	var sizes:=[C.MANUALS.size(),C.PILLS.size(),5,4,Mountains.empty_stock().size(),Mines.empty().size(),2,Loot.empty().size()]
	for name in bag:
		var i:=BAGS.find(name)
		if i<0 or not bag[name] is PackedInt32Array or bag[name].size()!=sizes[i]:return false
		for n in bag[name]:
			if n<0:return false
	return true

static func identity(p:Dictionary) -> String:
	return p.get("uid","traveller/"+str(p.key))

static func valid_assets(p:Dictionary) -> bool:
	return p.get("uid","legacy") is String and p.get("uid","legacy")!="" \
		and p.get("wallet",0) is int and p.get("wallet",0)>=0 \
		and p.get("credit",0) is int and p.get("credit",0)>=0 \
		and p.get("horse",false) is bool and p.get("personality","") is String and valid_bags(p.get("bag",{}))

# In memory use the same live state as settled provinces. Only save/transfer
# boundaries create snapshots. Avoid rebuilding every skill array every day.
static func attach(p:Dictionary,day:int) -> bool:
	if p.has("cultivation"):
		return p.cultivation is C and p.life is Life and p.rank==p.cultivation.rank
	if not valid_assets(p):return false
	var c:=C.new(p.rank)
	if p.has("training"):
		if not c.restore_state(p.training) or c.rank!=p.rank or c.hp<=0 or c.breaking_through():return false
	else:
		c.traits.assign_resident(p.name)
	var life:=Life.new()
	if p.has("vitals"):
		if not life.restore(p.vitals,day,true) or life.birth_day!=p.born:return false
	else:
		life.start_resident(p.name,c,day)
		life.birth_day=p.born
	p.cultivation=c
	p.life=life
	p.id=p.key
	p.uid=identity(p)
	p.erase("training")
	p.erase("vitals")
	return true

static func freeze(p:Dictionary) -> Dictionary:
	var record:=p.duplicate(true)
	if record.has("cultivation"):
		record.training=record.cultivation.save_state()
		record.vitals=record.life.save_state()
		record.rank=record.cultivation.rank
		record.erase("cultivation")
		record.erase("life")
		record.erase("id")
	return record

static func frozen_list(members:Array) -> Array:
	var result:Array[Dictionary]=[]
	for p in members:
		result.append(freeze(p))
	return result

static func village_member(m:Dictionary) -> Dictionary:
	var p:=m.duplicate(true)
	p.student=false
	p.outlaw=m.has("joined")
	if m.has("wound"):p.hurt=m.wound
	for field in ["path","due","start","wound","joined","practice"]:
		p.erase(field)
	return p

static func pack_province(p:Dictionary,m:Dictionary,origin:int) -> void:
	m.uid=p.uid
	m.name=p.name
	m.origin=p.get("origin",origin)
	m.born=p.life.birth_day
	m.rank=p.cultivation.rank
	m.native=true
	m.training=p.cultivation.save_state()
	m.vitals=p.life.save_state()
	m.horse=p.get("horse",false)
	m.wallet=p.get("wallet",0)
	m.credit=p.merits
	m.bag=p.get("bag",{}).duplicate(true)
	if p.has("personality"):m.personality=p.personality

static func pack_town(p,m:Dictionary,region:int) -> void:
	m.uid=p.uid
	m.name=p.person_name
	m.origin=p.origin_region if p.origin_region else region
	m.born=p.life.birth_day
	m.rank=p.cultivation.rank
	m.native=true
	m.training=p.cultivation.save_state()
	m.vitals=p.life.save_state()
	m.horse=p.horse
	m.wallet=p.silver
	m.credit=p.travel_credit
	m.personality=p.personality
	m.bag={}
	for field in BAGS:m.bag[field]=p.get(field).duplicate()

static func unpack_town(p,packet:Dictionary,s) -> void:
	p.uid=identity(packet)
	p.origin_region=packet.origin
	p.person_name=packet.name
	p.cultivation=packet.cultivation
	p.traits=p.cultivation.traits
	p.life=packet.life
	p.horse=packet.get("horse",false)
	p.silver=packet.get("wallet",p.silver)
	p.travel_credit=packet.get("credit",0)
	p.personality=packet.get("personality",p.personality)
	for field in packet.get("bag",{}):p.set(field,packet.bag[field].duplicate())
	s.expeditions.lives.register_arrival(p.cultivation)

static func recover(p:Dictionary) -> void:
	var c:C=p.cultivation
	c.injury.advance(1.0)
	if c.injured and p.has("bag") and p.bag.has("medicines") and p.bag.medicines[0]>0:
		p.bag.medicines[0]-=1
		c.injury.heal()
		c.hp=minf(c.max_hp(),c.hp+preload("res://region_market.gd").MEDICINE_AMOUNTS[0])
	if c.companion.species>=0:
		c.companion.cultivate(1,false)
		if c.second_companion.species>=0:c.second_companion.cultivate(1,false)

static func age(p:Dictionary,day:int) -> bool:
	if not p.has("cultivation") and not attach(p,day):return false
	var c:C=p.cultivation
	var life:Life=p.life
	life.today=day
	life.birth_day=p.born
	if life.last_day(c)<=day:return false
	if p.get("aged",-1)<day:
		p.aged=day
		recover(p)
	return true

static func practice(p:Dictionary,day:int,duration:float) -> bool:
	if not age(p,day):return false
	if p.get("studied",-1)==day or duration<=0:return true
	p.studied=day
	use_supplies(p)
	var c:C=p.cultivation
	Training.practice(c,duration,day)
	if c.ready_for_pill():
		use_supplies(p)
		Training.daily_attempt(p,day)
	p.rank=c.rank
	return p.life.last_day(c)>day

static func valid(p:Dictionary,day:int,loaded:Variant=null) -> bool:
	if p.has("cultivation") or p.has("life") or not valid_assets(p):return false
	if not preload("res://regional_work.gd").valid(p,day):return false
	for field in ["aged","studied"]:
		if p.has(field) and (not p[field] is int or p[field]<0 or p[field]>day):return false
	if p.get("native",false) and not p.has("training"):return false
	if not p.has("training") and not p.has("vitals"):return true
	var check:=p.duplicate()
	if not attach(check,day) or check.life.last_day(check.cultivation)<=day:return false
	if loaded!=null and p.has("training") and p.has("vitals") and p.has("uid"):
		loaded[p.key]=[check.cultivation,check.life]
	return true

# Validation has already deserialised these large records. Retain the checked
# objects on the live roster instead of doing it all over again at midnight.
static func activate(roster:Array,loaded:Dictionary) -> void:
	for p in roster:
		var pair:Variant=loaded.get(p.key)
		if not pair is Array:continue
		p.cultivation=pair[0]
		p.life=pair[1]
		p.id=p.key
		p.erase("training")
		p.erase("vitals")

static func use_supplies(p:Dictionary) -> void:
	if not p.has("bag") or p.bag.is_empty():return
	var c:C=p.cultivation
	var bag:Dictionary=p.get("bag",{})
	if c.needs_higher_manual() and bag.has("scrolls"):
		for i in bag.scrolls.size():
			if bag.scrolls[i]>0 and C.MANUALS[i].ceiling>=c.required_manual_rank() and c.learn_manual(i):
				bag.scrolls[i]-=1
				break
	if c.ready_for_pill():
		var stage:=c.realm()
		if c.pills[stage]==0 and bag.has("breakthrough_pills") and bag.breakthrough_pills[stage]>0:
			bag.breakthrough_pills[stage]-=1
			c.pills[stage]+=1
