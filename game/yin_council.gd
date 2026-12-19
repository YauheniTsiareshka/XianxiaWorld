extends RefCounted

const C=preload("res://cultivation_state.gd")
const Training=preload("res://npc_cultivation.gd")
const ROLE:="Соратник свободных душ"
const FIELDS:=["hero","residents","relations","events","grievance","war","truce","next_attack","sortie","last_hunt"]
var hero:=""
var residents:={}
var relations:={}
var events:=[]
var grievance:=0
var war:=false
var truce:=-1
var next_attack:=0
var sortie:={}
var last_hunt:=-1

func save_state() -> Dictionary:
	var out:={}
	for k in FIELDS:out[k]=get(k)
	return out.duplicate(true)

func restore(data:Dictionary,y,roster:Array) -> bool:
	for k in FIELDS:
		if typeof(data.get(k))!=typeof(get(k)):return false
	if data.hero!="" and not y.hero.is_empty():return false
	for id in data.residents:
		var b=data.residents[id]
		if not id is int or id<0 or id>=roster.size() or not b is Dictionary or b.get("uid")!=roster[id].uid:return false
		if roster[id].get("role")!=ROLE or roster[id].life.death_day!=-1 or not b.get("start") is int or not b.get("origin") is Vector2:return false
	if not data.sortie.is_empty():
		if not data.war or not data.sortie.get("party") is Array or not data.sortie.get("target") is int:return false
		for k in data.sortie.party:
			if not y.community.members.has(k):return false
	var copy:=data.duplicate(true)
	for k in FIELDS:set(k,copy[k])
	return true

func report() -> Dictionary:
	var r:={"war":war,"people":residents.size(),"wars":0,"raids":0,"freed":0,"reunions":0,"truces":0,"allies":0}
	for t in relations.values():
		if t.status=="союз":r.allies+=1
	for e in events:
		match e[1]:
			"война":r.wars+=1
			"поход":r.raids+=1
			"освобождение":r.freed+=1
			"встреча":r.reunions+=1
			"перемирие":r.truces+=1
	return r

func on_loss(y,key:String,day:int) -> void:
	if not sortie.is_empty():sortie.party.erase(key)
	if y.community.leader!="":return
	hero=""
	war=false
	sortie={}
	relations.clear()

func location(y,id:int,day:float) -> Vector2:
	var b:Dictionary=residents[id]
	var at:Vector2=y.community.camp+Vector2.from_angle(id*2.4)*6
	return b.origin.move_toward(at,maxf(0,day-b.start)*2100)

func enroll(a,y,p) -> bool:
	if y.community.leader=="" or p.role not in y.FREE or not y.idle(a,p) or p.has("plan") or y.applications.has(p.id):return false
	var from:Vector2=a.position(p,a.day)
	if not from.is_finite():return false
	var book:int=C.SOUL_BOOKS[p.id%2]
	residents[p.id]={"uid":p.uid,"start":a.day,"origin":from,"role":p.role,"book":book}
	p.role=ROLE
	events.append([a.day,"приём",p.uid,p.name])
	return true

func train(a,y,p) -> void:
	var b:Dictionary=residents[p.id]
	if y.community.leader=="":
		p.role=b.role
		residents.erase(p.id)
		return
	if location(y,p.id,a.day).distance_to(y.community.camp)>8:return
	var c=p.cultivation
	if c.learn_manual(b.book):c.select_manual(b.book)
	c.recover_qi(0.55,1.0)
	Training.practice(c,0.5,a.day)
	if c.ready_for_pill():a.resolve_training(p)

func meet(a,y,v,r,sim) -> bool:
	if not r.has("human") or r.has("visit") or not r.get("links",{}).has("род"):return false
	var kin:Dictionary=r.links["род"]
	var to:=Vector2.INF
	var found:=false
	for p in a.people:
		if p.get("soul_uid",p.uid)!=kin.uid or a.emigrants.has(p.id):continue
		found=true
		if p.life.death_day<0:to=a.position(p,a.day)
		break
	if not found and sim!=null:
		for p in sim.society.all_people:
			if p.uid!=kin.uid or p.away:continue
			found=true
			if p.alive:to=p.point
			break
	if not found or not to.is_finite():
		r.visit=-1
		events.append([a.day,"родные недоступны",v.body.key,kin.uid])
		return false
	v.intent="к родным"
	if not y.freedom.march(sim,v,to,a.day):return false
	if v.point.distance_to(to)<5:
		r.visit=a.day
		v.energy=y.freedom.capacity(v.level)
		events.append([a.day,"встреча",v.body.key,kin.uid,kin.name])
		for p in a.people:
			if p.uid==kin.uid and y.community.members.has(v.body.key):
				enroll(a,y,p)
				break
	return true

func diplomacy(a,y) -> void:
	var group=y.community
	for i in range(last_hunt+1,group.events.size()):
		var e=group.events[i]
		if e[0]<group.founded:continue
		if e[1]=="схватка":grievance+=1
		if e[1]=="уничтожение":grievance+=2
	last_hunt=group.events.size()-1
	# Local governments answer an embassy based on common enemies and ties.
	for home in a.land.sites.size():
		var site=a.land.sites[home]
		if site.kind not in ["город","секта"] or home==y.site:continue
		if not relations.has(home):
			relations[home]={"status":"нейтралитет","trust":0,"next":a.day+maxi(2,ceili(site.point.distance_to(group.camp)/2100.0))}
		var treaty:Dictionary=relations[home]
		if a.day<treaty.next:continue
		treaty.next=a.day+20
		var ties:=0
		var ruler:=false
		for p in a.people:
			if p.home!=home:continue
			if p.role in ["Глава","Лорд"] and p.life.death_day<0:ruler=true
			if residents.has(p.id):ties+=1
		var interest:=int(y.grudges.values().has(home))*2+mini(2,ties)+int(war)
		treaty.trust=clampi(treaty.trust+interest+posmod(hash([a.day,home,"совет"]),5)-2,-8,8)
		var status:="нейтралитет"
		if ruler:
			if treaty.trust>=5:status="союз"
			elif treaty.trust>=2:status="договор"
			elif treaty.trust<=-4:status="вражда"
		if status!=treaty.status:
			treaty.status=status
			events.append([a.day,"дипломатия",site.name,status])
		if status=="союз":
			for v in y.rogues:
				if group.members.has(v.body.key) and v.point.distance_to(group.camp)<15:
					v.energy=y.freedom.capacity(v.level)
	if a.day%10==0 and residents.size()<group.members.size():
		for p in a.people:
			if p.role not in y.FREE or p.cultivation.rank<5:continue
			var state:String=relations.get(p.home,{}).get("status","нейтралитет")
			if state=="вражда":continue
			var odds:=9 if state=="союз" else (18 if state=="договор" else 45)
			if posmod(hash([a.day,p.uid,"свобода"]),odds)==0 and enroll(a,y,p):break

func guard_power(y,a,at:Vector2) -> float:
	var power:=0.0
	for id in residents:
		if location(y,id,a.day).distance_to(at)<=30:power+=a.people[id].cultivation.attack()
	return power

func expedition(a,y) -> void:
	var group=y.community
	var available:=[]
	for v in y.rogues:
		if not group.members.has(v.body.key):continue
		if not v.has("book"):
			v.book=C.SOUL_BOOKS[posmod(hash(v.body.key),2)]
			v.mastery=1
		if v.intent=="культивация" and v.point.distance_to(group.camp)<=15:
			v.mastery=mini(v.level,v.mastery+1)
			if v.energy>=y.freedom.capacity(v.level)*0.7:available.append(v)
	if not sortie.is_empty():
		var on_site:=[]
		for v in y.rogues:
			if not sortie.party.has(v.body.key):continue
			v.point=v.point.move_toward(y.point,1800)
			if v.point.distance_to(y.point)<=10:on_site.append(v)
		if a.day<sortie.due:return
		var id:int=sortie.target
		sortie={}
		next_attack=a.day+18
		if on_site.size()<2 or not y.students.has(id) or y.location(id,a.day).distance_to(y.point)>22:return
		var m:Dictionary=y.students[id]
		if m.puppet.is_empty():return
		var enemy=a.people[id].cultivation
		var defence:float=enemy.attack()+enemy.absorption()+y.ThreadArt.attack(m.puppet)
		for p in a.people:
			if p.home!=y.site or p.id==id or not y.idle(a,p) or a.position(p,a.day).distance_to(y.point)>22:continue
			defence+=p.cultivation.attack()*(0.45 if p.role in ["Глава","Старейшина"] else 0.06)
		var force:=0.0
		for v in on_site:force+=y.freedom.strength(v)
		for v in on_site:
			y.freedom.absorb(v,defence*1.5/on_site.size())
			if v.hp<=0:
				force-=y.freedom.strength(v)
				y.freedom.destroy(y,v,a.day)
		if force>defence:
			var key:String=m.puppet.body.key
			y.escape(m,y.point,a.day)
			y.ThreadArt.bind(enemy,{})
			enemy.qi=0
			events.append([a.day,"освобождение",key,id])
		else:events.append([a.day,"отпор",id])
		return
	var targets:=[]
	for id in y.students:
		if not y.students[id].puppet.is_empty() and y.students[id].order.is_empty():targets.append(id)
	if not war and a.day>=truce and grievance>=3 and group.members.size()>=3 and not targets.is_empty():
		war=true
		events.append([a.day,"война",group.leader,grievance])
	if not war:return
	if group.members.size()<3 or (targets.is_empty() and a.day>=next_attack):
		war=false
		grievance=0
		truce=a.day+40
		events.append([a.day,"перемирие",truce])
		return
	if a.day<next_attack or targets.is_empty() or available.size()<2:return
	available.sort_custom(func(u,v):return u.level>v.level)
	var party:=[]
	for v in available.slice(0,mini(5,group.members.size()-1)):party.append(v.body.key)
	var id:int=targets[posmod(hash([a.day,"налёт"]),targets.size())]
	sortie={"party":party,"target":id,"due":a.day+maxi(1,ceili(group.camp.distance_to(y.point)/1800.0))}
	events.append([a.day,"поход",id,party.size()])

func tick(a,y) -> void:
	if y.community.leader=="":return
	diplomacy(a,y)
	expedition(a,y)