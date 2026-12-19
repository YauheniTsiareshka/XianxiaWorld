extends RefCounted
const Art=preload("res://yin_control.gd")
const C=Art.C

static func branch(s):
	for a in s.provinces.values():
		if a.yin!=null:return a
	return null

static func joined(s) -> bool:
	var a=branch(s)
	return a!=null and (not a.yin.hero.is_empty() or a.yin.council.hero!="")

static func allied(s) -> bool:
	var a=branch(s)
	return a!=null and a.yin.council.hero!=""

static func nearby(s) -> Dictionary:
	var region:int=s.context.region_at(s.hero_point)
	var area=s.provinces.get(region)
	var ledgers:=[s.migration.bodies,s.society.bodies]
	if area!=null:ledgers.append(area.bodies)
	var nearest:=5.0
	var result:={}
	for store in ledgers:
		for b in store.ground.values():
			if b.region!=region or b.until<=s.migration.day:continue
			var distance:float=s.hero_point.distance_to(b.point)
			if distance>nearest:continue
			var corpse:={}
			if store==s.society.bodies:
				for r in s.society.remains:
					if not r.bag and r.point==b.point and r.name==b.name:
						corpse=r
						break
				if corpse.is_empty():continue
				b.guarded=s.society.expeditions.lives.guarded(corpse)
			result={"body":b,"store":store,"corpse":corpse}
			nearest=distance
	return result

static func act(s,action:String,target:=Vector2.INF) -> bool:
	var a=branch(s)
	if a==null or s.hero.hp<=0 or s.hero.breaking_through():return false
	var y=a.yin
	var c=s.hero
	var m:Dictionary=y.hero
	var here:bool=s.hero_point.distance_to(y.point)<=22
	var d:int=a.day
	if action=="depart" and y.council.hero!="":
		y.council.hero=""
		return true
	if action in ["unbound","haven"]:
		if y.community.leader=="" or not m.is_empty() or s.hero_point.distance_to(y.community.camp)>15 or c.injured:return false
		if s.society.factions.rule.leader>=0 or not s.migration.realms.seat.is_empty() or s.society.hero_oath.serving() or s.merits.task>=0 or not s.merits.band.is_empty():return false
		var book:=C.UNBOUND if action=="unbound" else C.HAVEN
		var other:int=c.manual_levels[C.UNBOUND if book==C.HAVEN else C.HAVEN]
		if c.manual_levels[book]==0 and other>0 and other<10:return false
		if y.council.hero!="" and c.manual_levels[book]>0:return false
		for member in y.rogues:
			if y.community.members.has(member.body.key) and member.body.get("killer","")==s.society.families.hero_uid():return false
		s.stop_hero_meditation("")
		s.admission=s.Admission.new()
		s.society.families.politics.pledge.clear()
		s.society.factions.hero=s.Factions.NONE
		y.council.hero=s.society.families.hero_uid()
		c.learn_manual(book)
		c.select_manual(book)
		s.record_world_event("Братство свободных душ · получена техника «"+C.MANUALS[book].name+"»")
		return true
	if action=="oath":
		if y.council.hero!="":return false
		if not here or not m.is_empty() or not Art.candidate(c) or not y.teacher(a,"Хранитель табличек"):return false
		if s.society.factions.rule.leader>=0 or not s.migration.realms.seat.is_empty() or s.society.hero_oath.serving() or s.merits.task>=0 or not s.merits.band.is_empty():return false
		s.stop_hero_meditation("")
		s.admission=s.Admission.new()
		s.society.families.politics.pledge.clear()
		s.society.factions.hero=s.Factions.NONE
		y.serial+=1
		y.hero=Art.swear(c,d,y.serial)
		y.archive.issue(y.hero,s.society.families.hero_uid())
		y.hero.last=d
		y.hero.next=0.0
		s.record_world_event("Принята клятва секты Трупа Инь. Получены келья и гроб.")
		return true
	if m.is_empty():return false
	var p:Dictionary=m.puppet
	var roll:=posmod(hash([d,m.cell,m.skill,action,int(s.elapsed)]),100)
	if action=="redeem":
		return here and y.teacher(a,"Хранитель табличек") and y.archive.redeem(m,d)
	if action=="leave":
		if not here or not p.is_empty() or not m.cargo.is_empty():return false
		y.archive.retire(m)
		y.hero={}
		return true
	if action=="take" or action=="steal":
		if not m.cargo.is_empty() or not p.is_empty():return false
		var r:=nearby(s)
		if r.is_empty() or target!=r.body.point:return false
		var b:Dictionary=r.store.take(r.body.key,d,s.hero_point,action=="steal")
		if b.is_empty():return false
		if b.right=="кража":
			m.wanted=d+25
			for witness in s.residents:
				if witness.alive and witness.social_id>=0 and witness.point.distance_to(s.hero_point)<20:
					s.society.ties.attacked(s.society,-1,witness.social_id,true)
		if not r.corpse.is_empty():
			if s.society.has_loot(r.corpse):r.corpse.bag=true
			else:s.society.remains.erase(r.corpse)
		m.cargo=b
		m.notice="В гробу · "+b.name
		return true
	if action=="deposit" and here and not m.cargo.is_empty() and m.due<0 and y.vault.size()<6:
		return y.archive.deposit(y,m,d)
	if action=="claim" and here:return y.claim(m,c)
	if action=="bury" and m.due<0 and not m.cargo.is_empty():
		m.cargo={}
		m.notice="Останки преданы земле"
		return true
	if action=="prepare" and here and y.seals>0 and Art.prepare(m,c,d):
		y.seals-=1
		m.notice="Подготовка до дня "+str(m.due)
		return true
	if action=="finish" and here and m.due>=0 and d>=m.due:
		Art.seal(m,c,d,posmod(hash([m.due,m.cargo.key]),100))
		return true
	if p.is_empty():return false
	match action:
		"release":
			Art.bind(c,{})
			if p.will>=70:y.escape(m,s.hero_point,a.day)
			else:m.puppet={}
			m.notice="Нить разорвана"
			return true
		"rest":
			if p.danger!=0:return false
			Art.sleep_in_coffin(c,p)
			return true
		"bind","master":
			var help:=action=="master"
			if help and (not here or m.merit<5 or not y.teacher(a,"Мастер марионеток")):return false
			if not Art.restrain(m,c,roll,help):return false
			if help:m.merit-=5
			return true
		"guard":
			if not target.is_finite() or target.distance_to(s.hero_point)>12 or not s.is_regional_land(target):return false
			if not Art.command(m,c,0,target):return false
			p.guard=true
			return true
		"call":return Art.command(m,c,0,s.hero_point+Vector2.RIGHT)
		"shield":return Art.command(m,c,1,p.point)
		"reverse":return Art.command(m,c,3,p.point,roll)
		"step":
			var victim:Dictionary=s.region_target(s.hero_point,16.0)
			if victim.is_empty() or not Art.command(m,c,2,victim.point):return false
			p.guard=false
			s.record_combat_visual(s.hero_point,p.point,&"slash",0.0)
			s.region_damage(victim,Art.attack(p)+450+5*m.skill[2],true)
			m.next=s.elapsed+1.5
			return true
	return false

static func advance(s,delta:float) -> void:
	var a=branch(s)
	if a==null or s.hero.hp<=0:return
	var y=a.yin
	for v in y.rogues:
		if v.body.get("killer","")!=s.society.families.hero_uid() or v.memory.fragments<3 or y.freedom.lives[v.body.key].revenge>=0:continue
		if v.point.distance_to(s.hero_point)>8 or s.elapsed<v.get("strike_at",0) or s.duel_opponent!=null:continue
		v.point=v.point.move_toward(s.hero_point,3.0*delta)
		if v.point.distance_to(s.hero_point)<=2:
			v.strike_at=s.elapsed+2.5
			y.freedom.pursue(v,a.day)
			y.freedom.lives[v.body.key].fights+=1
			s.receive_region_hit(y.freedom.strength(v),v.point,false,false,"Вольная марионетка")
			if s.hero.hp<=0:
				y.freedom.verdict(v,s.society.families.hero_uid(),a.day)
				return
	if y.hero.is_empty():return
	var m:Dictionary=y.hero
	var p:Dictionary=m.puppet
	if a.day>m.last:y.archive.review(m,s.hero,a.day)
	if p.is_empty():
		m.last=a.day
		return
	m.cooldown=maxf(0,m.cooldown-delta)
	if a.day>m.last:
		m.last=a.day
		var warning:=Art.night(m,s.hero,posmod(hash([m.cell,a.day]),100),s.hero_meditating)
		if warning>0:s.hero_notice=m.notice
		if warning==4:
			Art.bind(s.hero,{})
			y.escape(m,s.hero_point,a.day)
			p.strike_at=s.elapsed+2.5
			s.receive_region_hit(Art.attack(p),p.point,false,false,"Восставшая марионетка")
			return
	if not p.awake:return
	if p.hp<=0 or p.point.distance_to(s.hero_point)>30:
		Art.sleep_in_coffin(s.hero,p)
		return
	if p.danger>=3:
		p.point=p.point.move_toward(s.hero_point+Vector2.from_angle(a.day)*6,delta*3.0)
		return
	if p.guard and p.point.distance_to(s.hero_point)>16:
		Art.sleep_in_coffin(s.hero,p)
		return
	if not p.guard:p.point=p.point.move_toward(s.hero_point+Vector2(1.3,0),delta*9)
	if s.elapsed<m.next or p.danger>=2 or p.hp<=0 or p.point.distance_to(s.hero_point)>16:return
	m.next=s.elapsed+(3 if p.danger==1 else 1.5)
	var enemy:Dictionary=s.region_target(p.point,4.0)
	if enemy.is_empty() or s.hero.qi<10:return
	s.hero.qi-=10
	s.record_combat_visual(p.point,enemy.point,&"slash",0.0)
	s.region_damage(enemy,Art.attack(p),true)
	Art.grow(s.hero,p,1)


static func targets(s,center:Vector2,radius:float) -> Array:
	var result:=[]
	var a=branch(s)
	if a==null or s.duel_opponent!=null:return result
	for v in a.yin.rogues:
		if allied(s) and a.yin.community.members.has(v.body.key):continue
		if v.get("human",false) and v.body.get("killer","")!=s.society.families.hero_uid():continue
		if v.point.distance_to(center)<=radius:
			result.append({"type":"rogue","id":v.body.key,"point":v.point,"vessel":v})
	return result

static func hurt(s,v:Dictionary,damage:float) -> String:
	var a=branch(s)
	if a==null or not a.yin.rogues.has(v):return ""
	var loss:=minf(v.hp+v.energy,maxf(1,damage-25*v.level))
	a.yin.freedom.absorb(v,loss)
	if v.hp<=0:
		a.yin.freedom.destroy(a.yin,v,a.day)
		return "Разрушена марионетка · "+v.body.name
	return "Вольная марионетка · −%d защиты"%int(loss)

static func owner_lost(s,permanent:bool) -> void:
	var a=branch(s)
	if a!=null and permanent:a.yin.council.hero=""
	if a==null or a.yin.hero.is_empty():return
	var m:Dictionary=a.yin.hero
	if not m.puppet.is_empty():
		Art.bind(s.hero,{})
		if m.puppet.will>=70 and m.puppet.hp>0:a.yin.escape(m,s.hero_point,a.day)
		elif permanent:m.puppet={}
		else:Art.sleep_in_coffin(s.hero,m.puppet)
	if permanent:
		a.yin.archive.retire(m)
		a.yin.hero={}
