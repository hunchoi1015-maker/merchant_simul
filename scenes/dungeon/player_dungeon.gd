extends Node2D
## 플레이어 던전 이동 & 채집
## 참고: 구현 기획서 §2-1(이동), §2-2(채집), §2-6(막다른 길)
##
## 입력: move_left(A) / move_right(D) — 좌우 2방향만 존재(선형 구조)
##       interact(좌클릭, 누르고 있기) — 인접 노드 채집

const TILE_SIZE: float = 32.0
const MOVE_DURATION: float = 0.25       # §2-1: 타일당 0.25초
const INTERACT_DURATION: float = 2.0    # §2-2: 채집 상호작용 2초
const BUFFER_WINDOW: float = 0.1        # §2-1: 입력 버퍼링 허용 시간

var current_tile_index: int = 0
var target_tile_index: int = 0
var is_moving: bool = false
var facing_direction: String = "FORWARD"

var _buffered_direction: int = 0
var _buffer_timer: float = 0.0

var _active_interaction_tile: int = -1


func _ready() -> void:
	position.x = current_tile_index * TILE_SIZE


func _process(delta: float) -> void:
	_handle_movement_input(delta)
	_handle_interact_input(delta)


func _handle_movement_input(delta: float) -> void:
	var input_dir: int = 0
	if Input.is_action_pressed("move_left"):
		input_dir -= 1
	if Input.is_action_pressed("move_right"):
		input_dir += 1

	if is_moving:
		# §2-1: 이동 중 새 입력은 0.1초 이내 큐잉, 그 이상 지난 입력은 무시
		if input_dir != 0:
			_buffered_direction = input_dir
			_buffer_timer = BUFFER_WINDOW
		elif _buffer_timer > 0.0:
			_buffer_timer -= delta
			if _buffer_timer <= 0.0:
				_buffered_direction = 0
		return

	if input_dir != 0:
		_try_start_move(input_dir)
	elif _buffered_direction != 0:
		_try_start_move(_buffered_direction)
		_buffered_direction = 0


func _try_start_move(direction: int) -> void:
	var new_target: int = current_tile_index + direction

	# §2-6: 타일 0(입구) 후진 무시, 타일 60(끝) 전진 무시 — 수동 방향전환만 허용
	if new_target < 0 or new_target > DungeonState.TOTAL_TILES:
		return

	# §2-2: 채집 상호작용 중 이동 시작 → 진행률은 유지된 채 상호작용만 중단(일시정지)
	_active_interaction_tile = -1

	target_tile_index = new_target
	facing_direction = "FORWARD" if direction > 0 else "BACKWARD"
	is_moving = true

	var tween: Tween = create_tween()
	tween.tween_property(self, "position:x", target_tile_index * TILE_SIZE, MOVE_DURATION)
	tween.finished.connect(_on_move_finished)


func _on_move_finished() -> void:
	current_tile_index = target_tile_index
	is_moving = false


func _handle_interact_input(delta: float) -> void:
	# §2-9: 이동 중(tween 진행 중)에는 상호작용 입력 무시
	if is_moving:
		return
	if not Input.is_action_pressed("interact"):
		return

	var node_tile: int = _find_nearby_node()
	if node_tile == -1:
		return

	_active_interaction_tile = node_tile
	_progress_interaction(node_tile, delta)


## 현재 위치와 인접한(±1칸) 채집 가능(DEPLETED 아닌) 노드를 찾음
func _find_nearby_node() -> int:
	for tile_index in DungeonState.node_instances.keys():
		var data: Dictionary = DungeonState.node_instances[tile_index]
		if data["status"] == "DEPLETED":
			continue
		if abs(tile_index - current_tile_index) <= 1:
			return tile_index
	return -1


func _progress_interaction(tile_index: int, delta: float) -> void:
	var data: Dictionary = DungeonState.node_instances[tile_index]
	data["status"] = "IN_PROGRESS"
	data["progress_seconds"] = min(data["progress_seconds"] + delta, INTERACT_DURATION)

	if data["progress_seconds"] >= INTERACT_DURATION:
		_complete_gathering(tile_index, data)


func _complete_gathering(tile_index: int, data: Dictionary) -> void:
	var added: bool = DungeonState.add_to_cargo(data["material_id"], data["rarity"])
	if not added:
		print("[Cargo] 카고가 가득 찼습니다 — 자원 획득 실패 (§2-3)")
	data["status"] = "DEPLETED"
	_active_interaction_tile = -1
