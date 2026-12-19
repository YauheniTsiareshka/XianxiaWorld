extends RefCounted

const Roster = preload("res://crane_settlements.gd")
const Resident = preload("res://town_resident.gd")
const Admission = preload("res://sect_admission.gd")
const Springs = preload("res://mountain_sites.gd")
const Mines = preload("res://metal_mines.gd")

const RANK := 21
const PATRONAGE := 1000
const FOUNDATION := 1500
const MERITS := 100
const YIELD := 15
const MISSIONS := ["mine_claim", "spring_claim", "siege", "assault"]
var leader := -1
var alliances: Array[Vector2i] = []
var springs := Roster.ints(Springs.FALLS.size(),-1)

func save_state() -> Dictionary:
	return {"leader":leader, "alliances":alliances.duplicate(), "springs":springs.duplicate()}

func restore(data: Variant, hero: int, wars: Array[Vector2i]) -> bool:
	if not data is Dictionary or not data.get("leader") is int or data.leader not in [-1,hero] \
			or not data.get("alliances") is Array or not Mines.valid(data.get("springs"),springs.size(),-1,Roster.COUNT-1):
		return false
	var treaties: Array[Vector2i] = []
	for pair in data.alliances:
		if not pair is Vector2i or pair.x < 0 or pair.x >= pair.y or pair.y >= Roster.COUNT or pair in treaties or pair in wars:
			return false
		treaties.append(pair)
	leader = data.leader
	alliances = treaties
	springs = data.springs.duplicate()
	return true

static func pair_of(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a,b),maxi(a,b))

func allied(a: int, b: int) -> bool:
	return pair_of(a,b) in alliances

static func active(s, side: int) -> bool:
	return Roster.city(side) or (Roster.sect(side) and not s.economy.books[side].closed)

static func funds(s, side: int) -> int:
	return s.treasuries[side] if Roster.city(side) else s.economy.books[side].silver

static func earn(s, side: int, amount: int) -> void:
	if Roster.city(side):
		s.treasuries[side] += amount
	else:
		s.economy.earn(side,amount)

func dissolve(s, side: int) -> void:
	for pair in alliances.duplicate():
		if pair.x == side or pair.y == side:
			alliances.erase(pair)
	for i in springs.size():
		if springs[i] == side:
			springs[i] = -1
	for site in s.mines.owners.size():
		if s.mines.owners[site] == side:
			s.mines.owners[site] = -1

static func announce(s, message: String, side: int) -> void:
	if Roster.city(side):
		s.news_recorded.emit(message,null,side)
	else:
		s.event_recorded.emit(message)

func treaty(s, kind: String, a: int, b: int) -> String:
	var pair := pair_of(a,b)
	var report: String = "%s и %s " % [s.Factions.NAMES[a],s.Factions.NAMES[b]]
	match kind:
		"war":
			s.factions.set_war(a,b,true)
			report = "%s объявляет войну · %s." % [s.Factions.NAMES[a],s.Factions.NAMES[b]]
			# Defensive pacts only apply to direct attacks. A common ally stays neutral.
			for ally in Roster.COUNT:
				if allied(b,ally) and not allied(a,ally) and active(s,ally) and not s.factions.enemies(a,ally):
					s.factions.set_war(a,ally,true)
					report += " Защитник · %s." % s.Factions.NAMES[ally]
		"peace":
			s.factions.set_war(a,b,false)
			report += "заключили мир."
		"ally":
			alliances.append(pair)
			report += "заключили оборонительный союз."
		"break":
			alliances.erase(pair)
			report += "расторгли союз."
	announce(s,report,a)
	return report

func status(w) -> String:
	var s = w.society
	var side: int = s.factions.hero
	var lines := PackedStringArray()
	if w.crossing!=null:
		lines.append(w.crossing.siege.settlement.status(w))
	if w.Yin.joined(w):
		var member:Dictionary=w.Yin.branch(w).yin.hero
		lines.append("Секта Трупа Инь · келья %d · %d заслуг\nУправление марионеткой и выход из секты · Y"%[member.cell,member.merit])
	elif side < 0:
		lines.append("Вольный странник · Присягни лорду города или пройди испытание секты.")
	else:
		var title := "Участник"
		if leader == side:
			title = "Лорд" if Roster.city(side) else "Глава"
		lines.append("%s · %s · в казне %d" % [title,s.Factions.NAMES[side],funds(s,side)])
		if leader != side:
			if Roster.city(side):
				var delay: int=s.families.politics.remaining(side,s.last_day)
				if delay>0:
					lines.append("После потери власти до возвращения на должность осталось %d дн."%delay)
				else:
					lines.append("Чтобы стать лордом, достигни 21-го ранга и внеси 1000 серебра в своём городе.")
			else:
				lines.append("Чтобы стать главой, достигни 21-го ранга и собери 100 заслуг во дворе секты. Заслуг %d." % merit(w,side))
		else:
			lines.append("Наместник ведёт повседневные дела. Поход стоит 12 серебра на бойца.")
			lines.append("Союзники защищают друг друга при объявлении войны. Источник даёт 15 серебра в день.")
	for other in Roster.COUNT:
		if not active(s,other):
			var court := Roster.court(other)
			lines.append("%s · пустой двор (%d, %d). Для основания нужны свобода от присяги, ранг 21 и 1500 серебра." % [s.Factions.NAMES[other],court.x,court.y])
			continue
		var relation := "Нейтралитет"
		if side == other:
			relation = "Свои"
		elif s.factions.enemies(side,other):
			relation = "Война"
		elif allied(side,other):
			relation = "Союз"
		var holdings := PackedStringArray()
		for i in s.mines.owners.size():
			if s.mines.owners[i] == other:
				holdings.append(Mines.TITLES[i])
		for i in springs.size():
			if springs[i] == other:
				holdings.append("Источник %d" % (i+1))
		var suffix := " · " + ", ".join(holdings) if not holdings.is_empty() else ""
		lines.append("%s · %s%s" % [s.Factions.NAMES[other],relation,suffix])
	for g in s.campaigns.groups:
		if g.kind in MISSIONS and not g.back and not g.ids.is_empty():
			var state := "удержание" if g.has("claim_since") else "в походе"
			lines.append("%s · %s · %s (%d)" % [s.Factions.NAMES[g.side],target_name(s,g.kind,g.target),state,g.ids.size()])
	return "\n".join(lines)

static func merit(w, side: int) -> int:
	return w.merits.earned if side == Roster.BRANCHES else w.society.pharmacy.balances[side]

static func option(kind: String, target: int, label: String) -> Dictionary:
	return {"id":"%s/%d" % [kind,target], "label":label}

func options(w) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var s = w.society
	var side: int = s.factions.hero
	if w.hero.hp <= 0 or w.Yin.joined(w) or not w.migration.realms.seat.is_empty():
		return list
	if side < 0:
		for id in Roster.sect_ids:
			if not active(s,id):
				list.append(option("found",id,"Основать секту · %s" % s.Factions.NAMES[id]))
		return list
	if side != leader:
		if Roster.city(side) and (s.families.politics.remaining(side,s.last_day)>0 or not s.families.schemes.active_force(side).is_empty()):
			return list
		list.append(option("lead",side,"Стать лордом · 1000 серебра" if Roster.city(side) else "Стать главой секты"))
		return list
	if w.crossing!=null and w.relations.hostile(w.Town.REGION,w.Terrain.Winter.ID):
		list.append(option("region_peace",w.Terrain.Winter.ID,"Мир с Вечной Зимой · взаимный возврат трофеев"))
	elif w.crossing!=null and w.crossing.siege.settlement.disputes.can_declare(floori(w.elapsed/w.SECONDS_PER_DAY)):
		list.append(option("region_war",w.Terrain.Winter.ID,"Возобновить войну с Вечной Зимой"))
	if w.crossing!=null:
		var link=w.crossing
		var terms=link.siege.settlement.terms
		if not w.relations.hostile(w.Town.REGION,w.Terrain.Winter.ID):
			if not terms.trade:
				list.append(option("trade_pact",1,"Торговый договор с Вечной Зимой"))
			elif terms.opponent<0:
				var enemy: int=terms.rival(w)
				if enemy>0:
					list.append(option("region_ally",enemy,"Союз с Вечной Зимой против области №%d"%enemy))
			else:
				list.append(option("region_break",terms.opponent,"Распустить военный союз с Вечной Зимой"))
		for captive in terms.held_ids(link,0):
			var price: int=link.border.abroad[0][captive].price
			list.append(option("ransom",captive,"Выкупить · %s · %d из казны Белого Журавля"%[s.all_people[captive].person_name,price]))
	list.append(option("donate",side,"Внести 100 серебра в казну"))
	var marching := deployed(s,side)
	if marching:
		list.append(option("recall",side,"Отозвать отряд"))
	for other in Roster.COUNT:
		if other == side or not active(s,other):
			continue
		var name: String = s.Factions.NAMES[other]
		if s.factions.enemies(side,other):
			list.append(option("peace",other,"Заключить мир · " + name))
			if not marching:
				var city := Roster.city(other)
				list.append(option("siege" if city else "assault",other,("Осада · " if city else "Разгромить · ") + name))
		elif allied(side,other):
			list.append(option("break",other,"Расторгнуть союз · " + name))
		else:
			list.append(option("ally",other,"Оборонительный союз · " + name))
			list.append(option("war",other,"Объявить войну · " + name))
	if not marching:
		for kind in ["mine_claim","spring_claim"]:
			var owners: PackedInt32Array = s.mines.owners if kind == "mine_claim" else springs
			for i in owners.size():
				if owners[i] < 0 or s.factions.enemies(side,owners[i]):
					list.append(option(kind,i,"Занять · " + target_name(s,kind,i)))
	list.append(option("resign",side,"Сложить полномочия"))
	return list

func act(w, id: String) -> String:
	# A visible button may outlive a treaty, a surrender or even a change of hero.
	if not options(w).any(func(item): return item.id == id):
		return "Решение больше недоступно."
	var s = w.society
	var side: int = s.factions.hero
	var kind := id.get_slice("/",0)
	var target := id.get_slice("/",1).to_int()
	if kind=="trade_pact":
		return w.crossing.siege.settlement.terms.sign_trade(w)
	if kind=="region_ally":
		return w.crossing.siege.settlement.terms.ally(w,target)
	if kind=="region_break":
		w.crossing.siege.settlement.terms.dissolve(w)
		return "Военный союз распущен."
	if kind=="ransom":
		if w.crossing.siege.settlement.terms.buy_back(w,0,target):
			return "Пленник возвращается домой."
		return "Не хватает серебра. В казне должно остаться 500."
	if kind=="region_war":
		return w.crossing.siege.settlement.disputes.declare(w,true)
	if kind=="region_peace":
		return w.crossing.siege.settlement.conclude_peace(w)
	if kind in ["war","peace","ally","break"]:
		return treaty(s,kind,side,target)
	if kind in MISSIONS:
		return march(s,side,kind,target,null)
	if kind == "recall":
		for g in s.campaigns.groups:
			if g.side == side and g.kind in MISSIONS and not g.back:
				s.campaigns.recall(s,g,"return")
		return "Отряд возвращается домой."
	if kind == "resign":
		leader = -1
		return "Совет принял твою отставку."
	if kind == "donate":
		if w.silver < 100:
			return "Не хватает серебра."
		w.silver -= 100
		earn(s,side,100)
		return "В казну внесено 100 серебра."
	if w.hero.rank < RANK:
		return "Нужен 21-й ранг культивации."
	if Roster.city(target):
		if w.town.city_at(w.hero_point) != target or w.silver < PATRONAGE:
			return "Посети свой город и принеси 1000 серебра."
		w.silver -= PATRONAGE
		earn(s,target,PATRONAGE)
	elif w.hero_point.distance_to(Roster.court(target)) > 25.0:
		return "Подойди ко двору секты на 25 м."
	elif kind == "found":
		if w.silver < FOUNDATION or w.admission.pending() or s.hero_oath.serving():
			return "Нужно 1500 серебра, без службы и открытого испытания."
		found(w,target)
	elif not w.admission.joined or w.admission.side() != target or merit(w,target) < MERITS:
		return "Нужны членство в секте и 100 заслуг."
	if Roster.city(target):
		s.families.politics.pledge.clear()
		s.families.politics.councils.erase(target)
	leader = target
	var report: String = "%s · ты теперь %s." % [s.Factions.NAMES[target],"лорд" if Roster.city(target) else "глава секты"]
	announce(s,report,target)
	return report

static func found(w, side: int) -> void:
	var s = w.society
	var b: Dictionary = s.economy.books[side]
	b.closed = false
	b.rebuilt = true
	b.unpaid = 0
	w.silver -= FOUNDATION
	s.economy.earn(side,FOUNDATION)
	var book: int = Admission.manuals(side)[0]
	w.admission.apply(book,side)
	w.admission.joined = true
	w.complete_admission()
	# New people keep distinct IDs and names. The original founders may still be alive.
	for i in 4:
		var p: Resident = s.new_traveler(Roster.court(side)+Vector2(6+i*2,6))
		p.admission.apply(book,side)
		p.admission.joined = true
		p.cultivation = Resident.Cultivation.new(12 if i == 0 else 6,1.0,false)
		p.cultivation.traits = p.traits
		p.cultivation.manual_levels[book] = p.cultivation.rank
		p.cultivation.select_manual(book)
		if side == Roster.BRANCHES:
			s.sect.admit(p)
		elif side == Roster.CRIMSON:
			s.Factions.admit(p)
		else:
			p.faction = StringName(s.Factions.NAMES[side])
			p.merits = Resident.Merits.new()
			p.office = &"disciple"
			p.tint = Roster.SECTS[side-Roster.CITY_COUNT].color
			p.role = "Ученик секты"
			p.task = &"sect"
		if i == 0:
			p.office = &"crimson_head" if side == Roster.CRIMSON else &"sect_head"
			p.role = "Наместник главы"
		s.add_person(p)

static func deployed(s, side: int) -> bool:
	for g in s.campaigns.groups:
		if g.side == side and g.kind in MISSIONS and not g.back and not g.ids.is_empty():
			return true
	return false

static func target_name(s, kind: String, index: int) -> String:
	match kind:
		"mine_claim": return Mines.TITLES[index]
		"spring_claim": return "Источник %d (%d, %d)" % [index+1,Springs.FALLS[index].x,Springs.FALLS[index].y]
	return s.Factions.NAMES[index]

static func objective(kind: String, index: int) -> Vector2:
	match kind:
		"mine_claim": return Mines.POINTS[index]
		# Use the dry gathering spot. The cascade itself can be inside the ridge margin.
		"spring_claim": return Springs.SPOTS[index]
		"siege": return Roster.CITIES[index].portal
	return Roster.court(index)

static func valid_mission(g: Dictionary) -> bool:
	if not g.get("target") is int or g.target < 0 or (g.success and not g.back):
		return false
	match g.kind:
		"mine_claim":
			if g.target >= Mines.POINTS.size():
				return false
		"spring_claim":
			if g.target >= Springs.FALLS.size():
				return false
		"siege":
			if not Roster.city(g.target) or g.side == g.target:
				return false
		"assault":
			if not Roster.sect(g.target) or g.side == g.target:
				return false
		_: return false
	return g.goal == objective(g.kind,g.target)

func contested(s, side: int, kind: String, target: int) -> bool:
	var owner := target
	if kind == "mine_claim":
		owner = s.mines.owners[target]
	elif kind == "spring_claim":
		owner = springs[target]
	return owner < 0 or (active(s,owner) and s.factions.enemies(side,owner))

static func guards(s, city: int, speaker: Resident) -> Array[Resident]:
	var team: Array[Resident] = []
	var limit := mini(4,s.guard_count(city)-1)
	for p: Resident in s.living:
		if team.size() >= limit:
			break
		if not p.paid_guard or p.home_city != city or p.task not in [&"idle",&""] or p == speaker or p.room >= 0 \
				or p.den_order >= 0 or p.guard_defending or p.oath.serving() or p.contract_city >= 0 \
				or p.rival != null or p.injury().severity != 0 or (p.cultivation != null and p.cultivation.breaking_through()):
			continue
		team.append(p)
	return team

func march(s, side: int, kind: String, target: int, speaker: Resident) -> String:
	if deployed(s,side) or not contested(s,side,kind,target):
		return "Цель больше недоступна."
	var team: Array[Resident] = guards(s,side,speaker) if Roster.city(side) else s.campaigns.volunteers(s,side,4,speaker)
	if team.size() < 2:
		return "Нужны два свободных бойца. Один стражник остаётся в городе."
	var city := target if kind == "siege" else (side if Roster.city(side) else 0)
	s.campaigns.issue(s,kind,side,city,objective(kind,target),team,2.0,target)
	if not deployed(s,side):
		return "Казна не может оплатить поход."
	return "Отряд в пути · %s. Удерживайте цель без противников три часа." % target_name(s,kind,target)

func council(s) -> void:
	# Factions facing the same enemy form defensive pacts. The player's council
	# never signs on its own.
	for a in Roster.COUNT:
		if a == leader or not active(s,a):
			continue
		for b in range(a+1,Roster.COUNT):
			if b == leader or not active(s,b) or allied(a,b) or s.factions.enemies(a,b):
				continue
			for foe in Roster.COUNT:
				if s.factions.enemies(a,foe) and s.factions.enemies(b,foe):
					treaty(s,"ally",a,b)
					return

func daily(s, day: int, speaker: Resident) -> void:
	for owner in springs:
		if owner >= 0:
			earn(s,owner,YIELD)
	if day > 0 and day % 10 == 0:
		council(s)
	# Stagger orders to avoid emptying all garrisons at dawn.
	if day < 5 or day % 5 != 0:
		return
	var turn := floori(day/5.0)-1
	var side := turn % Roster.COUNT
	if side == leader or not active(s,side) or deployed(s,side):
		return
	var foes := []
	for id in Roster.COUNT:
		if s.factions.enemies(side,id) and active(s,id):
			foes.append(id)
	var round_id := floori(turn/float(Roster.COUNT)) + side
	if not foes.is_empty() and round_id % 3 != 0:
		var enemy: int = foes[round_id % foes.size()]
		if round_id % 3 == 1 and s.mines.owners.has(enemy):
			march(s,side,"mine_claim",s.mines.owners.find(enemy),speaker)
		else:
			march(s,side,"siege" if Roster.city(enemy) else "assault",enemy,speaker)
		return
	var home: Vector2 = Roster.CITIES[side].portal if Roster.city(side) else Roster.court(side)
	var best := -1
	for site in springs.size():
		if not contested(s,side,"spring_claim",site):
			continue
		if best < 0 or home.distance_to(Springs.FALLS[site]) < home.distance_to(Springs.FALLS[best]):
			best = site
	if best >= 0:
		march(s,side,"spring_claim",best,speaker)

func advance(s, g: Dictionary, speaker: Resident) -> void:
	if s.now >= g.until or g.ids.size() < 2 or not contested(s,g.side,g.kind,g.target):
		s.campaigns.recall(s,g,"retreat")
		return
	var present := 0
	for id in g.ids:
		var p: Resident = s.all_people[id]
		if p == speaker or p.rival != null:
			continue
		if p.point.distance_to(g.goal) > 9.0:
			if p.path.is_empty():
				s.campaigns.travel(s,p,g)
			continue
		present += 1
		if not p.path.is_empty() and p.path[-1] == g.goal:
			p.path.clear()
			p.path_index = 0
	if present < 2 or (s.factions.enemies(g.side,s.factions.hero) and s.hero_body.distance_to(g.goal) <= 14.0) \
			or s.closest_wildlife_person(g.goal,14.0,func(p: Resident):
				return p.room < 0 and (p.paid_guard or Roster.sect_id(p.faction) >= 0) and s.factions.enemies(g.side,s.Factions.of(p))) != null:
		g.erase("claim_since")
		return
	if not g.has("claim_since"):
		g.claim_since = float(s.now)
		return
	if s.now - g.claim_since < s.DAY / 8.0:
		return
	var report: String = "%s · %s" % [s.Factions.NAMES[g.side],target_name(s,g.kind,g.target)]
	match g.kind:
		"mine_claim":
			s.mines.owners[g.target] = g.side
			report += " · шахта захвачена."
		"spring_claim":
			springs[g.target] = g.side
			report += " · источник занят."
		"siege":
			var tribute := floori(s.treasuries[g.target]/3.0)
			s.treasuries[g.target] -= tribute
			earn(s,g.side,tribute)
			s.factions.set_war(g.side,g.target,false)
			report += " · город сдался и выплатил %d серебра. Заключён мир." % tribute
		"assault":
			var members: Array[Resident] = []
			for p: Resident in s.living:
				if s.Factions.of(p) == g.target:
					members.append(p)
			s.economy.disband(s,g.target,members)
			report += " · обитель разорена."
	g.success = true
	s.news_recorded.emit(report,s.all_people[g.ids[0]],g.target if g.kind == "siege" else -1)
	s.campaigns.recall(s,g,"return")
