extends RefCounted

const Roster = preload("res://crane_settlements.gd")

const R = preload("res://town_resident.gd")
const C = R.Cultivation
const YEAR := R.Life.YEAR
const ADULT := 18
const MAX_CHILDREN := 2
const FIRST := "Странник"

# Names are permanent, including after a resident dies. A dependent belongs to
# the household OR to the region OR to the player, never to two inventories.
var hero_name := FIRST
var named_heir := ""
var unions: Array[Dictionary] = []
var home: Dictionary[String,R] = {}
var parents := {}
var spouses := {}
var clans := {}
var schemes := preload("res://clan_schemes.gd").new()
var politics := preload("res://clan_politics.gd").new()
var houses := preload("res://clan_households.gd").new()
var next_name := 1
# One branch stays in the family home. Its eldest can have descendants
# during a long-lived protagonist's lifetime.
var lineage := PackedStringArray()
var departed := {}
signal hero_inherits(estate: Dictionary)

func save_state() -> Dictionary:
	var children := []
	for p in home.values():
		children.append(p.save_state())
	return {"hero":hero_name,"unions":unions.duplicate(true),"home":children,"clans":clans.duplicate(),"houses":houses.books.duplicate(true),"politics":politics.save_state(),"schemes":schemes.save_state(),"next":next_name,"lineage":lineage.duplicate(),"departed":departed.duplicate(),"named_heir":named_heir}

func restore(data: Variant, people: Array, day: int) -> bool:
	if not data is Dictionary or not data.get("hero") is String or not data.get("unions") is Array \
			or not data.get("home") is Array or not data.get("clans") is Dictionary or not data.get("next") is int or data.next < 1:
		return false
	var known := {FIRST:true}
	home.clear()
	parents.clear()
	spouses.clear()
	unions.clear()
	for p in people:
		known[p.person_name] = true
	hero_name = data.hero
	next_name = data.next
	for u in data.unions.duplicate(true):
		if not u is Dictionary or not u.get("a") is String or not u.get("b") is String or u.a == u.b \
				or not u.get("kids") is Array or u.kids.size() > MAX_CHILDREN or not u.get("active") is bool \
				or not Roster.city(u.get("city")) or not u.get("since") is int or u.since > day or u.since < 0 \
				or not u.get("due") is int or u.due < -1 or not u.get("clan") is String or u.clan.is_empty():
			return false
		if not (u.city is int) or (u.due >= 0 and (not u.active or u.due <= u.since or u.kids.size() == MAX_CHILDREN)):
			return false
		if not known.has(u.a) or not known.has(u.b) or related(u.a,u.b):
			return false
		if u.active:
			if spouses.has(u.a) or spouses.has(u.b):
				return false
			spouses[u.a] = u
			spouses[u.b] = u
		for child in u.kids:
			if not child is String or child.is_empty() or child == FIRST or child in [u.a,u.b] or parents.has(child):
				return false
			parents[child] = u
			known[child] = true
		unions.append(u)
	if hero_name != FIRST and not parents.has(hero_name):
		return false
	for saved in data.home:
		var p := R.new("","","",Vector2.ZERO,0)
		if not saved is Dictionary or not p.restore_state(saved,day) or not p.alive or p.cultivation == null:
			return false
		var key := p.person_name
		if key == hero_name or not parents.has(key) or home.has(key) or people.any(func(other): return other.person_name == key):
			return false
		home[key] = p
	var line: Variant = data.get("lineage")
	if not line is PackedStringArray or not data.get("departed") is Dictionary:
		return false
	for key in line:
		if not parents.has(key) or line.count(key) != 1:
			return false
	lineage = line.duplicate()
	if not data.get("named_heir","") is String or (data.get("named_heir","")!="" and not lineage.has(data.named_heir)):
		return false
	named_heir=data.get("named_heir","")
	for key in data.departed:
		if (key != FIRST and not parents.has(key)) or home.has(key) or not data.departed[key] is int or data.departed[key] > day:
			return false
	departed = data.departed.duplicate()
	for key in data.clans:
		if not key is String or not data.clans[key] is int or data.clans[key] > day:
			return false
	if not houses.restore(data.get("houses",{}),unions,day):
		return false
	for clan in data.clans:
		if not houses.books.has(clan):
			return false
	clans = data.clans.duplicate()
	return politics.restore(data.get("politics",{}),self,day,known) and schemes.restore(data.get("schemes",{}),self,day,people)

func clan_of(who: String) -> String:
	return houses.affiliation.get(who,"")

func kin(a: String,b: String) -> bool:
	var clan := clan_of(a)
	if clan.is_empty() or a==b:
		return false
	if partner(a)==b or (clans.has(clan) and clan_of(b)==clan):
		return true
	if not parents.has(a) and not parents.has(b):
		return false
	return related(a,b)

func ancestors(who: String) -> Dictionary:
	var line := {who:true}
	var todo := [who]
	while not todo.is_empty():
		var pair: Dictionary = parents.get(todo.pop_back(),{})
		if not pair.is_empty():
			for relative in [pair.a,pair.b]:
				if not line.has(relative):
					line[relative] = true
					todo.append(relative)
	return line

func related(a: String, b: String) -> bool:
	var line := ancestors(a)
	for key in ancestors(b):
		if line.has(key):
			return true
	return false

func eligible(p: R, day: int) -> bool:
	return p.alive and p.life.age(day) >= ADULT and not spouses.has(p.person_name) and p.role != "Бандит" \
		and (p.home_city >= 0 or Roster.sect_id(p.faction) >= 0)

func marry(s, a: String, b: String, city: int) -> bool:
	if a.is_empty() or b.is_empty() or not Roster.city(city) or spouses.has(a) or spouses.has(b) or related(a,b):
		return false
	var clan := clan_of(a)
	if politics.score(clan,clan_of(b))<=politics.FEUD:
		return false
	if clan.is_empty():
		clan = clan_of(b)
	if clan.is_empty():
		clan = (b if a == hero_name else a).get_slice(" ",0) + " · " + str(unions.size()+1)
	var pair := {}
	if a==hero_name or b==hero_name:
		pair[hero_name]=-1
	for person in s.living:
		if person.person_name in [a,b]:
			pair[person.person_name]=person.social_id
	if pair.size()==2 and (s.ties.hostile(pair[a],pair[b]) or s.ties.hostile(pair[b],pair[a])):
		return false
	var u := {"a":a,"b":b,"city":city,"clan":clan,"since":s.last_day,"active":true,
		"due":-1 if a == hero_name else s.last_day + YEAR,"kids":[]}
	unions.append(u)
	houses.register(u)
	spouses[a] = u
	spouses[b] = u
	if pair.size()==2:
		s.ties.remember(pair[a],pair[b],s.last_day,45,"Свадьба")
		s.ties.remember(pair[b],pair[a],s.last_day,45,"Свадьба")
	politics.wedding(s,a,b)
	s.event_recorded.emit("Брак · %s и %s. Род %s." % [a,b,clan])
	return true

func partner(who: String) -> String:
	if not spouses.has(who):
		return ""
	var u: Dictionary = spouses[who]
	return u.b if u.a == who else u.a

func hero_action(sim, p: R) -> String:
	var day: int = sim.society.last_day
	if sim.hero_life.age(day) < ADULT or not p.alive or sim.hostile_to_hero(p) or p.memory.ferry == R.Memory.Ferry.OFFENDED:
		return ""
	if partner(hero_name) == p.person_name:
		var u: Dictionary = spouses[hero_name]
		if u.due < 0 and u.kids.size() < MAX_CHILDREN:
			return "Завести ребёнка · через год"
	elif not spouses.has(hero_name) and eligible(p,day) and p.memory.visits >= 3 and not related(hero_name,p.person_name):
		var a:=clan_of(hero_name)
		var b:=clan_of(p.person_name)
		if a!=b and clans.has(a) and clans.has(b):
			if politics.score(a,b)<=politics.FEUD:
				return ""
			return "Предложить династический брак · "+b
		return "Предложить брак"
	return ""

func propose(sim, p: R, expected: String) -> bool:
	if expected.is_empty() or expected != hero_action(sim,p) or sim.hero.hp <= 0 or not sim.residents.has(p) \
			or sim.hero_point.distance_to(p.point) > sim.TALK_RANGE:
		return false
	if not spouses.has(hero_name):
		return marry(sim.society,hero_name,p.person_name,city_for(p))
	spouses[hero_name].due = sim.society.last_day + YEAR
	sim.record_world_event("В семье ожидается ребёнок через год.")
	return true

static func city_for(p: R) -> int:
	return p.home_city if p.home_city >= 0 else (1 if p.faction == R.Town.CRIMSON_NAME else 0)

func daily(s, day: int) -> void:
	schemes.daily(s,day)
	var present := {}
	for p: R in s.living:
		present[p.person_name] = p
	for p in home.values():
		present[p.person_name] = p
	if day % 15 == 0:
		for key in lineage:
			if not home.has(key) or spouses.has(key) or home[key].life.age(day) < 22 or day >= home[key].life.last_day(home[key].cultivation):
				continue
			if unions.any(func(u): return u.a == key and not u.kids.is_empty()):
				continue
			var city: int = parents[key].city
			for p: R in s.living:
				if p.home_city == city and eligible(p,day) and not p.on_trip and p.rival == null and marry(s,key,p.person_name,city):
					break
		# One match per settlement per season. Respect local affiliation and proximity.
		var waiting := {}
		var matched := politics.match_couples(s,day)
		for p: R in s.living:
			if not eligible(p,day) or p.rival != null or p.on_trip or p.room >= 0:
				continue
			var side: int = s.Factions.of(p)
			if side < 0 or matched.has(side) or posmod(hash([p.person_name,day]),4) != 0:
				continue
			var other: R = waiting.get(side)
			if other != null and other.point.distance_to(p.point) <= 35.0 and marry(s,other.person_name,p.person_name,city_for(p)):
				matched[side] = true
			else:
				waiting[side] = p
	for u in unions:
		if not u.active or u.due < 0 or day < u.due:
			continue
		var other: R = present.get(u.b)
		if other == null or (u.a != hero_name and not present.has(u.a)):
			continue
		var first: C = s.hero_profile.call() if u.a == hero_name else present[u.a].cultivation
		var traits: C.Traits = first.traits if u.a == hero_name else present[u.a].traits
		birth(s,u,day,first,traits,other)
	for key in home.keys():
		var p := home[key]
		p.life.today = day
		if p.life.age(day) >= R.Life.START_AGE:
			p.practice(0.25,0.0)
		if p.life.age(day) < ADULT:
			continue
		var u: Dictionary = parents[key]
		if lineage.has(key) and day < p.life.last_day(p.cultivation):
			continue
		home.erase(key)
		if day >= p.life.last_day(p.cultivation):
			s.event_recorded.emit("%s умер от старости дома." % key)
			departed[key] = day
			present.erase(key)
			var estate := inventory(p)
			estate.name = key
			if not death(s,p,estate,true):
				hero_inherits.emit(estate)
			continue
		s.add_person(p,false)
		p.task = &"arrival"
		p.market_city = u.city
		p.last_income_at = s.now
		s.settle_arrival(p)
		present[key] = p
		s.event_recorded.emit("%s достиг совершеннолетия и начал самостоятельную жизнь." % key)
	if day % 15 == 0:
		var before:=clans.size()
		houses.season(s,day)
		if before!=clans.size():
			politics.rebuild(self)
		politics.season(s,day)
		schemes.after_council(s,day)

func birth(s,u: Dictionary,day: int,first: C,traits: C.Traits,other: R) -> void:
	var name := "%s %s · %d" % [u.clan.get_slice(" · ",0),s.GIVEN[next_name % s.GIVEN.size()],next_name]
	next_name += 1
	var child := R.new(name,"Горожанин","Вырос в семье %s." % u.clan,s.town.portals[u.city],next_name % 2)
	child.managed = true
	child.silver = 0
	var roll := name.hash()
	if roll % 4 != 0:
		child.traits.root = traits.root if roll % 2 == 0 else other.traits.root
	if (roll >> 4) % 4 != 0:
		child.traits.gift = other.traits.gift if (roll >> 4) % 2 == 0 else traits.gift
	var t1 := first.talent if first != null else 1.0
	var t2 := other.cultivation.talent if other.cultivation != null else 1.0
	child.cultivation = C.new(1,clampf((t1+t2)*0.5 + float(roll%21-10)*0.01,0.6,1.6))
	child.cultivation.traits = child.traits
	child.life.start_resident(name,child.cultivation,day)
	child.life.birth_day = day
	if (u.a == hero_name or lineage.has(u.a)) and not u.kids.any(func(k): return lineage.has(k)):
		lineage.append(name)
	u.kids.append(name)
	parents[name] = u
	houses.affiliation[name] = u.clan
	home[name] = child
	u.due = day + 3*YEAR if u.a != hero_name and u.kids.size() < MAX_CHILDREN else -1
	s.event_recorded.emit("В семье %s и %s родился ребёнок · %s." % [u.a,u.b,name])

func eligible_heirs(day: int) -> Array[R]:
	var result: Array[R]=[]
	for key in lineage:
		if not home.has(key) or not ancestors(key).has(hero_name):
			continue
		var p := home[key]
		if p.life.age(day) >= ADULT and day < p.life.last_day(p.cultivation):
			result.append(p)
	return result

func heir(day: int) -> R:
	var eligible:=eligible_heirs(day)
	for p in eligible:
		if p.person_name==named_heir:
			return p
	return eligible[0] if not eligible.is_empty() else null

# A successor is a different target even though both are played by the hero.
func hero_uid() -> String:
	return "hero" if hero_name==FIRST else "hero/"+hero_name

func succeed(p: R) -> void:
	named_heir=""
	politics.pledge.clear()
	departed[hero_name] = p.life.today
	close_marriage(hero_name)
	home.erase(p.person_name)
	hero_name = p.person_name

func close_marriage(who: String) -> void:
	var partner_name := partner(who)
	if partner_name.is_empty():
		return
	spouses[who].active = false
	spouses[who].due = -1
	spouses.erase(partner_name)
	spouses.erase(who)
	politics.rebuild(self)

static func inventory(p: R) -> Dictionary:
	var pills := p.breakthrough_pills.duplicate()
	if p.cultivation != null:
		for i in pills.size():
			pills[i] += p.cultivation.pills[i]
	return {"artifacts":p.artifacts.duplicate(),"silver":p.silver,"scrolls":p.scrolls.duplicate(),"pills":pills,"medicines":p.medicines.duplicate(),
		"wares":p.wares.duplicate(),"ore":p.ore.duplicate(),"beast_materials":p.beast_materials.duplicate(),"herbs":p.herbs.duplicate(),
		"spirit_herbs":p.spirit_herbs.duplicate(),"longevity":p.life.goods.duplicate()}

func death(s,p: R,body: Dictionary,natural: bool) -> bool:
	var key := p.person_name
	var spouse := partner(key)
	var clan := clan_of(key)
	close_marriage(key)
	if parents.has(key):
		departed[key] = s.last_day
	if not natural:
		return false
	var heirs := []
	for u in unions:
		if u.a == key or u.b == key:
			heirs.append_array(u.kids)
	if not spouse.is_empty():
		heirs.append(spouse)
	if clans.has(clan):
		for relative: R in s.living:
			if clan_of(relative.person_name) == clan:
				heirs.append(relative.person_name)
	for name in heirs:
		if name == key:
			continue
		var recipient: R = home.get(name)
		if recipient == null and name != hero_name:
			for living: R in s.living:
				if living.person_name == name:
					recipient = living
					break
			if recipient == null:
				continue
		if name == hero_name:
			hero_inherits.emit(body)
		else:
			s.credit_loot(recipient,body)
		s.event_recorded.emit("Наследство · %s → %s. Серебро · %d." % [key,name,body.silver])
		body.silver = 0
		p.silver = 0
		p.scrolls.fill(0)
		p.medicines.fill(0)
		p.herbs.fill(0)
		p.breakthrough_pills.fill(0)
		if p.cultivation != null:
			p.cultivation.pills.fill(0)
		for stack in s.LOOT_STACKS:
			body[stack].fill(0)
		return true
	return false

func description(who: String,day: int) -> String:
	var rows := PackedStringArray()
	var clan := clan_of(who)
	if not clan.is_empty():
		rows.append(("Клан " if clans.has(clan) else "Род ") + clan)
	if parents.has(who):
		rows.append("Родители · %s и %s" % [parents[who].a,parents[who].b])
	if spouses.has(who):
		rows.append("В браке с %s" % partner(who))
		if spouses[who].due >= 0:
			rows.append("До рождения · %d дн." % maxi(0,spouses[who].due-day))
	for u in unions:
		if who == u.a or who == u.b:
			for child in u.kids:
				var state := R.Life.year_text(home[child].life.age(day)) if home.has(child) else "взрослый"
				if departed.has(child):
					state = "скончался"
				rows.append("%s · %s" % [child,state])
	if who == hero_name:
		var next := heir(day)
		if next != null:
			rows.append("Наследник · " + next.person_name)
	return "\n".join(rows)
