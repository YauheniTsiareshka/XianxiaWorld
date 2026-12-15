extends RefCounted

const Market = preload("res://region_market.gd")
const Resident = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const RESERVE := 6
const CAPACITY := 8
const KINDS := 3

# Only public purchase terms travel. A trader cannot see a distant shop's
# changing inventory. Brewing on delivery may improve these conservative bids.
static func attach_prices(shop: Market, city: int, quote: Dictionary) -> Dictionary:
	var bids := PackedInt32Array()
	for herb in KINDS:
		var held := shop.herb_stock[city][herb]
		var room := Market.HERB_LIMIT - held - shop.reserved_herbs(city, herb)
		for n in CAPACITY:
			bids.append(Market.herb_bid(herb, held + n) if n < room else 0)
	quote.herb_bids = bids
	quote.budget = shop.funds[city]
	return quote

static func valid(quote: Dictionary) -> bool:
	if not quote.has("herb_bids"):
		return not quote.has("budget")
	var bids: Variant = quote.herb_bids
	if not bids is PackedInt32Array or bids.size() != KINDS * CAPACITY or not quote.get("budget") is int or quote.budget < 0:
		return false
	for herb in KINDS:
		var previous: int = Market.HERB_BIDS[herb]
		for n in CAPACITY:
			var price: int = bids[herb * CAPACITY + n]
			if price < 0 or price > previous:
				return false
			previous = price
	return true

static func price_text(report: Dictionary) -> String:
	if not report.has("herb_bids"):
		return ""
	var lines := PackedStringArray()
	for i in KINDS:
		var price: int = report.herb_bids[i * CAPACITY]
		if price > 0 and price <= report.budget:
			lines.append("%s %d" % [Market.HERB_NAMES[i], price])
	return ", ".join(lines)

static func cargo(p: Resident) -> int:
	return p.herbs[0] + p.herbs[1] + p.herbs[2]

static func manifest(p: Resident) -> String:
	var labels := PackedStringArray()
	for i in KINDS:
		if p.herbs[i] > 0:
			labels.append("%s ×%d" % [Market.HERB_NAMES[i], p.herbs[i]])
	return ", ".join(labels)

static func export_price(herb: int, held: int) -> int:
	# Quote after withdrawal, with a markup to cover the seller's tax.
	return ceili(Market.herb_bid(herb, held - 1) * 1.2)

static func plan(shop: Market, p: Resident, origin: int, report: Dictionary, wallet: int, committed: int) -> Dictionary:
	var result := {"amounts": PackedInt32Array([0, 0, 0]), "cost": 0, "sales": 0}
	if not report.has("herb_bids") or wallet <= 0:
		return result
	var budget: int = report.budget - committed
	var bids: PackedInt32Array = report.herb_bids
	# Include unsold goods in both carrying capacity and the buyer's budget.
	for i in KINDS:
		for n in mini(p.herbs[i], CAPACITY):
			var bid := bids[i * CAPACITY + n]
			if bid > 0 and bid <= budget:
				result.sales += bid
				budget -= bid
	for n in maxi(0, CAPACITY - cargo(p)):
		var best := -1
		var cost := 0
		var sale := 0
		for i in KINDS:
			var units: int = result.amounts[i]
			var held := shop.herb_stock[origin][i] - units
			if held <= RESERVE:
				continue
			var ask := export_price(i, held)
			var bid := bids[i * CAPACITY + p.herbs[i] + units]
			if ask <= wallet and bid <= budget and bid - ask > sale - cost:
				best = i
				cost = ask
				sale = bid
		if best < 0:
			break
		result.amounts[best] += 1
		result.cost += cost
		result.sales += sale
		wallet -= cost
		budget -= sale
	return result

static func load_goods(s, p: Resident, city: int, order: Dictionary) -> void:
	if order.cost == 0 or order.cost > p.silver:
		return
	# Brewing triggered by buying pills at the same counter can change the
	# surplus after the route was planned. Protect the local reserve.
	for herb in KINDS:
		if order.amounts[herb] > 0 and s.market.herb_stock[city][herb] - order.amounts[herb] < RESERVE:
			return
	for herb in KINDS:
		s.market.herb_stock[city][herb] -= order.amounts[herb]
		p.herbs[herb] += order.amounts[herb]
	p.silver -= order.cost
	s.market.funds[city] += order.cost
	s.market.sale_completed.emit(city, order.cost)
	s.event_recorded.emit("%s · закупка трав · %s · за %d серебра. Груз · %s." % [p.person_name, Town.CITY_NAMES[city], order.cost, manifest(p)])

static func unload(s, p: Resident, city: int) -> void:
	for herb in KINDS:
		if p.herbs[herb] == 0:
			continue
		var quote: Dictionary = s.market.herb_quote(city, herb, p.herbs[herb])
		if quote.count == 0:
			continue
		var paid: int = s.market.receive_herbs(city, herb, quote.count, quote.total)
		if paid > 0:
			p.herbs[herb] -= quote.count
			p.silver += paid
			s.news_recorded.emit("%s доставил в %s · %s ×%d за %d серебра." % [p.person_name, Town.DESTINATIONS[city], Market.HERB_NAMES[herb], quote.count, paid], p, city)
