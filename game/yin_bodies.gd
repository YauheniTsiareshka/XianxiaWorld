extends RefCounted

# A body has exactly one location: ground, coffin, vessel or grave. Loot never travels with it.
var ground:Dictionary={}
var receiver # Shared soul archive, connected once after creating or restoring a world.

func fallen(uid:String,title:String,c,region:int,point:Vector2,day:int,cause:String,criminal:=false,killer:="",face:="",born:=0) -> String:
	if c==null or uid.is_empty() or not point.is_finite():return ""
	var key:="%s@%d"%[uid,day]
	var consent:=posmod(hash([uid,day,"family"]),4)==0
	ground[key]={"key":key,"uid":uid,"name":title,"rank":c.rank,"region":region,"point":point,
		"killer":killer,"face":face,"manual":c.active_manual,"cause":cause,"day":day,"until":day+10,"quality":clampi(100-(30 if c.injured else 0)-(15 if cause=="охота" else 0),20,100),
		"guarded":c.companion.species>=0 or c.second_companion.species>=0,
		"right":"розыск" if criminal else ("договор" if consent and cause!="охота" else "кража"),"source":"находка"}
	if receiver!=null and receiver.rescue(ground[key],c,born):
		ground[key].guarded=true
		ground[key].vacant=true
	return key

func expire(day:int) -> void:
	for key in ground.keys():
		var b:Dictionary=ground[key]
		if day>=b.until or (b.right=="кража" and day>=b.day+4 and posmod(hash(key),3)==0):
			ground.erase(key)

func take(key:String,day:int,point:Vector2,allow_theft:bool) -> Dictionary:
	var b:Dictionary=ground.get(key,{})
	if b.is_empty() or b.guarded or day>=b.until or point.distance_to(b.point)>5:return {}
	if b.right=="кража" and not allow_theft:return {}
	ground.erase(key)
	b.quality=maxi(10,b.quality-5*(day-b.day))
	return b

func restore(data:Variant) -> bool:
	if not data is Dictionary:return false
	for k in data:
		var b=data[k]
		if not valid(b) or b.key!=k:return false
	ground=data.duplicate(true)
	return true

static func valid(b:Variant) -> bool:
	return b is Dictionary and b.get("key") is String and b.get("point") is Vector2 and b.point.is_finite() and b.get("rank") is int and b.rank in range(1,51) and b.get("day") is int and b.get("until")==b.day+10 and b.get("quality") is int and b.quality in range(1,101) and b.get("right") in ["договор","розыск","кража"] and b.get("guarded") is bool and b.get("name") is String and b.get("source") is String
