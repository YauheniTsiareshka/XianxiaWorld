extends "res://tests/check_hundred_days.gd"

const PathMenu = preload("res://path_panel.gd")
const R = Sim.TownResident
const C = R.Cultivation
const Y = R.Life.YEAR

func citizen(point: Vector2,rank: int) -> R:
	var s:=sim.society
	var p:=s.new_traveler(point)
	p.home_city=0
	p.task=&"idle"
	p.cultivation=C.new(rank)
	p.cultivation.traits=p.traits
	p.silver=0
	s.add_person(p)
	p.life.birth_day=-23*Y
	return p

func tick(day: int) -> void:
	sim.elapsed=(day+0.25)*sim.SECONDS_PER_DAY
	sim.society.now=sim.elapsed
	sim.society.last_day=day
	sim.society.families.daily(sim.society,day)

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	family()
	school()
	aid_and_protection()
	if not failed:
		print("PASS: clan money, succession, archive, council, protection, UI, mentor limits, lessons, hostility and reload")
	quit(int(failed))

func family() -> void:
	var s:=sim.society
	var f:=s.families
	var h:=f.houses
	sim.hero=C.new(21)
	sim.hero_life.birth_day=-22*Y
	sim.hero_point=s.town.portals[0]
	sim.silver=125
	var p:=citizen(sim.hero_point+Vector2.RIGHT,11)
	p.silver=1200
	var id:=p.social_id
	check(f.marry(s,f.hero_name,p.person_name,0),"marriage")
	var clan:=f.clan_of(f.hero_name)
	var b: Dictionary=h.books[clan]
	var panel:=PathMenu.new()
	root.add_child(panel)
	panel.present(sim)
	panel.open_tab(2)
	check(panel.text.text.contains(clan) and panel.actions.get_child_count()>=2,"family tab")
	panel.choose("record")
	panel.choose("deposit")
	panel.free()
	check(sim.silver==25 and b.silver==100 and b.archive.get(2)==f.hero_name,"family deposits and book")
	sim.hero_point=s.town.portals[1]
	check(h.actions(sim).is_empty(),"no remote banking")
	sim.hero_point=s.town.portals[0]
	h.act(sim,"aid")
	check(sim.silver==100 and b.silver==25 and b.spent==75,"real funds only")
	f.spouses[f.hero_name].due=Y
	tick(15)
	check(p.silver==1100 and b.silver==125 and b.archive.get(1)==p.person_name,"seasonal contribution")
	check(p.cultivation.manual_levels[2]==1 and p.cultivation.active_manual==2,"NPC family study")
	h.act(sim,"study1")
	check(sim.hero.manual_levels[1]==1 and sim.hero.active_manual==2,"player studies without switching")
	sim.silver=20
	h.act(sim,"aid")
	check(sim.silver==100 and b.silver==45,"new season")
	sim.silver=5
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"reload")
	s=sim.society
	f=s.families
	h=f.houses
	p=s.all_people[id]
	b=h.books[clan]
	h.act(sim,"aid")
	h.season(s,15)
	check(sim.silver==5 and p.silver==1100 and b.silver==45,"no double aid or dues after load")
	var bad:=h.books.duplicate(true)
	bad[clan].silver+=1
	check(not h.get_script().new().restore(bad,f.unions,15),"reject fabricated balance")
	bad=h.books.duplicate(true)
	bad[clan].archive[2]="Unknown"
	check(not h.get_script().new().restore(bad,f.unions,15),"reject fabricated writer")
	tick(Y)
	var name: String=f.unions[0].kids[0]
	var child: R=f.home[name]
	tick(16*Y)
	check(child.cultivation.manual_levels[2]==0,"no infant training")
	tick(17*Y)
	check(child.cultivation.active_manual==2 and child.cultivation.manual_levels[2]==1,"inherited technique, no free mastery")
	tick(19*Y)
	check(f.clans.has(clan) and h.members(s)[clan].adults==3,"clan forms once")
	check(s.office_candidate(0,&"lord")==p,"local clan backs qualified candidate")
	p.contract_city=0
	check(s.office_candidate(0,&"lord")!=p,"clan cannot bypass office rules")
	p.contract_city=-1
	var before: int=b.silver
	sim.end_life(true)
	check(sim.succeed_hero(),"successor continues")
	check(f.hero_name==name and h.books[clan].silver==before and h.books[clan].archive.has(2),"archive and balance outlive author")
	check(h.members(s)[clan].head==p.person_name and h.members(s)[clan].adults==2,"living head replaces founder")
	check(s.ties.close(s,-1,id),"heir and parent are close")

func aid_and_protection() -> void:
	var s:=sim.society
	var f:=s.families
	var p:=citizen(s.town.portals[0],8)
	var parent: R=s.all_people.filter(func(q):return q.person_name==f.parents[f.hero_name].b)[0]
	check(f.marry(s,f.hero_name,p.person_name,0),"marriage into recognised clan")
	var b: Dictionary=f.houses.books[f.clan_of(p.person_name)]
	var before: int=b.silver+parent.silver
	tick(s.last_day+15)
	check(p.silver==100 and b.silver+parent.silver+p.silver==before,"NPC aid from actual funds")
	check(not f.related(p.person_name,parent.person_name) and s.ties.close(s,p.social_id,parent.social_id),"in-laws protected via clan")
	p.point=sim.crossing.RUIN
	parent.point=p.point+Vector2.RIGHT
	s.sync_bodies()
	var attacker:=citizen(p.point+Vector2.RIGHT*1.5,1)
	s.ties.attacked(s,parent.social_id,attacker.social_id)
	check(s.ties.hostile(p.social_id,attacker.social_id),"witness protects clan member")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"reload marriage after succession")

func school() -> void:
	var s:=sim.society
	var a:=s.abodes
	a.today=s.last_day
	sim.hero_point=sim.crossing.RUIN
	sim.hero=C.new(11)
	var first:=citizen(sim.hero_point,3)
	var second:=citizen(sim.hero_point,4)
	var third:=citizen(sim.hero_point,5)
	for p in [first,second,third]:
		a.act(sim,"pupil%d"%p.social_id)
	check(a.pupils.values().count(-1)==2 and not a.pupils.has(third.social_id),"capacity by realm")
	check(not a.can_join(s,-1,first.social_id,first.cultivation),"no apprenticeship cycle")
	a.act(sim,"teach%d"%first.social_id)
	var trust:=s.ties.score(first.social_id,-1)
	a.act(sim,"teach%d"%first.social_id)
	check(first.cultivation.active_manual==1 and trust>15 and s.ties.score(first.social_id,-1)==trust,"one lesson with mutual trust per day")
	a.act(sim,"free_%d"%first.social_id)
	check(not a.pupils.has(first.social_id),"release pupil")
	s.ties.remember(second.social_id,-1,s.last_day,-200,"Предательство")
	a.daily(s,s.last_day)
	check(not a.pupils.has(second.social_id),"personal enemies part ways")
	var master:=citizen(sim.hero_point,21)
	master.meditating=true
	var relative:=citizen(sim.hero_point,2)
	check(s.families.marry(s,master.person_name,relative.person_name,0),"NPC household")
	var day:=s.last_day+posmod(master.social_id-s.last_day,15)
	a.daily(s,day)
	check(a.pupils.get(relative.social_id)==master.social_id and relative.cultivation.manual_levels[2]==1,"NPC takes relative and passes knowledge")
	check(a.describe_school(s,master.social_id).contains(relative.person_name),"NPC names pupil")
	s.factions.hero=0
	a.act(sim,"master%d"%master.social_id)
	check(a.pupils.get(-1)==master.social_id,"player learns from NPC")
	a.act(sim,"study%d"%master.social_id)
	check(sim.hero.manual_levels[2]==1 and sim.hero.active_manual==1,"player keeps active technique")
	a.act(sim,"leave_master")
	check(not a.pupils.has(-1),"player leaves NPC mentor")
	var corrupted:=a.save_state()
	corrupted.pupils[master.social_id]=relative.social_id
	check(not a.get_script().new().restore(corrupted,s),"reject circular schools")
