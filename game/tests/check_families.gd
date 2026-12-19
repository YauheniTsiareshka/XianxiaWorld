extends "res://tests/check_hundred_days.gd"

const Y := Sim.Life.YEAR
const R = Sim.TownResident
const View = preload("res://world_view.gd")
const Chat = preload("res://town_conversation.gd")
var initial: Dictionary

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	player()
	grandchildren()
	ordinary()
	if not failed:
		print("PASS: marriage, kinship, children, adulthood, clans, inheritance, succession, saves")
	quit(1 if failed else 0)

func tick(day: int) -> void:
	sim.elapsed = (day+0.25)*sim.SECONDS_PER_DAY
	sim.society.now = sim.elapsed
	sim.society.last_day = day
	sim.society.families.daily(sim.society,day)

func adult(city: int, skip: R = null) -> R:
	for p in sim.residents:
		if p.home_city == city and p.office == &"" and p != skip and p.role == "Горожанин":
			p.life.birth_day = -22*Y
			p.begin_cultivation(0)
			return p
	return null

func player() -> void:
	var p := adult(1)
	var family := sim.society.families
	sim.hero.learn_manual(0)
	sim.hero_point = p.point
	p.memory.visits = 3
	p.memory.first_day = 1
	p.memory.last_day = 3
	check(family.hero_action(sim,p).is_empty(),"No marriage at 16")
	sim.hero_life.birth_day = -20*Y
	var dialogue := Chat.new()
	dialogue.simulation = sim
	root.add_child(dialogue)
	check(dialogue.start(p),"Talk to spouse")
	var option := dialogue.choices.find_custom(func(o): return o.size() > 2 and o[2] == &"family")
	check(option >= 0,"Marriage available")
	if option >= 0:
		dialogue.choose(option)
	dialogue.free()
	check(family.partner(family.hero_name) == p.person_name,"Marriage")
	check(family.propose(sim,p,family.hero_action(sim,p)),"Plan birth")
	check(family.hero_action(sim,p).is_empty(),"One due date")
	tick(Y-1)
	check(family.home.is_empty(),"No early birth")
	tick(Y)
	check(family.home.size() == 1,"One child")
	if family.home.is_empty():
		return
	var child: R = family.home.values()[0]
	var key := child.person_name
	check(child.life.age(Y)==0 and not sim.residents.has(child),"Newborn at home")
	check(family.related(key,p.person_name),"Family relation")
	check(sim.restore_state(sim.save_state()),"Save with child")
	family = sim.society.families
	tick(19*Y-1)
	check(family.heir(sim.society.last_day)==null,"No underage heir")
	tick(19*Y)
	check(family.heir(sim.society.last_day)!=null,"Adult heir")
	if family.heir(sim.society.last_day)==null:
		return
	check(family.clans.has(family.clan_of(key)),"Recognised clan")
	sim.silver = 333
	sim.scrolls[1] = 2
	sim.hero_life.goods[3] = 4
	sim.hero.pills[0] = 2
	family.home[key].silver = 77
	family.home[key].scrolls[1] = 1
	family.home[key].life.goods[3] = 3
	family.home[key].breakthrough_pills[0] = 1
	var before := sim.elapsed
	sim.end_life(true)
	var view := View.new()
	view.simulation = sim
	view.show_title_menu = false
	view.persistence_enabled = false
	root.add_child(view)
	view.show_life_summary()
	check(view.succession_button.visible,"Offer succession")
	view.continue_dynasty(&"inherit")
	check(not sim.life_ended() and not sim.succeed_hero() and sim.elapsed == before,"Keep world")
	check(sim.silver == 410 and sim.scrolls[1] == 3 and sim.hero_life.goods[3] == 7 and sim.hero.pills[0] == 3,"Inherited once")
	check(sim.society.families.hero_name == key and sim.hero_life.age(19*Y) == 18,"Real child")
	view.free()
	check(sim.restore_state(sim.save_state()),"Save second generation")
	check(sim.society.families.hero_name == key and sim.silver == 410,"Reload dynasty")

func grandchildren() -> void:
	check(sim.restore_state(initial),"Reset grandchild")
	var s := sim.society
	var spouse := adult(1)
	sim.hero_life.birth_day = -20*Y
	sim.hero_point = spouse.point
	spouse.memory.visits = 3
	spouse.memory.first_day = 1
	spouse.memory.last_day = 3
	var family := s.families
	for i in 2:
		check(family.propose(sim,spouse,family.hero_action(sim,spouse)),"Create dynasty")
	tick(Y)
	var oldest: R = family.home.values()[0]
	var mate := adult(1,spouse)
	mate.room = -1
	mate.on_trip = false
	tick(23*Y)
	check(family.partner(oldest.person_name)!="","Adult heir found a spouse")
	tick(24*Y)
	check(family.lineage.size()==2,"Grandchild born")
	tick(42*Y)
	var grandchild: R = family.home[family.lineage[1]]
	sim.hero.learn_manual(0)
	s.abodes.act(sim,"will"+grandchild.person_name)
	check(family.heir(s.last_day)==grandchild,"Named heir takes precedence")
	check(sim.restore_state(sim.save_state()),"Will survives save and load")
	s=sim.society
	family=s.families
	check(family.heir(s.last_day).person_name==grandchild.person_name,"Will still valid")
	oldest=family.home[family.lineage[0]]
	family.named_heir=""
	oldest.life.birth_day = s.last_day - oldest.life.years(oldest.cultivation)*Y
	tick(42*Y+1)
	var next := family.heir(s.last_day)
	check(next != null and next != oldest and next.life.age(s.last_day)==18,"Next living generation")
	check(sim.restore_state(sim.save_state()),"Save surviving grandchild")
	sim.end_life()
	check(sim.succeed_hero() and sim.society.families.hero_name == next.person_name,"Continue with grandchild")
	check(sim.restore_state(sim.save_state()),"Load third generation")

func ordinary() -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var a := adult(1)
	var b := adult(1,a)
	check(s.families.marry(s,a.person_name,b.person_name,1),"Local couple")
	check(not s.families.marry(s,b.person_name,a.person_name,1),"No double marriage")
	tick(Y)
	tick(4*Y)
	var siblings: Array = s.families.unions[0].kids
	if siblings.size() != 2:
		check(false,"Two children")
		return
	check(s.families.related(siblings[0],siblings[1]),"Siblings")
	a.silver = 721
	a.scrolls[2] = 2
	a.life.goods[3] = 1
	a.cultivation.hp = 0
	var body := s.finish_death(a,false,"старость",null,null,false)
	check(body.silver == 0 and body.scrolls[2] == 0 and body.longevity[3] == 0 and s.families.home[siblings[0]].silver == 721,"Estate goes to oldest")
	check(sim.restore_state(sim.save_state()),"Save inheritance")
	s = sim.society
	tick(19*Y)
	check(not s.families.home.has(siblings[0]) and s.families.home.has(siblings[1]),"One adulthood")
	var heir := s.living[-1]
	check(heir.person_name == siblings[0] and heir.silver == 721 and heir.life.goods[3] == 1 and heir.scrolls[2] == 2,"Keep estate at adulthood")
	check(sim.restore_state(sim.save_state()),"Save NPC adulthood")
	var damaged := sim.save_state()
	damaged.region.society.families.unions[0].kids[1] = siblings[0]
	check(not sim.restore_state(damaged),"Reject duplicate child")
