extends Control

@onready var output_log: RichTextLabel = $OutputLog
@onready var command_input: LineEdit = $CommandInput

func _ready() -> void:
	command_input.text_submitted.connect(_on_command_submitted)
	command_input.grab_focus()
	log_line("명령어: buy <id> <qty> / sell <id> <qty> / next / help")
	log_line("아이템 id: salt, wheat, silk, spice, iron, gem, porcelain, tea")
	log_line("")
	print_market_report()
	MarketLogger.log_turn(GameClock.turn)

func _on_command_submitted(text: String) -> void:
	var parts := text.strip_edges().split(" ", false)
	command_input.text = ""
	command_input.grab_focus()
	if parts.is_empty():
		return

	match parts[0]:
		"buy":
			_handle_trade(parts, true)
		"sell":
			_handle_trade(parts, false)
		"next":
			GameClock.advance_turn()
			MarketLogger.log_turn(GameClock.turn)
			print_market_report()
		"help":
			log_line("명령어: buy <id> <qty> / sell <id> <qty> / next")
		_:
			log_line("알 수 없는 명령어: %s" % text)

func _handle_trade(parts: Array, is_buy: bool) -> void:
	if parts.size() < 3:
		log_line("형식: buy salt 10")
		return
	var item_id: String = parts[1]
	var qty: int = int(parts[2])
	var ok: bool = MarketSystem.buy(item_id, qty) if is_buy else MarketSystem.sell(item_id, qty)
	if ok:
		var verb := "buy" if is_buy else "sell"
		log_line("[%s] %s x%d 완료 (보유 골드: %d)" % [verb, item_id, qty, int(round(PlayerState.gold))])

func log_line(text: String) -> void:
	output_log.append_text(text + "\n")

func print_market_report() -> void:
	log_line("=== Turn %d / 120 ===  Gold: %d" % [GameClock.turn, int(round(PlayerState.gold))])
	for item in MarketSystem.items:
		var item_id: String = item["id"]
		var owned: int = PlayerState.inventory.get(item_id, 0)
		var avg_str := "avg=-"
		if owned > 0:
			var avg_cost: int = int(round(PlayerState.avg_cost.get(item_id, 0.0)))
			avg_str = "avg=%d" % avg_cost
		log_line("%-10s price=%d  stock=%d  owned=%d  %s" % [
			item["name"], item["current_price"], item["current_stock"], owned, avg_str
		])
	log_line("")
