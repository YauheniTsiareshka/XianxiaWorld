extends RefCounted

# A supplier buys a crate of tools on arrival. It travels back on the same
# camel as the unsold cargo. One crate equips the next village shift.
const TOOL_PRICE := 32
var tools := {}
var mined := 0
var forged := 0
var sold := 0
var hero_day := -1

func shift(p: Dictionary,day: int) -> bool:
	return (p.id+day)%2==0

func work(p: Dictionary,a: Dictionary,day: int,product: int) -> void:
	if not shift(p,day) or a.stock[product]>=180:
		return
	var count:=mini(180-a.stock[product],2 if a.crafted[0]>0 else 1)
	a.stock[product]+=count
	if product==1:
		mined+=count

func forge(a: Dictionary) -> void:
	if a.stock[1]>=3 and a.crafted[0]<20:
		a.stock[1]-=3
		a.crafted[0]+=1
		forged+=1

func trade(p: Dictionary,buyer: Dictionary) -> void:
	if buyer.crafted[0]>0 and p.cash>=TOOL_PRICE:
		buyer.crafted[0]-=1
		buyer.silver+=TOOL_PRICE
		p.cash-=TOOL_PRICE
		tools[p.id]=true
		sold+=1

func save_state() -> Dictionary:
	return {"mined":mined,"forged":forged,"sold":sold,"tools":tools.duplicate(),"hero_day":hero_day}

func restore(data: Variant,area) -> bool:
	if not data is Dictionary or not data.get("tools") is Dictionary:
		return false
	for k in ["mined","forged","sold"]:
		if not data.get(k) is int or data[k]<0:
			return false
	if data.sold>data.forged or not data.get("hero_day") is int or data.hero_day< -1 or data.hero_day>area.day:
		return false
	tools=data.tools.duplicate()
	mined=data.mined
	forged=data.forged
	sold=data.sold
	hero_day=data.hero_day
	return true

func valid_trips(area) -> bool:
	for id in tools:
		if not id is int or id<0 or id>=area.people.size() or tools[id]!=true:
			return false
		var p: Dictionary=area.people[id]
		if p.start<0 or p.role!="Поставщик" or area.day<p.start+p.duration:
			return false
	return true
