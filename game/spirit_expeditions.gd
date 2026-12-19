extends "res://spirit_nursery.gd"

const M = preload("res://mountain_sites.gd")
const C = preload("res://cultivation_state.gd")
const Town = preload("res://region17_town.gd")
const Sense = preload("res://spirit_sense.gd")
const Gear = C.Equipment
const HERO := -1
const TOUCH := 1.9
const PERIOD := 12
const WINDOW := 3
const COST := 80
const TITLES := ["Гробница лунного стража","Подземный дворец эха","Затопленная усыпальница"]
const RUNES := ["Волк","Медведь","Лисица"]
const CLUES := ["На камне проступает след стаи. Вдали слышен вой.","На камне пять глубоких борозд. В воздухе пахнет мёдом.","На камне рыжая шерсть. Девять теней сходятся в одну."]
# Ridge zero is close to the starting town. Every other settlement has a
# nearby ridge and can send its own party without crossing the whole region.
const RIDGES := [0,2,3,4,5,6,7,8,9]
const OPENS := [1,3,5,7,9,11,2,6,10]
const Missions = preload("res://vault_missions.gd")
const Lives = preload("res://spirit_lives.gd")
const CHALLENGES := ["Зал печатей","Ловушки","Каменный страж","Зеркало сознания"]
var missions := Missions.new()
var lives := Lives.new()
var patrols := preload("res://spirit_patrols.gd").new()
signal trial(event:String,id:int,site:int,kind:int)

func challenge(i:int) -> int:
	return (i+floori(maxi(0,sites[i].opened)/12.0))%4

func on_death(s,p) -> void:
	trials.erase(p.social_id)
	patrols.died(p)
	missions.abandon(p)
	lives.release(s,p.cultivation,p.social_id,p.person_name,p.point)

var trials := {}
var next_scan := 0.0
var lost_to := ""

func _init() -> void:
	for i in RIDGES.size():
		sites.append({"cub_day":0,"litter":0,"opened":-1,"winner":"","legacy":false,"known":false,"origin":-1})

	lives.ranges.setup(self)
	for i in sites.size():
		birth(i,0)

func born(i:int,b:Companion) -> void:
	lives.register(b)
	lives.ranges.record("birth",i,b)

func roam(i:int,b:Companion,today:int) -> void:
	lives.free[b.uid]={"beast":b,"point":cub(i),"name":"","former":-2,"guard":false,"since":today}
	lives.ranges.record("roam",i,b)

func tame(c,i:int,day:int) -> bool:
	if not super.tame(c,i,day):return false
	lives.ranges.record("tame",i,c.latest_beast())
	return true

func grow_litters(today:int) -> void:
	advance_litters(today,lives.day)

static func door(i:int) -> Vector2:
	return M.DOORS[RIDGES[i]] + Vector2(5,5)

static func cub(i:int) -> Vector2:
	return M.SPOTS[RIDGES[i]] + Vector2(0,6)

static func seal(i:int,choice:int) -> Vector2:
	return door(i) + Vector2(4.5*(choice-1),5)

static func tomb(i:int) -> Vector2:
	return door(i) + Vector2(0,10)

static func standing_on(i:int,point:Vector2) -> int:
	for n in RUNES.size():
		if point.distance_to(seal(i,n)) <= TOUCH:
			return n
	return -1

func rune(i:int) -> int:
	return posmod(hash(Vector2i(i,sites[i].opened)),3)

func open(i:int,day:int) -> bool:
	var a := sites[i]
	return a.opened >= 0 and day >= a.opened and day < a.opened + WINDOW and a.winner.is_empty()

func nearby(point:Vector2,day:int,animal:bool) -> int:
	for i in sites.size():
		if animal:
			if nursery.has(i) and point.distance_squared_to(cub(i)) <= REACH*REACH:
				return i
		elif open(i,day) and point.distance_squared_to(door(i)) <= REACH*REACH:
			return i
	return -1

func tick(s,day:int,speaker) -> void:
	if s.now < next_scan and floori((next_scan-s.DAY/24.0)/s.DAY) == day:
		return
	next_scan = s.now + s.DAY/24.0
	grow_litters(day)
	lives.tick(s,day,speaker)
	for key in trials.keys():
		var t:Dictionary = trials[key]
		if not open(t.site,day) or (key != HERO and not s.all_people[key].alive):
			trials.erase(key)
	for i in sites.size():
		var a := sites[i]
		var start:int = day - posmod(day-OPENS[i],PERIOD)
		if start >= 0 and start > a.opened:
			a.opened = start
			a.winner = ""
			a.known = false
			a.origin = -1
			for city in s.town.portals.size():
				if door(i).distance_to(s.town.portals[city]) < 520:
					a.origin = city
					s.news.report("На склоне «%s» открывается %s. Вход исчезнет через три дня." % [Town.RIDGE_NAMES[RIDGES[i]],TITLES[i%3]],s.now,city,-1)
					break
		if open(i,day) and heard(s,i,s.town.city_at(s.hero_body)):
			a.known = true
	patrols.plan(s,day,speaker)
	missions.dispatch(s,self,day,speaker)
	recruit(s,day,speaker)

func heard(s,i:int,city:int) -> bool:
	var a := sites[i]
	if city < 0 or a.origin < 0:
		return false
	if city == a.origin:
		return true
	# Only travellers who actually left after the opening can carry the news.
	var packet:Dictionary = s.news.received.get(Vector2i(city,a.origin),{})
	return not packet.is_empty() and packet.at >= a.opened*s.DAY

func recruit(s,day:int,speaker) -> void:
	var counts := {}
	for p in s.living:
		if p.task in [&"seek_cub",&"seek_vault"]:
			var key := Vector2i(p.mountain_id,int(p.task == &"seek_cub"))
			counts[key] = counts.get(key,0) + 1
	for p in s.living:
		var c = p.cultivation
		if p == speaker or c == null or c.active_manual < 0 or c.injured or c.breaking_through() or p.mountain_id >= 0 or p.last_mountain_day == day or patrols.group_of.has(p.social_id):
			continue
		if p.rival != null or p.on_trip or p.admission.pending() or p.pause > 0 or p.contract_city >= 0 or p.den_order >= 0 or p.room >= 0 or p.pending_fruit():
			continue
		if p.task in [&"sect",&"crimson"]:
			if p.office not in [&"disciple",&"crimson_pupil"] or not p.path.is_empty() or s.campaigns.duty.has(p):
				continue
			if p.merits != null and (p.merits.task >= 0 or not p.merits.band.is_empty()):
				continue
		elif p.home_city < 0 or not s.free_for_trade(p,p.home_city):
			continue
		# Eligibility rolls once per day, independently of frame rate.
		var draw := posmod(hash(Vector2i(p.social_id,day)),100)
		if c.manual_levels[C.LESHY]>=30 and c.can_bond():draw/=4
		if draw >= 35:
			continue
		var goal := -1
		var animal := false
		var best := INF
		for i in sites.size():
			var ridge:int = RIDGES[i]
			var risk:=patrols.known(patrols.side_of(p),i,day)
			var distance:float = p.point.distance_to(door(i))
			if risk<=patrols.strength(c) and distance < (1500.0 if c.manual_levels[C.LESHY]>0 else SEARCH_RADIUS) and nursery.has(i) and seeks_cub(c,draw) and distance < best and not counts.has(Vector2i(ridge,1)):
				goal = i
				animal = true
				best = distance
			if risk>patrols.strength(c)*3 or not open(i,day) or c.qi < COST or counts.get(Vector2i(ridge,0),0) >= 3:
				continue
			if distance > 650 and (not heard(s,i,p.home_city) or distance > (sites[i].opened+WINDOW-s.now/s.DAY)*s.DAY*p.walking_speed()*0.8):
				continue
			if distance*0.65 < best:
				best = distance*0.65
				goal = i
				animal = false
		if goal < 0:
			continue
		var old = p.task
		p.task = &"seek_cub" if animal else &"seek_vault"
		var target := cub(goal) if animal else door(goal)
		s.route_to(p,target,-1)
		if p.path.is_empty() or p.path[-1] != target:
			p.task = old
			p.path.clear()
			p.path_index = 0
			continue
		p.last_mountain_day = day
		p.mountain_id = RIDGES[goal]
		if not animal and not counts.has(Vector2i(p.mountain_id,0)):
			patrols.escort(s,p,goal,speaker)
		if not animal and patrols.known(patrols.side_of(p),goal,day)>patrols.combined(s,p,false):
			p.path.clear()
			p.task=old
			p.mountain_id=-1
			continue
		p.activity = ("Ищет детёныша · " + Town.RIDGE_NAMES[p.mountain_id]) if animal else "Ищет сокровища · " + TITLES[goal%3]
		var key := Vector2i(p.mountain_id,int(animal))
		counts[key] = counts.get(key,0) + 1

func walk(s,p,day:int) -> void:
	var i := RIDGES.find(p.mountain_id)
	var c = p.cultivation
	var id:int = p.social_id
	if p.task==&"vault_home":
		if missions.orders.has(id):
			missions.home(s,p)
		else:
			s.return_from_mountain(p)
		return
	var animal:bool = p.task == &"seek_cub"
	var over:bool = i < 0 or c.injured or day > p.last_mountain_day+3
	if not over:
		over = not nursery.has(i) if animal else not open(i,day)
	var t:Dictionary = trials.get(id,{})
	var goal := Vector2.INF
	if not over:
		goal = cub(i) if animal else door(i)
		if not t.is_empty():
			goal = seal(i,t.choice) if t.room == 1 else tomb(i)
	if not over and p.point.distance_to(goal) <= (REACH if t.is_empty() else TOUCH):
		p.path.clear()
		p.path_index = 0
		p.moving = false
		if animal:
			if tame(c,i,day):
				c.gear.auto_equip(c)
				s.news_recorded.emit("%s заключает духовный контракт · %s." % [p.person_name,c.latest_beast().title(c.rank)],p,-1)
		elif not trials.has(id):
			if enter(s,i,id,c,day):
				var correct:bool = c.companion.species >= 0 or posmod(hash(Vector3i(id,i,sites[i].opened)),100) < mini(95,55+c.rank*2)
				var choice := rune(i) if correct else (rune(i)+1)%3
				if challenge(i)==2:
					choice=1
				elif challenge(i)==3:
					choice=rune(i) if Sense.power(c)>=8 or c.qi>=160 else choice
				trials[id].choice = choice
				s.set_route(p,PackedVector2Array([seal(i,choice)]))
				p.activity = "Изучает защитную формацию · " + TITLES[i%3]
				return
		else:
			if s.now < t.ready:
				return
			if t.room == 1:
				if solve(s,id,c,t.choice,day,p.point,c.qi>200 or challenge(i)==3):
					if t.room==1:
						p.activity="Сражается с каменным стражем"
						return
					s.set_route(p,PackedVector2Array([tomb(i)]))
					p.activity = "Открывает саркофаг · " + TITLES[i%3]
					return
			elif t.room == 2:
				claim(s,id,c,day,p)
	elif not over and not p.path.is_empty():
		return
	trials.erase(id)
	if missions.orders.has(id):
		missions.home(s,p)
		return
	var side:int = s.Roster.sect_id(p.faction)
	if side >= 0 and not s.Sect.belongs(p):
		p.mountain_id = -1
		p.task = &"crimson" if side == s.Roster.CRIMSON else &"sect"
		p.activity = "Возвращается с поисков"
		s.set_route(p,PackedVector2Array([s.Roster.court(side)]))
	else:
		s.return_from_mountain(p)

func enter(s,i:int,id:int,c,day:int) -> bool:
	if not open(i,day) or trials.has(id) or c.active_manual < 0 or c.qi < COST or c.breaking_through() or c.hp <= 0:
		return false
	c.qi -= COST
	trials[id] = {"site":i,"room":1,"choice":-1,"ready":s.now+6.0,"guard":600+120*i}
	trial.emit("enter",id,i,challenge(i))
	return true

func solve(s,id:int,c,choice:int,day:int,point:Vector2,focus:=false) -> bool:
	var t:Dictionary = trials.get(id,{})
	if t.is_empty() or t.room != 1 or s.now < t.ready or not open(t.site,day):
		return false
	if choice < 0 or standing_on(t.site,point) != choice:
		return false
	var kind:=challenge(t.site)
	if kind==2:
		if choice!=1:
			return false
		var damage:float=c.attack()+c.beast_assist(s.now,Vector2.UP)
		if focus and c.qi>=80:
			c.qi-=80
			damage+=350
		t.guard=maxi(0,t.guard-roundi(damage))
		if t.guard>0:
			var cost:=maxi(20,120+10*t.site-int(c.absorption()))
			var defeated:bool=c.qi<cost
			c.qi=maxf(0,c.qi-cost)
			if defeated:
				trials.erase(id)
				trial.emit("repelled",id,t.site,kind)
				return false
			t.ready=s.now+3.0
			return true
	elif kind==3:
		if Sense.power(c)<8:
			if not focus or c.qi<160:
				if id!=HERO:
					trials.erase(id)
				return false
			c.qi-=160
		if choice!=rune(t.site):
			trials.erase(id)
			return false
	elif choice!=rune(t.site):
		if kind==1:
			c.qi=maxf(0,c.qi-160.0)
		trials.erase(id)
		trial.emit("repelled",id,t.site,kind)
		return false
	trial.emit("solved",id,t.site,kind)
	t.room = 2
	t.ready = s.now + (5.0 if c.companion.species >= 0 else 12.0)
	return true

func claim(s,id:int,c,day:int,p = null,world = null) -> String:
	var t:Dictionary = trials.get(id,{})
	if t.is_empty() or t.room != 2 or s.now < t.ready or not open(t.site,day):
		return ""
	var i:int = t.site
	var a := sites[i]
	var point:Vector2 = world.hero_point if id == HERO else p.point
	if point.distance_to(tomb(i)) > TOUCH:
		return ""
	a.winner = "Странник" if id == HERO else p.person_name
	var goods:=Missions.treasure(i,a.opened,not a.legacy,s.rng.seed)
	a.legacy=true
	var treasure:=missions.reward(s,id,i,goods,p,world)
	c.companion.grow(5)
	c.second_companion.grow(5)
	for key in trials.keys():
		if trials[key].site == i:
			if key == HERO and id != HERO:
				lost_to = a.winner
			trials.erase(key)
	var report := "%s забирает наследие · %s · %s." % [a.winner,TITLES[i%3],treasure]
	if id == HERO:
		s.event_recorded.emit(report)
	else:
		s.news_recorded.emit(report,p,-1)
	return report

func save_state() -> Dictionary:
	var young := {}
	for i in nursery:
		young[i] = nursery[i].save_state()
	return {"patrols":patrols.save_state(),"nursery":young,"lives":lives.save_state(),"missions":missions.save_state(),"sites":sites.duplicate(true),"trials":trials.duplicate(true),"next":next_scan}

func restore(data:Variant,s) -> bool:
	if not data is Dictionary or not data.get("sites") is Array or data.sites.size() != RIDGES.size() or not data.get("trials") is Dictionary:
		return false
	if not data.get("next") is float or not is_finite(data.next) or data.next < 0:
		return false
	for i in RIDGES.size():
		var a = data.sites[i]
		if not a is Dictionary:
			return false
		for field in sites[i]:
			if typeof(a.get(field)) != typeof(sites[i][field]):
				return false
		if a.cub_day < 0 or a.litter < 0 or a.opened < -1 or a.origin < -1 or a.origin >= s.town.portals.size():
			return false
		sites[i] = a.duplicate()
	for id in data.trials:
		var t = data.trials[id]
		if not id is int or id < HERO or id >= s.all_people.size() or not t is Dictionary or not t.get("site") is int or t.site < 0 or t.site >= sites.size():
			return false
		if not t.get("choice") is int or t.choice < (-1 if id == HERO else 0) or t.choice >= RUNES.size():
			return false
		if not t.get("room") is int or t.room not in [1,2] or not t.get("ready") is float or not is_finite(t.ready) or t.ready < 0:
			return false
	if not data.has("lives"):
		lives.day = maxi(0,s.last_day)
	elif not lives.restore(data.lives,s):
		return false
	nursery.clear()
	if not data.get("nursery",{}) is Dictionary:
		return false
	for i in data.get("nursery",{}):
		var b:=Companion.new()
		if not i is int or i<0 or i>=sites.size() or not b.restore(data.nursery[i]) or b.species!=species(i) or b.born>lives.day or lives.day-b.born>=NEST_DAYS:
			return false
		nursery[i]=b
	if data.has("patrols") and not patrols.restore(data.patrols,s,self):
		return false
	if data.has("missions") and not missions.restore(data.missions,s,self):
		return false
	next_scan = data.next
	trials = data.trials.duplicate(true)
	for t in trials.values():
		if not t.get("guard",0) is int or t.get("guard",0)<0:
			return false
		if not t.has("guard"):
			t.guard=600+120*t.site
	return true

func hero_site(world,day:int) -> int:
	if trials.has(HERO) and open(trials[HERO].site,day):
		return trials[HERO].site
	return nearby(world.hero_point,day,false)

func hint(world) -> String:
	var habitat=local_spirits(world)
	if habitat!=null:
		if habitat.entrance(world.hero_point,TOUCH)>=0:return "вход в тайное пространство"
		var wild:int=habitat.nearby(world.hero_point,REACH)
		if wild:return "духовный зверь · "+habitat.free[wild].beast.title(0)
	var den=near_den(world)
	if den!=null:
		return "детёныш · "+Companion.NAMES[den.species(den.nearest_cub(world.hero_point,REACH))][0]
	var day := floori(world.elapsed/world.SECONDS_PER_DAY)
	var i := nearby(world.hero_point,day,true)
	if i >= 0 and not trials.has(HERO):
		return "детёныш · " + Companion.NAMES[species(i)][0]
	i = hero_site(world,day)
	if i < 0:
		var uid:=lives.nearby(world.hero_point)
		if uid>0 and world.hero.can_bond():
			return "духовный зверь · "+lives.free[uid].beast.title(0)
		return ""
	if trials.has(HERO):
		var wait := ceili(trials[HERO].ready-world.elapsed)
		if wait > 0:
			return "испытание · осталось %d с" % wait
		if trials[HERO].room == 1:
			var n := standing_on(i,world.hero_point)
			if challenge(i)==2:
				return "сразиться со стражем" if n==1 else "найти стража в центре"
			if challenge(i)==3:
				return "исследовать зеркало сознания"
			if challenge(i)==1:
				return "проверить ловушки"
			return "коснуться печати · "+RUNES[n] if n >= 0 else "прочитать подсказку и выбрать печать"
		return "забрать сокровище" if world.hero_point.distance_to(tomb(i)) <= TOUCH else "найти саркофаг"
	return "тайный вход · " + TITLES[i%3]

func watch_hero(world,day:int) -> void:
	if not lost_to.is_empty():
		world.hero_notice = "Сокровищница опустела. Тебя опередил " + lost_to + "."
		lost_to = ""
	if not trials.has(HERO):
		return
	var t:Dictionary = trials[HERO]
	if world.hero.hp <= 0 or world.hero_point.distance_to(seal(t.site,1)) > 9.0 or not open(t.site,day):
		trials.erase(HERO)
		world.hero_notice = "Связь с тайным пространством прервалась."

static func distance_text(point:Vector2,origin:Vector2) -> String:
	var d := point-origin
	var side:String = ["В","ЮВ","Ю","ЮЗ","З","СЗ","С","СВ"][posmod(roundi(d.angle()*4/PI),8)]
	return "%s · %.0f м" % [side,d.length()]

func status(world) -> String:
	var c = world.hero
	var b = c.companion
	var day := floori(world.elapsed/world.SECONDS_PER_DAY)
	var point:Vector2 = world.hero_point
	var rows := PackedStringArray()
	if b.species >= 0:
		if c.second_companion.species >= 0:
			var other = c.second_companion
			rows.append("Второй спутник · %s · связь %.1f / 60 · удар +%d" % [other.title(c.rank),other.bond,other.power(c)])
		elif c.can_bond():
			rows.append("Путь Лешего · доступен второй контракт")
		rows.append("%s   ·   Связь %.1f / 60" % [b.title(c.rank),b.bond])
		rows.append("Совместный удар +%d раз в 3 с до 12 м   ·   Скорость +%d%%" % [b.power(c),b.pace(c.rank)])
		var growth:String = "Высшая форма" if b.stage()==2 else "Сила духа %.1f / %d" % [b.spirit, Companion.FIRST if b.stage()==0 else Companion.FINAL]
		rows.append(growth+" · Зверь культивирует самостоятельно. Связь с хозяином ускоряет рост.")
		rows.append("Возраст · %d дн.   Охот на воле · %d"%[day-b.born,b.hunts])
	else:
		rows.append("Духовный контракт   ·   Нет спутника")
		rows.append("Для договора нужны изученная техника и 100 ци. Второй контракт открывает «Путь Лешего» ур. 30.")
	var habitat=local_spirits(world)
	if habitat!=null:
		var den=habitat
		var wild:int=den.nearby(point,REACH)
		if wild:rows.append("Рядом · "+den.free[wild].beast.title(0)+" · нужно сознание %d"%den.required(wild))
		for k in den.vaults.size():
			if not den.opened(k):continue
			var distance:=distance_text(den.vaults[k].point,point)
			rows.append("%s · %s · ещё %d дн."%[TITLES[k],distance,den.vaults[k].opened+WINDOW-day])
			if point.distance_to(den.vaults[k].point)<=TOUCH:
				rows.append(CHALLENGES[den.challenge(k)]+" · вход 80 ци")
				if den.challenge(k)==2:rows.append("Сила удара вместе со спутниками · нужно %d"%(600+120*k))
				else:
					rows.append(CLUES[den.rune(k)])
					if den.challenge(k)==3:rows.append("Сила сознания · нужно 8")
		var index:int=den.nearest_cub(point,INF)
		if index>=0:
			rows.append("Свежие следы · %s · %s" % [den.sites[index].name,distance_text(den.sites[index].point,point)])
		else:
			rows.append("Пока нет свежих следов детёнышей.")
		return "\n".join(rows)
	if b.species<0 or c.can_bond():
		var closest := -1
		for n in sites.size():
			if nursery.has(n) and (closest < 0 or point.distance_to(cub(closest)) > point.distance_to(cub(n))):
				closest = n
		if closest >= 0:
			rows.append("Свежие следы · %s · %s" % [Town.RIDGE_NAMES[RIDGES[closest]],distance_text(cub(closest),point)])
		else:
			var next:int=sites[0].cub_day
			for site in sites:
				next=mini(next,site.cub_day)
			rows.append("Следующий выводок у водопадов через %d дн."%maxi(0,next-day))
	var ground:int=lives.ranges.nearest(point)
	if ground>=0:
		var g:Dictionary=lives.ranges.grounds[ground]
		rows.append("Угодья · %s · горных зайцев %d/%d"%[Town.RIDGE_NAMES[RIDGES[ground]],g.hares.size(),lives.ranges.MAX_HARES])
		if g.ruler>0:
			var chief:Dictionary=lives.free[g.ruler]
			rows.append("%s · %s · владеет %d дн. · %s"%["Повелитель зверей" if g.lord else "Вожак",chief.beast.title(0),day-g.since,distance_text(chief.point,point)])
			var war:=lives.ranges.war
			rows.append("Здоровье вожака · %d / %d"%[ceili(war.health(chief)),ceili(war.maximum(chief.beast))])
			if g.lord:
				if Sense.detects(c,point,chief.point.move_toward(point,12.0)) or Sense.detects(c,point,g.point.move_toward(point,15.0)):
					var power:=patrols.strength(c)
					var threat:=patrols.threat(g)
					rows.append("Духовное сознание · твоя сила %d, стая %d. %s"%[power,threat,"Лучше отступить." if power<threat else "Есть шанс победить."])
				rows.append("%s · помощников в стае %d/%d"%[war.SKILLS[chief.beast.species],g.pack.size(),war.PACK_SIZE])
			if not g.fight.is_empty() and g.fight.target==war.DUEL:
				rows.append("За угодья сражается "+lives.free[g.fight.rival].beast.title(0)+".")
			elif g.lord:
				rows.append("Стая нападает на культиваторов в радиусе %d м от источника. За пределами %d м погоня прекратится."%[war.CORE,war.LEASH])
		else:
			rows.append("Угодья пока свободны.")
	var animal := nearby(point,day,true)
	if animal >= 0:
		rows.append("Рядом · %s · сила духа %.1f · у водопада ещё %d дн."%[Companion.NAMES[species(animal)][0],nursery[animal].spirit,nursery[animal].born+NEST_DAYS-day])
	var uid:=lives.nearby(point)
	if uid>0:
		var a:Dictionary=lives.free[uid]
		var wait:int=a.since+(7 if a.guard else 1)-day
		rows.append("%s · %s · %s" % [a.beast.title(0),"Охраняет могилу" if a.guard else "На воле","Ещё не приручён" if a.former==-2 else "Прежний хозяин · "+a.name])
		rows.append("Сила духа %.1f · успешных охот %d"%[a.beast.spirit,a.beast.hunts])
		if lives.ranges.busy(uid):
			rows.append("Зверь сражается. Предложить контракт можно после боя.")
		else:
			rows.append("Для контракта нужно 100 ци и духовное сознание от %d."%lives.required_sense(a.beast))
		if wait>0:
			rows.append("Пока не доверяет людям. Осталось дней · %d"%wait)
	var side:int=world.society.factions.hero
	var local:int=world.town.city_at(point)
	for school in patrols.Roster.sect_ids:
		if patrols.Roster.court(school).distance_to(point)<35:
			local=school
			break
	for site in patrols.reports.get(local,{}):
		if patrols.known(local,site,day):
			var news:Dictionary=patrols.reports[local][site]
			rows.append("Слух · %s · повелитель, помощников %d · сведения за день %d"%[Town.RIDGE_NAMES[RIDGES[site]],news.power-11,news.day])
	for team in patrols.teams.values():
		if team.uid and team.side==side and not team.home:
			rows.append("Охота секты · %s · в отряде %d"%[Town.RIDGE_NAMES[RIDGES[team.site]],team.ids.size()])
	if missions.delivered.has(side):
		var last:Dictionary=missions.delivered[side].back()
		rows.append("Доставок в секту · %d. Последняя находка · %s, %s"%[missions.delivered[side].size(),last.name,last.item])
	rows.append("\nТайные пространства   ·   Область Журавля")
	var i := hero_site(world,day)
	if i >= 0:
		rows.append(TITLES[i%3] + "   ·   " + Town.RIDGE_NAMES[RIDGES[i]])
		var t:Dictionary = trials.get(HERO,{})
		var room:int = t.get("room",0)
		var kind:=challenge(i)
		var path := ["Врата",CHALLENGES[kind],"Сокровищница"]
		path[room] = "【" + path[room] + "】"
		rows.append("   →   ".join(path))
		var others := 0
		for key in trials:
			if key != HERO and trials[key].site == i:
				others += 1
		rows.append("Соперников в залах · %d. Наследие достанется первому. Оставайся внутри круга." % others)
		if room == 0:
			rows.append("Вложи 80 ци в защитную формацию. Ошибка разрушит связь и придётся начинать заново.")
		elif t.ready > world.elapsed:
			rows.append("До следующего зала · %d с. Закрой окно, чтобы время пошло." % ceili(t.ready-world.elapsed))
		elif room == 1:
			if kind==2:
				rows.append("Страж в центре · прочность %d · твой удар %.0f. Каждый ответный удар лишает тебя %d ци. Без ци тебя вытолкнет за врата."%[t.guard,c.attack(),maxi(20,120+10*i-int(c.absorption()))])
				rows.append("Каменный страж · " + distance_text(seal(i,1),point))
				return "\n".join(rows)
			elif kind==3:
				rows.append("Духовное сознание · %d / 8. При меньшей силе потрать 160 ци на фокусировку у верного отражения."%Sense.power(c))
				rows.append("В зеркале остаётся одно отражение · "+RUNES[rune(i)])
			elif kind==1:
				rows.append("Две плиты отнимут до 160 ци и выбросят из зала. Безопасный путь отмечен следом зверя. "+CLUES[rune(i)])
			else:
				rows.append(CLUES[rune(i)] + " Подойди к нужной печати и нажми E.")
			for n in RUNES.size():
				rows.append("%s · %s" % [RUNES[n],distance_text(seal(i,n),point)])
		else:
			rows.append("Подойди к саркофагу и нажми E · " + distance_text(tomb(i),point))
	else:
		rows.append("Слушай слухи в городах или ищи мерцание рядом с горными пещерами. Врата открыты три дня.")
	for n in sites.size():
		var a := sites[n]
		if not open(n,day):
			if a.known and a.winner != "" and day < a.opened + WINDOW:
				rows.append("%s · сокровище забрал %s" % [Town.RIDGE_NAMES[RIDGES[n]],a.winner])
			continue
		if a.known or Sense.detects(c,point,door(n)) or n == i or heard(world.society,n,world.town.city_at(point)):
			rows.append("%s · %s · осталось %.1f ч" % [Town.RIDGE_NAMES[RIDGES[n]],distance_text(door(n),point),24*(a.opened + WINDOW-world.elapsed/world.SECONDS_PER_DAY)])
	return "\n".join(rows)

static func local_spirits(world):
	return world.migration.habitat(world,world.context.region_at(world.hero_point))

static func near_den(world):
	var den=local_spirits(world)
	return den if den!=null and den.nearest_cub(world.hero_point,REACH)>=0 else null

func actions(world) -> Array:
	var day := floori(world.elapsed/world.SECONDS_PER_DAY)
	var point:Vector2 = world.hero_point
	var habitat=local_spirits(world)
	if habitat!=null:
		var choices:=[]
		if world.hero.can_bond():
			if habitat.nearest_cub(point,REACH)>=0:choices.append(["tame","Приручить детёныша · 100 ци"])
			if habitat.nearby(point,REACH):choices.append(["wild","Приручить зверя · 100 ци"])
		var door:int=habitat.entrance(point,TOUCH)
		if door>=0:
			if habitat.challenge(door)==2:choices.append(["vault1","Атаковать стража · 80 ци"])
			else:
				for k in RUNES.size():choices.append(["vault"+str(k),RUNES[k]+" · 80 ци"])
		return choices
	if world.hero.can_bond() and nearby(point,day,true)>=0:
		return [["tame","Заключить духовный контракт · 100 ци"]]
	var i := hero_site(world,day)
	if i < 0:
		var uid:=lives.nearby(point)
		if uid>0 and world.hero.can_bond() and not lives.ranges.busy(uid):
			return [["adopt","Предложить новый контракт · 100 ци"]]
		return []
	if not trials.has(HERO):
		return [["enter","Войти в тайное пространство · 80 ци"]]
	var t:Dictionary = trials[HERO]
	if world.elapsed < t.ready:
		return []
	if t.room == 2:
		return [["claim","Забрать наследие"]] if point.distance_to(tomb(i)) <= TOUCH else []
	var n := standing_on(i,point)
	if challenge(i)==2:
		if n!=1:
			return []
		return [["rune1","Ударить стража"],["force","Усиленный удар · 80 ци · ещё 350 урона"]]
	if n>=0 and challenge(i)==3:
		return [["rune"+str(n),"Коснуться отражения · "+RUNES[n]+(" · 160 ци" if Sense.power(world.hero)<8 else "")]]
	if n>=0 and challenge(i)==1:
		return [["rune"+str(n),"Встать на плиту · "+RUNES[n]]]
	return [["rune"+str(n),"Коснуться печати · " + RUNES[n]]] if n >= 0 else []

func act(world,action:String) -> String:
	var c = world.hero
	var s = world.society
	var day := floori(world.elapsed/world.SECONDS_PER_DAY)
	if c.hp <= 0 or c.breaking_through() or world.duel_opponent != null or world.mining_site >= 0:
		return "Сначала закончи текущее действие."
	if c.active_manual < 0:
		return "Сначала изучи технику культивации."
	if action in ["wild","vault0","vault1","vault2"]:
		var habitat=local_spirits(world)
		if habitat==null:return "Здесь нет прохода."
		if action=="wild":
			var wild:int=habitat.nearby(world.hero_point,REACH)
			if not habitat.adopt(c,wild):return "Не хватает сознания, ци или доверия зверя."
			lives.register_arrival(c)
			return "Новый контракт · "+c.latest_beast().title(0)
		var door:int=habitat.entrance(world.hero_point,TOUCH)
		var result:String=habitat.attempt(door,c,"Странник",{},world,int(action.right(1)))
		world.record_world_event(result)
		return result
	if action=="adopt":
		var uid:=lives.nearby(world.hero_point)
		if lives.ranges.busy(uid):
			return "Зверь ещё сражается."
		if lives.adopt(s,uid,c,HERO,"Странник",world.hero_point):
			return "Новый контракт · "+c.latest_beast().title(0)
		return "Зверь пока не готов. Проверь расстояние, запас ци, силу сознания и срок доверия."
	if action == "tame":
		var den=near_den(world)
		var animal:int=nearby(world.hero_point,day,true) if den==null else den.nearest_cub(world.hero_point,REACH)
		if animal<0 or not c.can_bond():
			return "Контракт недоступен."
		if den==null:
			if not tame(c,animal,day):
				return "Нужно 100 ци."
		else:
			if not den.tame(c,animal,day):
				return "Нужно 100 ци."
			lives.register_arrival(c)
		var report:String = "Духовный контракт заключён · " + c.latest_beast().title(c.rank)
		world.record_world_event(report)
		return report
	var i := hero_site(world,day)
	if i < 0:
		return "Врата недоступны."
	sites[i].known = true
	if action == "enter" and not trials.has(HERO):
		if not enter(s,i,HERO,c,day):
			return "Нужно 80 ци."
		return "Врата раскрываются · "+CHALLENGES[challenge(i)]+" · Подсказка · E."
	if not trials.has(HERO) or trials[HERO].site != i or world.elapsed < trials[HERO].ready:
		return "Печати ещё не готовы."
	if action in ["rune0","rune1","rune2","force"] and trials[HERO].room == 1:
		var kind:=challenge(i)
		var choice := 1 if action=="force" else action.right(1).to_int()
		if action=="force" and (kind!=2 or c.qi<80):
			return "Для усиленного удара нужно 80 ци."
		if standing_on(i,world.hero_point) != choice:
			return "Подойди ближе к печати."
		if solve(s,HERO,c,choice,day,world.hero_point,action=="force" or kind==3):
			if trials[HERO].room==1:
				return "Страж ответил ударом. Осталось прочности · %d"%trials[HERO].guard
			return "Испытание пройдено. Иди к золотому саркофагу."
		if kind==1:
			return "Ловушка поглотила до 160 ци. Формация вытолкнула тебя."
		if kind==2:
			return "Страж разбил защиту и вытолкнул тебя из зала."
		if kind==3:
			return "Не хватает 160 ци для фокусировки." if trials.has(HERO) else "Ложное отражение. Испытание прервано."
		return "Неверная печать. Формация вытолкнула тебя наружу."
	if action == "claim":
		if world.hero_point.distance_to(tomb(i)) > TOUCH:
			return "Подойди ближе к саркофагу."
		return claim(s,HERO,c,day,null,world)
	return "Испытание ещё не пройдено."
