class_name DialogueBox
extends Control
## 대화창 UI. §5-4(타이프라이터/스킵), §5-5(효과 적용), §5-2(엔딩 처리)
## 사용법: instantiate 후 start(npc_id, tree) 호출

signal dialogue_closed

const TYPE_SPEED_CHARS_PER_SEC: float = 30.0   # §5-4

@onready var npc_line_label: RichTextLabel = $Panel/VBox/NpcLineLabel
@onready var choices_container: VBoxContainer = $Panel/VBox/ChoicesContainer

var _current_tree: Dictionary
var _current_node_id: String = ""
var _npc_id: String = ""
var _outcome_override: String = ""
var _is_typing: bool = false
var _tween: Tween


## outcome을 비워두면 tree의 visit_reason에서 자동 유추됨 (§5-6/§6-1 연동)
func start(npc_id: String, tree: Dictionary, outcome: String = "") -> void:
	_npc_id = npc_id
	_current_tree = tree
	_outcome_override = outcome

	GameClock.request_pause()   # §8-3: 대화 중에는 시간 정지 (기존에 누락되어 있던 연결)
	UIModalState.open()

	var npc: Dictionary = NpcDatabase.get_npc(npc_id)
	npc["visit_count"] += 1

	_show_node(tree["entry_node_id"])


func _show_node(node_id: String) -> void:
	_current_node_id = node_id
	var node: Dictionary = _current_tree["nodes"][node_id]
	_clear_choices()
	_type_text(node["npc_line"])


func _type_text(text: String) -> void:
	npc_line_label.text = text
	npc_line_label.visible_ratio = 0.0
	_is_typing = true

	var duration: float = max(text.length() / TYPE_SPEED_CHARS_PER_SEC, 0.05)
	_tween = create_tween()
	_tween.tween_property(npc_line_label, "visible_ratio", 1.0, duration)
	_tween.finished.connect(_on_type_finished)


func _on_type_finished() -> void:
	_is_typing = false
	_show_choices()


## §5-4: 출력 중 클릭/스페이스 → 즉시 전체 표시. 이미 표시 완료면 무시(선택지로 진행해야 함)
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _is_typing:
		return

	var is_click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var is_space: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE

	if is_click or is_space:
		_skip_typing()
		get_viewport().set_input_as_handled()


func _skip_typing() -> void:
	if _tween:
		_tween.kill()
	npc_line_label.visible_ratio = 1.0
	_is_typing = false
	_show_choices()


func _show_choices() -> void:
	var node: Dictionary = _current_tree["nodes"][_current_node_id]
	var choices: Array = node.get("choices", [])

	if choices.is_empty():
		_finish_dialogue()
		return

	for choice in choices:
		var button: Button = Button.new()
		button.text = choice["player_line"]
		button.focus_mode = Control.FOCUS_NONE   # 스페이스바 오작동 방지 (제작 미니게임에서 겪은 버그와 동일 예방)
		button.pressed.connect(_on_choice_selected.bind(choice))
		choices_container.add_child(button)


func _clear_choices() -> void:
	for child in choices_container.get_children():
		child.queue_free()


func _on_choice_selected(choice: Dictionary) -> void:
	_apply_effects(choice.get("effects", {}))
	_clear_choices()

	var next_id: String = choice.get("next_node_id", "")
	if next_id == "":
		_finish_dialogue()
	else:
		_show_node(next_id)


## §5-5: 선택지 효과 적용 (즉시)
func _apply_effects(effects: Dictionary) -> void:
	if effects.is_empty():
		return

	var npc: Dictionary = NpcDatabase.get_npc(_npc_id)

	if effects.has("affinity_delta"):
		npc["affinity"] = max(0, npc["affinity"] + int(effects["affinity_delta"]))

	if effects.has("set_flag"):
		var flag: Dictionary = effects["set_flag"]
		npc["flags"][flag["key"]] = flag["value"]

	# priceModifier: MVP 미사용, 파싱만 함 (§5-5) — 흥정 시스템 구현 전까지 무시


func _finish_dialogue() -> void:
	if _current_tree.get("is_ending_node", false):
		DialogueController.mark_story_completed(_npc_id)   # §5-2

	if _current_tree["id"] != DialogueController.FALLBACK_TREE_ID:
		var npc: Dictionary = NpcDatabase.get_npc(_npc_id)
		if not npc["dialogue_history"].has(_current_tree["id"]):
			npc["dialogue_history"].append(_current_tree["id"])   # §5-3 일반 NPC 풀 로직용

	# §6-1: 대화가 실제로 재생된 방문은 종료 시점에 방문록 1건 기록
	var npc_name: String = NpcDatabase.get_npc(_npc_id)["name"]
	var visit_reason: String = _current_tree["trigger"]["visit_reason"]
	var outcome: String = _outcome_override if _outcome_override != "" else _infer_outcome(visit_reason)
	GuestbookState.record_visit(_npc_id, npc_name, visit_reason, outcome, _current_tree.get("guestbook_comment", ""))

	GameClock.request_resume()   # §8-3
	UIModalState.close()

	dialogue_closed.emit()
	queue_free()


func _infer_outcome(visit_reason: String) -> String:
	match visit_reason:
		"NEW_PURCHASE":
			return "PURCHASED"
		"REPAIR":
			return "REPAIRED"
		"CHAT_ONLY":
			return "CHAT_ONLY"
	return "CHAT_ONLY"
