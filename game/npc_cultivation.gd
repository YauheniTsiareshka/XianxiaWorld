extends RefCounted

# Decisions shared by scheduled residents and people simulated once a day.
# No map, settlement or origin IDs here. The caller supplies local opportunities.
const C = preload("res://cultivation_state.gd")
const Life = preload("res://lifespan.gd")
const REVIEW_SHARE := 0.2

const CALCULATING := "Предприимчивый и расчётливый."
const TEMPERS := ["Разговорчивый и любопытный.", "Осторожный, присматривается к людям.", "Прямолинейный и упорный.", "Терпеливый, любит тишину.", CALCULATING]

static func training_ability(c:C) -> int:
	if c == null or c.active_manual < 0 or c.injured or c.hp <= 0 or c.breaking_through() or c.can_gain_knowledge():
		return -1
	var chosen := -1
	var lowest := C.MAX_ABILITY_MASTERY
	var manual := c.combat_manual()
	for kind in [C.AbilityType.ATTACK, C.AbilityType.DEFENCE, C.AbilityType.MOVEMENT, C.AbilityType.ESCAPE, C.AbilityType.AREA]:
		var id := C.ability_id(manual, kind)
		if c.knows_ability(id) and c.ability_levels[id] < lowest:
			lowest = c.ability_levels[id]
			chosen = id
	return chosen

static func beast_student(c:C) -> bool:
	return c.manual_levels[C.LESHY]>0 and c.manual_levels[C.LESHY]<mini(c.rank,30) and (c.rank>=30 or c.companion.species>=0)

static func practice(c:C, days:float, day:int, terrain:=0.0) -> void:
	if c.breaking_through() or days<=0.0:
		return
	var ability := training_ability(c)
	if c.active_manual>=0 and not c.injured and c.hp>0:
		var books := PackedInt32Array()
		var higher := -1
		for i in c.manual_levels.size():
			if i==c.active_manual or c.manual_levels[i]==0:
				continue
			if c.needs_higher_manual() and C.MANUALS[i].ceiling>=c.required_manual_rank():
				if higher<0 or c.manual_levels[i]>c.manual_levels[higher]:
					higher=i
			if c.catching_up(i):
				books.append(i)
		if higher>=0:
			c.select_manual(higher)
			ability=-1
		elif not books.is_empty() and not (beast_student(c) and c.active_manual==C.LESHY):
			# Rotate by calendar day, so a high-level book cannot starve the others.
			var focus:=beast_student(c) and books.has(C.LESHY)
			var old := C.LESHY if focus else books[posmod(day,books.size())]
			var primary := c.active_manual
			var budget := days*(0.85 if focus else REVIEW_SHARE) if c.can_gain_knowledge() or ability>=0 else days
			c.select_manual(old)
			# Stop at the person's current rank. Only the main book may advance it.
			while budget>0.000000001 and c.catching_up(old):
				var rate := c.manual_knowledge_rate(1.0,terrain)
				if rate<=0.0:
					break
				var used := minf(budget,(c.knowledge_target()-c.manual_progress[old])/rate)
				if used<=0.0:
					break
				c.practice(used,1.0,terrain)
				budget-=used
				days-=used
			c.select_manual(primary)
	if ability<0:
		c.practice(days,1.0,terrain)
	else:
		c.practice_ability(ability,days,1.0,terrain)

static func risk(c:C, life:Life, day:int, who:String, persistent:bool, lotus:bool,
		half_saved:bool, can_buy:bool) -> bool:
	var fear := life.desperation(day,c)
	if fear>=1.0:
		return true
	if c.realm()>=2:
		if c.years_lost==0 or lotus:
			return true
		return posmod(who.hash()+day,4)<=floori(fear*4.0)
	if fear>0.0:
		var threshold := 0.1+posmod(who.hash(),61)/100.0
		if persistent or lotus:
			threshold-=0.1
		if half_saved:
			threshold+=0.15
		if can_buy:
			threshold+=0.15
		if fear>=threshold:
			return true
	return not half_saved and (lotus or (persistent and c.traits.root_bonus(c.active_manual)>0))

# Daily simulation resolves the whole attempt in one step. The detailed schedule
# uses begin/finish instead so that combat may interrupt the same decision.
static func daily_attempt(p:Dictionary, day:int) -> C.Transition:
	var c:C=p.cultivation
	if not c.can_break_through(false):
		return C.Transition.UNAVAILABLE
	var pill := c.can_break_through()
	var temper:String=p.get("personality",TEMPERS[posmod(p.name.hash(),TEMPERS.size())])
	if not pill and not risk(c,p.life,day,p.name,temper.contains("упорн"),false,false,false):
		return C.Transition.UNAVAILABLE
	var draw := posmod(hash(Vector2i(p.id,day)),1000)/1000.0
	var injury := posmod(hash(Vector2i(day,p.id+500)),1000)/1000.0
	return c.attempt_breakthrough(draw,injury,pill)
