extends SceneTree

const Generator=preload("res://world_generator.gd")
const Sim=preload("res://world_simulation.gd")
const R=Sim.TownResident
const Chat=preload("res://town_conversation.gd")
var w := Sim.new()
var failed := false

func check(ok: bool,reason: String) -> void:
	if not ok:
		failed=true
		printerr("FAIL: ",reason)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	w.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := w.save_state()
	for scenario in [loans,revenge,hero_feud,aid,rescue,medicine,meetings]:
		check(w.restore_state(initial),"reset")
		scenario.call()
	if not failed:
		print("PASS: temperament, friendship, loans, dialogue, memories, witnesses, revenge, rescue, protection and persistence")
	quit(int(failed))

func person(offset: float,character: String) -> R:
	var p=w.society.new_traveler(w.crossing.RUIN+Vector2.RIGHT*offset)
	p.task=&"idle"
	p.home_city=0
	p.personality=character
	p.silver=180
	w.society.add_person(p)
	return p

func reload_world() -> bool:
	return w.restore_state(bytes_to_var(var_to_bytes(w.save_state())))

func loans() -> void:
	var p=person(0,"Общительный")
	var q=person(2,"Осторожный")
	var s=w.society
	var ties=s.ties
	var a: int=p.social_id
	var b: int=q.social_id
	q.silver=10
	for day in range(1,5):
		s.last_day=day
		ties.daily(s,day)
		ties.talk(s,a,b,day)
	check(ties.score(a,b)==40 and ties.score(b,a)==28,"one talk per day, trust at different rates")
	check(ties.loans.has(b) and p.silver==130 and q.silver==60,"friends spontaneously lend")
	check(not ties.loan(s,b,a),"one debt")
	w.elapsed=4.5*w.SECONDS_PER_DAY
	s.now=w.elapsed
	check(reload_world(),"restoring actual loan")
	s=w.society
	ties=s.ties
	p=s.all_people[a]
	q=s.all_people[b]
	s.last_day=11
	ties.daily(s,11)
	check(not ties.loans.has(b) and p.silver==180 and q.silver==10,"loan repaid in person")
	q.silver=0
	check(ties.loan(s,b,a),"next loan")
	q.silver=0 # Spent the borrowed cash before the deadline.
	s.last_day=19
	ties.daily(s,19)
	check(ties.loans[b].late,"overdue")
	var before: int=ties.score(a,b)
	s.last_day=20
	ties.daily(s,20)
	check(ties.score(a,b)>=before,"no repeated penalties")
	s.finish_death(q,false,"старость",null,null,false)
	check(not ties.loans.has(b),"no loan after death")

func revenge() -> void:
	var friend=person(0,"Верный")
	var victim=person(1,"Общительный")
	var stranger=person(2,"Прямой")
	var far=person(100,"Верный")
	var killer=person(1.5,"Жадный")
	var s=w.society
	var ties=s.ties
	var id: int=friend.social_id
	var foe: int=killer.social_id
	for witness in [friend,far]:
		ties.remember(witness.social_id,victim.social_id,0,50,"Друг")
	s.damage_person(victim,100000,false,false,"засада",killer.point,null,killer)
	check(ties.hostile(id,foe) and ties.get_bond(id,foe).get("vow")==victim.person_name,"witness recognises killer")
	check(not ties.hostile(stranger.social_id,foe) and not ties.hostile(far.social_id,foe),"no collective or remote revenge")
	check(reload_world(),"vengeance persists")
	s=w.society
	friend=s.all_people[id]
	killer=s.all_people[foe]
	killer.mortal_health=1
	check(s.ties.engage(s,friend) and not killer.alive,"avenger attacks through real combat")
	check(not s.ties.hostile(id,foe) and s.ties.get_bond(id,foe).vow.is_empty(),"revenge complete")
	check(reload_world(),"save after revenge")

func hero_feud() -> void:
	var friend=person(0,"Верный")
	var victim=person(1,"Общительный")
	w.hero_point=friend.point
	var s=w.society
	s.sync_bodies()
	s.ties.remember(friend.social_id,victim.social_id,0,60,"Близкий друг")
	s.damage_person(victim,10,false,true,"арена",w.hero_point,null,null,true)
	check(not w.hostile_to_hero(victim),"duel does not create enemies")
	s.damage_person(victim,20000,false,false,"удар",w.hero_point,null,null,true)
	check(w.hostile_to_hero(friend),"hero recognised by witness")
	s.ties.retire(s,-1,true)
	check(not w.hostile_to_hero(friend),"new hero not blamed")

func aid() -> void:
	var defender=person(0,"Верный")
	var friend=person(1,"Общительный")
	var bandit=person(1.4,"Жадный")
	var s=w.society
	var ties=s.ties
	ties.help(s,defender.social_id,friend.social_id,"Спасение")
	check(ties.protect(s,friend.social_id,bandit.point)==defender,"friend protects from nearby beasts")
	s.damage_person(friend,1,false,false,"налёт",bandit.point,null,bandit)
	bandit.mortal_health=1
	check(ties.engage(s,defender) and not bandit.alive,"friend comes to aid")
	check(not ties.get_bond(defender.social_id,friend.social_id).favor and not ties.get_bond(friend.social_id,defender.social_id).favor,"reciprocal rescue clears favour")

func rescue() -> void:
	var p=person(0,"Осторожный")
	var beast=w.wildlife._beasts.values()[0]
	p.point=beast.point+Vector2.RIGHT
	beast.target=p
	w.hero_point=beast.point
	w.region_damage({"id":beast.id,"type":beast.kind},1e8)
	var ties=w.society.ties
	check(ties.get_bond(p.social_id,-1).get("favor",false) and p.memory.visits>0,"beast rescue creates gratitude and contact")
	var money:=w.silver
	ties.act(w,p,"favor")
	ties.act(w,p,"favor")
	check(w.silver==money+50 and p.silver==130,"one favour only")

func medicine() -> void:
	var p=person(0,"Отзывчивый")
	var q=person(1,"Осторожный")
	p.medicines[0]=1
	q.injury().suffer(2)
	w.society.ties.daily(w.society,0)
	check(q.injury().severity==0 and p.medicines[0]==0 and q.medicines[0]==0,"kind stranger used a real pill")

func meetings() -> void:
	var p=person(0,"Общительный")
	w.hero_point=p.point
	w.silver=200
	var chat=Chat.new()
	chat.simulation=w
	root.add_child(chat)
	check(chat.start(p) and chat.personal.visible,"personal button")
	chat.personal.pressed.emit()
	check(chat.line.text.contains("Общительный"),"character shown")
	chat.choose(0)
	var ties=w.society.ties
	ties.act(w,p,"give")
	check(w.silver==150 and p.silver==230,"one gift daily")
	ties.act(w,p,"lend")
	ties.act(w,p,"forgive")
	check(w.silver==100 and p.silver==280 and not ties.loans.has(p.social_id),"forgiveness is not a second payment")
	chat.free()
	for i in 12:
		ties.remember(p.social_id,-1,0,1,"Помощь")
	check(ties.get_bond(p.social_id,-1).log.size()==ties.HISTORY,"memory capped")
	check(reload_world(),"reload contacts")
