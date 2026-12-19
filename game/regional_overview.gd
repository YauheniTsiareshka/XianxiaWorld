extends AcceptDialog

const Domain=preload("res://regional_domains.gd")
const Growth=preload("res://regional_settlements.gd")
var report:=RichTextLabel.new()

func _ready() -> void:
	ok_button_text="Закрыть"
	report.bbcode_enabled=true
	report.selection_enabled=true
	report.add_theme_font_size_override("normal_font_size",17)
	report.add_theme_font_size_override("bold_font_size",18)
	add_child(report)

func show_region(sim,id: int) -> void:
	var m=sim.migration
	title="Область №%02d  ·  %s"%[id,sim.clock_text(true)]
	var lines:=PackedStringArray()
	var sites:Array=m.growth.areas[id].villages
	var groups:Array=sim.society.bands if id==m.CRANE and sim.town!=null else m.bands[id]
	var realms=m.realms
	var crowns=m.crowns
	var den=m.habitat(sim,id)
	var lives=sim.society.expeditions.lives
	var grounds:Array=den.grounds if den!=null else lives.ranges.grounds
	var free:Dictionary=den.free if den!=null else lives.free
	var young:int=den.nursery.size() if den!=null else sim.society.expeditions.nursery.size()
	var lords:=grounds.filter(func(g):return g.lord).size()
	var packs:=grounds.filter(func(g):return not g.pack.is_empty()).size()
	lines.append("[color=#a9e3cb][b]Духовные звери[/b][/color]")
	lines.append("Угодья %d   /   детёныши %d   /   на воле %d   /   повелители %d   /   стаи %d"%[grounds.size(),young,free.size(),lords,packs])
	if den!=null:
		lines.append("Нападения на караваны %d   /   потеряно товаров %d   /   сокровища %d"%[den.stats.caravans,den.stats.lost,den.stats.loot])
		lines.append("Заказы на повелителей %d   /   исполнено %d"%[den.stats.orders,den.stats.hunted])
		for g in den.grounds:
			if g.has("bounty"):
				lines.append("[color=#f6b68d]Охота · %s · %.2f / %.2f км · %d серебра[/color]"%[den.free[g.ruler].beast.title(0),g.point.x/1000,g.point.y/1000,den.REWARD])
		if sim.provinces.has(id):
			var watch=sim.provinces[id].watch
			lines.append("Сопровождение поставщиков · наймов %d   /   отбито атак %d   /   потрачено %d серебра"%[watch.hired,watch.defended,watch.hired*watch.WAGE])
		for record in den.history.slice(-3):
			lines.append("День %d · %s · %s"%[record[0],record[1],record[3]])
	lines.append("")
	var claims:Array=m.fauna.claims.filter(func(o):return o.region==id and grounds[o.source].ruler==o.chief and grounds[o.site].ruler==o.guard)
	for o in claims:
		lines.append("Владения · %s удерживает угодья №%d и №%d"%[free[o.chief].beast.title(0),o.source+1,o.site+1])
	for j in m.fauna.journeys:
		if id==j.from or id==j.to:
			lines.append("Переход зверя · №%d → №%d · прибытие на %d-й день"%[j.from,j.to,j.due])
	for h in m.fauna.humans:
		if h.region==id:
			lines.append("[color=#ffdf96]День %d · %s принимает человеческий облик · %s · ранг %d[/color]"%[h.day,m.fauna.Bond.NAMES[h.beast.species][2],h.name,h.rank])
	for k in crowns.offensives:
		var raid:Dictionary=crowns.offensives[k]
		if crowns.courts[k].area==id or crowns.courts[raid.target].area==id:
			lines.append("[color=#ffad94]Поход на город · %s → %s · бой на %d-й день[/color]"%[crowns.town(m,k).name,crowns.town(m,raid.target).name,raid.due])
	if realms.scouts.has(id):
		var scout:Dictionary=realms.scouts[id]
		lines.append("[color=#ffcd87]Разведка крепости №%d · доклад на %d-й день[/color]"%[scout.target,scout.due])
		if scout.warned:lines.append("Разведчиков заметили. Главарь созывает бойцов.")
	if realms.sieges.has(id):
		var siege:Dictionary=realms.sieges[id]
		lines.append("[color=#ffcd87]Поход на крепость №%d · прибытие на %d-й день[/color]"%[siege.target,siege.due])
	if realms.wars.has(id):
		var war:Dictionary=realms.wars[id]
		lines.append("[color=#ffad94]Война за «%s» · сражение на %d-й день[/color]"%[sites[war.site].name,war.due])
	lines.append("[color=#f6d69d][b]Новые поселения[/b][/color]")
	if sites.is_empty():lines.append("Переселенцы ещё не основали деревень.")
	for i in sites.size():
		var v:Dictionary=sites[i]
		var code:int=crowns.key(id,i)
		lines.append("\n[b]%s[/b]   ·   жители %d/%d   ·   стража %d"%[Domain.title(v),v.members.size()+v.locals.size(),Domain.capacity(v),v.guard])
		lines.append("Основание · день %d   /   %s · %d   /   отправлено %d"%[v.since,Growth.goods(id,v),v.stock,v.shipped])
		if v.has("freight"):
			var f:Dictionary=v.freight
			lines.append("Сведения о рынках · %d   /   продаж %d   /   выручка %d серебра"%[f.news.size(),f.sales,f.income])
			if f.get("beast_loss",0)>0 or f.robbed>0:
				lines.append("Потери груза · звери %d   /   разбойники %d"%[f.get("beast_loss",0),f.robbed])
			if f.has("warning") and f.warning.until>=m.day:
				lines.append("[color=#f6b68d]Опасный путь до %s · ещё %d дн.[/color]"%[Growth.Trade.title(sim,f.warning.to,f.warning.site),f.warning.until-m.day+1])
			if f.partners.size()>=2:lines.append("Торговая гильдия · вкладчиков %d   /   касса %d   /   дивиденды %d"%[f.partners.size(),f.fund,f.dividends])
			if not f.trip.is_empty():
				var t:Dictionary=f.trip
				var dest:String=v.name if t.back else Growth.Trade.title(sim,t.to,t.site)
				lines.append("[color=#9edddb]%s → %s · %s · прибытие на %d-й день[/color]"%[t.name,dest,Growth.Trade.MODES[t.mode] if not t.back or t.mode!=3 else "Пешком",t.due])
				lines.append("Груз %d   /   серебро %d   /   охрана %s"%[t.cargo,t.cash,Domain.person(v,t.guard) if t.guard else "нет"])
			elif f.last!="":lines.append(f.last)
		if v.capital:lines.append("[color=#ffdb84]%s · столица с %d-го дня[/color]"%[v.realm,v.capital])
		if v.city and crowns.courts.has(code):describe(lines,m,code)
		if v.from_fort:lines.append("Бывшая крепость №%d · основатель %s"%[v.from_fort,v.founder])
		if v.contact:lines.append("[color=#ffad94]Тайная связь с шайкой №%d[/color]"%v.contact)
		var hurt:int=v.members.filter(func(p):return p.get("hurt",0)>m.day).size()
		if hurt:lines.append("Лечатся после штурма · %d"%hurt)
		if v.patron and not v.owner:lines.append("Покровитель · %s   /   отправлено %d ед."%[sites[v.patron-1].name,v.dues])
		if v.city:
			lines.append("[color=#fed595]Статус города с %d-го дня   ·   лорд %s[/color]"%[v.city,Domain.person(v,v.lord)])
			lines.append("В казне %d серебра   ·   на рынке %d товаров   ·   продано %d"%[v.treasury,v.market,v.sold])
		elif v.owner:
			lines.append("[color=#ff9b86]Шайка №%d удерживает с %d-го дня   ·   дань %d ед.[/color]"%[v.owner,v.taken,v.tribute])
		elif v.freed:lines.append("[color=#99eabc]Освобождена на %d-й день[/color]"%v.freed)
		if v.master:
			var pupils:int=v.members.filter(func(p):return p.student).size()
			lines.append("[color=#d6bcff]%s   ·   глава %s   ·   учеников %d[/color]"%[v.sect,Domain.person(v,v.master),pupils])
	lines.append("\n[color=#ffb292][b]Крепости и лагеря[/b][/color]")
	var active:=0
	for g in groups:
		var count:int=g.members.size()
		if g.has("camp"):count=g.members.filter(func(p):return p.alive).size()
		if count==0:continue
		active+=1
		var name:String=g.get("name","Шайка")
		if g.has("id"):name+=" №%d"%g.id
		if g.get("fort",0):name+="   ·   крепость с %d-го дня   ·   стены %d/3"%[g.fort,g.wall]
		elif g.get("ruins",0):name+="   ·   крепость разрушена на %d-й день"%g.ruins
		lines.append("\n[b]%s[/b]   ·   бойцов %d"%[name,count])
		if g.has("id"):
			lines.append("Главарь %s   ·   оружия %d   ·   в гарнизонах %d   ·   дань %d ед."%[g.leader_name,g.arms,g.garrison,g.tithe])
			if g.ally:lines.append("Оборонительный союз с шайкой №%d"%g.ally)
			if not g.has("camp"):
				var wounded:int=g.members.filter(func(p):return p.wound>m.day).size()
				if wounded:lines.append("Раненых бойцов · %d"%wounded)
			if g.aiding and g.watch>=m.day:
				lines.append("Подкрепление для №%d · %s"%[g.aiding,"у крепости" if g.arrival<=m.day else "прибытие на %d-й день"%g.arrival])
			elif g.watch>=m.day and g.watch>0:lines.append("Сбор защитников до %d-го дня"%g.watch)
			if g.patron_id:lines.append("Покровитель · лорд Заставы №%d"%g.patron_id)
			if g.fort:
				var missing:=PackedStringArray()
				if m.day-g.fort<12:missing.append("крепости нужно простоять ещё %d дн."%(12-m.day+g.fort))
				if g.wins<2:missing.append("побед %d/2"%g.wins)
				if g.supplies<12:missing.append("припасов %d/12"%g.supplies)
				if count<14:missing.append("бойцов %d/14"%count)
				if not g.wall:missing.append("нет стены")
				if not g.garrison:missing.append("нет захваченной деревни")
				if g.tithe<10:missing.append("дани %d/10"%g.tithe)
				if realms.sieges.get(id,{}).get("target")==g.id:missing.append("идёт штурм")
				if g.aiding or not realms.Front.idle(g):missing.append("отряд в походе")
				lines.append("До титула лорда · "+("все основные условия выполнены" if missing.is_empty() else " · ".join(missing)))
			if g.garrison:
				var names:=PackedStringArray()
				for v in sites:
					if v.owner==g.id:names.append(v.name)
				lines.append("Владения   ·   "+", ".join(names))
	if active==0:lines.append("Действующих шаек нет.")
	var shown:=0
	var history:Array=m.domains.history+realms.history
	for e in crowns.history:
		if e[2] in ["recognitions","refusals"]:continue
		if crowns.courts[e[1]].area==id:history.append([e[0],id,e[2],e[3]])
	history.sort_custom(func(a,b):return a[0]<b[0])
	for i in range(history.size()-1,-1,-1):
		var event:Array=history[i]
		if event[1]!=id:continue
		if shown==0:lines.append("\n[color=#b7d9e8][b]Последние события[/b][/color]")
		lines.append("День %d   ·   %s"%[event[0],event[3]])
		shown+=1
		if shown>=10:break
	report.text="\n".join(lines)
	report.scroll_to_line(0)
	var screen_size:Vector2=get_parent().get_viewport().get_visible_rect().size
	popup_centered(Vector2i(minf(800,screen_size.x-36),minf(690,screen_size.y-60)))

func describe(lines:PackedStringArray,m,k:int) -> void:
	var crowns=m.crowns
	var c:Dictionary=crowns.courts[k]
	var top:Dictionary=crowns.courts[crowns.root(k)]
	if top.crown:
		lines.append("[color=#f6d69d][b]%s[/b] · император %s · с %d-го дня[/color]"%[top.empire,top.name,top.crown])
	if c.liege:
		lines.append("%s · %s (№%d) · уплачено дани %d серебра"%["Вассал" if c.bond=="oath" else "Завоёванный город",crowns.town(m,c.liege).name,crowns.courts[c.liege].area,c.tribute])
	else:
		var dependents:=PackedStringArray()
		for n in crowns.courts:
			if n!=k and crowns.root(n)==k:dependents.append("%s (№%d)"%[crowns.town(m,n).name,crowns.courts[n].area])
		if not dependents.is_empty():lines.append("Во владении · "+", ".join(dependents))
	lines.append("Легитимность %d/100 · репутация %d · признали %d · отказали %d"%[c.legitimacy,c.reputation,c.recognized.size(),c.refused.size()])
	if c.outlaw:lines.append("Правитель в прошлом состоял в шайке.")
	for side in ["recognized","refused"]:
		var names:=PackedStringArray()
		for other in c[side]:
			names.append("%s (№%d)"%[crowns.town(m,other).name,crowns.courts[other].area])
		if not names.is_empty():lines.append(("Признали · " if side=="recognized" else "Отказали · ")+", ".join(names))
	if c.investigator:lines.append("Расследование города «%s» · решение на %d-й день"%[crowns.town(m,c.investigator).name,c.due])
	if c.exposed>m.day:lines.append("[color=#ffad94]Связь с разбойниками доказана. Отказ в признании до %d-го дня.[/color]"%c.exposed)
