extends RefCounted

# A village consigns surplus to one named carrier. Goods and proceeds
# exist in the manifest until arrival, robbery, loss or unloading.
const Road=preload("res://road_transport.gd")
const Portal=preload("res://portal_service.gd")
const Work=preload("res://regional_work.gd")
const Data=preload("res://world_data.gd")
const RESERVE:=24
const SHARE:=60
const WAGE:=6
const MODES:=["Пешком","Верхом","Полёт","Портал"]
const STATS:=["sales","income","lost","lost_cash","robbed","blocked","fees","escorts","flights","rides","reports","dividends","departures","crossings"]

static func open(v:Dictionary) -> void:
	if v.has("freight"):return
	var f:={"trip":{},"news":[],"fund":0,"partners":[],"horse":false,"next":0,"last":""}
	for k in STATS:f[k]=0
	v.freight=f

static func person(v:Dictionary,key:int) -> Dictionary:
	for p in v.members:
		if p.key==key:return p
	return {}

static func available(v:Dictionary,p:Dictionary,day:int) -> bool:
	return p.key not in [v.master,v.lord] and not p.student and not p.has("job") and not p.has("journey") and not p.has("hauling") and p.get("hurt",0)<=day and p.has("cultivation") and not p.cultivation.injured and not p.cultivation.breaking_through()

static func finance(v:Dictionary,day:int) -> void:
	var f:Dictionary=v.freight
	# Founders subscribe together. A solitary investor keeps their savings.
	for key in f.partners.duplicate():
		if person(v,key).is_empty():f.partners.erase(key)
	var willing:=[]
	for p in v.members:
		if p.key in f.partners or not available(v,p,day) or p.has("plan") or p.get("wallet",0)<2*SHARE:continue
		if posmod(hash([p.uid,day/10]),3)!=0:willing.append(p)
	if willing.size()+f.partners.size()<2:return
	for p in willing:
		if f.partners.size()>=6:break
		p.wallet-=SHARE
		f.fund+=SHARE
		f.partners.append(p.key)
	if not f.horse and f.fund>=Road.HORSE_PRICE:
		f.fund-=Road.HORSE_PRICE
		v.cash+=Road.HORSE_PRICE
		f.horse=true

static func same_goods(a:int,b:int) -> bool:
	return (a==Data.CRANE_REGION)==(b==Data.CRANE_REGION)

# Crane villages grow three named herbs. The other villages produce
# herbs, ore or timber. Timber has household buyers, not an alchemy slot.
static func slot(id:int,product:int) -> int:
	if id==Data.CRANE_REGION:return product
	return [1,-1,-2][product]

static func point(sim,id:int,index:int) -> Vector2:
	if index<0:return sim.migration.market(sim,id).desk
	return sim.migration.growth.areas[id].villages[index].point

static func title(sim,id:int,index:int) -> String:
	if index<0:return sim.migration.market(sim,id).name
	return sim.migration.growth.areas[id].villages[index].name

static func permitted(sim,origin:int,id:int,index:int) -> bool:
	var m=sim.migration
	if id!=origin and (not m.links[origin].has(id) or sim.relations.hostile(origin,id)):return false
	if index<0:return true
	var v:Dictionary=m.growth.areas[id].villages[index]
	return not v.owner and v.unsafe<=m.day and not v.members.is_empty()

# Only arrival code samples stocks, funds and current demand.
static func quote(sim,origin:int,product:int,id:int,index:int) -> Dictionary:
	var m=sim.migration
	var bid:=0
	var units:=0
	if permitted(sim,origin,id,index):
		if index<0:
			var shop=m.market(sim,id)
			var k:=slot(origin,product)
			if k>=-1:
				var count:int=shop.state.ore[0] if k<0 else shop.state.ingredients[k]
				bid=maxi(1,12-count/2) if k<0 else maxi(1,Work.HERBS[k]-count)
				units=mini(50-count,int(shop.state.silver/bid))
		else:
			var dest:Dictionary=m.growth.areas[id].villages[index]
			var budget:int=dest.treasury if dest.city else maxi(0,dest.cash-120)
			bid=maxi(1,5-int(dest.market/4))
			units=mini(18-dest.market,int(budget/bid))
	return {"region":id,"site":index,"day":m.day,"bid":bid,"units":maxi(0,units)}

static func receive(f:Dictionary,report:Dictionary) -> void:
	for old in f.news:
		if old.region==report.region and old.site==report.site:
			if old.day>=report.day:return
			f.news.erase(old)
			break
	if f.news.size()>=20:f.news.pop_front()
	f.news.append(report.duplicate())
	f.reports+=1

static func destination(sim,id:int,v:Dictionary) -> Dictionary:
	var m=sim.migration
	var f:Dictionary=v.freight
	var known:={}
	var best:={}
	var top:=0.0
	for q in f.news:
		var distance:float=v.point.distance_to(point(sim,q.region,q.site))
		var days:=maxi(1,ceili(distance/3000.0))
		if m.day-q.day>20+2*days:continue
		known[Vector2i(q.region,q.site)]=true
		if not permitted(sim,id,q.region,q.site):continue
		var amount:=mini(q.units,mini(16 if f.horse else 6,v.stock-RESERVE))
		var danger:int=m.bands[id].size()+int(v.taken>0)*2
		if q.region!=id:danger+=m.bands[q.region].size()
		if f.get("warning",{}).get("until",-1)>=m.day and f.warning.to==q.region and f.warning.site==q.site:danger+=2
		var score:float=(amount*q.bid-danger*WAGE-0.7*(m.day-q.day))/(1.0+2.0*days)
		if score>top:
			top=score
			best=q
	# Carry news home from a visit before committing stock to a new route.
	if not best.is_empty() and f.departures%5!=0:return best
	var nearest:=INF
	var scout:={}
	var regions:Array=[id]
	regions.append_array(m.links[id].keys())
	for rid in regions:
		if sim.relations.hostile(id,rid):continue
		var sites:Array=m.growth.areas[rid].villages
		for i in range(-1,sites.size()):
			if known.has(Vector2i(rid,i)) or not permitted(sim,id,rid,i):continue
			if i<0 and slot(id,v.product)==-2:continue
			if i>=0 and (is_same(sites[i],v) or (same_goods(id,rid) and sites[i].product==v.product)):continue
			var d:float=v.point.distance_to(point(sim,rid,i))
			if d<nearest:
				scout={"region":rid,"site":i,"bid":0,"units":0}
				nearest=d
	return scout if not scout.is_empty() else best

static func transport(v:Dictionary,p:Dictionary,distance:float,expected:int,portal:bool,risky:bool) -> int:
	var f:Dictionary=v.freight
	var c=p.cultivation
	var qi:=distance*Road.QI_PER_METRE*2.0
	if Road.can_fly(c) and c.qi>=qi+0.25*c.max_qi():
		c.qi-=qi
		f.flights+=1
		return 2
	if portal and risky:
		var fee:=Portal.distance_fare(distance)
		var keepers:=[]
		for member in v.members:
			if not is_same(member,p) and not member.has("journey") and not member.has("hauling") and member.get("hurt",0)==0:
				keepers.append(member)
				if keepers.size()==2:break
		if keepers.size()==2 and fee>0 and expected>fee+WAGE and f.fund>=fee:
			f.fund-=fee
			f.fees+=fee
			var share:=fee/20
			v.treasury+=fee-2*share
			for member in keepers:member.wallet=member.get("wallet",0)+share
			return 3
	if f.horse or p.get("horse",false):
		f.rides+=1
		return 1
	return 0

static func dispatch(sim,id:int,v:Dictionary,q:Dictionary) -> void:
	var m=sim.migration
	var f:Dictionary=v.freight
	if not f.trip.is_empty() or not permitted(sim,id,q.region,q.site):return
	var p:={}
	var guard:={}
	for a in v.members:
		if not available(v,a,m.day):continue
		if p.is_empty():
			p=a
			continue
		if Road.can_fly(a.cultivation) and not Road.can_fly(p.cultivation):
			if guard.is_empty() or p.rank>guard.rank:guard=p
			p=a
		elif guard.is_empty() or a.rank>guard.rank:guard=a
	if p.is_empty():return
	var amount:=maxi(0,mini(q.units,mini(16 if f.horse or p.get("horse",false) else 6,v.stock-RESERVE)))
	var meters:float=v.point.distance_to(point(sim,q.region,q.site))
	var risky:bool=f.get("warning",{}).get("until",-1)>=m.day or not m.bands[id].is_empty() or v.taken>0 or meters>3000
	var portal:bool=id==q.region and v.city>0 and q.site>=0 and m.growth.areas[id].villages[q.site].city>0
	var mode:=transport(v,p,meters,amount*q.bid,portal,risky)
	var days:=maxi(1,ceili(meters/[3000.0,4800.0,9000.0,3000.0][mode]))
	var escort:=0
	var hire:bool=f.fund>=WAGE or (v.cash>=120+WAGE and amount*q.bid>2*WAGE)
	if mode<2 and amount>0 and not guard.is_empty() and (risky or amount>6) and hire:
		if f.fund>=WAGE:f.fund-=WAGE
		else:v.cash-=WAGE
		guard.wallet=guard.get("wallet",0)+WAGE
		guard.hauling=true
		escort=guard.key
		f.escorts+=1
	p.hauling=true
	v.stock-=amount
	f.departures+=1
	f.trip={"carrier":p.key,"name":p.name,"guard":escort,"to":q.region,"site":q.site,"mode":mode,
		"cargo":amount,"cash":0,"due":m.day+(1 if mode==3 else days),"days":days,"back":false,"report":{}}
	f.last=("Разведка цен" if not amount else "Поставка")+" · "+title(sim,q.region,q.site)

static func sell(sim,id:int,v:Dictionary,t:Dictionary) -> void:
	var m=sim.migration
	if v.owner or not permitted(sim,id,t.to,t.site):
		v.freight.blocked+=1
		return
	var q:=quote(sim,id,v.product,t.to,t.site)
	var amount:=mini(q.units,t.cargo)
	if amount>0:
		var price:int=amount*q.bid
		if t.site<0:
			var shop=m.market(sim,t.to)
			var k:=slot(id,v.product)
			shop.state.silver-=price
			shop.state.spent+=price
			if k<0:shop.state.ore[0]+=amount
			else:shop.state.ingredients[k]+=amount
			shop.record(m.day,t,"Караван · "+v.name,price,amount)
		else:
			var buyer:Dictionary=m.growth.areas[t.to].villages[t.site]
			if buyer.city:buyer.treasury-=price
			else:buyer.cash-=price
			buyer.market+=amount
		t.cargo-=amount
		t.cash+=price
		v.shipped+=amount
		m.domains.stats.trade+=amount
		m.growth.stats.shipped+=amount
		m.growth.stats.deliveries+=1
		v.freight.sales+=1
		if id!=t.to:v.freight.crossings+=1
	t.report=quote(sim,id,v.product,t.to,t.site)

static func unload(v:Dictionary,p:Dictionary,t:Dictionary) -> void:
	var f:Dictionary=v.freight
	if not t.report.is_empty():receive(f,t.report)
	v.stock+=t.cargo
	var wage:=ceili(t.cash*0.2)
	p.wallet=p.get("wallet",0)+wage
	f.income+=t.cash
	var guild:int=t.cash/4 if f.partners.size()>=2 else 0
	v.cash+=t.cash-wage-guild
	f.fund+=guild
	var share:=floori(float(guild)/maxi(1,f.partners.size()*2))
	if share>0:
		for key in f.partners:
			var investor:=person(v,key)
			if not investor.is_empty():
				investor.wallet=investor.get("wallet",0)+share
				f.fund-=share
				f.dividends+=share
	f.last="%s · вернулся · выручка %d, остаток %d"%[p.name,t.cash,t.cargo]

static func tick(sim,id:int,v:Dictionary) -> void:
	var m=sim.migration
	var f:Dictionary=v.freight
	var t:Dictionary=f.trip
	if t.is_empty():return
	var p:=person(v,t.carrier)
	var guard:=person(v,t.guard)
	if guard.is_empty():t.guard=0
	if not p.is_empty():
		if not t.back and t.mode<2 and m.day<=t.due:
			var end:=point(sim,t.to,t.site)
			var progress:float=1.0-float(t.due-m.day)/t.days
			var a:Vector2=v.point.lerp(end,progress-1.0/t.days)
			var b:Vector2=v.point.lerp(end,progress)
			var land:int=id if id==t.to or progress<0.5 else t.to
			var den=m.habitat(sim,land)
			if den!=null and den.encounter(p,a,b,t.cargo>0,guard,t.mode==1):
				var lost:=mini(t.cargo,2 if not guard.is_empty() else 4)
				t.cargo-=lost
				den.stats.lost+=lost
				f["beast_loss"]=f.get("beast_loss",0)+lost
				f.warning={"until":m.day+18,"to":t.to,"site":t.site}
		if m.day<t.due:return
		if not t.back:
			if t.cargo and t.mode<2:
				var strength:int=2+p.rank/3+(guard.rank+4 if not guard.is_empty() else 0)
				var stolen:int=m.gangs.ambush(sim,id,v,t.cargo,strength)
				f.robbed+=stolen
				t.cargo-=stolen
			sell(sim,id,v,t)
			t.back=true
			t.due=m.day+t.days
			return
		unload(v,p,t)
		p.erase("hauling")
	else:
		f.lost+=t.cargo
		f.lost_cash+=t.cash
		f.last="Погиб торговец · "+t.name
	if not guard.is_empty():guard.erase("hauling")
	f.trip={}
	f.next=m.day+1

static func plan(sim,id:int,v:Dictionary) -> void:
	var day:int=sim.migration.day
	if v.owner or v.unsafe>day or v.members.size()<4 or v.stock<=RESERVE:return
	open(v)
	var f:Dictionary=v.freight
	if not f.trip.is_empty() or day<f.next:return
	f.next=day+3
	finance(v,day)
	var q:=destination(sim,id,v)
	if not q.is_empty():dispatch(sim,id,v,q)

static func valid_target(m,origin:int,id:Variant,index:Variant) -> bool:
	return id is int and index is int and (origin==id or m.links[origin].has(id)) and index>=-1 and index<m.growth.areas[id].villages.size()

static func valid(m,id:int,v:Dictionary,day:int) -> bool:
	var busy:={}
	for p in v.members:
		if p.has("hauling"):
			if p.hauling!=true or p.has("journey") or p.has("job"):return false
			busy[p.key]=true
	if not v.has("freight"):return busy.is_empty()
	var f:Variant=v.freight
	if not f is Dictionary or not f.get("trip") is Dictionary or not f.get("horse") is bool or not f.get("last") is String:return false
	for k in STATS+["fund","next"]:
		if not f.get(k) is int or f[k]<0 or f[k]>1000000000:return false
	if not f.get("news") is Array or f.news.size()>20 or not f.get("partners") is Array or f.partners.size()>6:return false
	if not f.get("beast_loss",0) is int or f.get("beast_loss",0)<0:return false
	if f.has("warning"):
		var w:Variant=f.warning
		if not w is Dictionary or not valid_target(m,id,w.get("to"),w.get("site")) or not w.get("until") is int or w.until>day+18:return false
	var seen:={}
	for key in f.partners:
		if not key is int or key<1 or key>m.serial or seen.has(key):return false
		seen[key]=true
	var news:Array=f.news.duplicate()
	var t:Dictionary=f.trip
	if not t.is_empty():
		if not valid_target(m,id,t.get("to"),t.get("site")) or not t.get("back") is bool or not t.get("name") is String:return false
		for k in ["carrier","guard","due","days","mode","cash","cargo"]:
			if not t.get(k) is int or t[k]<0:return false
		if not busy.erase(t.carrier) or (t.guard!=0 and not busy.erase(t.guard)):return false
		if t.cargo+v.stock>100 or t.mode>=MODES.size() or t.cash>704 or t.cargo>16 or t.days<1 or t.days>500 or t.due<=day or t.due>day+t.days:return false
		if not t.get("report") is Dictionary or (not t.back and (t.cash>0 or not t.report.is_empty())):return false
		if not t.report.is_empty():news.append(t.report)
	for q in news:
		if not q is Dictionary or not valid_target(m,id,q.get("region"),q.get("site")):return false
		for k in ["day","bid","units"]:
			if not q.get(k) is int or q[k]<0:return false
		if q.day>day or q.bid>44 or q.units>50:return false
	return busy.is_empty()
