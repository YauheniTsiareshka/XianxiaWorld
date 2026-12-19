extends RefCounted
const C=preload("res://cultivation_state.gd")
const NAMES:=["Нить Инь","Мёртвый заслон","Шаг из гроба","Обратная печать"]
const COST:=[30,120,350,900]
const WARN:=["Послушание","Задержка приказа","Отказ","Самовольное движение","Восстание"]

static func candidate(c) -> bool:
	return c.active_manual>=0 and c.qi>=100 and c.consciousness()-c.gear.used>=6 and not c.breaking_through() and not c.injured

static func swear(c,day:int,cell:int) -> Dictionary:
	c.learn_manual(C.YIN)
	c.select_manual(C.YIN)
	c.qi-=100
	return {"day":day,"cell":cell,"cargo":{},"puppet":{},"order":{},"due":-1,"wanted":0,
		"skill":[0,0,0,0],"cooldown":0.0,"merit":0,"notice":"Клятва принята. Выдан учебный гроб."}

static func cost(b:Dictionary) -> int:
	return 5+int(b.rank/2.0)

static func chance(c,b:Dictionary) -> int:
	return clampi(74+int(b.quality/5.0)+2*(c.manual_levels[C.YIN]-b.rank),15,96)

static func prepare(m:Dictionary,c,day:int) -> bool:
	if m.cargo.is_empty() or not m.puppet.is_empty() or m.due>=0 or c.manual_levels[C.YIN]<1 or c.qi<200:return false
	if c.consciousness()-c.gear.used<cost(m.cargo):return false
	c.qi-=200
	m.due=day+1
	return true

static func seal(m:Dictionary,c,day:int,roll:int) -> bool:
	var b:Dictionary=m.cargo
	if b.is_empty() or m.due<0 or day<m.due:return false
	m.due=-1
	m.cargo={}
	if roll>=chance(c,b):
		c.injured=true
		m.notice="Печать сорвалась. Тело утрачено, мастер ранен."
		return false
	var potential:=maxi(1,b.rank+int(b.quality/20.0))
	var level:=mini(3,mini(c.manual_levels[C.YIN],potential))
	m.puppet={"body":b,"level":level,"max":potential,"hp":float(500+level*150),"will":b.rank*2,
		"xp":0,"danger":0,"awake":false,"shield":false,"point":Vector2.ZERO,"guard":false,"since":day}
	preload("res://yin_freedom.gd").remember(m.puppet)
	m.notice="Печать наложена. Призовите слугу Нитью Инь."
	m.merit+=10
	return true

static func bind(c,p:Dictionary) -> void:
	c.yin_cost=cost(p.body) if not p.is_empty() and p.awake else 0
	c.yin_guard=p if c.yin_cost>0 else {}

static func sleep_in_coffin(c,p:Dictionary) -> void:
	p.shield=false
	p.awake=false
	p.guard=false
	bind(c,p)

static func available(m:Dictionary,c,k:int) -> bool:
	var p:Dictionary=m.puppet
	if p.is_empty() or k<0 or k>3 or c.manual_levels[C.YIN]<1+k*10 or c.qi<COST[k]:return false
	if k==3:return p.danger>=2
	if p.hp<=0 or p.danger>=2:return false
	if k==0:return p.awake or c.consciousness()-c.gear.used>=cost(p.body)
	return p.awake and (not p.shield if k==1 else m.cooldown<=0)

static func command(m:Dictionary,c,k:int,at:Vector2,roll:=0) -> bool:
	if not available(m,c,k):return false
	var p:Dictionary=m.puppet
	c.qi-=COST[k]
	m.skill[k]=mini(100,m.skill[k]+1)
	match k:
		0:
			p.awake=true
			p.point=at
			p.guard=false
			bind(c,p)
		1:p.shield=true
		2:
			p.point=at
			m.cooldown=8.0
			grow(c,p,3)
		3:
			if roll+int(p.will/4.0)>c.consciousness()-c.gear.used+m.skill[3]+c.manual_levels[C.YIN]:
				p.will+=20
				m.notice="Обратная печать сорвалась"
				return false
			p.danger=0
			p.will=10
	return true

static func attack(p:Dictionary) -> int:
	return 70+p.level*85

static func grow(c,p:Dictionary,amount:int) -> void:
	p.xp+=amount
	if p.xp>=5 and p.level<mini(p.max,mini(c.rank,c.manual_levels[C.YIN])):
		p.level+=1
		p.hp+=150
		p.xp-=5

# Never skip a warning, even if the owner runs out of qi during a fight.
static func night(m:Dictionary,c,roll:int,meditating:bool) -> int:
	var p:Dictionary=m.puppet
	m.cooldown=0.0
	if not p.awake:
		p.hp=minf(500+150*p.level,p.hp+300)
		p.will=maxi(0,p.will-5)
		return p.danger
	if p.hp<=0:
		sleep_in_coffin(c,p)
		return p.danger
	if meditating:grow(c,p,1)
	var drain:=30+cost(p.body)*5
	var weak:bool=c.injured or c.qi<maxf(drain,0.2*c.max_qi()) or c.consciousness()<c.gear.used
	c.qi=maxf(0,c.qi-drain)
	if p.has("memory") and p.will>=45:p.memory.fragments=maxi(p.memory.fragments,1)
	p.will=mini(180,p.will+1+int(p.level/6.0)+(20 if weak else 0))
	var risk:=clampi(int((p.will-45)/2.0)+p.body.rank-c.manual_levels[C.YIN]+(45 if weak else 0)-int(m.skill[0]/4.0),0,95)
	if p.danger>0 or roll<risk:
		p.danger=mini(4,p.danger+1)
		p.shield=false
		m.notice=WARN[p.danger]+" · "+p.body.name
	return p.danger

static func restrain(m:Dictionary,c,roll:int,master:=false) -> bool:
	var p:Dictionary=m.puppet
	if p.is_empty() or p.danger==0 or c.qi<80:return false
	c.qi-=80
	if not master and roll>=clampi(65+c.manual_levels[C.YIN]-p.body.rank-int(p.will/4.0),10,90):return false
	p.danger=0
	p.will=15
	sleep_in_coffin(c,p)
	m.notice="Слуга запечатан"
	return true
