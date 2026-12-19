extends RefCounted

const YEAR=preload("res://world_calendar.gd").DAYS_PER_YEAR
const BANDS:=[[5,10,8],[11,20,16],[21,30,30],[31,50,48]]
const PRICE:=30
const LIMITS:=[10,30,100]
const CLUE:="На обороте таблички указана совместимость с чужой душой. Келья готовит тело ученика к переселению."
const TRUTH:="В реестре заказчиков указан номер твоей кельи. Подготовленная оболочка — ты."
var tablets:={}
var board:=[]
var receipts:={}
var history:=[]
var paid:=0
var completed:=0

func renew(day:int) -> void:
	for i in BANDS.size():
		if board.size()<=i:board.append({})
		var t:Dictionary=board[i]
		if t.is_empty() or day>=t.until:
			board[i]={"start":day,"until":day+10,"filled":false}

func issue(m:Dictionary,uid:String) -> void:
	tablets[m.cell]={"uid":uid,"issued":m.day,"held":true,"secret":0,"warned":false,"debt":0,"closed":false}

func retire(m:Dictionary) -> void:
	if not tablets.has(m.cell):return
	var t:Dictionary=tablets[m.cell]
	t.closed=true
	t.held=false

func review(m:Dictionary,c,day:int) -> void:
	var t:Dictionary=tablets[m.cell]
	if t.closed:return
	var clue:=2 if c.rank>=30 else (1 if c.rank>=21 or m.merit>=20 else 0)
	if clue>t.secret:
		t.secret=clue
		m.notice=TRUTH if clue==2 else CLUE
		history.append([day,"тайна",m.cell,clue])
	if not t.held or t.warned:return
	for i in LIMITS.size():
		if day>=t.issued+YEAR*LIMITS[i] and c.rank<11+10*i:
			t.warned=true
			t.debt=10
			m.notice="Просрочен срок развития. Архив требует 10 заслуг."
			history.append([day,"предупреждение",m.cell,10])
			break

func redeem(m:Dictionary,day:int) -> bool:
	var t:Dictionary=tablets[m.cell]
	var fee:int=PRICE+t.debt
	if not t.held or t.closed or m.merit<fee:return false
	m.merit-=fee
	t.held=false
	t.debt=0
	t.secret=2
	m.notice=TRUTH
	history.append([day,"выкуп",m.cell,fee])
	return true

func tier(rank:int) -> int:
	for i in BANDS.size():
		if rank>=BANDS[i][0] and rank<=BANDS[i][1]:return i
	return -1

func bonus(rank:int,day:int) -> int:
	var i:=tier(rank)
	if i<0 or i>=board.size() or board[i].filled or day>=board[i].until:return 0
	return BANDS[i][2]

func quote(b:Dictionary,day:int) -> int:
	if b.is_empty() or receipts.has(b.key) or b.quality<30 or b.rank<5:return 0
	return 2+int(b.rank/2.0)+int(b.quality/25.0)+bonus(b.rank,day)

func deposit(y,m:Dictionary,day:int) -> bool:
	if m.cargo.is_empty() or m.due>=0 or y.vault.size()>=6:return false
	var b:Dictionary=m.cargo
	var reward:=quote(b,day)
	if reward>0:
		var extra:=bonus(b.rank,day)
		if extra>0:
			board[tier(b.rank)].filled=true
			completed+=1
		paid+=reward
		m.merit+=reward
		receipts[b.key]={"cell":m.cell,"rank":b.rank,"amount":reward,"extra":extra,"day":day}
		history.append([day,"доставка",m.cell,b.rank,reward,extra])
	y.vault.append(b)
	m.cargo={}
	m.notice="Тело принято в зал гробов. Заслуги +%d"%reward
	return true

func report() -> Dictionary:
	var reveals:=0
	var held:=0
	var redeemed:=0
	for t in tablets.values():
		if t.secret>0:reveals+=1
		if t.held:held+=1
		elif not t.closed:redeemed+=1
	return {"deliveries":receipts.size(),"merit":paid,"orders":completed,"issued":tablets.size(),"held":held,"redeemed":redeemed,"revelations":reveals}

func save_state() -> Dictionary:
	return {"tablets":tablets,"board":board,"receipts":receipts,"history":history,"paid":paid,"completed":completed}.duplicate(true)

func restore(data:Variant,members:Array,day:int) -> bool:
	if not data is Dictionary or not data.get("tablets") is Dictionary or not data.get("board") is Array or data.board.size()!=BANDS.size():return false
	if not data.get("receipts") is Dictionary or not data.get("history") is Array:return false
	for ticket in data.board:
		if not ticket is Dictionary or not ticket.get("start") is int or ticket.start>day or ticket.get("until")!=ticket.start+10 or not ticket.get("filled") is bool:return false
	var owners:={}
	for m in members:
		if not data.tablets.has(m.cell) or owners.has(m.cell):return false
		owners[m.cell]=true
	for cell in data.tablets:
		var t=data.tablets[cell]
		if not t is Dictionary or not t.get("uid") is String or not t.get("closed") is bool or t.closed==owners.has(cell):return false
		if not t.get("held") is bool or (t.closed and t.held) or t.get("secret") not in [0,1,2] or t.get("debt") not in [0,10]:return false
		if not t.get("issued") is int or t.issued>day or not t.get("warned") is bool:return false
	var total:=0
	var count:=0
	for r in data.receipts.values():
		if not r is Dictionary or not data.tablets.has(r.get("cell")) or not r.get("amount") is int or r.amount<=0 or not r.get("extra") is int:return false
		total+=r.amount
		if r.extra>0:count+=1
	if total!=data.get("paid") or count!=data.get("completed"):return false
	var copy:Dictionary=data.duplicate(true)
	for key in save_state():set(key,copy[key])
	return true
