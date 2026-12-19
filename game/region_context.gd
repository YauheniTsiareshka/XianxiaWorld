extends RefCounted

# Read-only geography shared by UI, residents and the world. The simulation owns
# the changing population and stock. Never cache a price or a vacancy here.
const Data=preload("res://world_data.gd")
const Workshops=preload("res://region_workshops.gd")
const Winter=preload("res://winter_land.gd")
const Lake=preload("res://belozerye_land.gd")
const Sands=preload("res://sand_land.gd")
var profiles:={}
var shapes:={}
var growth
var detailed

static func describe(land) -> Dictionary:
	var cities:Array[int]=[]
	var schools:Array[int]=[]
	var resources:={}
	for i in land.sites.size():
		var site:Dictionary=land.sites[i]
		if site.kind=="город": cities.append(i)
		if site.kind=="секта": schools.append(i)
	for place in land.places:
		resources[place.kind]=resources.get(place.kind,0)+1
	return {"id":land.ID,"city_ids":cities,"school_ids":schools,"resources":resources,
		"legends":land is Lake,"winter":land is Winter,"mines":land is Sands,
		"recipes":Workshops.products(land.ID)}

func build(town,provinces:Dictionary,migration) -> void:
	growth=migration.growth
	detailed=town
	profiles.clear()
	shapes=migration.growth.shapes
	for id in shapes:
		var profile:Dictionary={"id":id,"recipes":Workshops.products(id),"resources":{},
			"city_ids":[],"school_ids":[],"legends":false,"winter":false,"mines":false}
		if provinces.has(id):
			profile=provinces[id].profile.duplicate(true)
			profile.model="daily"
		elif town!=null and id==town.REGION:
			profile.model="detailed"
			profile.city_ids=range(town.Roster.CITY_COUNT)
			profile.school_ids=town.Roster.sect_ids.duplicate()
			profile.mines=true
			profile.resources={"шахта":preload("res://metal_mines.gd").POINTS.size(),
				"пещера":town.Mountains.DOORS.size(),"водопад":town.Mountains.FALLS.size(),
				"руины":town.RUIN_SITES.size(),"лес":town.FOREST_PATCHES.size()}
		else:
			profile.model="aggregate"
		profile.market_ids=profile.city_ids.duplicate()
		profile.coastal=id in migration.ports
		profile.routes=migration.links[id].duplicate()
		profiles[id]=profile

# Founded towns change during play. Query their actual markets on demand.
func settlements(id:int) -> Array:
	var result:=[]
	if not profiles.has(id):return result
	for v in growth.areas[id].villages:
		result.append({"name":v.name,"point":v.point,"city":v.city>0,
			"market":v.city>0,"market_stock":v.market,"school":v.master!=0,"danger_until":v.unsafe})
	return result

func region_at(point:Vector2) -> int:
	if not point.is_finite():return 0
	if detailed!=null and detailed.has_landscape(point):
		return detailed.REGION
	for id in shapes:
		if Geometry2D.is_point_in_polygon(point/1000.0,shapes[id]):
			return id
	return 0
