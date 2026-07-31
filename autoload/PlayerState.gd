extends Node

## 플레이어 자본/인벤토리 상태. 프로토타입은 배치(batch) 관리 없이 단순 합산 수량만 사용.

var gold: float = 5000.0
var inventory: Dictionary = {}   # { item_id: quantity }
var avg_cost: Dictionary = {}    # { item_id: 평단가(가중평균 매수단가) }
