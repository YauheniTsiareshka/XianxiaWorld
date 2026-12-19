extends RefCounted

const C = preload("res://cultivation_state.gd")
const Roster = preload("res://crane_settlements.gd")
const Loot = preload("res://beast_loot.gd")
const KINDS := ["silver","core","pill","book","fang"]
signal event(kind:String,id:int,site:int,side:int,goods:Dictionary)
var orders := {}
var sent := {}
var delivered := {}

static func treasure(i:int,opening:int,first:bool,seed_value:=0) -> Dictionary:
	if first:
		return {"kind":"book" if i%2==0 else "fang","amount":1,"id":C.PACT if i%2==0 else C.Equipment.FANG}
	var cycle := floori(opening/12.0)
	match (cycle+i)%5:
		0: return {"kind":"core","amount":1,"id":Loot.Item.CORE}
		1: return {"kind":"pill","amount":2,"id":4}
		2: return {"kind":"book","amount":1,"id":[C.FIRE,C.STEEL,C.VINE,C.ALCHEMY,C.FORGING][posmod(hash(Vector3i(i,opening,seed_value)),5)]}
	return {"kind":"silver","amount":100+i*10,"id":0}

static func label(goods:Dictionary) -> String:
	match goods.kind:
		"core": return Loot.NAMES[goods.id]
		"pill": return "Пилюля познания ×%d"%goods.amount
		"book": return C.MANUALS[goods.id].name
		"fang": return C.Equipment.NAMES[goods.id]
	return "%d серебра"%goods.amount

static func give(goods:Dictionary,p,hero:bool,study:=true) -> void:
	var c=p.hero if hero else p.cultivation
	match goods.kind:
		"silver": p.silver+=goods.amount
		"pill": p.medicines[goods.id]+=goods.amount
		"core": p.beast_materials[goods.id]+=goods.amount
		"fang":
			c.gear.owned[goods.id]+=1
			if not hero and study:
				c.gear.auto_equip(c)
		"book":
			if hero or not study or not c.learn_manual(goods.id):
				p.scrolls[goods.id]+=1
			elif c.needs_higher_manual() and c.rank<C.MANUALS[goods.id].ceiling:
				c.select_manual(goods.id)

func dispatch(s,x,day:int,speaker) -> void:
	for side in Roster.sect_ids:
		if s.economy.books[side].closed or sent.get(side,-1)==day:
			continue
		var goal := -1
		var best := INF
		var home := Roster.court(side)
		for i in x.sites.size():
			if not x.open(i,day):
				continue
			var distance := home.distance_to(x.door(i))
			if distance>760 or distance>=best:
				continue
			goal=i
			best=distance
		if goal<0:
			continue
		var head=s.Pharmacy.head(s,side)
		if head==null or head==speaker or head.rival!=null or head.cultivation==null or head.cultivation.breaking_through():
			continue
		var busy:=false
		for o in orders.values():
			if o.side==side:
				busy=true
				break
		if busy:
			continue
		var chosen=null
		var score:=-1
		for p in s.living:
			if p==speaker or p.office not in [&"disciple",&"crimson_pupil"] or Roster.sect_id(p.faction)!=side:
				continue
			if p.task not in [&"sect",&"crimson"] or p.mountain_id>=0 or s.campaigns.duty.has(p) or p.rival!=null or p.on_trip or p.pending_fruit() or p.point.distance_to(home)>45:
				continue
			if p.last_mountain_day==day or p.room>=0 or p.cultivation==null or p.cultivation.injured or p.cultivation.breaking_through() or p.cultivation.qi<x.COST:
				continue
			if p.merits!=null and (p.merits.task>0 or not p.merits.band.is_empty()):
				continue
			var strength:int=p.cultivation.rank+int(p.cultivation.companion.species>=0)*6
			if strength>score:
				score=strength
				chosen=p
		if chosen==null or best/chosen.walking_speed()+20.0>(x.sites[goal].opened+x.WINDOW)*s.DAY-s.now:
			continue
		var old=chosen.task
		chosen.task=&"seek_vault"
		s.route_to(chosen,x.door(goal),-1)
		if chosen.path.is_empty() or chosen.path[-1]!=x.door(goal):
			chosen.task=old
			chosen.path.clear()
			chosen.path_index=0
			continue
		chosen.last_mountain_day=day
		chosen.mountain_id=x.RIDGES[goal]
		chosen.activity="За наследием для секты · "+x.TITLES[goal%3]
		orders[chosen.social_id]={"side":side,"site":goal,"cargo":{}}
		x.patrols.escort(s,chosen,goal,speaker)
		sent[side]=day
		event.emit("dispatch",chosen.social_id,goal,side,{})
		s.event_recorded.emit("%s · %s отправляет %s за наследием."%[head.faction,head.person_name,chosen.person_name])

func reward(s,id:int,i:int,goods:Dictionary,p,world) -> String:
	var order:Dictionary=orders.get(id,{})
	if order.is_empty():
		give(goods,world if id==-1 else p,id==-1)
	else:
		order.cargo=goods
		order.opened=s.expeditions.sites[i].opened
	event.emit("win",id,i,order.get("side",-1),goods)
	return label(goods)

func abandon(p) -> void:
	var o:Dictionary=orders.get(p.social_id,{})
	if o.is_empty():
		return
	if not o.cargo.is_empty():
		give(o.cargo,p,false,false)
	event.emit("lost" if not o.cargo.is_empty() else "failed",p.social_id,o.site,o.side,o.cargo)
	orders.erase(p.social_id)

func home(s,p) -> void:
	var id:int=p.social_id
	var o:Dictionary=orders[id]
	var side:int=o.side
	var target:=Roster.court(side)
	var bank:Dictionary=s.economy.books[side]
	if bank.closed or Roster.sect_id(p.faction)!=side:
		abandon(p)
	elif p.point.distance_to(target)>12:
		if p.task!=&"vault_home" or p.path.is_empty():
			p.task=&"vault_home"
			p.activity="Несёт наследие в секту" if not o.cargo.is_empty() else "Возвращается из экспедиции"
			s.route_to(p,target,-1)
		return
	elif o.cargo.is_empty():
		abandon(p)
	else:
		var g:Dictionary=o.cargo
		var recipient=s.Pharmacy.head(s,side)
		if recipient==null:
			recipient=p
		match g.kind:
			"silver": s.economy.earn(side,g.amount)
			"book":
				bank.manuals[g.id]+=1
				recipient.cultivation.learn_manual(g.id)
			"pill": bank.pills[g.id]+=g.amount
			"core":
				if s.smithies.materials[side][g.id]<s.smithies.MATERIAL_LIMIT:
					s.smithies.materials[side][g.id]+=1
				else:
					recipient.beast_materials[g.id]+=1
			"fang": recipient.receive_artifact(g.id)
		var merits:=20 if g.kind in ["book","fang"] else 8
		s.economy.award(p,merits)
		if not delivered.has(side):
			delivered[side]=[]
		delivered[side].append({"day":s.last_day,"name":p.person_name,"item":label(g)})
		event.emit("delivery",id,o.site,side,g)
		s.news_recorded.emit("%s · %s доставляет «%s» и получает %d заслуг."%[p.faction,p.person_name,label(g),merits],p,-1)
		orders.erase(id)
	p.path.clear()
	p.path_index=0
	p.mountain_id=-1
	p.task=&"crimson" if side==Roster.CRIMSON else &"sect"
	p.activity="Возвращается к занятиям"

func save_state() -> Dictionary:
	return {"orders":orders.duplicate(true),"sent":sent.duplicate(),"delivered":delivered.duplicate(true)}

func restore(data:Variant,s,x) -> bool:
	if not data is Dictionary or not data.get("orders") is Dictionary or not data.get("sent") is Dictionary or not data.get("delivered") is Dictionary:
		return false
	for id in data.orders:
		var o=data.orders[id]
		if not id is int or id<0 or id>=s.all_people.size() or not o is Dictionary or not Roster.sect(o.get("side")) or not o.get("site") is int or o.site<0 or o.site>=x.sites.size():
			return false
		var p=s.all_people[id]
		if not p.alive or p.task not in [&"seek_vault",&"vault_home"] or p.mountain_id!=x.RIDGES[o.site] or not o.get("cargo") is Dictionary:
			return false
		if not o.cargo.is_empty():
			var current:int=x.sites[o.site].opened
			var opened=o.get("opened",current)
			if not opened is int or opened<0 or opened>current or (current-opened)%12!=0:
				return false
			if o.cargo.get("kind") not in KINDS or o.cargo not in [treasure(o.site,opened,true),treasure(o.site,opened,false,s.rng.seed)]:
				return false
	for side in data.sent:
		if not Roster.sect(side) or not data.sent[side] is int:
			return false
	for side in data.delivered:
		if not Roster.sect(side) or not data.delivered[side] is Array:
			return false
		for rec in data.delivered[side]:
			if not rec is Dictionary or not rec.get("day") is int or not rec.get("name") is String or not rec.get("item") is String:
				return false
	orders=data.orders.duplicate(true)
	sent=data.sent.duplicate()
	delivered=data.delivered.duplicate(true)
	return true
