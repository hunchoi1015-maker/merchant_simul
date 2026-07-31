class_name ItemsSeed
extends RefCounted

## 프로토타입용 초기 아이템 8종.
## 가격은 정수로만 다룸 (반올림). min_price/max_price는 기술문서에 수치가 없어
## base_price 기준 임의로 0.3배 ~ 3.0배로 잡았음 (밸런싱 단계에서 조정 필요).

static func get_items() -> Array:
	return [
		_make_item("salt", "소금", 100, 100),
		_make_item("wheat", "밀", 80, 120),
		_make_item("silk", "비단", 450, 50),
		_make_item("spice", "향신료", 600, 40),
		_make_item("iron", "철", 200, 80),
		_make_item("gem", "보석", 3000, 10),
		_make_item("porcelain", "도자기", 350, 35),
		_make_item("tea", "차", 150, 70),
	]

static func _make_item(id: String, name: String, base_price: int, starting_stock: int) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"base_price": base_price,
		"current_price": base_price,           # 정수
		"price_volatility": 0.06,              # 확정: 전 품목 공통 ±6%
		"min_price": int(round(base_price * 0.314)),
		"max_price": int(round(base_price * 3.14)),
		"starting_stock": starting_stock,
		"current_stock": starting_stock,
		"previous_stock": starting_stock,
	}
