extends "res://tests/check_clan_politics.gd"

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var fresh:=sim.save_state()
	setup_clans()
	sim.hero=C.new(21)
	sim.silver=4000
	var killer:=citizen(sim.hero_point+Vector2.RIGHT,41)
	killer.personality="Расчётливый"
	var rule:=sim.society.factions.rule
	rule.act(sim,"lead/0")
	check(rule.leader==0 and sim.silver==3000,"actual appointment")
	var initial:=sim.save_state()
	for scenario in [election,rumours,bribed_deputy,assassination,escape,revolt,defense]:
		if not sim.restore_state(bytes_to_var(var_to_bytes(initial))):
			check(false,"restore incumbent")
			break
		scenario.call()
	check(sim.restore_state(fresh),"reset world")
	independent_ruler()
	if not failed:
		print("PASS: hero council, slander, personal attack, escape, armed transfer, intervention, lockout and reload")
	quit(int(failed))

func independent_ruler() -> void:
	var s:=sim.society
	var f:=s.families
	sim.hero=C.new(21)
	sim.silver=1800
	sim.hero_point=s.town.portals[0]
	s.factions.hero=0
	s.factions.rule.act(sim,"lead/0")
	var head:=citizen(sim.hero_point,35)
	var spouse:=citizen(sim.hero_point,21)
	f.marry(s,head.person_name,spouse.person_name,0)
	tick(Y)
	tick(FIRST_COUNCIL)
	var clan:=f.clan_of(head.person_name)
	f.houses.deposit(f.houses.books[clan],300)
	s.ties.remember(head.social_id,-1,s.last_day,-75,"Личный враг")
	tick(s.last_day+1)
	var plan: Dictionary=f.schemes.plans.get(clan,{})
	check(f.clan_of(f.hero_name)=="" and plan.get("kind")=="coup","grudge against independent ruler")
	check(reload_world(),"save independent ruler")

func bribed_deputy() -> void:
	var s:=sim.society
	var f:=s.families
	var deputy:=s.all_people[lord_id]
	deputy.personality="Расчётливый"
	var before:=deputy.silver
	var purse:=sim.silver
	f.houses.deposit(f.houses.books[rival],150)
	var choices:=f.schemes.options(s,0,rival,150)
	for choice in choices:
		if choice.kind=="bribe" and choice.target==lord_id:
			f.schemes.stage(s,rival,choice)
			break
	var poll:=f.politics.ballot(s,0,deputy)
	check(deputy.silver==before+150 and sim.silver==purse,"deputy pockets the bribe")
	check(poll.entries[hero_house].backers.is_empty() and poll.entries[rival].backers.size()==2,"stolen support")

func reload_world() -> bool:
	return sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state())))

func election() -> void:
	var s:=sim.society
	var pol:=s.families.politics
	var poll:=pol.ballot(s,0,s.all_people[lord_id])
	check(poll.entries[hero_house].weight==41 and poll.entries[hero_house].person.social_id==lord_id,"hero replaces deputy on ballot")
	check(Council.status(sim).contains("(ты)"),"player sees government support")
	tick(s.last_day+15)
	check(pol.councils[0].claim==rival and pol.councils[0].lord==s.families.hero_name and s.factions.rule.leader==0,"first warning")
	check(reload_world(),"save after warning")
	s=sim.society
	tick(s.last_day+15)
	check(s.factions.rule.leader==-1 and s.factions.hero==0 and s.office_holder(0,&"lord").social_id==rival_id,"council removes ruler")
	check_lockout()

func check_lockout() -> void:
	check(reload_world(),"loss persists")
	var s:=sim.society
	var money:=sim.silver
	s.factions.rule.act(sim,"lead/0")
	check(s.factions.rule.leader==-1 and money==sim.silver and s.families.politics.remaining(0,s.last_day)==Y,"no immediate buyback")
	s.last_day+=Y
	s.factions.rule.act(sim,"lead/0")
	check(s.factions.rule.leader==0 and sim.silver==money-1000,"authority can be regained")

func rumours() -> void:
	var s:=sim.society
	var f:=s.families
	var before: int=f.politics.ballot(s,0,s.all_people[lord_id]).entries[hero_house].total
	f.houses.deposit(f.houses.books[rival],60)
	while posmod(hash([s.rng.seed,rival,lord_id,s.last_day+1]),100)<45:
		s.rng.seed+=1
	tick(s.last_day+1)
	var plan: Dictionary=f.schemes.plans.get(rival,{})
	check(plan.get("kind")=="slander" and plan.get("ruler")==f.hero_name,"AI targets ruling player")
	check(f.politics.ballot(s,0,s.all_people[lord_id]).entries[hero_house].total==before-20,"slander hurts player support")

func start_violence(coup: bool) -> bool:
	var s:=sim.society
	var f:=s.families
	if not coup:
		for p in s.living:
			if p.social_id!=rival_id and f.clan_of(p.person_name)==rival:
				p.point=s.town.portals[1]
	f.houses.deposit(f.houses.books[rival],400)
	f.politics.change(s,rival,hero_house,-70,"Вражда")
	tick(s.last_day+1)
	var plan: Dictionary=f.schemes.plans.get(rival,{})
	var kind:="coup" if coup else "contract"
	check(plan.get("kind")==kind and plan.get("ruler")==f.hero_name,"AI chooses "+kind+" got "+str(plan))
	return plan.get("kind")==kind

func assassination() -> void:
	if not start_violence(false): return
	check(reload_world(),"load personal order")
	var s:=sim.society
	var plan: Dictionary=s.families.schemes.plans[rival]
	var agent:=s.all_people[plan.team[0]]
	var money:=agent.silver
	var steward:=s.all_people[lord_id]
	sim.hero.hp=1
	sim.hero.qi=0
	for step in 120:
		sim.elapsed+=0.25
		s.now=sim.elapsed
		sim.advance_resident_fights()
		if plan.state!="active": break
		s.families.schemes.engage(s,agent)
		check(sim.hostile_to_hero(agent),"can fight back")
	check(plan.state=="done" and sim.hero.hp<=0 and agent.silver==money+400,"contract paid for actual lethal hit")
	check(s.factions.rule.leader==-1 and s.factions.hero==0 and s.office_holder(0,&"lord")==steward and steward.alive,"steward remains after assassination")

func escape() -> void:
	if not start_violence(false):return
	var s:=sim.society
	var plan: Dictionary=s.families.schemes.plans[rival]
	sim.hero_point=s.town.portals[1]
	s.families.schemes.engage(s,s.all_people[plan.team[0]])
	check(plan.state=="failed" and s.factions.rule.leader==0 and s.families.houses.books[rival].silver>=400,"escape saves ruler")

func revolt() -> void:
	if not start_violence(true):return
	check(reload_world(),"save active rebellion")
	var s:=sim.society
	var plan: Dictionary=s.families.schemes.plans[rival]
	var chief:=s.all_people[plan.team[0]]
	check(sim.hostile_to_hero(chief) and Council.status(sim).contains(chief.person_name),"player identifies rebels")
	sim.hero_point=s.town.portals[1]
	var lord:=s.all_people[lord_id]
	s.damage_person(lord,1e9,false,false,"мятеж",chief.point,null,chief)
	check(plan.state=="done" and s.office_holder(0,&"lord")==chief and s.factions.rule.leader==-1 and s.factions.hero==0,"overthrown while away")
	sim.hero_point=s.town.portals[0]
	check_lockout()

func defense() -> void:
	if not start_violence(true):return
	var s:=sim.society
	var plan: Dictionary=s.families.schemes.plans[rival]
	var chief:=s.all_people[plan.team[0]]
	sim.region_damage({"type":"person","person":chief},1e9)
	check(plan.state=="failed" and s.factions.rule.leader==0 and not chief.alive,"hero can suppress uprising")
