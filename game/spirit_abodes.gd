extends RefCounted

const Sense = preload("res://spirit_sense.gd")
const C = preload("res://cultivation_state.gd")
const R = preload("res://town_resident.gd")
const Mountains = preload("res://mountain_sites.gd")
const Mines = preload("res://metal_mines.gd")
const Calendar = preload("res://world_calendar.gd")
const HERO := -1
const EMPTY := -2
const RADIUS := 6.0
const BUILD := 100
const STONE := 1
const IMPRINT := 5
const NAMES := ["Сбор ци", "Сокрытие", "Защита", "Подавление", "Сигнал"]
const EFFECTS := ["+50% к плотности ци", "+10 к сокрытию", "поглощает ещё 150 урона", "ослабляет удар из круга на 100", "+20 м к обнаружению угроз"]
var sites: Array[Dictionary] = []
var owners := {}
var pupils := {} # Student id -> teacher id. Negative ids belong to the hero only.
var wills := {}
var reborn := {}
var last_taught := {}
var today := 0

func save_state() -> Dictionary:
	return {"sites":sites,"pupils":pupils,"wills":wills,"reborn":reborn,"lessons":last_taught}.duplicate(true)

func restore(data: Variant, s) -> bool:
	if not data is Dictionary:
		return false
	today = s.last_day
	sites.clear()
	owners.clear()
	if not data.get("sites",[]) is Array:
		return false
	for a in data.get("sites",[]):
		if not a is Dictionary or not a.get("owner") is int or not a.get("point") is Vector2 or not a.point.is_finite() or not a.get("name") is String:
			return false
		if a.owner < EMPTY or a.owner >= s.all_people.size() or owners.has(a.owner) or not a.get("until") is PackedInt32Array or a.until.size()!=NAMES.size():
			return false
		if not a.get("imprint") is bool or not a.get("level") is int or not a.get("cache") is Dictionary:
			return false
		var copy: Dictionary = a.duplicate(true)
		if not a.cache.is_empty():
			copy.cache = s.restore_remains(a.cache)
			if copy.cache.is_empty() or a.owner != EMPTY:
				return false
		if a.owner != EMPTY:
			owners[a.owner] = copy
		sites.append(copy)
	for field in ["pupils","wills","reborn","lessons"]:
		var entries: Variant = data.get(field,{})
		if not entries is Dictionary:
			return false
		for id in entries:
			if not id is int or id < HERO or id >= s.all_people.size():
				return false
			var value: Variant = entries[id]
			if field=="reborn":
				if not value is bool:
					return false
			elif not value is int:
				return false
			elif field!="lessons" and (value==id or value < HERO or value>=s.all_people.size()):
				return false
		set("last_taught" if field=="lessons" else field,entries.duplicate())
	for id: int in pupils:
		if cycle(id,pupils[id]):
			return false
	return true

func nearby(point: Vector2, distance := RADIUS) -> Dictionary:
	for a in sites:
		if point.distance_squared_to(a.point)<=distance*distance:
			return a
	return {}

func active(id: int, kind: int, point: Vector2) -> bool:
	var a: Dictionary = owners.get(id,{})
	return not a.is_empty() and a.until[kind]>today and point.distance_squared_to(a.point)<=RADIUS*RADIUS

func visible(sim,a: Dictionary) -> bool:
	if a.owner==HERO:
		return true
	var veil: int = a.level+10 if a.until[1]>today else 0
	return sim.hero_point.distance_to(a.point)<2.0 or Sense.detects(sim.hero,sim.hero_point,a.point,veil)

func shield(id: int,point: Vector2,source: Vector2) -> float:
	var amount := 150.0 if active(id,2,point) else 0.0
	if active(id,3,point) and active(id,3,source):
		amount+=100
	return amount

func bonus_for(s,p: R) -> float:
	if sites.is_empty():
		return 0.0
	var a := nearby(p.point)
	if not a.is_empty() and a.owner>=0 and s.all_people[a.owner]==p and a.until[0]>today:
		return 0.5
	return 0.0

func establish(s,id: int,point: Vector2,c: C) -> Dictionary:
	if owners.has(id) or not nearby(point,2*RADIUS).is_empty() or c==null or c.active_manual<0:
		return {}
	if s.town.city_at(point)>=0 or s.town.building_at(point,0.3)>=0:
		return {}
	var title: String = s.families.hero_name if id==HERO else s.all_people[id].person_name
	var a := {"owner":id,"name":title,"point":point,"imprint":false,"until":PackedInt32Array([0,0,0,0,0]),"level":Sense.power(c),"cache":{}}
	owners[id]=a
	sites.append(a)
	s.event_recorded.emit("Новая обитель · "+title)
	return a

func activate(a: Dictionary,kind: int,bag: PackedInt32Array) -> bool:
	if kind<0 or kind>=NAMES.size() or bag[STONE]<=0:
		return false
	bag[STONE]-=1
	a.until[kind]=maxi(a.until[kind],today)+Calendar.DAYS_PER_SEASON
	return true

func imprint(id: int,bag: PackedInt32Array,c: C) -> bool:
	if not owners.has(id) or reborn.has(id) or owners[id].imprint or bag[STONE]<IMPRINT or c.rank<21:
		return false
	bag[STONE]-=IMPRINT
	owners[id].imprint=true
	return true

# Only one second life per character. The imprint stores no money or items.
func awaken(id: int,c: C,life,day: int) -> bool:
	if not owners.has(id) or not owners[id].imprint or reborn.has(id):
		return false
	owners[id].imprint=false
	reborn[id]=true
	life.birth_day=day-life.START_AGE*life.YEAR
	life.death_day=-1
	c.cancel_breakthrough()
	c.years_lost=0
	c.hp=c.max_hp()*0.5
	c.qi=0.0
	return true

func claim(s,a: Dictionary,p: R=null) -> bool:
	if a.owner!=EMPTY or a.cache.is_empty():
		return false
	var estate: Dictionary = a.cache
	a.cache={}
	if p==null:
		s.families.hero_inherits.emit(estate)
	else:
		s.credit_loot(p,estate)
	s.event_recorded.emit("%s нашёл наследие · %s · %d серебра" % [p.person_name if p!=null else s.families.hero_name,a.name,estate.silver])
	sites.erase(a)
	return true

func visit(s,p: R) -> void:
	var a := nearby(p.point,2*RADIUS)
	if not a.is_empty():
		if a.owner>=0 and s.all_people[a.owner]==p and p.point.distance_to(a.point)<=RADIUS:
			maintain(a,p)
			return
		if a.owner==EMPTY and p.point.distance_to(a.point)<=RADIUS and (a.until[1]<=today or Sense.power(p.cultivation)>=a.level+10):
			claim(s,a,p)
		return
	if p.cultivation==null or p.cultivation.rank<5 or p.silver < BUILD+s.LIVING_RESERVE+s.Finances.reserve(p,s.market) or p.task==&"merchant":
		return
	var id: int = s.all_people.find(p)
	if id<0 or owners.has(id):
		return
	a=establish(s,id,p.point,p.cultivation)
	if not a.is_empty():
		p.silver-=BUILD
		maintain(a,p)

func maintain(a: Dictionary,p: R) -> void:
	if a.get("last_charge",-1)==today:
		return
	a.last_charge=today
	if p.wares[STONE]==0 and p.ore[Mines.ROUGH]>=2:
		p.ore[Mines.ROUGH]-=2
		p.wares[STONE]+=1
	if p.wares[STONE]==0:
		return
	imprint(a.owner,p.wares,p.cultivation)
	for kind in [0,1,2,3]:
		if a.until[kind]<=today:
			activate(a,kind,p.wares)

func bequeath(s,p: R,body: Dictionary,natural: bool) -> bool:
	var id: int = s.all_people.find(p)
	if not natural or not wills.has(id):
		return false
	var recipient: int = wills[id]
	if recipient==HERO:
		s.families.hero_inherits.emit(body)
	elif s.all_people[recipient].alive:
		s.credit_loot(s.all_people[recipient],body)
	else:
		return false
	s.event_recorded.emit("Завещание · %s → %s" % [p.person_name,s.families.hero_name if recipient==HERO else s.all_people[recipient].person_name])
	clear_estate(s,p,body)
	return true

func clear_estate(s,p: R,body: Dictionary) -> void:
	body.silver=0
	for key in s.LOOT_STACKS:
		body[key].fill(0)
	p.silver=0
	p.scrolls.fill(0)
	p.breakthrough_pills.fill(0)
	p.herbs.fill(0)
	p.medicines.fill(0)
	if p.cultivation!=null:
		p.cultivation.pills.fill(0)

func vacate(s,p: R,body: Dictionary,unclaimed: bool) -> void:
	var id: int = s.all_people.find(p)
	pupils.erase(id)
	wills.erase(id)
	for registry in [pupils,wills]:
		for member in registry.keys():
			if registry[member]==id:
				registry.erase(member)
	if not owners.has(id):
		return
	var a: Dictionary = owners[id]
	owners.erase(id)
	if not unclaimed:
		sites.erase(a)
		return
	a.owner=EMPTY
	a.imprint=false
	a.cache=body.duplicate(true)
	a.cache.point=a.point
	var book := p.cultivation.active_manual
	if book>=0:
		a.cache.scrolls[book]+=1
	clear_estate(s,p,body)
	s.event_recorded.emit("Заброшена обитель · "+p.person_name)

static func capacity(c: C) -> int:
	return c.realm()+1 if c!=null and c.active_manual>=0 else 0

func cycle(student: int,teacher: int) -> bool:
	var steps:=0
	while teacher!=student and pupils.has(teacher) and steps<pupils.size():
		teacher=pupils[teacher]
		steps+=1
	return teacher==student or (steps>=pupils.size() and pupils.has(teacher))

func can_join(s,student: int,teacher: int,c: C) -> bool:
	return not pupils.has(student) and pupils.values().count(teacher)<capacity(c) \
		and not s.ties.hostile(student,teacher) and not s.ties.hostile(teacher,student) and not cycle(student,teacher)

func release(id: int) -> void:
	var master: int=pupils.get(id,EMPTY)
	pupils.erase(id)
	if wills.get(master)==id:
		wills.erase(master)

func describe_school(s,id: int) -> String:
	var rows:=PackedStringArray()
	if pupils.has(id):
		rows.append("Наставник · "+s.ties.who(s,pupils[id]))
	for student: int in pupils:
		if pupils[student]==id:
			rows.append("Ученик · "+s.ties.who(s,student))
	return "\n".join(rows)

func school_status(s) -> String:
	var rows:=PackedStringArray()
	if pupils.has(HERO):
		rows.append("Наставник · "+s.all_people[pupils[HERO]].person_name)
	rows.append("Ученики · %d из %d. Для урока подойди к собеседнику и открой «Обитель и наследие»." % [pupils.values().count(HERO),capacity(s.hero_profile.call())])
	for id: int in pupils:
		if pupils[id]==HERO:
			var p: R=s.all_people[id]
			rows.append("  %s · %s%s" % [p.person_name,C.rank_title(p.cultivation.rank)," · урок сегодня" if last_taught.get(id)==today else ""])
	return "\n".join(rows)

func daily(s,day: int) -> void:
	today=day
	for p: R in s.living:
		if p.cultivation==null or not p.meditating or p.rival!=null:
			continue
		if s.town.city_at(p.point)<0 and (Mountains.cave_at(p.point)>=0 or p.task==&"camp"):
			visit(s,p)
		if p.cultivation.rank<11:
			continue
		var teacher: int = s.all_people.find(p)
		if day%Calendar.DAYS_PER_SEASON!=teacher%Calendar.DAYS_PER_SEASON:
			continue
		if p.personality.contains("Осторожн"):
			p.cultivation.concealed=true
		if pupils.values().count(teacher)>=capacity(p.cultivation) or p.cultivation.active_manual<0 or p.cultivation.manual_levels[p.cultivation.active_manual]<5:
			continue
		var side: int = s.Factions.of(p)
		var candidate:=EMPTY
		var priority:=-1000
		for other: R in s.nearby_bodies(p.point,Vector2(6,6),p):
			if other.cultivation==null or other.cultivation.rank>=p.cultivation.rank or other.rival!=null or other.room!=p.room:
				continue
			var id:=other.social_id
			if id<0 or other.point.distance_to(p.point)>6 or not can_join(s,id,teacher,p.cultivation):
				continue
			var faction: int=s.Factions.of(other)
			var kin: bool=s.families.kin(other.person_name,p.person_name)
			if s.factions.enemies(side,faction) or (not kin and (side<0 or side!=faction)):
				continue
			var score: int=clampi(s.ties.score(teacher,id),-100,100)+(250 if kin else 0)
			if score>priority:
				candidate=id
				priority=score
		if candidate!=EMPTY:
			pupils[candidate]=teacher
			if not wills.has(teacher) and s.families.partner(p.person_name).is_empty() and not s.families.parents.has(p.person_name):
				wills[teacher]=candidate
			s.ties.remember(candidate,teacher,day,15,"Принят в ученики")
			s.event_recorded.emit("Наставник · %s взял в ученики %s" % [p.person_name,s.all_people[candidate].person_name])
	for id: int in pupils.keys():
		var teacher: int = pupils[id]
		if s.ties.hostile(id,teacher) or s.ties.hostile(teacher,id):
			release(id)
			continue
		if id<0 or teacher<0:
			continue
		var master: R = s.all_people[teacher]
		var child: R = s.all_people[id]
		if master.alive and child.alive and master.meditating and master.rival==null and child.rival==null and master.room==child.room and master.point.distance_to(child.point)<=6 and not s.factions.enemies(s.Factions.of(master),s.Factions.of(child)):
			lesson(s,teacher,id,master.cultivation,child.cultivation)

func lesson(s,teacher: int,id: int,master: C,child: C) -> String:
	var previous: int=last_taught.get(id,-1)
	var result:=teach(master,child,id)
	if previous!=last_taught.get(id,-1):
		if s.ties.score(id,teacher)<60:
			s.ties.remember(id,teacher,s.last_day,8,"Урок наставника")
		if s.ties.score(teacher,id)<60:
			s.ties.remember(teacher,id,s.last_day,4,"Успехи ученика")
	return result

func teach(master: C,child: C,id: int) -> String:
	if master==null or child==null or master.active_manual<0 or child.breaking_through() or last_taught.get(id,-1)==today:
		return "Новый урок доступен завтра."
	var book := master.active_manual
	if master.manual_levels[book] < 5:
		return "Для передачи техники наставник должен освоить пять уровней."
	if child.learn_manual(book):
		if id!=HERO and C.MANUALS[book].ceiling>C.MANUALS[child.active_manual].ceiling:
			child.select_manual(book)
		last_taught[id]=today
		return "Передана техника «%s»" % C.MANUALS[book].name
	if child.active_manual!=book or child.manual_levels[book]>=master.manual_levels[book]:
		return "Ученик уже знаком с техникой. Для урока он должен практиковать её и уступать наставнику."
	var gain := child.gain_knowledge(15.0)
	if gain>0:
		last_taught[id]=today
	return "Урок · +%.1f познания" % gain

func succession(next: R) -> void:
	if owners.has(HERO):
		var a: Dictionary = owners[HERO]
		a.name=next.person_name
		a.imprint=false
		a.level=Sense.power(next.cultivation)
	reborn.erase(HERO)
	last_taught.erase(HERO)
	wills.erase(HERO)
	release(HERO)
	for registry in [pupils,wills]:
		for id in registry.keys():
			if registry[id]==HERO:
				registry.erase(id)

func actions(sim) -> Array:
	var s=sim.society
	var result := []
	var c: C=sim.hero
	if c.active_manual<0:
		return result
	result.append(["veil","Раскрыть уровень" if c.concealed else "Скрыть уровень культивации"])
	var a := nearby(sim.hero_point)
	if a.is_empty() and not owners.has(HERO) and s.town.city_at(sim.hero_point)<0 and nearby(sim.hero_point,2*RADIUS).is_empty() and s.town.building_at(sim.hero_point,0.3)<0:
		result.append(["build","Обустроить обитель · 100 серебра"])
	elif not a.is_empty() and visible(sim,a):
		if a.owner==EMPTY:
			result.append(["claim","Забрать наследие · "+a.name])
		elif a.owner==HERO:
			for i in NAMES.size():
				var days := maxi(0,a.until[i]-today)
				result.append(["array%d"%i,"%s · %s · %d дн. +15" % [NAMES[i],EFFECTS[i],days]])
			if not a.imprint and not reborn.has(HERO) and c.rank>=21:
				result.append(["imprint","Оставить отпечаток души · 5 камней"])
			if not a.imprint:
				result.append(["leave","Покинуть обитель · формации исчезнут"])
	if sim.ore[Mines.ROUGH]>=2:
		result.append(["cut","Огранить 2 необработанных камня в 1 духовный"])
	if pupils.has(HERO):
		result.append(["leave_master","Завершить обучение у "+s.all_people[pupils[HERO]].person_name])
	for student: int in pupils:
		if pupils[student]==HERO:
			result.append(["free_%d"%student,"Отпустить ученика · "+s.all_people[student].person_name])
	for p: R in s.living:
		if p.cultivation==null or p.point.distance_to(sim.hero_point)>sim.TALK_RANGE or sim.hostile_to_hero(p) or p.rival!=null:
			continue
		var id: int = s.all_people.find(p)
		if s.ties.hostile(id,HERO) or s.ties.hostile(HERO,id) or s.factions.enemies(s.factions.hero,s.Factions.of(p)):
			continue
		if pupils.get(id,EMPTY)==HERO:
			result.append(["teach%d"%id,"Провести урок · "+p.person_name])
		elif pupils.get(HERO,EMPTY)==id:
			result.append(["study%d"%id,"Получить урок · "+p.person_name])
		elif c.rank>p.cultivation.rank and can_join(s,id,HERO,c):
			result.append(["pupil%d"%id,"Взять в ученики · "+p.person_name])
		elif p.cultivation.rank>c.rank and can_join(s,HERO,id,p.cultivation) and p.cultivation.active_manual>=0 and p.cultivation.manual_levels[p.cultivation.active_manual]>=5 \
				and ((s.Factions.of(p)==s.factions.hero and s.factions.hero>=0) or s.families.kin(p.person_name,s.families.hero_name)):
			result.append(["master%d"%id,"Стать учеником · "+p.person_name])
	for p: R in s.families.eligible_heirs(s.last_day):
		if p.person_name!=s.families.named_heir:
			result.append(["will"+p.person_name,"Завещать имущество · "+p.person_name])
	return result

func act(sim,action: String) -> String:
	if sim.life_ended() or sim.hero.hp<=0 or sim.hero.breaking_through() or not actions(sim).any(func(pair):return pair[0]==action):
		return "Действие недоступно."
	var s=sim.society
	var c: C=sim.hero
	var a := nearby(sim.hero_point)
	match action:
		"leave_master":
			release(HERO)
			return "Обучение завершено."
		"veil":
			c.concealed=not c.concealed
			return "Уровень скрыт" if c.concealed else "Уровень открыт"
		"build":
			if sim.silver<BUILD:
				return "Нужно 100 серебра."
			if establish(s,HERO,sim.hero_point,c).is_empty():
				return "Выбери другое место."
			sim.silver-=BUILD
			return "Обитель основана."
		"claim":
			return "Наследие получено." if claim(s,a) else "Тайник пуст."
		"cut":
			sim.ore[Mines.ROUGH]-=2
			sim.wares[STONE]+=1
			return "Получен духовный камень."
		"imprint":
			return "Отпечаток души сохранён." if imprint(HERO,sim.wares,c) else "Нужно пять камней."
		"leave":
			sites.erase(a)
			owners.erase(HERO)
			return "Обитель покинута."
	if action.begins_with("array"):
		return "Формация заряжена на сезон." if activate(a,action.to_int(),sim.wares) else "Нужен духовный камень."
	if action.begins_with("will"):
		s.families.named_heir=action.substr(4)
		return "Наследник · "+s.families.named_heir
	var id := action.to_int()
	match action.substr(0,5):
		"free_":
			release(id)
			return "Ученик покинул школу."
		"pupil":
			pupils[id]=HERO
			s.ties.remember(id,HERO,s.last_day,15,"Принят в ученики")
		"maste":
			pupils[HERO]=id
			s.ties.remember(id,HERO,s.last_day,10,"Начало наставничества")
		"teach": return lesson(s,HERO,id,c,s.all_people[id].cultivation)
		"study": return lesson(s,id,HERO,s.all_people[id].cultivation,c)
	return "Ученичество · "+s.all_people[id].person_name

func status(sim) -> String:
	var c: C=sim.hero
	var lines := PackedStringArray(["Духовное сознание · радиус %.0f м · уровень %s" % [Sense.radius(c),"скрыт" if c.concealed else "открыт"],
		"Серебро %d     Духовные камни %d     Необработанные %d" % [sim.silver,sim.wares[STONE],sim.ore[Mines.ROUGH]]])
	if c.active_manual<0:
		lines.append("Сначала изучи мануал в рюкзаке · B")
	elif owners.has(HERO):
		var a: Dictionary=owners[HERO]
		var pos:= Mountains.surface(a.point)
		lines.append("Обитель · %.3f / %.3f км%s" % [pos.x/1000,pos.y/1000," · пещера" if Mountains.cave_at(a.point)>=0 else ""])
		lines.append("Круг 6 м · 1 камень на формацию на 15 дней.")
		if a.imprint:
			lines.append("Отпечаток готов. Возрождение в обители в возрасте 16 лет.")
		elif not reborn.has(HERO):
			lines.append("С Создания Ядра можно один раз возродиться за 5 камней. После боя вещи останутся на месте гибели.")
	else:
		lines.append("Выбери свободное место вне города или в пещере. Обитель стоит 100 серебра.")
	var s=sim.society
	var links:=describe_school(s,HERO)
	if not links.is_empty():
		lines.append(links)
	lines.append("Подойди к культиватору для ученичества. Технику передают с 5-го уровня её освоения.")
	var next: R = s.families.heir(s.last_day)
	lines.append("Наследник · "+next.person_name if next!=null else "Завещание доступно, когда в семье появятся взрослые потомки.")
	return "\n".join(lines)
