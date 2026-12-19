extends "res://tests/check_clan_households.gd"

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s:=sim.society
	var t:=s.ties
	var goals:=t.goals
	var p:=citizen(s.town.portals[0],12)
	var q:=citizen(p.point+Vector2.RIGHT,16)
	p.personality="Верный"
	q.silver=500
	var a:=p.social_id
	var b:=q.social_id
	goals.daily(s,1)
	var g: Dictionary=goals.profiles[a]
	g.aim=goals.WEALTH
	g.target=250
	t.remember(a,b,0,85,"Друг")
	t.remember(b,a,0,80,"Друг")
	s.abodes.pupils[a]=b
	s.abodes.wills[b]=a
	for day in range(1,31):
		check(not goals.compare(s,p,q,day),"loyal friend")
	check(g.envy==100 and t.description(s,p).contains(q.person_name),"envy is visible")
	p.personality="Расчётливый"
	for day in range(31,160):
		if goals.compare(s,p,q,day): break
	check(goals.stats.betrayals==1 and t.hostile(b,a) and not t.close(s,a,b),"betrayal destroys trust")
	check(not s.abodes.pupils.has(a) and not s.abodes.wills.has(b),"mentoring and inheritance")
	var until: int=goals.profiles[b].disgraced
	check(goals.influence(q,until-1)==goals.influence(q,until)-6,"temporary scandal")
	p.silver=250
	goals.daily(s,2)
	check(g.wins==1,"new goal")
	g.aim=goals.POWER
	g.target=0
	for id in goals.profiles:
		if id!=a:
			goals.profiles[id].aim=goals.WEALTH
			goals.profiles[id].target=500
	check(s.office_candidate(0,&"lord")==p,"office ambition")
	var data:=goals.save_state()
	check(goals.restore(data,s),"goal round trip")
	data.profiles[a].rival=a
	check(not goals.restore(data,s),"no self rivalry")
	if not failed: print("PASS: ambition, envy, betrayal, reprieve, succession and restore")
	quit(int(failed))
