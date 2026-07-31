extends Node

## 기술문서 3~6절 구현.
## 가격계산 = 시장가 × (1 + 가격변동성(%) ± (남은재고/시작재고 × 2)(%))
## 부호(±)는 "재고가 감소했으면 +, 증가했으면 -"로 해석 (문서 3절 확인사항 참고).
## 가격은 정수로만 다룸 — 매턴 계산 후 반올림해서 저장.

var items: Array = []

func _ready() -> void:
	items = ItemsSeed.get_items()

func get_item(item_id: String) -> Dictionary:
	for item in items:
		if item["id"] == item_id:
			return item
	return {}

func update_stock(item: Dictionary) -> void:
	item["previous_stock"] = item["current_stock"]
	var natural_change_pct := randf_range(-0.03, 0.03)  # 임의값, 튜닝 대상
	var new_stock := int(round(item["current_stock"] * (1.0 + natural_change_pct)))
	item["current_stock"] = max(new_stock, 0)

func calculate_price(item: Dictionary) -> int:
	var noise := randf_range(-item["price_volatility"], item["price_volatility"])
	var stock_ratio := float(item["current_stock"]) / float(item["starting_stock"])
	var stock_term := stock_ratio * 0.02

	var sign := 1.0 if item["current_stock"] < item["previous_stock"] else -1.0

	var raw_price: float = item["current_price"] * (1.0 + noise + sign * stock_term)
	raw_price = clamp(raw_price, item["min_price"], item["max_price"])
	return int(round(raw_price))  # 가격은 정수로만 (반올림)

func update_all_items() -> void:
	for item in items:
		update_stock(item)
		item["current_price"] = calculate_price(item)

func buy(item_id: String, qty: int) -> bool:
	var item := get_item(item_id)
	if item.is_empty():
		print("알 수 없는 아이템: %s" % item_id)
		return false
	if item["current_stock"] <= 0:
		print("품절: 매수 불가")
		return false
	if qty <= 0:
		print("수량은 1 이상이어야 합니다")
		return false

	qty = min(qty, int(item["current_stock"]))
	var price: int = item["current_price"]
	var cost: int = price * qty
	if PlayerState.gold < cost:
		print("골드 부족 (필요: %d / 보유: %d)" % [cost, int(PlayerState.gold)])
		return false

	# 평단가 갱신 (가중평균)
	var prev_qty: int = PlayerState.inventory.get(item_id, 0)
	var prev_avg: float = PlayerState.avg_cost.get(item_id, 0.0)
	var new_qty: int = prev_qty + qty
	var new_avg: float = (prev_avg * prev_qty + price * qty) / float(new_qty)
	PlayerState.avg_cost[item_id] = new_avg

	PlayerState.gold -= cost
	PlayerState.inventory[item_id] = new_qty
	item["current_stock"] -= qty
	return true

func sell(item_id: String, qty: int) -> bool:
	var item := get_item(item_id)
	if item.is_empty():
		print("알 수 없는 아이템: %s" % item_id)
		return false

	var owned: int = PlayerState.inventory.get(item_id, 0)
	qty = min(qty, owned)
	if qty <= 0:
		print("보유 수량 없음")
		return false

	var price: int = item["current_price"]
	var revenue: int = price * qty
	PlayerState.gold += revenue
	PlayerState.inventory[item_id] -= qty
	item["current_stock"] += qty

	# 전량 매도 시 평단가 초기화 (더 이상 보유하지 않으므로)
	if PlayerState.inventory[item_id] <= 0:
		PlayerState.avg_cost.erase(item_id)

	return true
