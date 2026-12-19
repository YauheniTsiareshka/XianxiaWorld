extends RefCounted

const R = preload("res://town_resident.gd")
const Roster = preload("res://crane_settlements.gd")
const Politics = preload("res://clan_politics.gd")

static func status(sim) -> String:
	var s=sim.society
	var f=s.families
	var politics: Politics=f.politics
	var rows:=PackedStringArray()
	var city: int=s.town.city_at(sim.hero_point)
	var own: String=f.clan_of(f.hero_name)
	rows.append("Городские советы · следующий через %d дн." % (Politics.SEASON-s.last_day%Politics.SEASON))
	rows.append("Для смены лорда нужны два местных клана и перевес в 10 очков на двух советах подряд. Союзники могут отдать свой голос одному претенденту.")
	if city<0:
		rows.append("Войди в город, чтобы увидеть расстановку сил.")
	for id in Roster.CITY_COUNT:
		var lord: R=s.office_holder(id,&"lord")
		var title: String=lord.person_name if lord!=null else "место свободно"
		if s.factions.rule.leader==id:
			title="герой · наместник "+title
		rows.append("\n%s · %s" % [R.Town.CITY_NAMES[id],title])
		if politics.councils.has(id):
			rows.append(politics.councils[id].report)
		if id!=city and s.factions.rule.leader!=id:
			continue
		if s.factions.rule.leader==id:
			rows.append("Ты правишь этим городом. При мятеже защищай наместника. Наёмники могут напасть на тебя в городе.")
		for plan in f.schemes.plans.values():
			if plan.city==id and (plan.clan==own or plan.revealed) and s.last_day-plan.day<=Politics.SEASON:
				rows.append("%s · %s"%[plan.clan,plan.note])
				if plan.state=="active" and not plan.team.is_empty():
					var names:=PackedStringArray()
					for unit in plan.team:
						names.append(s.all_people[unit].person_name)
					var left:=maxi(0,plan.day+f.schemes.LIMIT-s.last_day)
					rows.append("  %s · %s · осталось %d дн."%[", ".join(names),"бой начался" if plan.started else "в пути",left])
		if id!=city:
			continue
		if f.clans.has(own) and f.houses.books[own].city==city:
			rows.append("Заговоры · одно действие рода за сезон. В кошельке %d серебра."%sim.silver)
			rows.append("Клевета · −20 очков сопернику. Подкуп · чужой голос твоему кандидату. Обман могут раскрыть.")
			rows.append("Для переворота нужны кандидат и хотя бы один свободный боец рода. Срок мятежа или заказа — три дня. При провале заказа залог получит семейная казна.")
			if not f.schemes.can_act(s,own):
				rows.append("Род уже выбрал действие. Дождись нового сезона и завершения текущего дела.")
		var poll:=politics.ballot(s,id,lord)
		rows.append("Прогноз · голосующих кланов %d" % poll.voters)
		for entry in poll.entries.values():
			var role: String=entry.clan if entry.clan!="" else "без клана"
			var supporters: String=" · "+", ".join(entry.backers) if not entry.backers.is_empty() else ""
			rows.append("  %s (%s) · %d очк. · собственный вес %d%s" % [entry.get("title",entry.person.person_name),role,entry.total,entry.weight,supporters])
		if s.factions.hero==id:
			rows.append("Можно поддержать один клан до ближайшего совета. Поддержка даёт +15 его кандидату.")
	rows.append("\nОтношения кланов · союз от +40, вражда от −40")
	rows.append("Династический брак даёт +45, пока супруги вместе. Дар в 100 серебра из личного кошелька даёт +20 раз в сезон каждой паре кланов.")
	var shown:=false
	for a: String in f.clans:
		for b: String in f.clans:
			if a>=b:
				continue
			var r:=politics.record(a,b)
			var married: bool=politics.marriages.get(a,{}).has(b)
			if not married and r.is_empty() and own not in [a,b]:
				continue
			var value:=politics.score(a,b)
			var details:=" · брак" if married else ""
			if not r.is_empty():
				details+=" · "+r.reason+" (день %d)" % (r.day+1)
			rows.append("%s и %s · %s (%+d)%s" % [a,b,Politics.state(value),value,details])
			shown=true
	if not shown:
		rows.append("Между кланами пока нет известных связей.")
	return "\n".join(rows)

static func actions(sim) -> Array:
	var result:=[]
	var s=sim.society
	var f=s.families
	var politics: Politics=f.politics
	var city: int=s.town.city_at(sim.hero_point)
	if city<0 or sim.life_ended() or sim.hero.hp<=0 or sim.hero.breaking_through():
		return result
	var own: String=f.clan_of(f.hero_name)
	var local: Dictionary=f.houses.succession_scores(s,city)
	for clan: String in local:
		if s.factions.hero==city and not politics.backed(s,city,clan):
			result.append(["vote"+clan,"Поддержать клан %s на ближайшем совете" % clan])
		if own==clan or not f.clans.has(own) or sim.silver<Politics.GIFT or politics.score(own,clan)>=100:
			continue
		var day: int=s.last_day
		var gift: int=politics.record(own,clan).get("gift",-1)
		if gift<day-day%Politics.SEASON:
			result.append(["gift"+clan,"Передать клану %s 100 серебра · отношения +20" % clan])
	for option in f.schemes.options(s,city,own,sim.silver):
		result.append([option.id,option.label])
	if politics.pledge.get("city")==city:
		result.append(["cancel","Отозвать поддержку"])
	return result

static func act(sim,id: String) -> String:
	if not actions(sim).any(func(pair):return pair[0]==id):
		return "Действие недоступно."
	var s=sim.society
	var f=s.families
	var politics: Politics=f.politics
	if id.begins_with("plot/"):
		var house: String=f.clan_of(f.hero_name)
		for choice in f.schemes.options(s,s.town.city_at(sim.hero_point),house,sim.silver):
			if choice.id==id:
				return f.schemes.stage(s,house,choice,sim)
		return "Замысел уже недоступен."
	var clan:=id.substr(4)
	if id=="cancel":
		politics.pledge.clear()
		return "Поддержка отозвана."
	if id.begins_with("vote"):
		politics.pledge={"clan":clan,"hero":f.hero_name,"day":s.last_day,"city":s.factions.hero}
		return "На ближайшем совете ты поддержишь клан "+clan
	var own: String=f.clan_of(f.hero_name)
	sim.silver-=Politics.GIFT
	f.houses.deposit(f.houses.books[clan],Politics.GIFT)
	politics.change(s,own,clan,20,"дар от "+f.hero_name)
	politics.record(own,clan).gift=s.last_day
	return "Клан %s получил 100 серебра. Отношения %+d." % [clan,politics.score(own,clan)]
