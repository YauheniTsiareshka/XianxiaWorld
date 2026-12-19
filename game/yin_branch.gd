extends RefCounted
const ThreadArt=preload("res://yin_control.gd")
const C=ThreadArt.C
const Bodies=preload("res://yin_bodies.gd")
const Training=preload("res://npc_cultivation.gd")
const SOURCE:="Источник Инь"
const ROLES:=["Глава","Старейшина","Старейшина","Хранитель табличек","Мастер марионеток","Алхимик"]
const FREE:=["Житель","Травник","Лесоруб","Рудокоп"]
const PUPIL:="Ученик Инь"
const FIELDS:=["students","hero","serial","stats","logbook","makers","hunters","rebels","rogues","seals","grudges","applications","vault"]
var archive:=preload("res://yin_archive.gd").new()
var freedom:=preload("res://yin_freedom.gd").new()
var transfers:=preload("res://yin_transfers.gd").new()
var council:=preload("res://yin_council.gd").new()
var community:=preload("res://yin_community.gd").new()
var students:={}
var hero:={}
var serial:=0
var stats:={"joined":0,"lost":0,"hunts":0,"strikes":0,"kills":0,"taken":0,"hunt_taken":0,"thefts":0,
	"warrants":0,"retaliations":0,"lawful":0,"agreements":0,"failed":0,"made":0,"hunted":0,"warnings":0,
	"refusals":0,"revolts":0,"prevented":0,"subdued":0,"escaped":0,"days":0,"slain":0,"rogue_kills":0,"orphan":0}
var logbook:=[]
var makers:={}
var hunters:={}
var rebels:={}
var rogues:=[]
var grudges:={}
var applications:={}
var seals:=12
var vault:=[]
var roads:Bodies
var site:int
var point:Vector2

func _init(home:int,at:Vector2):
	site=home
	point=at
	archive.renew(0)

func report() -> Dictionary:
	var r:=stats.duplicate()
	r.archive=archive.report()
	r.independent=freedom.report()
	r.community=community.report()
	r.council=council.report()
	r.transfers=transfers.report()
	r.living=students.size()
	r.makers=makers.size()
	r.hunters=hunters.size()
	r.rebel_bodies=rebels.size()
	r.free=rogues.size()
	r.active=0
	r.owned=0
	for m in students.values():
		if not m.puppet.is_empty():
			r.owned+=1
			if m.puppet.awake:r.active+=1
	r.latest=logbook.slice(maxi(0,logbook.size()-2))
	return r

func save_state() -> Dictionary:
	var data:={}
	for k in FIELDS:data[k]=get(k)
	data.archive=archive.save_state()
	data.transfers=transfers.save_state()
	data.community=community.save_state()
	data.council=council.save_state()
	data.freedom={"lives":freedom.lives,"events":freedom.events}
	if vault.is_empty():data.erase("vault")
	return data.duplicate(true)

func restore(data:Variant,a,roster:Array=[]) -> bool:
	if not data is Dictionary:return false
	if not data.has("vault"):
		data=data.duplicate()
		data.vault=[]
	for k in FIELDS:
		if typeof(data.get(k))!=typeof(get(k)):return false
	for k in stats:
		if not data.stats.get(k) is int or data.stats[k]<0:return false
	var seen:={}
	for id in data.students:
		if not id is int or id<0 or id>=a.founders+100000:return false
	if data.vault.size()>6 or data.seals<0 or data.seals>18 or data.serial<data.students.size():return false
	for b in data.vault:
		if not Bodies.valid(b) or seen.has(b.key) or a.bodies.ground.has(b.key):return false
		seen[b.key]=true
	var members:Array=data.students.values()
	if not data.hero.is_empty():members.append(data.hero)
	for m in members:
		if not m is Dictionary or not m.get("puppet") is Dictionary or not m.get("cargo") is Dictionary or not m.get("order") is Dictionary or not m.get("skill") is Array or m.skill.size()!=4:return false
		if not m.cargo.is_empty() and not m.puppet.is_empty():return false
		if not m.get("due") is int or (m.due!=-1 and (m.cargo.is_empty() or m.due<1)):return false
		if not m.get("cell") is int or m.cell<1 or m.cell>data.serial or not m.get("merit") is int or m.merit<0:return false
		if not m.order.is_empty():
			var t=m.order
			if not t.get("start") is int or not t.get("end") is int or t.end<=t.start or not t.get("origin") is Vector2 or not t.get("dest") is Vector2:return false
			if t.get("kind") not in ["поиск","домой","охота","беглец"] or not t.has("target"):return false
			if t.kind=="беглец" and not t.target is String:return false
			if t.kind=="охота" and (not t.target is int or t.target<0):return false
		if not m.puppet.is_empty() and not valid_puppet(m.puppet):return false
		var b:Dictionary=m.puppet.get("body",m.cargo)
		if b.is_empty():continue
		if not Bodies.valid(b) or seen.has(b.key) or a.bodies.ground.has(b.key):return false
		seen[b.key]=true
	for p in data.rogues:
		if not valid_puppet(p) or seen.has(p.body.key) or a.bodies.ground.has(p.body.key):return false
		seen[p.body.key]=true
	if data.has("archive"):
		if not archive.restore(data.archive,members,a.day) or not freedom.restore(data.get("freedom"),data.rogues,a.day):return false
	else:
		archive.tablets.clear()
		archive.renew(a.day)
		for id in data.students:
			if id>=roster.size():return false
			archive.issue(data.students[id],roster[id].uid)
		if not data.hero.is_empty():archive.issue(data.hero,"hero")
		for v in data.rogues:freedom.release(v,a.day)
	if not community.restore(data.get("community",community.save_state()),freedom.lives,a.day):return false
	if not council.restore(data.get("council",council.save_state()),self,roster):return false
	if not transfers.restore(data.get("transfers",transfers.save_state()),roster,a.day,self):return false
	var copy:Dictionary=data.duplicate(true)
	for k in FIELDS:set(k,copy[k])
	return true

static func valid_puppet(p:Variant) -> bool:
	return p is Dictionary and Bodies.valid(p.get("body")) and p.get("level") is int and p.level in range(1,51) and p.get("awake") is bool and p.get("danger") in [0,1,2,3,4] and p.get("hp") is float and p.hp>=0 and p.get("point") is Vector2

func admit(id:int,c,day:int,uid:String) -> void:
	serial+=1
	students[id]=ThreadArt.swear(c,day,serial)
	archive.issue(students[id],uid)

func transfer(a,p) -> void:
	a.accounts[p.home].living-=1
	p.former=p.home
	p.role=PUPIL
	p.home=site
	a.accounts[site].living+=1
	p.erase("plan")

func is_wanted(id:int) -> bool:
	return students.has(id) and students[id].wanted>0

func location(id:int,at:float) -> Vector2:
	var m:Dictionary=students[id]
	var t:Dictionary=m.order
	if t.is_empty():return point+Vector2.from_angle(2.4*m.cell)*(4+m.cell%4)
	return t.origin.lerp(t.dest,clampf((at-t.start)/(t.end-t.start),0,1))

func lost(p,here:Vector2,day:int) -> void:
	if not students.has(p.id):return
	var m:Dictionary=students[p.id]
	if not m.puppet.is_empty() and m.puppet.will>=70 and m.puppet.hp>0:
		escape(m,here,day)
		stats.orphan+=1
	ThreadArt.bind(p.cultivation,{})
	archive.retire(m)
	students.erase(p.id)
	grudges.erase(p.id)
	stats.lost+=1

func escape(m:Dictionary,here:Vector2,day:int) -> void:
	var v:Dictionary=m.puppet
	v.point=here
	v.guard=false
	v.awake=true
	v.shield=false
	v.danger=4
	freedom.release(v,day)
	rogues.append(v)
	m.puppet={}

func idle(a,p) -> bool:
	if p.life.death_day>=0 or a.emigrants.has(p.id) or p.has("journey") or p.start>=0 or p.cultivation.breaking_through():return false
	if a.watch.escorts.has(p.id) or a.watch.tracks.has(p.id):return false
	if a.crossing!=null:
		for busy in [a.crossing.south_ready,a.crossing.explorers,a.crossing.campaign.jobs,a.crossing.campaign.recruits,a.ecology.trips]:
			if busy.has(p.id):return false
	return not a.lake or not a.legends.trips.has(p.id)

func teacher(a,role:String) -> bool:
	for p in a.people:
		if p.home==site and p.role==role and idle(a,p):return true
	return false

func dawn(a) -> void:
	archive.renew(a.day)
	if a.day%4==0 and teacher(a,"Мастер марионеток"):
		seals=mini(18,seals+1)
	if applications.is_empty() and students.size()<24 and a.day%8==0 and teacher(a,"Хранитель табличек"):
		for p in a.people:
			if p.role not in FREE or not idle(a,p) or p.has("plan") or not ThreadArt.candidate(p.cultivation):continue
			if posmod(hash([p.uid,a.day,"клятва"]),23)!=0:continue
			applications[p.id]=a.day+maxi(1,ceili(point.distance_to(a.position(p,a.day))/2700.0))
			break
	for id in applications.keys():
		if applications[id]>a.day:continue
		applications.erase(id)
		var p=a.people[id]
		if students.size()>=24 or not idle(a,p) or p.role not in FREE or not ThreadArt.candidate(p.cultivation):continue
		transfer(a,p)
		admit(id,p.cultivation,a.day,p.uid)
		stats.joined+=1
		logbook.append([a.day,"клятва",p.name])
	if not hero.is_empty() and hero.due>=0 and hero.due<=a.day:hero.notice="Вернитесь в келью для завершения печати"

func depart(m:Dictionary,day:int,kind:String,origin:Vector2,dest:Vector2,target:Variant) -> void:
	m.order={"start":day,"end":day+maxi(1,ceili(origin.distance_to(dest)/2700.0)),"origin":origin,"dest":dest,"kind":kind,"target":target}

func claim(m:Dictionary,c) -> bool:
	if not m.cargo.is_empty() or not m.puppet.is_empty() or m.due>=0:return false
	for b in vault:
		if c.consciousness()-c.gear.used<ThreadArt.cost(b):continue
		m.cargo=b
		vault.erase(b)
		m.notice="Мастер выдал тело со склада · "+b.name
		return true
	return false

func seek(a,p,m:Dictionary) -> void:
	var c=p.cultivation
	if not vault.is_empty() and claim(m,c):return
	var ruthless:=posmod(hash(p.uid),3)!=0
	var best:=-INF
	var found:={}
	for ledger in [a.bodies,roads]:
		if ledger==null:continue
		for b in ledger.ground.values():
			if b.region!=a.land.ID or b.guarded or (b.right=="кража" and not ruthless) or ThreadArt.cost(b)>c.consciousness()-c.gear.used:continue
			var distance:=point.distance_to(b.point)
			if a.day+ceili(distance/2700.0)>=b.until:continue
			var value:float=archive.bonus(b.rank,a.day)+b.rank-distance/1400.0+(5 if b.right!="кража" else 0)
			if value>best:
				best=value
				found=b
	if not found.is_empty():
		depart(m,a.day,"поиск",point,found.point,found.key)
		return
	if not ruthless or a.day-m.day<3 or m.wanted>0 or posmod(hash([p.uid,a.day,"охота"]),9)!=0:return
	var target:={}
	for v in a.people:
		if v.role not in FREE or not idle(a,v) or v.home==site or v.cultivation.companion.species>=0:continue
		if posmod(hash([v.uid,p.id,a.day]),6)!=0:continue
		var rank:int=v.cultivation.rank
		if rank<3 or rank>c.rank+2 or ThreadArt.cost({"rank":rank})>c.consciousness()-c.gear.used:continue
		var score:float=archive.bonus(rank,a.day)+rank-point.distance_to(a.position(v,a.day))/3000.0
		if score>best:
			best=score
			target=v
	if target.is_empty():return
	depart(m,a.day,"охота",point,a.position(target,a.day),target.id)
	stats.hunts+=1
	hunters[p.uid]=true
	logbook.append([a.day,"охота",p.name,target.name,target.cultivation.rank])

func crime(a,p,m,home:int) -> void:
	m.wanted=a.day+25
	grudges[p.id]=home
	stats.warrants+=1

func arrive(a,p,m) -> void:
	var t:Dictionary=m.order
	if a.day<t.end:return
	m.order={}
	if t.kind=="беглец":
		community.intercept(a,self,p,m,t)
		return
	if t.kind=="домой":
		if archive.quote(m.cargo,a.day)>0 and archive.deposit(self,m,a.day):
			p.merits=m.merit
		return
	var b:={}
	if t.kind=="охота":
		var v=a.people[t.target]
		if v.role in FREE and idle(a,v) and a.position(v,a.day).distance_to(t.dest)<24:
			stats.strikes+=1
			var enemy=v.cultivation
			var c=p.cultivation
			var guards:=0
			for g in a.people:
				if g.home==v.home and g.role in ["Дозорный","Стражник"] and idle(a,g):guards+=1
			var power:float=(c.attack()+c.qi/50.0)*(0.65+posmod(hash([a.day,p.id,v.id]),70)/100.0)
			crime(a,p,m,v.home)
			if power>enemy.attack()+enemy.qi/50.0+guards*320:
				a.kill(v,"охота",t.dest,p.get("soul_uid",p.uid),p.name)
				stats.kills+=1
				b=a.bodies.take("%s@%d"%[v.uid,a.day],a.day,t.dest,true)
				if not b.is_empty():
					b.source="охота"
					stats.hunt_taken+=1
				logbook.append([a.day,"убийство",p.name,v.name])
			else:
				c.injured=true
				c.qi=0
	else:
		for ledger in [a.bodies,roads]:
			if ledger==null:continue
			b=ledger.take(t.target,a.day,t.dest,true)
			if not b.is_empty():break
		if not b.is_empty():
			if b.right=="кража":
				stats.thefts+=1
				if posmod(hash([p.id,a.day]),2)==0:crime(a,p,m,a.land.nearest_city(t.dest))
			elif b.right=="договор":stats.agreements+=1
			else:stats.lawful+=1
	if not b.is_empty():
		m.cargo=b
		stats.taken+=1
	depart(m,a.day,"домой",t.dest,point,-1)

func study(a,p) -> void:
	var m:Dictionary=students[p.id]
	var c=p.cultivation
	var d:int=a.day
	archive.review(m,c,d)
	if m.order.is_empty() and m.merit>=archive.PRICE and archive.tablets[m.cell].held and teacher(a,"Хранитель табличек"):
		archive.redeem(m,d)
	p.merits=m.merit
	if m.wanted>0 and d>=m.wanted:
		m.wanted=0
		grudges.erase(p.id)
	if not m.order.is_empty():
		arrive(a,p,m)
		return
	c.recover_qi(0.55,1.0)
	Training.practice(c,0.45,d)
	if transfers.reserved(p.id):return
	if c.ready_for_pill() and a.resolve_training(p):return
	if c.injured:return
	if not m.puppet.is_empty():
		var v:Dictionary=m.puppet
		if not v.awake and v.danger==0:ThreadArt.command(m,c,0,location(p.id,d))
		elif v.awake and v.danger==0 and not v.shield:ThreadArt.command(m,c,1,v.point)
		return
	if m.due>=0:
		if d<m.due:return
		var b:Dictionary=m.cargo
		if ThreadArt.seal(m,c,d,posmod(hash([p.uid,d,"seal"]),100)):
			makers[p.uid]=true
			stats.made+=1
			if b.source=="охота":stats.hunted+=1
			p.merits+=10
			logbook.append([d,"печать",p.name,b.name,b.source])
		else:stats.failed+=1
	elif not m.cargo.is_empty():
		if seals>0 and ThreadArt.prepare(m,c,d):seals-=1
	elif d%2==p.id%2:seek(a,p,m)

func dusk(a,sim=null) -> void:
	for id in students.keys():
		var m:Dictionary=students[id]
		var p=a.people[id]
		var c=p.cultivation
		var v:Dictionary=m.puppet
		var at:=location(id,a.day)
		if grudges.has(id) and a.day%7==id%7:
			for g in a.people:
				if g.home!=grudges[id] or g.role not in ["Дозорный","Стражник"] or not idle(a,g):continue
				stats.retaliations+=1
				var damage:float=maxf(50,g.cultivation.attack()-c.absorption())
				if not v.is_empty() and v.awake and v.danger==0:
					ThreadArt.grow(c,v,2)
					if ThreadArt.command(m,c,2,at):damage=maxf(0,damage-ThreadArt.attack(v))
				c.take_qi_damage(damage)
				if c.hp<=0:a.kill(p,"месть",at,g.uid,g.name)
				break
		if not students.has(id) or v.is_empty():continue
		if v.awake:stats.days+=1
		v.point=at
		var warning:=ThreadArt.night(m,c,posmod(hash([id,a.day,"воля"]),100),true)
		if warning==0:continue
		var roll:=posmod(hash([a.day,id,"reply"]),100)
		if warning==1:stats.warnings+=1
		if warning==2:stats.refusals+=1
		if warning<4:
			if roll<25 or (warning>=2 and roll<55):
				var help:bool=roll<12 and m.merit>=5 and teacher(a,"Мастер марионеток")
				if ThreadArt.restrain(m,c,posmod(hash([id,a.day,"bind"]),100),help):
					if help:
						m.merit-=5
						p.merits=m.merit
					stats.prevented+=1
			continue
		stats.revolts+=1
		rebels[v.body.key]=true
		logbook.append([a.day,"бунт",p.name,v.body.name])
		c.take_qi_damage(maxf(25,ThreadArt.attack(v)-c.absorption()))
		if c.hp>0 and (ThreadArt.command(m,c,3,at,roll) or ThreadArt.restrain(m,c,roll)):
			stats.subdued+=1
		else:
			escape(m,at,a.day)
			ThreadArt.bind(c,{})
			stats.escaped+=1
			if c.hp<=0:
				stats.slain+=1
				a.kill(p,"бунт",at)
	transfers.tick(a,self)
	freedom.tick(a,self,sim)
	community.gather(a,self)
	council.tick(a,self)
	if a.day>=council.truce:community.hunt(a,self)
