class_name NpcVisitor
extends Node2D
## 상점 안을 걸어다니는 NPC 방문자. §9-4

signal despawned

enum State { WALKING_TO_SHELF, BROWSING, IN_DIALOGUE, LEAVING }

const SPEED: float = 128.0        # §9-4: 플레이어와 동일
const INTERACT_RADIUS: float = 48.0

var state: State = State.WALKING_TO_SHELF
var target_position: Vector2
var npc_id: String
var visitor_data: Dictionary

@onready var body: ColorRect = $Body
@onready var hint_icon: Label = $HintIcon


func _ready() -> void:
	hint_icon.visible = false


func setup(door_pos: Vector2, shelf_pos: Vector2, visitor: Dictionary) -> void:
	position = door_pos
	target_position = shelf_pos
	npc_id = visitor["npc_id"]
	visitor_data = visitor
	state = State.WALKING_TO_SHELF

	var npc: Dictionary = NpcDatabase.get_npc(npc_id)
	var sprite_file: String = npc.get("sprite_file", "")
	if sprite_file != "":
		SpriteAssets.apply_sprite(body, SpriteAssets.character_path(sprite_file))


func _process(delta: float) -> void:
	match state:
		State.WALKING_TO_SHELF, State.LEAVING:
			_move_toward(target_position, delta)
		State.BROWSING:
			hint_icon.visible = true


func _move_toward(target: Vector2, delta: float) -> void:
	var direction: Vector2 = target - position
	var step: float = SPEED * delta
	if direction.length() <= step:
		position = target
		_on_arrived()
	else:
		position += direction.normalized() * step


func _on_arrived() -> void:
	if state == State.WALKING_TO_SHELF:
		state = State.BROWSING
	elif state == State.LEAVING:
		despawned.emit()
		queue_free()


## 플레이어가 이 NPC와 상호작용 가능한 상태·거리인지
func can_interact(player_pos: Vector2) -> bool:
	return state == State.BROWSING and global_position.distance_to(player_pos) <= INTERACT_RADIUS


func start_dialogue() -> void:
	state = State.IN_DIALOGUE
	hint_icon.visible = false


func start_leaving(door_pos: Vector2) -> void:
	state = State.LEAVING
	target_position = door_pos
	hint_icon.visible = false
