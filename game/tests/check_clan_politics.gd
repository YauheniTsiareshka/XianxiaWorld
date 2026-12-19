extends "res://tests/check_clan_households.gd"

const Council = preload("res://clan_council_panel.gd")
const FIRST_COUNCIL := 19*Y
var ruling: String
var rival: String
var hero_house: String
var rival_id: int
var lord_id: int
var kids: Array=[]

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	setup_clans()
	var saved:=sim.save_state()
	for scenario in [diplomacy,alliance,contest,witness,dynastic_hero]:
		check(sim.restore_state(bytes_to_var(var_to_bytes(saved))),"council save")
		scenario.call()
	await layout()
	if not failed:
		print("PASS: diplomacy, dynastic marriage, city vote, transfer, rivalry, witness, UI and reload")
	quit(int(failed))

func layout() -> void:
	var panel:=PathMenu.new()
	root.add_child(panel)
	for screen in [Vector2i(1280,720),Vector2i(1040,790),Vector2i(960,540)]:
		root.size=screen
		root.content_scale_size=screen
		panel.present(sim)
		panel.open_tab(3)
		for frame in 6:
			await process_frame
		check(Rect2(Vector2.ZERO,panel.size).encloses(panel.book.get_rect()),"council fits "+str(screen))
		panel.hide()
	panel.free()

func setup_clans() -> void:
	var s:=sim.society
	var f:=s.families
	var lord:=s.office_holder(0,&"lord")
	lord_id=lord.social_id
	sim.hero_point=s.town.portals[0]
	sim.hero_life.birth_day=-22*Y
	sim.hero=C.new(5)
	sim.silver=300
	s.factions.hero=0
	var challenger:=citizen(sim.hero_point,35)
	rival_id=challenger.social_id
	for founder in [lord.person_name,challenger.person_name,f.hero_name]:
		var spouse:=citizen(sim.hero_point,31 if founder==challenger.person_name else 2)
		check(f.marry(s,founder,spouse.person_name,0),"marriage")
		f.spouses[founder].due=Y
	ruling=f.clan_of(lord.person_name)
	rival=f.clan_of(challenger.person_name)
	hero_house=f.clan_of(f.hero_name)
	tick(Y)
	for i in 2:
		kids.append(f.unions[i].kids[0])
	tick(FIRST_COUNCIL)
	check(f.clans.has(rival) and f.clans.has(ruling) and f.clans.has(hero_house),"three clans")
	check(f.politics.councils[0].claim==rival and s.office_holder(0,&"lord")==lord,"first challenge retains lord")

func diplomacy() -> void:
	var s:=sim.society
	var f:=s.families
	var pol:=f.politics
	var panel:=PathMenu.new()
	root.add_child(panel)
	panel.present(sim)
	panel.open_tab(3)
	check(panel.text.text.contains(rival) and panel.text.text.contains(s.all_people[rival_id].person_name),"candidate preview")
	panel.choose("vote"+rival)
	check(pol.backed(s,0,rival),"player support")
	panel.choose("vote"+ruling)
	check(not pol.backed(s,0,rival) and pol.backed(s,0,ruling),"one vote")
	var balance: int=f.houses.books[rival].silver
	var pocket:=sim.silver
	panel.choose("gift"+rival)
	panel.choose("gift"+rival)
	panel.free()
	check(sim.silver==pocket-100 and f.houses.books[rival].silver==balance+100 and pol.score(rival,hero_house)==20,"gift paid once")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"gift and vote restored")
	s=sim.society
	pol=s.families.politics
	Council.act(sim,"gift"+rival)
	check(sim.silver==pocket-100 and pol.backed(s,0,ruling),"no replay")
	s.factions.rule.leader=0
	tick(FIRST_COUNCIL+15)
	check(pol.pledge.is_empty() and s.office_holder(0,&"lord").social_id==lord_id,"new ruler needs a separate challenge")
	var bad:=s.families.save_state()
	bad.politics.councils[0].claim="Fake clan"
	check(not s.Families.new().restore(bad,s.all_people,s.last_day),"reject unknown claimant")

func heirs() -> Array:
	var result:=[]
	var s:=sim.society
	for key in kids:
		var p: R=s.living.filter(func(q):return q.person_name==key)[0]
		p.home_city=0
		p.room=-1
		p.point=s.town.portals[0]
		p.on_trip=false
		result.append(p)
	return result

func dynastic_hero() -> void:
	var s:=sim.society
	var f:=s.families
	var spouse: R=heirs()[0]
	sim.end_life(true)
	check(sim.succeed_hero(),"play as grown heir")
	sim.hero_point=spouse.point
	spouse.memory.visits=3
	var offer:=f.hero_action(sim,spouse)
	check(offer.contains("династический") and f.propose(sim,spouse,offer),"hero arranges marriage in dialogue")
	check(f.politics.score(hero_house,ruling)==45 and f.clan_of(f.hero_name)==hero_house,"player house preserved")

func alliance() -> void:
	var s:=sim.society
	var f:=s.families
	var pair:=heirs()
	var pol:=f.politics
	pol.change(s,rival,ruling,20,"Примирение")
	var matches:=pol.match_couples(s,s.last_day)
	check(matches.has(0) and f.partner(kids[0])==kids[1],"automatic dynastic marriage")
	check(f.clan_of(kids[0])==ruling and f.clan_of(kids[1])==rival and pol.score(rival,ruling)==45,"symmetric marriage bonus")
	check(s.ties.clan_ally(s,s.all_people[rival_id],lord_id),"allied clans protect against beasts")
	var poll:=pol.ballot(s,0,s.all_people[lord_id])
	var backers:=0
	for entry in poll.entries.values():
		backers+=entry.backers.size()
	check(backers==3 and poll.winner.backers.size()==2,"one vote per house")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"reload marriage")
	s=sim.society
	f=s.families
	pol=f.politics
	check(pol.score(ruling,rival)==45,"marriage derived once")
	tick(FIRST_COUNCIL+15)
	check(s.office_holder(0,&"lord").social_id==lord_id and pol.councils[0].claim=="","alliance stops challenge")
	f.close_marriage(kids[0])
	check(pol.score(rival,ruling)==0,"widowhood ends bonus")
	pol.change(s,ruling,rival,-50,"Вражда")
	check(not f.marry(s,kids[0],kids[1],0),"feud blocks marriage")

func contest() -> void:
	var s:=sim.society
	var pol:=s.families.politics
	var old:=s.all_people[lord_id]
	var next:=s.all_people[rival_id]
	var money: int=s.treasuries[0]
	var purse:=old.silver
	pol.season(s,s.last_day)
	check(s.office_holder(0,&"lord")==old,"no second vote on same day")
	s.last_day+=15
	pol.meet(s,0,s.last_day)
	check(s.office_holder(0,&"lord")==next and old.alive and old.office==&"" and old.home_city==0,"peaceful transfer")
	check(old.silver==purse and s.treasuries[0]==money and old.room<0,"no confiscation or duplicate ruler")
	check(pol.score(ruling,rival)<=-40,"rivalry becomes feud")
	sim.elapsed=(s.last_day+0.25)*sim.SECONDS_PER_DAY
	s.now=sim.elapsed
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"reload transferred office")
	s=sim.society
	check(s.office_holder(0,&"lord").social_id==rival_id and s.families.politics.councils[0].changed==s.last_day,"office and first-year protection persist")

func witness() -> void:
	var s:=sim.society
	var f:=s.families
	var p:=heirs()
	var victim: R=p[0]
	var murderer: R=p[1]
	var observer:=s.all_people[lord_id]
	victim.point=sim.crossing.RUIN
	murderer.point=victim.point+Vector2.RIGHT
	observer.point=victim.point+Vector2.LEFT
	observer.room=-1
	s.sync_bodies()
	s.ties.help(s,victim.social_id,murderer.social_id,"Спасение")
	check(f.politics.score(ruling,rival)==-5,"rescue improves relations")
	s.ties.death(s,victim,murderer,false)
	check(f.politics.score(ruling,rival)<=-40,"witness creates clan feud")
