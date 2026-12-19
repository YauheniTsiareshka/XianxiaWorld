extends RefCounted

const Art = preload("res://raster_art.gd")
const Resident = preload("res://town_resident.gd")
const ROOT := "res://art/belozerye/"
const FACADES := ["izba","terem","sloboda","dvor","gate","watch"]
const OUTFITS := 6

static func building(key: String) -> AtlasTexture:
	if key=="kremlin":
		return Art.single_frame(ROOT+"citadel.png")
	var index:=FACADES.find(key)
	var sheet:=Art.grid_frames(ROOT+"buildings.png",3,2)
	return sheet[index] if index>=0 and index<sheet.size() else null

static func outfit(person_name: String, role: int) -> int:
	if person_name.get_slice(" · ",0).ends_with("а"):
		return 4 if role in [2,3,4] else 1
	return 0 if role in [1,4] else role

static func frames(skin: int) -> Array[AtlasTexture]:
	return Art.grid_frames(ROOT+"walk-%d.png"%skin, Resident.POSES_PER_ROW,3)

# Visual state only. Camera panning and repeated draws of a paused moment
# cannot advance the stride. Start a fresh stride after a teleport.
class Gait:
	var foot:=Vector2.INF
	var time:=-1.0
	var facing:=Resident.Facing.SOUTH
	var distance:=0.0
	var column:=0

	func follow(point:Vector2, seconds:float) -> int:
		var dt:=seconds-time
		if dt>0.0 and dt<=1.0 and foot.is_finite() and foot.distance_to(point)<6.0:
			var delta:=point-foot
			if delta.is_zero_approx():
				column=0
				distance=0.0
			else:
				if absf(delta.x)>absf(delta.y)*1.15:
					facing=Resident.Facing.EAST if delta.x>0 else Resident.Facing.WEST
				elif absf(delta.y)>absf(delta.x)*1.15 or column==0:
					facing=Resident.Facing.SOUTH if delta.y>0 else Resident.Facing.NORTH
				distance=fposmod(distance+minf(delta.length(),dt*2.5),Resident.METERS_PER_POSE*Resident.WALK_POSES.size())
				column=Resident.WALK_POSES[int(distance/Resident.METERS_PER_POSE)]
		elif dt!=0 or point!=foot:
			distance=0.0
			column=0
			facing=Resident.Facing.SOUTH
		time=seconds
		foot=point
		var row:=Resident.Facing.EAST if facing==Resident.Facing.WEST else facing
		return row*Resident.POSES_PER_ROW+column
