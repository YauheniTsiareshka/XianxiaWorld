extends RefCounted

# A physical roster slot is never copied. The client survives only in this slot.
const C=preload("res://cultivation_state.gd")
const CLIENTS:=[
	{"uid":"soul/ink","name":"Хэ Мо","rank":32,"manual":C.CRIMSON,"age":96,"opens":12},
	{"uid":"soul/frost","name":"Бай Шуан","rank":35,"manual":C.STAR,"age":117,"opens":52},
	{"uid":"soul/ash","name":"Цин Лу","rank":33,"manual":C.SOUL_ALCHEMY,"age":103,"opens":92}]
var clients:=CLIENTS.duplicate(true)
var attempts:={}
var pending:={}
var outcomes:={}
var events:=[]

func rescue(b:Dictionary,c,born:int,roll:=-1) -> bool:
	if c.rank<31 or b.uid=="" or b.uid.begins_with("hero") or attempts.has(b.uid):return false
	if b.cause in ["старость","разрушение души","рассеяние"]:return false
	for client in clients:
		if b.uid==client.uid:return false
	var chance:=clampi(35+2*(c.rank-31)+int(35*c.qi/maxf(c.max_qi(),1))-(18 if c.injured else 0),5,95)
	var saved:bool=(posmod(hash([b.key,"искра"]),100) if roll<0 else roll)<chance
	attempts[b.uid]={"day":b.day,"name":b.name,"region":b.region,"rank":b.rank,"saved":saved,"chance":chance}
	if not saved:return false
	var book:int=c.active_manual
	for k in c.manual_levels.size():
		if c.manual_levels[k]>0 and (book<0 or c.manual_levels[k]>c.manual_levels[book]):book=k
	if book<0:book=C.YIN
	clients.append({"uid":b.uid,"name":b.name,"rank":c.rank,"manual":book,"mastery":maxi(1,c.manual_levels[book]),
		"born":born,"age":0,"opens":b.day+(2 if b.region==1 else 8)})
	return true

func available(a,y,id:int,client:Dictionary) -> bool:
	if not y.students.has(id):return false
	var m:Dictionary=y.students[id]
	var p:Dictionary=a.people[id]
	var c=p.cultivation
	var t:Dictionary=y.archive.tablets[m.cell]
	return t.held and not t.closed and not p.has("soul_uid") and m.due<0 and m.order.is_empty() \
		and y.idle(a,p) and a.day>=m.day+7 and c.rank in range(21,31) and c.manual_levels[C.YIN]>=11 \
		and abs(c.rank-client.rank)<=maxi(12,client.rank-30) and c.companion.species<0 and c.second_companion.species<0

func ritual(a,y,i:int,roll:int) -> void:
	if not pending.has(i) or outcomes.has(i):return
	var ticket:Dictionary=pending[i]
	if a.day<ticket.due and available(a,y,ticket.id,clients[i]):return
	var client:Dictionary=clients[i]
	var id:int=ticket.id
	var p:Dictionary=a.people[id]
	pending.erase(i)
	var result:="сорвано"
	if available(a,y,id,client) and y.teacher(a,"Хранитель табличек") and y.teacher(a,"Глава"):
		var m:Dictionary=y.students[id]
		var c=p.cultivation
		var defence:=clampi(12+int(c.manual_levels[C.YIN])+int(25*c.qi/c.max_qi())+mini(15,m.merit)-2*(client.rank-c.rank),5,90)
		if roll<defence:
			result="сопротивление"
			c.qi=0
			m.notice="Чужая душа изгнана"
		else:
			result="переселение"
			# The master's bond dies with the old identity. No second corpse, loot or wages.
			if not m.puppet.is_empty():y.escape(m,y.point,a.day)
			y.ThreadArt.bind(c,{})
			p.soul_uid=client.uid
			p.name=client.name
			p.life.birth_day=mini(p.life.birth_day,int(client.get("born",-client.age*y.archive.YEAR)))
			c.learn_manual(client.manual)
			c.manual_levels[client.manual]=maxi(c.manual_levels[client.manual],mini(c.rank,mini(C.MANUALS[client.manual].ceiling,client.get("mastery",c.rank))))
			c.select_manual(client.manual)
			c.qi=0
			c.hp=minf(c.hp,c.max_hp())
			m.merit=0
			m.skill.fill(0)
			p.merits=0
			m.notice="В келье пробудился заказчик · "+client.name
		var t:Dictionary=y.archive.tablets[m.cell]
		t.held=false
		t.secret=2
		t.debt=0
	outcomes[i]=ticket.merged({"result":result,"day":a.day})
	events.append([a.day,result,client.name,ticket.name,ticket.uid,ticket.cell])

func tick(a,y) -> void:
	for i in pending.keys():
		var t:Dictionary=pending[i]
		if a.day>=t.due or not available(a,y,t.id,clients[i]):
			ritual(a,y,i,posmod(hash([i,t.uid,t.due,"переселение"]),100))
	if not pending.is_empty() or not y.teacher(a,"Хранитель табличек") or not y.teacher(a,"Глава"):return
	for i in clients.size():
		var client:Dictionary=clients[i]
		if a.day<client.opens or outcomes.has(i):continue
		var pick:=-1
		for id in y.students:
			if not available(a,y,id,client):continue
			if pick<0 or a.people[id].cultivation.rank>a.people[pick].cultivation.rank:pick=id
		if pick<0:continue
		var m:Dictionary=y.students[pick]
		var p:Dictionary=a.people[pick]
		pending[i]={"id":pick,"uid":p.uid,"name":p.name,"cell":m.cell,"due":a.day+3}
		m.notice="Чужие воспоминания · до ритуала 3 дня"
		events.append([a.day,"заказ",client.name,p.name,p.uid,m.cell])
		break

func reserved(id:int) -> bool:
	for t in pending.values():
		if t.id==id:return true
	return false

func report() -> Dictionary:
	var out:={"attempts":attempts.size(),"saved":clients.size()-CLIENTS.size(),"reborn":0,"orders":pending.size()+outcomes.size(),"victims":0,"resisted":0,"cancelled":0}
	for i in outcomes:
		var t:Dictionary=outcomes[i]
		if i>=CLIENTS.size() and t.result=="переселение":out.reborn+=1
		match t.result:
			"переселение":out.victims+=1
			"сопротивление":out.resisted+=1
			"сорвано":out.cancelled+=1
	return out

func save_state() -> Dictionary:
	return {"clients":clients,"attempts":attempts,"pending":pending,"outcomes":outcomes,"events":events}.duplicate(true)

func restore(data:Dictionary,roster:Array,day:int,y) -> bool:
	if not data.get("pending") is Dictionary or not data.get("outcomes") is Dictionary or not data.get("events") is Array:return false
	if data.pending.size()>1:return false
	var pool=data.get("clients",CLIENTS)
	if not pool is Array or pool.size()<CLIENTS.size() or not data.get("attempts",{}) is Dictionary:return false
	var seen:={}
	for i in pool.size():
		var c=pool[i]
		if i<CLIENTS.size() and c!=CLIENTS[i]:return false
		if not c is Dictionary or not c.get("uid") is String or seen.has(c.uid) or not c.get("name") is String:return false
		if not c.get("rank") is int or c.rank<31 or c.rank>50 or not c.get("manual") is int or c.manual<0 or c.manual>=C.MANUALS.size():return false
		if i>=CLIENTS.size() and (not data.attempts.get(c.uid,{}).get("saved",false) or not c.get("born") is int or not c.get("opens") is int):return false
		seen[c.uid]=true
	clients=pool.duplicate(true)
	attempts=data.get("attempts",{}).duplicate(true)
	var hosts:={}
	for i in data.pending.keys()+data.outcomes.keys():
		if not i is int or i<0 or i>=clients.size():return false
		var t=data.pending.get(i,data.outcomes.get(i))
		if not t is Dictionary or not t.get("id") is int or t.id<0 or t.id>=roster.size() or not t.get("due") is int:return false
		if t.get("uid")!=roster[t.id].get("uid") or y.archive.tablets.get(t.get("cell"),{}).get("uid")!=t.uid:return false
		if data.pending.has(i):
			if data.outcomes.has(i) or t.due<=day or t.due>day+3:return false
		else:
			if not t.get("day") is int or t.day>day or t.get("result") not in ["переселение","сопротивление","сорвано"]:return false
			if t.result=="переселение":
				if hosts.has(t.id):return false
				hosts[t.id]=clients[i]
	for rec in roster:
		if rec.get("soul_uid","")!=hosts.get(rec.id,{}).get("uid",""):return false
	pending=data.pending.duplicate(true)
	outcomes=data.outcomes.duplicate(true)
	events=data.events.duplicate(true)
	return true