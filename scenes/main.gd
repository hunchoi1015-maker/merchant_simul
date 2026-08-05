extends Control
## GameClock 동작 확인용 테스트 씬.
## 실제 상점/던전 씬이 생기면 이 씬은 지우거나 디버그 전용으로만 남겨도 됨.

@onready var time_label: Label = $TimeLabel
@onready var pause_button: Button = $PauseTestButton

var _test_paused: bool = false


func _ready() -> void:
	GameClock.day_started.connect(_on_day_started)
	GameClock.night_started.connect(_on_night_started)
	pause_button.pressed.connect(_on_pause_button_pressed)


func _process(_delta: float) -> void:
	var phase: String = "(Night)" if GameClock.is_night else "(Day)"
	time_label.text = "%s - Day %d %s" % [GameClock.get_time_string(), GameClock.current_day, phase]


func _on_day_started(day: int) -> void:
	# TODO: §4-1 낮 방문자 리스트 생성 로직 연결
	print("[GameClock] Day %d started (06:00) — 낮 방문자 리스트 생성 지점" % day)


func _on_night_started(day: int) -> void:
	# TODO: §4-5 밤 특수 방문 판정, §7-1 내구도 감소 배치 로직 연결
	print("[GameClock] Night started on day %d (15:00) — 밤 방문 판정 / 내구도 감소 지점" % day)


func _on_pause_button_pressed() -> void:
	if _test_paused:
		GameClock.request_resume()
		pause_button.text = "Toggle Pause (Test)"
	else:
		GameClock.request_pause()
		pause_button.text = "Resume (Paused)"
	_test_paused = not _test_paused
