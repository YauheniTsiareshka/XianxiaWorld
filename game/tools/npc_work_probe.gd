extends SceneTree
# Without the optional full flag only the daily model is advanced.
const Sim=preload("res://world_simulation.gd")
const Generator=preload("res://world_generator.gd")
const C=Sim.Cultivation
var sim:=Sim.new()
var sample:={}
var routes:={}
var names:={}
var peak:={}
var acquired:={}
var milestones:={}
var initial_skills:={}
var increased:={}
var totals:={}
var chosen:={}
var barriers:={}
var failures:=false

func _initialize():
	run.call_deferred()

func inspect(p:Dictionary,first:bool,day:int):
	var uid:String=p.uid
	var t:Variant=p.cultivation if p.has("cultivation") else p.get("training")
	if first:
		if p.rank!=10 or t==null:return
		for i in t.manual_levels.size():
			if t.manual_levels[i]>0 and C.MANUALS[i].ceiling>10:return
		sample[uid]=p.name
		initial_skills[uid]=t.ability_levels.duplicate()
		return
	if not sample.has(uid) or t==null:return
	if p.has("plan") and not routes.has(uid):
		var kind:String="search" if p.plan.kind=="search" else "save"
		routes[uid]=kind
		chosen[kind]=chosen.get(kind,0)+1
	peak[uid]=maxi(peak.get(uid,0),p.get("wallet",0))
	if not increased.has(uid):
		for k in t.ability_levels.size():
			if initial_skills[uid][k]>0 and t.ability_levels[k]>initial_skills[uid][k]:
				increased[uid]=true
				break
	if not acquired.has(uid):
		for i in t.manual_levels.size():
			if t.manual_levels[i]>0 and C.MANUALS[i].ceiling>10:
				var source:="craft" if i in [C.FORGING,C.ALCHEMY] else ("find" if i in [3,4,5] else "buy")
				acquired[uid]=source
				totals[source]=totals.get(source,0)+1
				if not names.has(source):names[source]=[p.name,day,C.MANUALS[i].name]
				break
	if acquired.has(uid):
		var stage:="foundation" if t.rank>10 else ("catching up" if t.manual_levels[t.active_manual]<10 else ("readiness" if t.breakthrough<100 else "waiting"))
		barriers[stage]=barriers.get(stage,0)+1
	if t.rank>10 and not milestones.has(uid):
		milestones[uid]=day
		if not names.has("breakthrough"):names.breakthrough=[p.name,day]

func census(first:bool,day:int):
	barriers.clear()
	for id in sim.migration.links:
		for v in sim.migration.growth.areas[id].villages:
			for p in v.members:inspect(p,first,day)
	if first:return
	for area in sim.provinces.values():
		for p in area.people:
			if p.uid in sample and not area.emigrants.has(p.id) and p.life.death_day<0:inspect(p,false,day)
	for p in sim.society.living:
		if p.uid in sample and p.cultivation!=null:inspect({"uid":p.uid,"cultivation":p.cultivation,"wallet":p.silver,"name":p.person_name},false,day)

func run() -> void:
	var args=OS.get_cmdline_user_args()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if args.size() not in [2,3] or int(args[1])<1 or (args.size()==3 and args[2]!="full"):
		printerr("Expected day200.bin or new, then days")
		quit(1)
		return
	if args[0]!="new" and not sim.restore_state(bytes_to_var(FileAccess.get_file_as_bytes(args[0]))):
		printerr("ERROR: world restore")
		quit(1)
		return
	var full:=args.size()==3
	var start:=sim.migration.day
	census(true,start)
	print("start ",start," sample ",sample.size())
	var begin:=Time.get_ticks_msec()
	for day in range(start+1,start+1+int(args[1])):
		if full:
			var end:float=Sim.START_TIME+day*Sim.SECONDS_PER_DAY
			var midnight:float=day*Sim.SECONDS_PER_DAY
			while sim.elapsed<midnight-0.05 and not sim.life_ended():
				sim.advance(minf(5.0,midnight-0.05-sim.elapsed))
			var tick:=Time.get_ticks_usec()
			sim.advance(0.05)
			print("rollover ",sim.migration.day," us ",Time.get_ticks_usec()-tick)
			while sim.elapsed<end and not sim.life_ended():sim.advance(minf(5.0,end-sim.elapsed))
			if sim.life_ended() or sim.migration.day!=day:
				quit(1)
				return
		else:
			sim.elapsed=Sim.START_TIME+day*Sim.SECONDS_PER_DAY
			sim.advance_regions()
		census(false,day)
		if day%20==0 or day==start+1:
			print(day," choices ",chosen," books ",totals," skills ",increased.size()," foundation ",milestones.size())
	var sums:={}
	for id in sim.migration.links:
		var s:Dictionary=sim.migration.market(sim,id).state
		for k in s:
			if s[k] is int:sums[k]=sums.get(k,0)+s[k]
		if id==7:print("lake ",s.brewed," pills ",s.forged," swords, paid ",s.spent)
	var trade:={}
	for id in sim.migration.links:
		for v in sim.migration.growth.areas[id].villages:
			if not v.has("freight"):continue
			if not sim.migration.growth.Trade.valid(sim.migration,id,v,sim.migration.day):
				printerr("ERROR: invalid freight ",id," ",v.name," stock ",v.stock," ",v.freight.trip)
				failures=true
			for k in sim.migration.growth.Trade.STATS:trade[k]=trade.get(k,0)+v.freight[k]
			for k in ["markets","guilds","horses","active"]:
				var n:=int(k=="markets" or (k=="guilds" and v.freight.partners.size()>=2) or (k=="horses" and v.freight.horse) or (k=="active" and not v.freight.trip.is_empty()))
				trade[k]=trade.get(k,0)+n
	print("freight ",trade)
	var top:=""
	for uid in peak:
		if top=="" or peak[uid]>peak[top]:top=uid
	if top!="":print("max ",sample[top]," ",peak[top])
	print("examples ",names," barriers ",barriers)
	print("all ",sums," elapsed ms ",Time.get_ticks_msec()-begin)
	var m:=Sim.Migration.new()
	m.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	var save=sim.migration.save_state()
	if not m.restore(save,sim.migration.day) or m.save_state()!=save or not m.unique_owners(sim.society,sim.provinces,sim.distant,sim.hero):
		printerr("ERROR: migration save")
		failures=true
	for area in sim.provinces.values():
		var copy:=Sim.Province.new(area.land,area.day)
		var loaded:=copy.restore(area.save_state())
		if not loaded or copy.save_state()!=area.save_state():
			print("load ",loaded," differing ",area.save_state().keys().filter(func(k):return area.save_state()[k]!=copy.save_state()[k]))
			printerr("ERROR: province ",area.land.ID)
			failures=true
	if full:
		var whole=bytes_to_var(var_to_bytes(sim.save_state()))
		var check:=Sim.new()
		check.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
		if not check.restore_state(whole) or check.migration.save_state()!=whole.migration:
			printerr("ERROR: full save")
			failures=true
	print("saved ",not failures)
	quit(int(failures))
