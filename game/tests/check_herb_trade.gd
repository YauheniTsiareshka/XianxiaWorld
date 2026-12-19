extends "res://tests/check_hundred_days.gd"

const Market = Sim.Market

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	check_lotus()
	check_brewing()
	check_inventory()
	await check_window()
	if not failed:
		print("PASS: free herb sales, local prices, budgets, brewing, orders, saves and shop controls")
	quit(1 if failed else 0)

func check_lotus() -> void:
	var shop := sim.market
	sim.hero_point = sim.society.office_holder(1, &"alchemist").point
	sim.herbs[3] = 5
	sim.silver = 100
	shop.herb_stock[1][3] = 4
	shop.funds[1] = 1000
	check(not shop.job(1, Market.Job.LOTUS).is_empty(), "Four lotuses no longer fill the shelf")
	var quote: Dictionary = shop.herb_quote(1, 3, 5)
	# Sequential bids at 4..8 lotuses are 233, 200, 175, 156, 140.
	check(quote.unit == 233 and quote.count == 5 and quote.total == 904, "Exact cumulative offer")
	check(shop.herb_stock[1][3] == 4 and shop.funds[1] == 1000, "Preview is read-only")
	check(not sim.sell_herbs(1, 3, 6) and not sim.sell_herbs(0, 3, 1), "No overselling or remote sales")
	check(not sim.sell_herbs(1, 3, 5, 905), "Decline stale offer")
	check(shop.funds[1] == 1000 and sim.silver == 100 and sim.herbs[3] == 5, "Failed trades are atomic")
	check(sim.sell_herbs(1, 3, 5, 904), "Sell without open job")
	check(sim.silver == 1004 and shop.funds[1] == 96 and sim.herbs[3] == 0 and shop.herb_stock[1][3] == 9, "Local silver and stock conserved")
	check(shop.herb_quote(1, 3, 1).unit == 127 and shop.herb_quote(0, 3, 1).unit == 700, "Other cities have independent prices")

func check_brewing() -> void:
	var shop := sim.market
	sim.hero_point = sim.society.office_holder(0, &"alchemist").point
	check(sim.market_job(0), "Accepted order coexists with direct buying")
	var budget: int = shop.funds[0]
	sim.herbs = PackedInt32Array([6, 2, 2, 0])
	shop.herb_stock[0] = PackedInt32Array([0, 0, 2, 0])
	var preview := Market.Alchemy.new()
	check(preview.restore(shop.brewer(0).save_state()),"Copy current brewing skill")
	var batches := preview.batches
	var expected := shop.stock[0][Market.Item.MEDICINE_FIRST]
	for attempt in 2:
		expected += int(shop.batch(0,0,preview))
	var quote: Dictionary = shop.herb_quote(0, 0, 4)
	check(shop.brewer(0).batches==batches,"Quote does not consume brewing rolls")
	check(quote.total == 90 and shop.herb_stock[0][2] == 2, "Brewing during purchase raises later bids without consuming the preview")
	check(sim.sell_herbs(0, 0, 4, 90), "Sell excess bloodleaf")
	check(shop.stock[0][Market.Item.MEDICINE_FIRST] == expected and shop.brewer(0).batches==batches+2 and shop.herb_stock[0][2] == 0, "Two attempts at current skill")
	check(shop.funds[0] == budget - 90 and sim.market_deliver(0) and shop.funds[0] == budget - 90, "Reserved order still pays exactly once")
	shop.funds[0] = 0
	sim.herbs[0] = 2
	check(shop.herb_quote(0, 0, 2).count == 0 and not sim.sell_herbs(0, 0, 1), "No minting silver")

func check_inventory() -> void:
	sim.hero_point = sim.society.office_holder(2, &"alchemist").point
	sim.spirit_herbs = PackedInt32Array([2, 1])
	sim.market.funds[2] = 300
	check(sim.market.herb_quote(2, 4, 2).count == 1, "Quote only affordable portion")
	check(not sim.sell_herbs(2, 4, 2) and sim.sell_herbs(2, 4, 1), "Limited budget")
	check(sim.spirit_herbs == PackedInt32Array([1, 1]) and sim.market.funds[2] == 100, "Correct bag and city")
	check(not sim.sell_herbs(2, -1, 1) and not sim.sell_herbs(2, 6, 1) and not sim.sell_herbs(2, 4, 0), "Invalid trades rejected")
	var saved := sim.save_state()
	check(sim.restore_state(saved) and sim.market.herb_quote(2, 4, 1).unit == 133, "Saved stock reprices spiritual herbs")
	saved.market.spirit_stock[2][0] = -1
	check(not sim.restore_state(saved) and sim.market.herb_quote(2, 4, 1).unit == 133, "Reject negative saved inventory without changing the live market")
	saved.market.erase("spirit_stock")
	check(sim.restore_state(saved) and sim.market.herb_quote(2, 4, 1).unit == 200, "Legacy save")

func check_window() -> void:
	var view = preload("res://main.tscn").instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	var panel = view.terrain_view.character_panel
	var world = view.simulation
	world.hero_point = world.society.office_holder(1, &"alchemist").point
	world.market.herb_stock[1][3] = 4
	world.herbs[3] = 5
	view.terrain_view.set_physics_process(false)
	panel.open_market(1)
	for frame in 5:
		await process_frame
	panel.refresh()
	panel.herb_tab.button_pressed = true
	var row: Dictionary = panel.herb_rows[3]
	check(row.single.is_visible_in_tree() and row.single.text.contains("233") and row.batch.text.contains("904"), "Visible unit and batch offers")
	for frame in 5:
		await process_frame
	var before: Vector2 = row.single.global_position
	row.single.pressed.emit()
	for frame in 5:
		await process_frame
	check(row.single.global_position == before, "Single-sale button stays under the cursor after selling")
	check(world.herbs[3] == 4 and row.single.text.contains("200") and row.batch.text.contains("671"), "Refresh after one sale")
	row.batch.pressed.emit()
	check(world.herbs[3] == 0 and row.single.disabled and row.batch.disabled, "Sold out")
	world.medicines[4] = 1
	world.market.stock[1][8] = 0
	world.market.funds[1] = 1000
	panel.refresh()
	var sale: Dictionary = panel.pill_rows[4]
	var money: int = world.silver
	check(sale.button.is_visible_in_tree() and not sale.button.disabled and sale.price == 128, "Insight buyback quote")
	sale.button.pressed.emit()
	check(world.medicines[4] == 0 and world.market.stock[1][8] == 1 and world.silver == money + 128 and sale.button.disabled, "Pill sold once")
	panel.goods_tab.button_pressed = true
	check(panel.market_goods.is_visible_in_tree() and not row.single.is_visible_in_tree(), "Return to purchases")
	view.queue_free()
	await process_frame
