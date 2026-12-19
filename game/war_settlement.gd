extends RefCounted

const Town = preload("res://region17_town.gd")
const Land = preload("res://winter_land.gd")
const OCCUPATION_DAYS := 10
const LOSS_THRESHOLD := 50
const NEGOTIATION_DAYS := 3

# Indexed by the occupied city. The occupation belongs to a school, not the
# carrier. Its payments are independent of whether the convoy survives.
var occupied := [{},{}]
var tribute := [0,0]
var council := -1
var terms := preload("res://regional_treaties.gd").new()
var disputes := preload("res://regional_disputes.gd").new()
var processed := -1

func occupy(siege, city: int, school: int, name: String) -> void:
	occupied[city]={"school":school,"name":name,"start":siege.clock,"paid":0}
	siege.events.append([siege.clock,"occupy",city,school,name])

func liberate(sim,city: int) -> void:
	if occupied[city].is_empty():
		return
	var siege=sim.crossing.siege
	siege.events.append([siege.clock,"release",city,occupied[city].school])
	sim.record_world_event(siege.TARGET[city]+" · оккупация завершена.")
	occupied[city]={}

func collect(sim,north) -> void:
	var link=sim.crossing
	var siege=link.siege
	var s=sim.society
	for city in 2:
		var post: Dictionary=occupied[city]
		if post.is_empty():
			continue
		var school: int=post.school
		if (city==0 and north.accounts[school].living==0) or (city==1 and s.economy.books[school].closed):
			liberate(sim,city)
			continue
		var due := mini(OCCUPATION_DAYS,floori(siege.clock-post.start))
		while post.paid<due:
			var account: Dictionary=north.accounts[link.GATES]
			var balance: int=s.treasuries[0] if city==0 else account.silver
			var amount := floori(balance/20.0)
			post.paid+=1
			if amount<=0:
				continue
			if city==0:
				s.treasuries[0]-=amount
				north.accounts[school].silver+=amount
			else:
				account.silver-=amount
				s.economy.earn(school,amount)
				s.economy.books[school].city_tribute+=amount
			tribute[city]+=amount
			siege.events.append([siege.clock,"tribute",city,amount,school])
		if post.paid>=OCCUPATION_DAYS:
			liberate(sim,city)

func status(sim) -> String:
	var link=sim.crossing
	var war: bool=sim.relations.hostile(Town.REGION,Land.ID)
	var text := "Журавль и Вечная Зима · "+("война" if war else "мир")
	if not war:
		text+=disputes.status(floori(link.siege.clock))
	if war and council>=0:
		text+=" · идут переговоры"
	for city in 2:
		var post: Dictionary=occupied[city]
		if not post.is_empty():
			text+="\n%s под властью %s · осталось %d сут."%[link.siege.TARGET[city],post.name,OCCUPATION_DAYS-post.paid]
	if tribute[0]+tribute[1]>0:
		text+="\nПолучено дани · Журавль %d · Вечная Зима %d"%[tribute[1],tribute[0]]
	return text+terms.status(link)

func update(sim,north) -> bool:
	var link=sim.crossing
	var siege=link.siege
	var day := floori(siege.clock)
	var new_day := day!=processed
	if new_day:
		processed=day
		terms.free_prisoners(sim,false)
		if sim.relations.hostile(Town.REGION,Land.ID):
			siege.issue_trophies(sim,north)
		else:
			terms.restitute(sim)
			if disputes.peace_day>=0:
				terms.cooperation(sim,north,day)
				terms.plot(sim,day)
	if not sim.relations.hostile(Town.REGION,Land.ID):
		liberate(sim,0)
		liberate(sim,1)
		return disputes.tick(sim,north,new_day)
	if new_day:
		var losses: Array=link.border.losses
		if day>=60 and mini(losses[0]-disputes.baseline[0],losses[1]-disputes.baseline[1])>=LOSS_THRESHOLD:
			if council<0:
				council=day
				siege.events.append([siege.clock,"talks",-1,losses.duplicate()])
				sim.record_world_event("После тяжёлых потерь Журавль и Вечная Зима начали переговоры о мире.")
			elif day>=council+NEGOTIATION_DAYS and sim.society.factions.rule.leader<0:
				conclude_peace(sim)
				return false
	if not occupied[0].is_empty() or not occupied[1].is_empty():
		collect(sim,north)
	return true

func conclude_peace(sim) -> String:
	if not sim.relations.hostile(Town.REGION,Land.ID):
		return "Мир уже заключён."
	var link=sim.crossing
	var north=sim.provinces[Land.ID]
	sim.relations.set_hostile(Town.REGION,Land.ID,false)
	link.siege.clock=sim.elapsed/sim.SECONDS_PER_DAY
	council=-1
	disputes.start_peace(link)
	terms.peace(sim)
	liberate(sim,0)
	liberate(sim,1)
	link.siege.events.append([link.siege.clock,"peace",-1])
	link.siege.update(sim,north,false)
	link.border.contacts.clear()
	link.border.response.tick(sim,north,false)
	link.control.next=sim.elapsed
	link.control.tick(sim,north,link,false)
	link.campaign.reports.clear()
	link.campaign.pending.clear()
	link.campaign.overdue.clear()
	link.campaign.alarms.clear()
	for id in link.campaign.jobs:
		var job: Dictionary=link.campaign.jobs[id]
		if job.kind=="civil":
			continue
		job.erase("observed")
		job.threat=0
		if link.passages.has(id):
			link.turn_back(id,north.day)
		elif job.kind=="ward":
			job.stay=mini(job.stay,maxi(0,north.day-job.depart-job.walk))
	var message := "Область Журавля и Вечная Зима заключили мир. Походы прекращены. Обе стороны требуют возврата мануалов и артефактов со складов."
	sim.record_world_event(message)
	return message

func save_state() -> Dictionary:
	return {"terms":terms.save_state(),"disputes":disputes.save_state(),"occupied":occupied.duplicate(true),"tribute":tribute.duplicate(),"council":council,"processed":processed}

func restore(data: Variant,north,clock: float) -> bool:
	if not data is Dictionary or not data.get("council") is int or not data.get("processed") is int:
		return false
	if data.council < -1 or data.council>data.processed or data.processed>floori(clock):
		return false
	for k in ["occupied","tribute"]:
		if not data.get(k) is Array or data[k].size()!=2:
			return false
	for city in 2:
		var post: Variant=data.occupied[city]
		if not data.tribute[city] is int or data.tribute[city]<0 or not post is Dictionary:
			return false
		if post.is_empty():
			continue
		if not post.get("start") is float or not is_finite(post.start) or post.start<0 or post.start>clock or not post.get("paid") is int or post.paid<0 or post.paid>=OCCUPATION_DAYS:
			return false
		if not post.get("school") is int or not post.get("name") is String:
			return false
		if city==0:
			if post.school<0 or post.school>=north.land.sites.size() or north.land.sites[post.school].kind!="секта":
				return false
		elif not Town.Roster.sect(post.school):
			return false
	if data.has("terms") and not terms.restore(data.terms):
		return false
	if data.has("disputes") and not disputes.restore(data.disputes,floori(clock)):
		return false
	occupied=data.occupied.duplicate(true)
	tribute=data.tribute.duplicate()
	council=data.council
	processed=data.processed
	return true
