class_name CraftingBundle
extends RefCounted
## §1-3 난이도별 타이밍 바 묶음 데이터 생성
## trigger_time = 노트가 판정 기준선(§1-1, x=800px)에 도달해야 하는 목표 시각(초)

const DIFFICULTY_CONFIG := {
	"EASY":   {"count": 3,  "speed": 250.0, "interval": 2.0},
	"NORMAL": {"count": 8,  "speed": 350.0, "interval": 0.8},
	"HARD":   {"count": 13, "speed": 500.0, "interval": 0.6},
}

const FIRST_NOTE_LEAD_TIME: float = 1.5   # 첫 노트가 도착하기까지 여유 시간(초)


## 반환: Array[{trigger_time, speed, pitch_index}]
static func generate(difficulty: String) -> Array:
	var config: Dictionary = DIFFICULTY_CONFIG[difficulty]
	var notes: Array = []
	var t: float = FIRST_NOTE_LEAD_TIME
	for i in range(config["count"]):
		notes.append({
			"trigger_time": t,
			"speed": config["speed"],
			"pitch_index": i % 12,   # §1-6: 피치 인덱스 0~11 순환
		})
		t += config["interval"]
	return notes
