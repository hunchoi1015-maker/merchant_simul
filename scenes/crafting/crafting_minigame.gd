extends Node2D
## 제작 미니게임 "담금질 두드리기"
## 참고: 구현 기획서 §1
##
## 입력: interact(좌클릭) — 던전 채집과 입력 통일(§1-4)

signal crafting_finished(result: Dictionary)

const JUDGE_LINE_X: float = 800.0
const SPAWN_X: float = -40.0
const TRAVEL_DISTANCE: float = JUDGE_LINE_X - SPAWN_X   # 840px (§1-3)

const PERFECT_RANGE: float = 10.0   # §1-2
const GREAT_RANGE: float = 25.0
const GOOD_RANGE: float = 45.0      # = MISS 경계

const CLICK_DEBOUNCE_MS: int = 50   # §1-4

const BASE_FAIL_RATE: float = 0.02        # §1-8
const FAIL_RATE_PER_MISS: float = 0.03
const FAIL_RATE_PER_SKILL: float = 0.005

const NOTE_SCENE: PackedScene = preload("res://scenes/crafting/timing_bar_note.tscn")

@export var difficulty: String = "NORMAL"
@export var skill_level: int = 1
@export var show_difficulty_buttons: bool = true   # 허브에서 실행할 땐 false로 설정해 재료로 난이도가 자동 결정되게 함

@onready var judge_line: ColorRect = $JudgeLine
@onready var note_container: Node2D = $NoteContainer
@onready var camera: Camera2D = $Camera2D
@onready var flash: ColorRect = $UI/Flash
@onready var result_label: Label = $UI/ResultLabel
@onready var easy_button: Button = $UI/DifficultyRow/EasyButton
@onready var normal_button: Button = $UI/DifficultyRow/NormalButton
@onready var hard_button: Button = $UI/DifficultyRow/HardButton

@onready var iron_anvil: Node2D = $IronAnvil
@onready var hammer: Node2D = $Hammer

const HAMMER_REST_OFFSET: Vector2 = Vector2(0, -30)   # 대기 위치 (철 기준 상대 오프셋)
const HAMMER_STRIKE_OFFSET: Vector2 = Vector2(0, 4)    # 내려찍었을 때 위치

var _pending_notes: Array = []
var _active_notes: Array = []
var _elapsed_time: float = 0.0
var _last_click_ms: int = 0
var _finished: bool = false
var _time_paused: bool = false

var _epic_weight: float
var _rare_weight: float
var _common_weight: float
var _miss_count: int = 0
var _hits: Array = []


func _ready() -> void:
	easy_button.pressed.connect(func(): restart("EASY"))
	normal_button.pressed.connect(func(): restart("NORMAL"))
	hard_button.pressed.connect(func(): restart("HARD"))

	# 버튼이 기본 포커스를 가져가면 스페이스바(ui_accept)가 눌린 버튼을 재실행시켜버림 → 포커스 비활성화
	easy_button.focus_mode = Control.FOCUS_NONE
	normal_button.focus_mode = Control.FOCUS_NONE
	hard_button.focus_mode = Control.FOCUS_NONE

	$UI/DifficultyRow.visible = show_difficulty_buttons

	judge_line.position.x = JUDGE_LINE_X

	# 망치 연출: 철은 판정선 자리에 고정, 망치는 그 위 대기 위치에 고정 (§ "두드리는 위치는 동일")
	iron_anvil.position = Vector2(JUDGE_LINE_X, 0)
	hammer.position = iron_anvil.position + HAMMER_REST_OFFSET
	SpriteAssets.apply_sprite($IronAnvil/Body, SpriteAssets.crafting_path("iron.png"))
	SpriteAssets.apply_sprite($Hammer/Body, SpriteAssets.crafting_path("hammer.png"))
	camera.make_current()   # 상점 화면에서 제작 화면으로 카메라 전환
	restart(difficulty)


func _process(delta: float) -> void:
	if _finished:
		return

	_elapsed_time += delta
	_spawn_due_notes()
	_auto_miss_passed_notes()
	_handle_click_input()

	if _pending_notes.is_empty() and _active_notes.is_empty():
		_finish_session()


## 테스트/난이도 전환용 재시작. 실제 게임에서는 상점에서 재료 투입 시 이 함수를 호출하게 됨.
func restart(new_difficulty: String) -> void:
	for note in _active_notes:
		note.queue_free()
	_active_notes.clear()

	difficulty = new_difficulty
	_pending_notes = CraftingBundle.generate(difficulty)
	_elapsed_time = 0.0
	_finished = false
	_hits.clear()
	_miss_count = 0

	_epic_weight = float(skill_level)
	_rare_weight = float(skill_level) * 3.0
	_common_weight = 100.0

	result_label.text = ""

	if not _time_paused:
		GameClock.request_pause()   # §8-3: 제작 미니게임 중에는 시간 정지
		UIModalState.open()
		_time_paused = true


func _spawn_due_notes() -> void:
	while not _pending_notes.is_empty():
		var next_note: Dictionary = _pending_notes[0]
		var spawn_time: float = next_note["trigger_time"] - (TRAVEL_DISTANCE / next_note["speed"])
		if _elapsed_time < spawn_time:
			break
		_pending_notes.pop_front()
		_spawn_note(next_note)


func _spawn_note(data: Dictionary) -> void:
	var note: TimingBarNote = NOTE_SCENE.instantiate()
	note_container.add_child(note)
	note.position.x = SPAWN_X
	note.speed = data["speed"]
	note.pitch_index = data["pitch_index"]
	_active_notes.append(note)


func _auto_miss_passed_notes() -> void:
	for note in _active_notes.duplicate():
		if note.resolved:
			continue
		if note.position.x - JUDGE_LINE_X > GOOD_RANGE:
			_resolve_note(note, "MISS")


func _handle_click_input() -> void:
	if not Input.is_action_just_pressed("interact"):
		return

	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_click_ms < CLICK_DEBOUNCE_MS:
		return
	_last_click_ms = now_ms

	var nearest: TimingBarNote = _find_nearest_judgeable_note()
	if nearest == null:
		return   # §1-4: 후보가 없으면 허공 클릭, 페널티 없음

	var distance: float = abs(nearest.position.x - JUDGE_LINE_X)
	var judgement: String
	if distance <= PERFECT_RANGE:
		judgement = "PERFECT"
	elif distance <= GREAT_RANGE:
		judgement = "GREAT"
	else:
		judgement = "GOOD"

	_resolve_note(nearest, judgement)


## §1-4 규칙 2: 후보가 여럿이면 기준선에 가장 가까운 노트 우선
func _find_nearest_judgeable_note() -> TimingBarNote:
	var best: TimingBarNote = null
	var best_distance: float = INF
	for note in _active_notes:
		if note.resolved:
			continue
		var distance: float = abs(note.position.x - JUDGE_LINE_X)
		if distance <= GOOD_RANGE and distance < best_distance:
			best = note
			best_distance = distance
	return best


func _resolve_note(note: TimingBarNote, judgement: String) -> void:
	note.resolved = true
	_hits.append(judgement)
	if judgement == "MISS":
		_miss_count += 1
	_apply_weight_update(judgement)
	_play_feedback(judgement, note.pitch_index)
	_show_judgement_popup(note.position, judgement)
	_active_notes.erase(note)
	note.queue_free()


## 판정 결과를 노트 위치에 잠깐 띄워서 보여줌 (플레이어가 어떤 판정이었는지 인지할 수 있도록)
func _show_judgement_popup(note_position: Vector2, judgement: String) -> void:
	var label: Label = Label.new()
	label.text = judgement
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", _judgement_color(judgement))
	label.position = note_position + Vector2(-30.0, -70.0)
	note_container.add_child(label)

	var tween: Tween = create_tween()
	tween.tween_property(label, "position:y", label.position.y - 30.0, 0.5)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5)
	tween.tween_callback(label.queue_free)


func _judgement_color(judgement: String) -> Color:
	match judgement:
		"PERFECT":
			return Color(1.0, 0.85, 0.2)
		"GREAT":
			return Color(0.4, 1.0, 0.4)
		"GOOD":
			return Color(0.6, 0.8, 1.0)
		"MISS":
			return Color(1.0, 0.3, 0.3)
	return Color.WHITE


## §1-7: 가중치 방식 확률 계산 (클램프 + 바닥 보정)
func _apply_weight_update(judgement: String) -> void:
	var n: float = float(skill_level)
	match judgement:
		"PERFECT":
			_epic_weight += 2.0 * n
			_rare_weight += 2.0 * n
			_common_weight -= 4.0 * n
		"GREAT":
			_epic_weight += n
			_rare_weight += n
			_common_weight -= 2.0 * n
		"GOOD":
			pass
		"MISS":
			_epic_weight -= n
			_rare_weight -= n
			_common_weight += 2.0 * n

	_epic_weight = max(_epic_weight, 0.0)
	_rare_weight = max(_rare_weight, 0.0)
	_common_weight = max(_common_weight, 1.0)   # 0으로 나누기 방지용 바닥 보정


func _play_feedback(judgement: String, pitch_index: int) -> void:
	# §1-6: 사운드 피치 매핑 (오디오 자산 없이 로그로만 표시, 실제 프로젝트에서는 AudioStreamPlayer로 교체)
	var pitch_hz: float = 261.63 * pow(2.0, (pitch_index * 2.0) / 12.0)
	print("[Craft] %s (pitch %.1fHz)" % [judgement, pitch_hz])

	_swing_hammer(judgement)

	# §1-9: 이펙트 타이밍
	match judgement:
		"PERFECT":
			_shake_camera(4.0, 0.08)
			_flash_screen(0.1, 0.05)
		"GREAT":
			_shake_camera(2.0, 0.06)
		_:
			pass


## 개발자 요구사항: 클릭 타이밍에 맞춰 망치가 항상 같은 위치(철 위)를 내려침.
## 노트 판정 로직과는 완전히 별개의 시각 연출 레이어.
func _swing_hammer(judgement: String) -> void:
	var rest_position: Vector2 = iron_anvil.position + HAMMER_REST_OFFSET
	var strike_position: Vector2 = iron_anvil.position + HAMMER_STRIKE_OFFSET

	# 판정이 좋을수록 스윙을 더 크고 강하게 (연출 강도 차등)
	var swing_rotation: float = deg_to_rad(15.0)
	var down_duration: float = 0.07
	match judgement:
		"PERFECT":
			swing_rotation = deg_to_rad(30.0)
			down_duration = 0.05
		"GREAT":
			swing_rotation = deg_to_rad(22.0)
			down_duration = 0.06
		"MISS":
			swing_rotation = deg_to_rad(8.0)   # 헛스윙에 가깝게 약하게
			down_duration = 0.09

	hammer.rotation = 0.0
	hammer.position = rest_position

	var tween: Tween = create_tween()
	tween.tween_property(hammer, "position", strike_position, down_duration)
	tween.parallel().tween_property(hammer, "rotation", swing_rotation, down_duration)
	tween.tween_property(hammer, "position", rest_position, down_duration * 1.5)
	tween.parallel().tween_property(hammer, "rotation", 0.0, down_duration * 1.5)


func _shake_camera(amplitude: float, duration: float) -> void:
	var tween: Tween = create_tween()
	var steps: int = 4
	for i in range(steps):
		var offset: Vector2 = Vector2(randf_range(-amplitude, amplitude), randf_range(-amplitude, amplitude))
		tween.tween_property(camera, "offset", offset, duration / steps)
	tween.tween_property(camera, "offset", Vector2.ZERO, duration / steps)


func _flash_screen(alpha: float, duration: float) -> void:
	flash.modulate.a = alpha
	var tween: Tween = create_tween()
	tween.tween_property(flash, "modulate:a", 0.0, duration)


## §1-8: 실패 판정 → §1-7 확률표로 품질 굴림
func _finish_session() -> void:
	_finished = true

	var fail_rate: float = BASE_FAIL_RATE + float(_miss_count) * FAIL_RATE_PER_MISS - float(skill_level) * FAIL_RATE_PER_SKILL
	fail_rate = clamp(fail_rate, 0.0, 0.8)

	var failed: bool = randf() < fail_rate
	var quality: String = ""

	if not failed:
		var total: float = _epic_weight + _rare_weight + _common_weight
		var roll: float = randf() * total
		if roll <= _epic_weight:
			quality = "EPIC"
		elif roll <= _epic_weight + _rare_weight:
			quality = "RARE"
		else:
			quality = "COMMON"

	var result: Dictionary = {"hits": _hits, "failed": failed, "quality": quality}

	result_label.text = ("실패 (재료 일부 소모)" if failed else "완성: %s" % quality)
	print("[Craft] Result: ", result)

	if _time_paused:
		GameClock.request_resume()   # §8-3
		UIModalState.close()
		_time_paused = false

	crafting_finished.emit(result)
