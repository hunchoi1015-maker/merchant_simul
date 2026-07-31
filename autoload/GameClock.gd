extends Node

## 턴(day) 카운터. 승패 판정은 이번 프로토타입 범위에서 제외 (공식 검증 목적).

signal turn_advanced(turn: int)

var turn: int = 0

func advance_turn() -> void:
	MarketSystem.update_all_items()
	turn += 1
	turn_advanced.emit(turn)
