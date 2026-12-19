extends "res://tests/check_clan_politics.gd"

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	setup_clans()
	sim.silver=1500
	var paid:=citizen(sim.hero_point,41)
	paid.personality="Расчётливый"
	var initial:=sim.save_state()
	for scenario in [bribe,refusal,rumor,contract,teleport_chase,timeout,unrelated_death,rebellion,defeat]:
		if not sim.restore_state(bytes_to_var(var_to_bytes(initial))):
			check(false,"scenario baseline")
			break
		scenario.call()
	if not failed:
		print("PASS: plots, bribery, refusal, escrow, unrelated death, NPC revolt, suppression, government and reload")
	quit(int(failed))

func reload_world() -> bool:
	return sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state())))

func order(kind: String,target: int) -> bool:
	var id:="plot/"+kind+"/"+str(target)
	var actions:=Council.actions(sim)
	if not actions.any(func(pair):return pair[0]==id):
		check(false,"missing "+id+" in "+str(actions))
		return false
	var note:=Council.act(sim,id)
	check(sim.society.families.schemes.plans.has(hero_house),"commit "+note)
	return sim.society.families.schemes.plans.has(hero_house)

func bribe() -> void:
	var s:=sim.society
	var p:=s.all_people[rival_id]
	p.personality="Расчётливый"
	var before:=p.silver
	var own:=sim.silver
	if not order("bribe",rival_id): return
	Council.act(sim,"plot/bribe/"+str(rival_id))
	check(sim.silver==own-150 and p.silver==before+150,"bribe moves once")
	check(reload_world(),"reload bribe")
	s=sim.society
	var poll:=s.families.politics.ballot(s,0,s.all_people[lord_id])
	check(poll.entries[hero_house].backers.size()==2 and poll.entries[rival].backers.is_empty(),"one clan vote redirected")
	tick(s.last_day+15)
	check(s.families.schemes.plans[hero_house].state=="done","consumed on council")

func refusal() -> void:
	var s:=sim.society
	s.all_people[rival_id].personality="Верный"
	if not order("bribe",rival_id): return
	check(sim.silver==1500 and s.families.schemes.plans[hero_house].revealed,"loyal candidate rejects bribe")
	check(s.families.politics.score(hero_house,rival)==-25,"exposure")

func rumor() -> void:
	var s:=sim.society
	var lord:=s.all_people[lord_id]
	var prior: int=s.families.politics.ballot(s,0,lord).entries[rival].total
	while posmod(hash([s.rng.seed,hero_house,rival_id,s.last_day]),100)<45:
		s.rng.seed+=1
	if not order("slander",rival_id): return
	check(sim.silver==1440 and s.families.politics.ballot(s,0,lord).entries[rival].total==prior-20,"slander is temporary and personal")
	s.families.schemes.after_council(s,s.last_day+15)
	check(s.families.politics.ballot(s,0,lord).entries[rival].total==prior,"reputation restored")

func contract() -> void:
	if not order("contract",lord_id): return
	check(sim.silver==1100 and reload_world(),"escrow and live contract")
	var s:=sim.society
	var jobs:=s.families.schemes
	var plan: Dictionary=jobs.plans[hero_house]
	var agent:=s.all_people[plan.team[0]]
	var lord:=s.all_people[lord_id]
	var prior:=agent.silver
	check(Council.status(sim).contains(agent.person_name),"agent visible in council")
	check(jobs.engage(s,agent) and not agent.path.is_empty() and lord.alive,"assassin walks to lord")
	for i in 200:
		s.move_person(agent,0.25)
		agent.room=s.town.building_at(agent.point,0.0)
		if agent.room==lord.room and agent.point.distance_to(lord.point)<3:
			break
	check(agent.room==lord.room and agent.point.distance_to(lord.point)<3,"can enter palace")
	lord.cultivation.hp=1
	lord.cultivation.qi=0
	s.npc_attack=Callable()
	s.now+=4
	jobs.engage(s,agent)
	check(not lord.alive and agent.silver==prior+400 and plan.state=="done","killer earns reward through combat")
	check(jobs.fighters.is_empty() and reload_world(),"payment persistent")
	s=sim.society
	s.families.schemes.daily(s,s.last_day+1)
	check(s.office_holder(0,&"lord")!=null,"successor selected")

func teleport_chase() -> void:
	if not order("contract",lord_id): return
	var s:=sim.society
	var jobs:=s.families.schemes
	var plan: Dictionary=jobs.plans[hero_house]
	var agent:=s.all_people[plan.team[0]]
	var lord:=s.all_people[lord_id]
	var escaped:=false
	for step in 240:
		sim.elapsed+=0.25
		s.now=sim.elapsed
		sim.advance_resident_fights()
		if plan.state!="active": break
		s.move_person(agent,0.25)
		agent.room=s.town.building_at(agent.point,0.0)
		jobs.engage(s,agent)
		jobs.engage(s,lord)
		if lord.point.distance_to(s.office_position(lord.home_room))>5.0:
			escaped=true
			check(lord.room==s.town.building_at(lord.point,0.0),"room follows teleport")
	check(escaped and plan.state=="done","pursuit after escape with actual combat abilities")

func timeout() -> void:
	if not order("contract",lord_id): return
	var s:=sim.society
	var b: Dictionary=s.families.houses.books[hero_house]
	var before: int=b.silver
	var corrupt:=s.families.save_state()
	corrupt.schemes.plans[hero_house].team=[lord_id]
	check(not s.Families.new().restore(corrupt,s.all_people,s.last_day),"target cannot be killer")
	for i in 2:
		s.families.schemes.daily(s,s.last_day+3)
	check(b.silver==before+400 and s.families.schemes.fighters.is_empty(),"expired escrow returned exactly once")
	check(reload_world(),"refund persisted")

func unrelated_death() -> void:
	if not order("contract",rival_id): return
	var s:=sim.society
	var b: Dictionary=s.families.houses.books[hero_house]
	var before: int=b.silver
	var agent:=s.all_people[s.families.schemes.plans[hero_house].team[0]]
	var purse:=agent.silver
	s.damage_person(s.all_people[rival_id],1e9,true,false,"зверь")
	check(b.silver==before+400 and agent.silver==purse,"other killer gets no contract reward")

func rebel() -> bool:
	var s:=sim.society
	var f:=s.families
	var b: Dictionary=f.houses.books[rival]
	f.houses.deposit(b,350)
	f.politics.change(s,rival,ruling,-60,"Вражда")
	var before: int=b.silver
	tick(s.last_day+1)
	var plan: Dictionary=f.schemes.plans.get(rival,{})
	check(plan.get("kind")=="coup" and b.silver==before-300,"NPC finances its own uprising")
	return plan.get("kind")=="coup"

func rebellion() -> void:
	if not rebel(): return
	check(reload_world(),"save during uprising")
	var s:=sim.society
	var jobs:=s.families.schemes
	var plan: Dictionary=jobs.plans[rival]
	var chief:=s.all_people[plan.team[0]]
	var lord:=s.all_people[lord_id]
	var guard:=citizen(chief.point+Vector2.RIGHT,12)
	guard.paid_guard=true
	s.npc_attack=Callable()
	check(jobs.engage(s,guard),"guard intercepts rebels")
	guard.paid_guard=false
	s.damage_person(lord,1e9,false,false,"мятеж",chief.point,null,chief)
	check(s.office_holder(0,&"lord")==chief and jobs.fighters.is_empty(),"rebels take office")
	check(reload_world(),"load after armed succession")

func defeat() -> void:
	if not rebel(): return
	var s:=sim.society
	var jobs:=s.families.schemes
	var chief:=s.all_people[jobs.plans[rival].team[0]]
	var lord:=s.all_people[lord_id]
	s.damage_person(chief,1e9,false,false,"подавление мятежа",lord.point,null,lord)
	check(jobs.plans[rival].state=="failed" and jobs.fighters.is_empty() and s.office_holder(0,&"lord")==lord,"leader's death ends revolt")
