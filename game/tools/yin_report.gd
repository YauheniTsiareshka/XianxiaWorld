extends SceneTree

# Usage: godot --headless --path game --script res://tools/yin_report.gd -- path/to/day200.bin
# Read the checkpoint directly. This does not start a second world or advance time.
var seen:={}
var errors:=[]

func register(b:Dictionary,where:String) -> void:
	if b.is_empty():return
	if seen.has(b.key):errors.append([b.key,where,seen[b.key]])
	seen[b.key]=where

func inspect(data:Dictionary) -> Dictionary:
	seen.clear()
	errors.clear()
	var result:={}
	var areas:Array=data.provinces.values()
	for bank in areas+[data.migration,data.region.society]:
		for b in bank.get("bodies",{}).values():register(b,"ground")
	for area in areas:
		var y=area.get("yin")
		if y==null:continue
		var active:=[]
		var count:=0
		var holding:=0
		for id in y.students:
			var m:Dictionary=y.students[id]
			var v:Dictionary=m.puppet
			var owner:Dictionary=area.people[id]
			if owner.life.death_day!=-1:errors.append(["dead",id])
			if not m.cargo.is_empty():
				register(m.cargo,str(id))
				holding+=1
			if not v.is_empty():
				register(v.body,str(id))
				count+=1
				active.append([id,v.body.name,v.body.key,v.body.source,v.level,v.danger,v.since])
		for v in y.rogues:register(v.body,"free")
		for b in y.get("vault",[]):register(b,"vault")
		if not y.hero.is_empty():register(y.hero.puppet.get("body",y.hero.cargo),"hero")
		var stats:Dictionary=y.stats
		if stats.revolts!=stats.escaped+stats.subdued:errors.append("revolts")
		if stats.hunted>stats.kills or stats.kills>stats.strikes or stats.strikes>stats.hunts:errors.append("hunts")
		for pair in [["охота","hunts"],["убийство","kills"],["печать","made"],["бунт","revolts"],["клятва","joined"]]:
			var n:=0
			for row in y.logbook:
				if row[1]==pair[0]:n+=1
			if n!=stats[pair[1]]:errors.append(pair)
		result={"day":area.day,"stats":stats,"owned":count,"carried":holding,"living":y.students.size(),
			"free":y.rogues.size(),"makers":y.makers.size(),"hunters":y.hunters.size(),"rebel_bodies":y.rebels.size(),
			"active":active,"events":y.logbook,"errors":errors}
		if y.has("freedom"):
			audit_freedom(area,y,result,data.region.society.people)
			if y.has("transfers"):audit_rebirth(area,y,result)
	return result

func audit_freedom(area:Dictionary,y:Dictionary,result:Dictionary,crane:Array) -> void:
	var lives:Dictionary=y.freedom.lives.duplicate(true)
	var live:={}
	var deaths:={}
	var locations:={}
	for p in crane:
		if p.get("uid","")=="":continue
		deaths[p.uid]=p.life.death_day
		locations[p.uid]="Журавль"
	for p in area.people:
		if area.emigrants.has(p.id):continue
		if p.has("soul_uid"):
			deaths[p.soul_uid]=p.life.death_day
			locations[p.soul_uid]="Вечная Зима"
		deaths[p.uid]=p.life.death_day
		locations[p.uid]="Вечная Зима"
	for v in y.rogues:
		live[v.body.key]=v
		if not lives.has(v.body.key):errors.append(["no history",v.body.key])
	var total:=0
	var settled:={}
	for key in lives:
		var r:Dictionary=lives[key]
		r.registry=locations.get(r.killer,"")
		r.killer_death=deaths.get(r.killer,-1)
		if (r.end<0)!=live.has(key):errors.append(["state",key])
		if live.has(key):
			var v:Dictionary=live[key]
			if v.body.get("killer","")!=r.killer or v.memory.killer!=r.killer or v.level!=r.level:errors.append(["memory",key])
			r.intent=v.intent
			r.origin=v.body.source
			r.since=v.since
			r.former_rank=v.body.rank
			r.remembered=v.memory.fragments==3 and r.killer!=""
			for row in y.logbook:
				if row[0]==v.since and row[1]=="печать" and row[3]==v.body.name:r.master=row[2]
		var growth:=0
		var verdicts:=0
		var attacks:=0
		for e in y.freedom.events:
			if e[1]!=key:continue
			match e[2]:
				"рост":growth+=1
				"бой":
					if e[3]!=r.killer:errors.append(["wrong target",key])
					attacks+=1
				"месть":
					if r.killer=="" or e[3]!=r.killer or e[0]!=r.revenge or settled.has(r.killer):errors.append(["revenge id",key])
					settled[r.killer]=key
					if not r.killer.begins_with("hero") and deaths.get(r.killer,-1)!=r.revenge:errors.append(["death day",key])
					verdicts+=1
		if verdicts!=int(r.revenge>=0) or r.level-r.initial!=growth:errors.append(["life events",key])
		if not r.killer.begins_with("hero") and attacks!=r.fights:errors.append(["fights",key])
		total+=verdicts
	var spent:=0
	var orders:=0
	for receipt in y.archive.receipts.values():
		spent+=receipt.amount
		if receipt.extra>0:orders+=1
	if spent!=y.archive.paid or orders!=y.archive.completed:errors.append("payments")
	result.individuals=lives
	result.freedom_events=y.freedom.events
	result.archive_events=y.archive.history
	result.revenge_count=total

func audit_rebirth(area:Dictionary,y:Dictionary,result:Dictionary) -> void:
	var souls:={}
	var awake:={}
	var members:={}
	var group:Dictionary=y.community
	var living:={}
	for v in y.rogues:
		living[v.body.key]=v
		result.individuals[v.body.key].location=[v.point.x,v.point.y]
	for key in group.members:
		if members.has(key) or not living.has(key):errors.append(["membership",key])
		members[key]=true
	if group.leader!="" and not members.has(group.leader):errors.append("no leader")
	for e in y.freedom.events:
		if e[2]!="облик":continue
		if awake.has(e[1]) or e[3]<31 or result.individuals[e[1]].get("human")!=e[0]:errors.append(["awakening",e])
		awake[e[1]]=true
	for key in result.individuals:
		var r:Dictionary=result.individuals[key]
		if r.has("human")!=awake.has(key) or (living.has(key) and living[key].get("human",false)!=awake.has(key)):errors.append(["human state",key])
	for p in area.people:
		if not p.has("soul_uid"):continue
		if souls.has(p.soul_uid):errors.append(["duplicate soul",p.id])
		souls[p.soul_uid]=p.uid
	var tr:Dictionary=y.transfers.duplicate(true)
	for i in tr.outcomes:
		var t:Dictionary=tr.outcomes[i]
		var client:Dictionary=tr.get("clients",preload("res://yin_transfers.gd").CLIENTS)[i]
		t.client=client.name
		var p:Dictionary=area.people[t.id]
		t.alive=p.life.death_day<0
		t.held=y.archive.tablets[t.cell].held
		t.rank=p.cultivation.rank
		t.redeemed=-1
		for e in y.archive.history:
			if e[1]=="выкуп" and e[2]==t.cell:t.redeemed=e[0]
		if tr.pending.has(i) or t.uid!=p.uid:errors.append(["double order",i])
		if t.result!="переселение":continue
		if souls.get(client.uid)!=t.uid or t.held or t.redeemed>=0:errors.append(["soul",i])
		souls.erase(client.uid)
	if not souls.is_empty():errors.append("unregistered soul")
	result.transfers=tr
	if y.has("council"):
		var council:Dictionary=y.council
		var ledger:=tr.get("attempts",{}) as Dictionary
		var clients:Dictionary={}
		for i in range(3,tr.clients.size()):
			var c:Dictionary=tr.clients[i]
			if clients.has(c.uid) or not ledger.get(c.uid,{}).get("saved",false):errors.append(["client",i])
			clients[c.uid]=true
		for uid in ledger:
			if ledger[uid].saved!=clients.has(uid):errors.append(["soul registration",uid])
		var freed:={}
		for e in council.events:
			if e[1]=="освобождение":
				if freed.has(e[2]) or result.individuals.get(e[2],{}).get("start")!=e[0]:errors.append(["rescue",e])
				freed[e[2]]=true
		var allies:=[]
		for id in council.residents:
			var rec:Dictionary=area.people[id]
			var ally:Dictionary=council.residents[id]
			allies.append([rec.uid,rec.cultivation.rank,ally.book,rec.cultivation.manual_levels[ally.book]])
		result.council={"war":council.war,"events":council.events,"treaties":council.relations,"allies":allies}
		for key in living:
			result.individuals[key].book=living[key].get("book",-1)
			result.individuals[key].mastery=living[key].get("mastery",0)
	result.faction={"day":group.founded,"leader":group.leader,"members":group.members,"events":group.events}
	if group.camp.is_finite():result.faction.camp=[group.camp.x,group.camp.y]

func _initialize() -> void:
	var bad:=false
	for path in OS.get_cmdline_user_args():
		var snapshot=preload("res://game_save.gd").read(path) if path.ends_with(".sav") else bytes_to_var(FileAccess.get_file_as_bytes(path))
		if not snapshot is Dictionary or not snapshot.has("provinces"):
			bad=true
			continue
		var result:=inspect(snapshot)
		print(JSON.stringify(result))
		if result.is_empty() or not errors.is_empty():bad=true
	quit(int(bad))
