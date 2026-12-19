extends SceneTree
const Save=preload("res://game_save.gd")

func _initialize() -> void:
	for path in OS.get_cmdline_user_args():
		var data:=Save.read(path)
		if data.is_empty():
			quit(1)
			return
		var m:Dictionary=data.migration
		var result:={"day":m.day,"registries":{},"deaths":[]}
		for region in data.provinces.keys()+[17]:
			var area:Dictionary=data.region.society if region==17 else data.provinces[region]
			var living:=0
			for p in area.people:
				if p.get("cultivation")==null or p.cultivation.rank<31:continue
				if p.get("away",false) or area.get("emigrants",{}).has(p.get("id",-1)):continue
				if p.life.death_day<0:living+=1
				else:result.deaths.append([region,p.uid,p.cultivation.rank,p.life.death_day])
			result.registries[region]=living
		print(JSON.stringify(result))
	quit()
