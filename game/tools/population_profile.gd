extends SceneTree
# Profile an isolated copy of a real checkpoint. No rendering, no changes to the archive.
const Generator=preload("res://world_generator.gd")
const Save=preload("res://game_save.gd")
const Pet=preload("res://spirit_companion.gd")

class Profile:
	extends "res://world_simulation.gd"
	var phases:={}
	func advance_regions(_budget_us:=0) -> void:
		var date:=elapsed/SECONDS_PER_DAY
		while regional_day!=null or migration.day<floori(date):
			if regional_day==null:regional_day=RegionalDay.new(self)
			var label:String=RegionalDay.Phase.keys()[regional_day.phase]
			if regional_day.phase==RegionalDay.Phase.SITES and regional_day.index<regional_day.ids.size() and regional_day.cursor>=0:
				var id=regional_day.ids[regional_day.index]
				if regional_day.cursor>=migration.growth.areas[id].villages.size():label="GANGS_AND_STATES"
			var t=Time.get_ticks_usec()
			if regional_day.step(self):regional_day=null
			phases[label]=phases.get(label,0)+Time.get_ticks_usec()-t
		distant.advance(date)

var rows:={}
var species:={}
var ranks:={}
var roles:={}
var stages:={}
func add(table:Dictionary,k,n:=1) -> void:
	table[k]=table.get(k,0)+n

func pet(b,kind:String) -> void:
	if b==null or b.species<0:return
	if not species.has(kind):species[kind]={}
	add(species[kind],Pet.KINDS[b.species])
	add(stages,2 if b.spirit>=Pet.FINAL else int(b.spirit>=Pet.FIRST))

func person(label:String,c,role:="") -> void:
	add(rows,label)
	if role!="":add(roles,role)
	add(ranks,0 if c==null else ceili(c.rank/10.0))
	if c==null:return
	if c is Dictionary:
		pet(c.get("companion"),"bound")
		pet(c.get("second_companion"),"bound")
	else:
		pet(c.companion,"bound")
		pet(c.second_companion,"bound")

func group(label:String,list:Array) -> void:
	for p in list:person(label,p.get("cultivation",p.get("training")))

func run() -> void:
	var sim:=Profile.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if not sim.restore_state(Save.read(OS.get_cmdline_user_args()[0])):
		print("FAIL")
		quit(1)
		return
	var m=sim.migration
	var y=sim.provinces[1].yin
	for p in sim.society.living:person("crane",p.cultivation,p.role)
	for id in sim.provinces:
		var a=sim.provinces[id]
		for p in a.people:
			if p.life.death_day<0 and not a.emigrants.has(p.id):person(str(id),p.cultivation,p.role)
	for l in m.housed.values():group("housed",l)
	for id in m.links:
		for v in m.growth.areas[id].villages:group("village",v.members)
		for g in m.bands[id]:group("band",g.members)
		var habitat=m.habitat(sim,id)
		var nursery=habitat if habitat!=null else sim.society.expeditions
		var wild=habitat if habitat!=null else nursery.lives
		for b in wild.free.values():pet(b.beast,"free")
		for b in nursery.nursery.values():pet(b,"cubs")
	for b in m.fauna.journeys:pet(b.beast,"travelling")
	group("road",m.road)
	pet(sim.hero.companion,"bound")
	pet(sim.hero.second_companion,"bound")
	var beasts:={}
	var raid:={}
	var dens:=0
	var raiding:=0
	var levels:={}
	for den in sim.wildlife._dens.values():
		dens+=1
		if den.raid_city>=0:raiding+=1
		for b in den.beasts:
			add(beasts,b.kind)
			add(levels,ceili(b.rank/10.0))
			if den.raid_city>=0:add(raid,b.kind)
	var guardians:={}
	var ecology=sim.provinces[1].ecology
	for node in ecology.nodes:
		if ecology.has_beast(node):add(guardians,ecology.SPECIES[node.kind])
	print("POP ",JSON.stringify({"winter":guardians,"day":m.day,"rows":rows,"species":species,"stages":stages,"ranks":ranks,"roles":roles,"beasts":beasts,"raid":raid,"levels":levels,"dens":dens,"raiding":raiding,"yin":y.report()}))
	sim.wildlife.profile_active=true
	sim.profile_ticks=true
	sim.society.profile_ticks=true
	var start:=Time.get_ticks_usec()
	for i in roundi(sim.SECONDS_PER_DAY/5.0):sim.advance(5.0)
	var total:=Time.get_ticks_usec()-start
	print("CPU ",JSON.stringify({"us":total,"active_us":sim.wildlife.active_us,"steps":sim.wildlife.active_steps,"timings":sim.timings,"people":sim.society.timings,"phases":sim.phases,"end":m.day}))
	quit()

func _initialize() -> void:
	run.call_deferred()
