extends RefCounted

const NAME:="Братство свободных душ"
var camp:=Vector2.INF
var leader:=""
var founded:=-1
var members:=[]
var events:=[]
var next_hunt:=0

# Provincial founders have household lines and study partners from world creation.
# No relatives are inferred for migrants from a matching display name.
static func circle(a,p) -> Dictionary:
	var links:={}
	if p.id>=a.founders or p.has("soul_uid"):return links
	for other in a.people:
		if other.id>=a.founders:break
		if other.id==p.id or other.has("soul_uid"):continue
		var relation:=""
		if other.id%a.FAMILY.size()==p.id%a.FAMILY.size() and not links.has("род"):
			relation="род"
		elif other.home==p.home:
			if other.id==(p.id ^ 1):relation="друг"
			elif other.role in ["Глава","Старейшина","Мастер марионеток","Лорд","Староста"] and other.cultivation.rank>p.cultivation.rank:
				relation="наставник"
		if relation!="":links[relation]={"uid":other.uid,"name":other.name}
	return links

static func crane_circle(s,p) -> Dictionary:
	var links:={}
	var id:int=p.social_id
	var teacher:int=s.abodes.pupils.get(id,-2)
	for other in s.all_people:
		if other==p or other.uid=="":continue
		var link:={"uid":other.uid,"name":other.person_name}
		if other.social_id==teacher:links["наставник"]=link
		if not links.has("род") and s.families.kin(p.person_name,other.person_name):links["род"]=link
		if not links.has("друг") and s.ties.score(id,other.social_id)>=s.ties.FRIEND:links["друг"]=link
	if teacher==-1:links["наставник"]={"uid":s.families.hero_uid(),"name":s.families.hero_name}
	return links

func gather(a,y) -> void:
	var eligible:=[]
	for v in y.rogues:
		if v.memory.fragments==3 and v.level>=11 and a.land.contains(v.point) and v.intent!="месть":
			eligible.append(v)
	if founded<0:
		if eligible.size()<3:return
		var first:Dictionary=eligible[0]
		for v in eligible:
			if v.level>first.level:first=v
		if first.level<21:return
		camp=first.shelter
		for v in eligible:v.shelter=camp
		var present:=[]
		for v in eligible:
			if camp.distance_to(v.point)<=15:present.append(v)
		if present.size()<3 or not present.has(first):return
		founded=a.day
		leader=first.body.key
		events.append([a.day,"основание",leader])
	if leader=="":return
	for v in eligible:
		v.shelter=camp
		if not members.has(v.body.key) and camp.distance_to(v.point)<=15:
			members.append(v.body.key)
			events.append([a.day,"вступление",v.body.key])

func leave(y,key:String,day:int) -> void:
	members.erase(key)
	if leader!=key:return
	leader=""
	var best:=0
	for v in y.rogues:
		if members.has(v.body.key) and v.level>best:
			best=v.level
			leader=v.body.key
	events.append([day,"преемник" if leader!="" else "распад",leader])

func hunt(a,y) -> void:
	if a.day<next_hunt or not y.teacher(a,"Мастер марионеток"):return
	var target:={}
	for v in y.rogues:
		var r:Dictionary=y.freedom.lives[v.body.key]
		if a.day-r.start<12 or not a.land.contains(v.point) or a.day<r.get("safe",0):continue
		# A fugitive has to be spotted first. Moving targets leave more traces.
		if a.day%7!=posmod(hash(v.body.key),7):continue
		var chance:=25 if v.intent=="культивация" else 60
		if members.has(v.body.key):chance=85
		if posmod(hash([a.day,v.body.key,"след"]),100)>=chance:continue
		if target.is_empty() or v.level>target.level:target=v
	if target.is_empty():return
	var pick:=-1
	for id in y.students:
		var m:Dictionary=y.students[id]
		var p=a.people[id]
		if not y.idle(a,p) or not m.order.is_empty() or m.due>=0 or p.cultivation.injured or y.transfers.reserved(id):continue
		if not m.cargo.is_empty() or p.cultivation.rank<11 or p.cultivation.rank+6<target.level:continue
		if pick<0 or a.people[pick].cultivation.rank<p.cultivation.rank:pick=id
	if pick<0:return
	y.depart(y.students[pick],a.day,"беглец",y.point,target.point,target.body.key)
	next_hunt=a.day+(9 if y.council.war else 14)
	y.freedom.lives[target.body.key].safe=a.day+45
	events.append([a.day,"розыск",target.body.key,a.people[pick].uid])

func intercept(a,y,p,m,t) -> void:
	for v in y.rogues:
		if v.body.key!=t.target or v.point.distance_to(t.dest)>30:continue
		var c=p.cultivation
		var party:=[v]
		if members.has(t.target):
			for ally in y.rogues:
				if ally!=v and members.has(ally.body.key) and ally.point.distance_to(v.point)<30:party.append(ally)
		events.append([a.day,"схватка",t.target,p.uid,party.size()])
		var support:float=y.council.guard_power(y,a,v.point)
		var result:="отступление"
		for turn in 8:
			var power:float=c.attack()
			if m.puppet.get("awake",false) and m.puppet.danger==0:power+=y.ThreadArt.attack(m.puppet)
			y.freedom.absorb(v,maxf(10,power-25*v.level-support*0.25))
			if v.hp<=0:
				y.freedom.destroy(y,v,a.day)
				m.merit+=15
				p.merits=m.merit
				result="уничтожение"
				break
			for ally in party:
				c.take_qi_damage(maxf(10,y.freedom.strength(ally)-c.absorption()))
				if c.hp<=0:
					events.append([a.day,"гибель ловца",t.target,p.uid])
					a.kill(p,"защита беглецов",v.point,"puppet/"+ally.body.key,ally.body.name)
					var uid:String=p.get("soul_uid",p.uid)
					if p.life.death_day==a.day and ally.body.get("killer","")==uid and ally.memory.fragments==3:
						y.freedom.pursue(ally,a.day)
						y.freedom.verdict(ally,uid,a.day)
					y.stats.rogue_kills+=1
					return
			if c.qi<0.2*c.max_qi():break
		events.append([a.day,result,t.target,p.uid])
		break
	y.depart(m,a.day,"домой",t.dest,y.point,-1)

func report() -> Dictionary:
	var r:={"founded":founded,"members":members.size(),"leader":leader,"hunts":0,"battles":0,"defended":0,"lost":0,"hunters_lost":0}
	for e in events:
		match e[1]:
			"розыск":r.hunts+=1
			"схватка":
				r.battles+=1
				if e[4]>1:r.defended+=1
			"уничтожение":r.lost+=1
			"гибель ловца":r.hunters_lost+=1
	return r

func save_state() -> Dictionary:
	return {"camp":camp,"leader":leader,"members":members,"founded":founded,"events":events,"next_hunt":next_hunt}.duplicate(true)

func restore(data:Dictionary,lives:Dictionary,day:int) -> bool:
	for k in save_state():
		if typeof(get(k))!=typeof(data.get(k)):return false
	if data.founded>day or data.founded< -1 or (data.founded>=0)!=data.camp.is_finite():return false
	if not data.members.is_empty() and (data.founded<0 or not data.members.has(data.leader)):return false
	if data.members.is_empty() and data.leader!="":return false
	for key in data.members:
		if data.members.count(key)!=1 or lives.get(key,{}).get("end")!=-1:return false
	var copy:=data.duplicate(true)
	for k in save_state():set(k,copy[k])
	return true
