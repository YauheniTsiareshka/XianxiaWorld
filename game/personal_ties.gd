extends RefCounted

# Directed, sparse relationships. The southern and northern rosters are
# append-only. A change of profession or faction does not change identity.
const R = preload("res://town_resident.gd")
const F = preload("res://regional_factions.gd")
const Sense = preload("res://spirit_sense.gd")
const HERO := -1
const FRIEND := 40
const ENEMY := -40
const LOAN := 50
const TERM := 7
const HISTORY := 6
const WITNESS := 14.0
const NATURES := ["Общительный","Осторожный","Верный","Злопамятный","Расчётливый","Отзывчивый"]
enum Nature { SOCIAL, CAREFUL, LOYAL, BITTER, FRUGAL, KIND }
var goals := preload("res://ambitions.gd").new()
var bonds := {}
var loans := {} # debtor -> one creditor
var foes := {} # derived index, only hostile pairs
var threats := {} # victim -> recent aggressor and time

static func north(id: int) -> int:
	return -2-id

static func temperament(p: R) -> int:
	var text := p.personality.to_lower()
	if "осторожн" in text: return Nature.CAREFUL
	if "общительн" in text or "разговорчив" in text: return Nature.SOCIAL
	if "расчётлив" in text or "жадн" in text: return Nature.FRUGAL
	if "упорн" in text or "злопамятн" in text: return Nature.BITTER
	if "отзывчив" in text: return Nature.KIND
	if "верный" in text or "терпелив" in text: return Nature.LOYAL
	return posmod(p.person_name.hash(),NATURES.size())

func nature(s,id: int) -> int:
	if id==HERO: return Nature.SOCIAL
	if id<HERO: return posmod(-2-id,NATURES.size())
	return temperament(s.all_people[id])

func who(s,id: int) -> String:
	if id==HERO: return s.families.hero_name
	if id<HERO: return "Северянин №%d"%(-1-id)
	return s.all_people[id].person_name

func get_bond(a: int,b: int) -> Dictionary:
	return bonds[a].get(b,{}) if bonds.has(a) else {}

func score(a: int,b: int) -> int:
	return get_bond(a,b).get("score",0)

func hostile(a: int,b: int) -> bool:
	return foes.has(a) and foes[a].has(b)

func update_hostility(a: int,b: int,r: Dictionary) -> void:
	if r.score<=ENEMY or not r.vow.is_empty():
		if not foes.has(a):
			foes[a]={}
		foes[a][b]=true
	elif foes.has(a):
		foes[a].erase(b)
		if foes[a].is_empty():
			foes.erase(a)

func remember(a: int,b: int,day: int,change: int,reason: String) -> Dictionary:
	if not bonds.has(a):
		bonds[a]={}
	if not bonds[a].has(b):
		bonds[a][b]={"score":0,"log":[],"vow":"","favor":false,"talk":-1,"gift":-1,"hit":-1,"rescue":-1,"loan":-1}
	var r: Dictionary=bonds[a][b]
	r.score=clampi(r.score+change,-100,100)
	r.log.append([day,reason])
	if r.log.size()>HISTORY:
		r.log.pop_front()
	update_hostility(a,b,r)
	return r

func close(s,a: int,b: int) -> bool:
	if a==b or hostile(a,b) or hostile(b,a): return false
	if score(a,b)>=FRIEND: return true
	if a<HERO or b<HERO: return false
	if s.abodes.pupils.get(a)==b or s.abodes.pupils.get(b)==a:
		return true
	var x := who(s,a)
	var y := who(s,b)
	if not s.families.kin(x,y):
		return false
	var side_a: int=s.factions.hero if a==HERO else F.of(s.all_people[a])
	var side_b: int=s.factions.hero if b==HERO else F.of(s.all_people[b])
	return not s.factions.enemies(side_a,side_b)

func talk(s,a: int,b: int,day: int) -> void:
	if a==b or hostile(a,b) or hostile(b,a):
		return
	for x in [a,b]:
		var y: int=b if x==a else a
		var r := get_bond(x,y)
		if r.get("talk",-1)>=day or r.get("score",0)>=60:
			continue
		var gain := 6
		match nature(s,x):
			Nature.SOCIAL: gain=10
			Nature.CAREFUL,Nature.FRUGAL: gain=4
		var first := r.is_empty()
		var old := score(x,y)
		r=remember(x,y,day,gain,"Знакомство" if first else "Беседа")
		r.talk=day
		if old<FRIEND and r.score>=FRIEND:
			r.log.back()[1]="Начало дружбы"

func help(s,a: int,b: int,reason: String) -> void:
	# a was saved by b. A reciprocal rescue pays back the original favour.
	if a==b or get_bond(a,b).get("rescue",-1)==s.last_day:
		return
	if b==HERO and a>=0:
		s.all_people[a].memory.meet(s.last_day+1)
	elif a==HERO and b>=0:
		s.all_people[b].memory.meet(s.last_day+1)
	var reverse := get_bond(b,a)
	var repaid: bool=reverse.get("favor",false)
	var r := remember(a,b,s.last_day,55 if nature(s,a)==Nature.LOYAL else 45,reason)
	r.rescue=s.last_day
	r.favor=not repaid
	var thanks := remember(b,a,s.last_day,15,"Возвращён долг спасения" if repaid else "Пришёл на помощь")
	thanks.favor=false
	if a>=HERO and b>=HERO:
		s.families.politics.incident(s,who(s,a),who(s,b),15,"спасение близкого")
	s.event_recorded.emit("%s спасает %s. %s"%[who(s,b),who(s,a),"Долг чести возвращён." if repaid else "Долг чести."])

func clan_ally(s,p: R,id: int) -> bool:
	var f=s.families
	if id<HERO or f.clans.size()<2 or hostile(id,p.social_id):
		return false
	var a: String=f.clan_of(p.person_name)
	var b: String=f.clan_of(who(s,id))
	if a.is_empty() or b.is_empty() or a==b or f.politics.score(a,b)<f.politics.ALLY:
		return false
	var side: int=s.factions.hero if id==HERO else F.of(s.all_people[id])
	return not s.factions.enemies(F.of(p),side)

func protect(s,id: int,point: Vector2) -> R:
	for p: R in s.nearby_bodies(point,Vector2.ONE*WITNESS):
		var ally := p.social_id
		if ally==id or p.room>=0 or p.role=="Бандит" or p.task==&"winter_visit" or s.now-p.strike_at<s.GUARD_STRIKE_PERIOD: continue
		if hostile(ally,id) or not (close(s,ally,id) or get_bond(ally,id).get("favor",false) or clan_ally(s,p,id)): continue
		if p.cultivation!=null and p.cultivation.breaking_through(): continue
		if nature(s,ally)==Nature.CAREFUL and p.injury().severity>0: continue
		if p.point.distance_to(point)<=s.npc_attack_reach(p,s.BANDIT_REACH) and F.clear_path(s,p.point,point):
			return p
	return null

func beast_rescue(s,target: Variant,attacker: Variant,at: Vector2) -> void:
	if target is StringName and target==&"hero" and attacker is R and attacker.alive and s.hero_body.distance_to(at)<=WITNESS:
		help(s,HERO,attacker.social_id,"Спасение от зверя")
		return
	if not target is R or not target.alive or target.point.distance_to(at)>WITNESS:
		return
	if attacker is R and attacker.alive and attacker!=target:
		help(s,target.social_id,attacker.social_id,"Спасение от зверя")
	elif attacker is StringName and attacker==&"hero":
		help(s,target.social_id,HERO,"Спасение от зверя")

func attacked(s,victim: int,attacker: int,survived:=true) -> void:
	if victim==attacker: return
	if attacker==HERO and victim>=0:
		s.all_people[victim].memory.meet(s.last_day+1)
	elif victim==HERO and attacker>=0:
		s.all_people[attacker].memory.meet(s.last_day+1)
	threats[victim]=[attacker,s.now]
	if get_bond(victim,attacker).get("hit",-1)==s.last_day:
		return
	var loss := 60 if nature(s,victim)==Nature.BITTER else 45
	var r := remember(victim,attacker,s.last_day,-loss,"Нападение")
	r.hit=s.last_day
	r.favor=false
	if not survived or victim<HERO or attacker<HERO: return
	var at: Vector2=s.hero_body if victim==HERO else s.all_people[victim].point
	var source: Vector2=s.hero_status.call().point if attacker==HERO else s.all_people[attacker].point
	if not at.is_finite(): return
	for ally: R in s.nearby_bodies(at,Vector2.ONE*WITNESS):
		var id := ally.social_id
		if id in [attacker,victim] or ally.room>=0 or at.distance_to(ally.point)>WITNESS or ally.point.distance_to(source)>WITNESS: continue
		if not (close(s,id,victim) or get_bond(id,victim).get("favor",false)): continue
		if close(s,id,attacker) or hostile(id,attacker) or not F.clear_path(s,ally.point,source) or not F.clear_path(s,ally.point,at): continue
		if attacker==HERO and not s.sees_hero(ally,s.hero_status.call()): continue
		if attacker>=0 and not Sense.spots(ally,s.all_people[attacker]): continue
		remember(id,attacker,s.last_day,-50,"Нападение на близкого · "+who(s,victim))

func avenge(s,witness: int,attacker: int,name: String,observer:="",culprit:="") -> void:
	if witness==attacker or witness==HERO:
		return
	var r := remember(witness,attacker,s.last_day,-200,"Убийство близкого · "+name)
	r.vow=name
	r.favor=false
	s.event_recorded.emit("%s клянётся отомстить за гибель %s. Цель · %s."%[who(s,witness) if observer.is_empty() else observer,name,who(s,attacker) if culprit.is_empty() else culprit])

func death(s,victim: R,killer: R,by_hero: bool) -> void:
	var dead := victim.social_id
	if dead<0: return
	goals.profiles.erase(dead)
	if killer!=null or by_hero:
		var attacker: int=HERO if by_hero else killer.social_id
		var source: Vector2=s.hero_status.call().point if by_hero else killer.point
		var witnessed:=false
		if source.is_finite():
			for p: R in s.nearby_bodies(victim.point,Vector2.ONE*WITNESS,victim):
				var id := p.social_id
				if id==attacker or p.room!=victim.room or p.point.distance_to(victim.point)>WITNESS or p.point.distance_to(source)>WITNESS:
					continue
				if not F.clear_path(s,p.point,source) or not F.clear_path(s,p.point,victim.point):
					continue
				if (by_hero and not s.sees_hero(p,s.hero_status.call())) or (not by_hero and not Sense.spots(p,killer)):
					continue
				if close(s,id,dead):
					if s.families.clan_of(p.person_name)==s.families.clan_of(victim.person_name):
						witnessed=true
					avenge(s,id,attacker,victim.person_name)
				elif threats.has(id) and threats[id][0]==dead and s.now-threats[id][1]<=12:
					help(s,id,attacker,"Спасение от нападавшего")
		if witnessed:
			s.families.politics.incident(s,victim.person_name,who(s,attacker),-100,"убийство члена клана")
		if not by_hero and threats.has(HERO) and threats[HERO][0]==dead and s.now-threats[HERO][1]<=12 and s.hero_body.distance_to(victim.point)<=WITNESS:
			help(s,HERO,attacker,"Спасение от нападавшего")
		if not get_bond(attacker,dead).get("vow","").is_empty():
			s.event_recorded.emit("%s отомстил за гибель %s."%[who(s,attacker),get_bond(attacker,dead).vow])
	retire(s,dead,false)

func retire(s,id: int,successor: bool) -> void:
	loans.erase(id)
	threats.erase(id)
	for debtor in loans.keys():
		if loans[debtor].creditor==id:
			loans.erase(debtor)
	for person in threats.keys():
		if threats[person][0]==id: threats.erase(person)
	for a in bonds.keys():
		if not bonds[a].has(id): continue
		if successor:
			bonds[a].erase(id)
		else:
			var r: Dictionary=bonds[a][id]
			r.favor=false
			if not r.vow.is_empty():
				r.vow=""
				remember(a,id,s.last_day,0,"Смерть противника")
		if foes.has(a):
			foes[a].erase(id)
			if foes[a].is_empty(): foes.erase(a)
		if bonds[a].is_empty():
			bonds.erase(a)
	foes.erase(id)
	if successor or id<HERO:
		bonds.erase(id)
	elif bonds.has(id):
		var last: Dictionary=get_bond(id,HERO)
		bonds.erase(id)
		if not last.is_empty():
			bonds[id]={HERO:last}

func loan(s,debtor: int,creditor: int,sim=null) -> bool:
	if debtor==creditor or loans.has(debtor) or loans.has(creditor) or debtor<HERO or creditor<HERO:
		return false
	var previous: int=get_bond(creditor,debtor).get("loan",-1)
	if hostile(debtor,creditor) or hostile(creditor,debtor) or (previous>=0 and s.last_day-previous<TERM):
		return false
	var lender=sim if creditor==HERO else s.all_people[creditor]
	var borrower=sim if debtor==HERO else s.all_people[debtor]
	if lender==null or borrower==null or lender.silver<LOAN:
		return false
	if creditor!=HERO:
		var kind := nature(s,creditor)
		var reserve := 200 if kind in [Nature.FRUGAL,Nature.CAREFUL] else 50
		if not close(s,creditor,debtor) or lender.silver<LOAN+reserve:
			return false
	lender.silver-=LOAN
	borrower.silver+=LOAN
	loans[debtor]={"creditor":creditor,"due":s.last_day+TERM,"late":false}
	remember(debtor,creditor,s.last_day,12,"Получено в долг 50 серебра")
	remember(creditor,debtor,s.last_day,0,"Одолжено 50 серебра").loan=s.last_day
	return true

func pay(s,debtor: int,sim=null,forgive:=false) -> bool:
	if not loans.has(debtor): return false
	var note: Dictionary=loans[debtor]
	var creditor: int=note.creditor
	var lender=sim if creditor==HERO else s.all_people[creditor]
	var borrower=sim if debtor==HERO else s.all_people[debtor]
	if lender==null or borrower==null: return false
	if not forgive:
		if borrower.silver<LOAN: return false
		borrower.silver-=LOAN
		lender.silver+=LOAN
	loans.erase(debtor)
	remember(creditor,debtor,s.last_day,0 if forgive else 15,"Долг прощён" if forgive else "Возврат займа")
	remember(debtor,creditor,s.last_day,30 if forgive else 3,"Мне простили долг" if forgive else "Долг выплачен")
	s.event_recorded.emit("%s и %s · %s."%[who(s,debtor),who(s,creditor),"Долг прощён" if forgive else "Возвращено 50 серебра"])
	return true

func daily(s,day: int,sim=null) -> void:
	goals.daily(s,day)
	var repaid := {}
	for id in threats.keys():
		if s.now-threats[id][1]>12:
			threats.erase(id)
	for debtor in loans.keys():
		var note: Dictionary=loans[debtor]
		var creditor: int=note.creditor
		if day>=note.due and debtor!=HERO and (creditor!=HERO or (sim!=null and sim.hero.hp>0)):
			var p: R=s.all_people[debtor]
			var point: Vector2=sim.hero_point if creditor==HERO else s.all_people[creditor].point
			if point.distance_to(p.point)<=6 and F.clear_path(s,p.point,point) and pay(s,debtor,sim):
				repaid[debtor]=true
				continue
		if day>note.due and not note.late:
			note.late=true
			var penalty := 55 if nature(s,creditor)==Nature.FRUGAL else 30
			remember(creditor,debtor,day,-penalty,"Просрочен заём")
			remember(debtor,creditor,day,0,"Срок возврата прошёл")
	# Only consider people in the same spatial bucket once per day.
	# Each person has time for one conversation, including in crowded towns.
	var busy := {}
	for p: R in s.living:
		var id := p.social_id
		if busy.has(id) or p.on_trip or p.mountain_id>=0 or p.task==&"winter_visit" or p.role=="Бандит" or p.rival!=null:
			continue
		var other: R
		var best := INF
		for q: R in s.nearby_bodies(p.point,Vector2.ONE*5,p):
			var other_id := q.social_id
			if busy.has(other_id) or p.room!=q.room or q.on_trip or q.mountain_id>=0 or q.task==&"winter_visit" or q.role=="Бандит" or q.rival!=null:
				continue
			var distance := p.point.distance_squared_to(q.point)
			if distance>25 or distance>=best or hostile(id,other_id) or hostile(other_id,id) or s.factions.enemies(F.of(p),F.of(q)):
				continue
			if not Sense.spots(p,q) or not Sense.spots(q,p) or (p.room<0 and not F.clear_path(s,p.point,q.point)):
				continue
			best=distance
			other=q
		if other==null: continue
		var b := other.social_id
		busy[id]=true
		busy[b]=true
		talk(s,id,b,day)
		if goals.compare(s,p,other,day) or goals.compare(s,other,p,day):
			continue
		for pair in [[p,other],[other,p]]:
			var lender: R=pair[0]
			var friend: R=pair[1]
			if lender.medicines[0]>0 and friend.medicines[0]==0 and friend.injury().severity>0 and lender.task in [&"idle",&"sect",&"crimson",&""] and friend.task!=&"merchant":
				if temperament(lender)==Nature.KIND or close(s,lender.social_id,friend.social_id):
					lender.medicines[0]-=1
					friend.medicines[0]+=1
					s.use_remedy(friend)
					remember(friend.social_id,lender.social_id,day,20,"Помог вылечить травму")
					if get_bond(lender.social_id,friend.social_id).get("favor",false):
						remember(lender.social_id,friend.social_id,day,5,"Долг чести возвращён пилюлей").favor=false
			if not repaid.has(friend.social_id) and friend.silver<25 and lender.silver>=100 and friend.task in [&"idle",&"sect",&"crimson",&"settlement_wait",&""] and lender.task in [&"idle",&"sect",&"crimson",&""]:
				if loan(s,friend.social_id,lender.social_id):
					s.event_recorded.emit("%s одалживает %s 50 серебра на неделю."%[lender.person_name,friend.person_name])
	for a in foes.keys():
		for b in foes[a].keys():
			var r := get_bond(a,b)
			if r.vow.is_empty() and day-r.log.back()[0]>=15 and nature(s,a)!=Nature.BITTER:
				remember(a,b,day,10,"Обида понемногу утихает")
	if sim!=null and sim.crossing!=null:
		northern_day(s,sim.provinces[sim.Terrain.Winter.ID],day)

func northern_day(s,province,day: int) -> void:
	var present := {}
	for p in province.people:
		if province.emigrants.has(p.id): continue
		if p.life.death_day>=0:
			if bonds.has(north(p.id)): retire(s,north(p.id),false)
			continue
		if p.start>=0 or province.crossing.explorers.has(p.id) or province.crossing.campaign.jobs.has(p.id) or province.ecology.trips.has(p.id):
			continue
		if not present.has(p.home):
			present[p.home]=p
			continue
		var q: Dictionary=present[p.home]
		present.erase(p.home)
		if province.position(p,day).distance_to(province.position(q,day))>14: continue
		talk(s,north(p.id),north(q.id),day)
		for pair in [[p,q],[q,p]]:
			var a: Dictionary=pair[0]
			var b: Dictionary=pair[1]
			if a.merits>=30 and b.merits<15 and b.cultivation.qi<b.cultivation.max_qi()*0.8 and score(north(a.id),north(b.id))>=FRIEND:
				a.merits-=15
				b.merits+=15
				remember(north(b.id),north(a.id),day,12,"Помощь на восстановление · 15 заслуг")

func engage(s,p: R) -> bool:
	var a := p.social_id
	if not foes.has(a) or p.room>=0 or p.role=="Бандит" or p.guard_defending or p.on_trip or p.task not in [&"idle",&"sect",&"crimson",&"camp",&"settlement_wait",&""]:
		return false
	for b in foes[a]:
		if b<HERO: continue
		var opponent: R=null if b==HERO else s.all_people[b]
		var aim: Vector2=s.hero_body if b==HERO else opponent.point
		if aim.distance_squared_to(p.point)>WITNESS*WITNESS: continue
		if opponent!=null and (not opponent.alive or opponent.room>=0 or not Sense.spots(p,opponent)): continue
		if b==HERO and not s.sees_hero(p,s.hero_status.call()): continue
		if not F.clear_path(s,p.point,aim): continue
		var r := get_bond(a,b)
		var strength: float=s.combat_strength(p.strength(),p.cultivation,p.health())
		var enemy: float=s.hero_status.call().combat_strength if b==HERO else s.combat_strength(opponent.strength(),opponent.cultivation,opponent.health())
		var kind := nature(s,a)
		var risk := 1.25 if kind in [Nature.CAREFUL,Nature.FRUGAL] else (0.65 if kind==Nature.BITTER else 0.9)
		if strength<risk*enemy: continue
		var reach: float=s.npc_attack_reach(p,s.BANDIT_REACH)
		if aim.distance_to(p.point)>reach:
			if p.managed and not r.vow.is_empty() and p.path.is_empty():
				s.pursue(p,aim)
			else:
				continue
		elif s.now-p.strike_at>=s.GUARD_STRIKE_PERIOD:
			if opponent==null:
				s.hero_hit.call(p,p.strength()*0.30,s.BANDIT_REACH)
			else:
				s.attack_target(p,opponent,p.strength()*0.30,s.BANDIT_REACH,
					func(hit: float,source: Vector2):
						if p.alive and opponent.alive and hostile(a,b):
							s.damage_person(opponent,hit,false,false,"личная вражда · "+p.person_name,source,null,p))
		p.meditating=false
		p.activity="Мстит за гибель "+r.vow if not r.vow.is_empty() else "Личная вражда · "+who(s,b)
		return true
	return false

func title(p: R) -> String:
	var r := get_bond(p.social_id,HERO)
	if not r.get("vow","").is_empty(): return "Месть за "+r.vow
	if r.get("score",0)<=ENEMY: return "Вражда"
	if r.get("score",0)<0: return "Обида"
	if r.get("favor",false): return "Благодарность"
	if r.get("score",0)>=FRIEND: return "Дружба"
	return p.memory.attitude()

func description(s,p: R,limit:=HISTORY) -> String:
	var id := p.social_id
	var r := get_bond(id,HERO)
	var lines := PackedStringArray(["%s · отношение %+d"%[NATURES[temperament(p)],score(id,HERO)]])
	var aim:=goals.describe(s,p)
	if aim!="": lines.append(aim)
	if r.get("favor",false): lines.append("Помнит спасение и должен тебе услугу.")
	if get_bond(HERO,id).get("favor",false): lines.append("Ты в долгу за спасение.")
	if not r.get("vow","").is_empty(): lines.append("Клянётся отомстить за гибель "+r.vow+".")
	for debtor in [HERO,id]:
		if loans.has(debtor) and loans[debtor].creditor in [HERO,id]:
			var note: Dictionary=loans[debtor]
			lines.append("%s · %d серебра · до дня %d%s"%["Ты должен" if debtor==HERO else "Тебе должны",LOAN,note.due+1," · просрочено" if note.late else ""])
	var log: Array=r.get("log",[])
	for i in range(log.size()-1,maxi(-1,log.size()-1-limit),-1):
		lines.append("День %d · %s"%[log[i][0]+1,log[i][1]])
	return "\n".join(lines)

func connections(s,p: R) -> String:
	var lines := PackedStringArray()
	var id := p.social_id
	for b in bonds.get(id,{}):
		if b<0: continue
		var r := get_bond(id,b)
		var status := ""
		if not r.vow.is_empty(): status="Месть за "+r.vow
		elif r.score<=ENEMY: status="Вражда"
		elif r.favor: status="Долг чести"
		elif r.score>=FRIEND: status="Дружба"
		if loans.has(id) and loans[id].creditor==b: status="Долг 50 серебра"
		if not status.is_empty():
			lines.append("%s · %s · %s"%[who(s,b),status,r.log.back()[1]])
			if lines.size()==5: break
	return "\n".join(lines) if not lines.is_empty() else "Пока нет близких связей."

func act(sim,p: R,action: String) -> String:
	var s=sim.society
	var id := p.social_id
	if not p.alive or id<0 or sim.hero.hp<=0 or sim.hero_point.distance_to(p.point)>sim.TALK_RANGE or sim.hostile_to_hero(p):
		return "Сейчас это невозможно."
	if action=="give":
		if sim.silver<LOAN or get_bond(id,HERO).get("gift",-1)>=s.last_day:
			return "Для подарка нужно 50 серебра. Можно дарить раз в день."
		sim.silver-=LOAN
		p.silver+=LOAN
		remember(id,HERO,s.last_day,20 if temperament(p)==Nature.FRUGAL else 15,"Подарок · 50 серебра").gift=s.last_day
		return "Спасибо. Я запомню твою помощь."
	if action=="borrow":
		return "Верни мне 50 серебра через неделю." if loan(s,HERO,id,sim) else "Я пока не могу дать тебе в долг."
	if action=="lend":
		return "Верну при встрече через неделю." if loan(s,id,HERO,sim) else "Сейчас заём невозможен."
	if action=="repay" and loans.has(HERO) and loans[HERO].creditor==id:
		return "Мы в расчёте." if pay(s,HERO,sim) else "Нужно 50 серебра."
	if action in ["collect","forgive"] and loans.has(id) and loans[id].creditor==HERO:
		if not pay(s,id,sim,action=="forgive"): return "Мне пока нечем платить."
		return "Спасибо за щедрость." if action=="forgive" else "Мы в расчёте."
	if action=="thank" and get_bond(HERO,id).get("favor",false):
		if sim.silver<LOAN: return "Нужно 50 серебра."
		sim.silver-=LOAN
		p.silver+=LOAN
		remember(HERO,id,s.last_day,0,"Долг чести возвращён").favor=false
		remember(id,HERO,s.last_day,25,"Получена благодарность за спасение")
		return "Спасибо. Мы в расчёте."
	if action=="favor" and get_bond(id,HERO).get("favor",false):
		if p.silver<LOAN: return "Сейчас у меня нет 50 серебра."
		p.silver-=LOAN
		sim.silver+=LOAN
		remember(id,HERO,s.last_day,5,"Отплатил за спасение серебром").favor=false
		return "Возьми 50 серебра за моё спасение."
	return "Это решение уже недоступно."

func save_state() -> Dictionary:
	return {"goals":goals.save_state(),"bonds":bonds.duplicate(true),"loans":loans.duplicate(true),"threats":threats.duplicate(true)}

func restore(data: Variant,s) -> bool:
	if not data is Dictionary: return false
	for key in ["bonds","loans","threats"]:
		if not data.get(key) is Dictionary: return false
	for a in data.bonds:
		if not a is int or a>=s.all_people.size() or not data.bonds[a] is Dictionary: return false
		for b in data.bonds[a]:
			var r: Variant=data.bonds[a][b]
			if not b is int or b==a or b>=s.all_people.size() or not r is Dictionary: return false
			if not r.get("score") is int or r.score< -100 or r.score>100 or not r.get("favor") is bool or not r.get("vow") is String: return false
			if not r.get("log") is Array or r.log.is_empty() or r.log.size()>HISTORY: return false
			for item in r.log:
				if not item is Array or item.size()!=2 or not item[0] is int or item[0]<0 or item[0]>s.last_day or not item[1] is String: return false
			for k in ["talk","gift","hit","loan","rescue"]:
				if not r.get(k) is int or r[k]<-1 or r[k]>s.last_day: return false
	for a in data.loans:
		var note: Variant=data.loans[a]
		if not a is int or a<HERO or not note is Dictionary or not note.get("creditor") is int or note.creditor<HERO: return false
		if not data.bonds.get(a,{}).has(note.creditor) or not data.bonds.get(note.creditor,{}).has(a): return false
		if (a>=0 and not s.all_people[a].alive) or (note.creditor>=0 and not s.all_people[note.creditor].alive): return false
		if not note.get("late") is bool or not note.get("due") is int or note.due!=data.bonds[note.creditor][a].loan+TERM: return false
	for a in data.threats:
		var threat: Variant=data.threats[a]
		if not threat is Array or threat.size()!=2 or not threat[1] is float or not is_finite(threat[1]) or threat[1]<0 or threat[1]>s.now: return false
		if not data.bonds.get(a,{}).has(threat[0]): return false
	if data.has("goals") and not goals.restore(data.goals,s): return false
	bonds=data.bonds.duplicate(true)
	loans=data.loans.duplicate(true)
	threats=data.threats.duplicate(true)
	foes.clear()
	for a in bonds:
		for b in bonds[a]:
			if (a<0 or s.all_people[a].alive) and (b<0 or s.all_people[b].alive):
				update_hostility(a,b,bonds[a][b])
	return true

func valid_north(count: int) -> bool:
	for a in bonds:
		if a< -1-count: return false
		for b in bonds[a]:
			if b< -1-count: return false
	return true
