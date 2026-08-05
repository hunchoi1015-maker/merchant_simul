extends Node2D
## 던전 씬 — 구현 기획서 §9-1-1 (방 3개: 얕음/중간/깊음)

const GATHER_NODE_SCENE: PackedScene = preload("res://scenes/dungeon/gather_node.tscn")

# 방 전환 시 플레이어가 나타날 위치 (해당 방의 "들어온 문" 바로 안쪽)
# 주의: 반드시 그 문의 InteractableArea 판정 범위 밖에 스폰되어야 함
#      (겹치면 스폰하자마자 body_entered가 다시 발동해 즉시 재전환되는 루프 버그가 생김)
const SPAWN_SHALLOW_FROM_SHOP := Vector2(80, 225)
const SPAWN_SHALLOW_FROM_MID := Vector2(590, 225)   # DoorToMid(670,225, 반폭20) 판정범위(650~690) 밖
const SPAWN_MID_FROM_SHALLOW := Vector2(80, 275)
const SPAWN_MID_FROM_DEEP := Vector2(740, 275)      # DoorToDeep(820,275, 반폭20) 판정범위(800~840) 밖
const SPAWN_DEEP_FROM_MID := Vector2(80, 325)

const EXTERIOR_SPAWN_FROM_DUNGEON := Vector2(500, 230)   # 외부 씬의 DungeonDoor 앞

@onready var player: FreeMovePlayer = $Player

@onready var room_shallow: Node2D = $RoomShallow
@onready var room_mid: Node2D = $RoomMid
@onready var room_deep: Node2D = $RoomDeep

@onready var back_to_shop_door: InteractableArea = $RoomShallow/BackToShopDoor/InteractArea
@onready var door_shallow_to_mid: InteractableArea = $RoomShallow/DoorToMid/InteractArea
@onready var door_mid_to_shallow: InteractableArea = $RoomMid/DoorToShallow/InteractArea
@onready var door_mid_to_deep: InteractableArea = $RoomMid/DoorToDeep/InteractArea
@onready var door_deep_to_mid: InteractableArea = $RoomDeep/DoorToMid/InteractArea

@onready var escape_shallow: InteractableArea = $RoomShallow/EscapeLever/InteractArea
@onready var escape_mid: InteractableArea = $RoomMid/EscapeLever/InteractArea
@onready var escape_deep: InteractableArea = $RoomDeep/EscapeLever/InteractArea

@onready var escape_message_label: Label = $UI/EscapeMessageLabel

var current_room: String = "SHALLOW"
var _rooms: Dictionary


func _ready() -> void:
	_rooms = {"SHALLOW": room_shallow, "MID": room_mid, "DEEP": room_deep}

	_apply_shared_sprites()

	back_to_shop_door.hint.text = "밖으로 나가기"
	door_shallow_to_mid.hint.text = "중간 방으로"
	door_mid_to_shallow.hint.text = "얕은 방으로"
	door_mid_to_deep.hint.text = "깊은 방으로"
	door_deep_to_mid.hint.text = "중간 방으로"
	escape_shallow.hint.text = "긴급 탈출 (골드 소모)"
	escape_mid.hint.text = "긴급 탈출 (골드 소모)"
	escape_deep.hint.text = "긴급 탈출 (골드 소모)"

	back_to_shop_door.interacted.connect(_on_back_to_shop)
	door_shallow_to_mid.interacted.connect(func(): _move_to_room("MID", SPAWN_MID_FROM_SHALLOW))
	door_mid_to_shallow.interacted.connect(func(): _move_to_room("SHALLOW", SPAWN_SHALLOW_FROM_MID))
	door_mid_to_deep.interacted.connect(func(): _move_to_room("DEEP", SPAWN_DEEP_FROM_MID))
	door_deep_to_mid.interacted.connect(func(): _move_to_room("MID", SPAWN_MID_FROM_DEEP))

	escape_shallow.interacted.connect(_on_escape_pressed)
	escape_mid.interacted.connect(_on_escape_pressed)
	escape_deep.interacted.connect(_on_escape_pressed)

	_populate_gather_nodes()
	_enter_room("SHALLOW", SPAWN_SHALLOW_FROM_SHOP)


func _apply_shared_sprites() -> void:
	# 문(던전 방-방 연결문 규격)
	SpriteAssets.apply_sprite($RoomShallow/BackToShopDoor/Body, SpriteAssets.object_path("door_dungeon_room.png"))
	SpriteAssets.apply_sprite($RoomShallow/DoorToMid/Body, SpriteAssets.object_path("door_dungeon_room.png"))
	SpriteAssets.apply_sprite($RoomMid/DoorToShallow/Body, SpriteAssets.object_path("door_dungeon_room.png"))
	SpriteAssets.apply_sprite($RoomMid/DoorToDeep/Body, SpriteAssets.object_path("door_dungeon_room.png"))
	SpriteAssets.apply_sprite($RoomDeep/DoorToMid/Body, SpriteAssets.object_path("door_dungeon_room.png"))

	# 긴급탈출 종
	SpriteAssets.apply_sprite($RoomShallow/EscapeLever/Body, SpriteAssets.object_path("escape_bell.png"))
	SpriteAssets.apply_sprite($RoomMid/EscapeLever/Body, SpriteAssets.object_path("escape_bell.png"))
	SpriteAssets.apply_sprite($RoomDeep/EscapeLever/Body, SpriteAssets.object_path("escape_bell.png"))

	# 바닥 타일 (방마다 기존 Floor 색과 동일한 색조로 modulate)
	SpriteAssets.apply_tile_texture($RoomShallow/FloorTile, SpriteAssets.tile_path("floor_tile.png"), Color(0.22, 0.32, 0.22))
	SpriteAssets.apply_tile_texture($RoomMid/FloorTile, SpriteAssets.tile_path("floor_tile.png"), Color(0.22, 0.22, 0.32))
	SpriteAssets.apply_tile_texture($RoomDeep/FloorTile, SpriteAssets.tile_path("floor_tile.png"), Color(0.32, 0.22, 0.22))


func _populate_gather_nodes() -> void:
	for node_id in DungeonState.node_instances.keys():
		var data: Dictionary = DungeonState.node_instances[node_id]
		var room_node: Node2D = _rooms[data["room"]]
		var gather: GatherNodeVisual = GATHER_NODE_SCENE.instantiate()
		room_node.add_child(gather)
		gather.position = data["position"]
		gather.setup(node_id)


func _enter_room(room_id: String, spawn_position: Vector2) -> void:
	for id in _rooms.keys():
		var room: Node2D = _rooms[id]
		room.visible = (id == room_id)
		# 안 보이는 방은 처리(입력/물리)까지 완전히 멈춰서, 백그라운드에서 몰래 진행되는 일 방지
		room.process_mode = Node.PROCESS_MODE_INHERIT if id == room_id else Node.PROCESS_MODE_DISABLED

	current_room = room_id
	player.position = spawn_position

	var size: Vector2 = DungeonState.ROOM_SIZES[room_id]
	player.set_camera_limits(0, 0, size.x, size.y)


func _move_to_room(room_id: String, spawn_position: Vector2) -> void:
	FadeTransition.transition(func():
		_enter_room(room_id, spawn_position)
	)


func _on_back_to_shop() -> void:
	SceneTransitionState.set_spawn(EXTERIOR_SPAWN_FROM_DUNGEON)
	FadeTransition.transition(func():
		get_tree().change_scene_to_file("res://scenes/exterior/exterior_scene.tscn")
	)


## §9-5: 방 기준 긴급 탈출
func _on_escape_pressed() -> void:
	var cost: int = DungeonState.get_emergency_escape_cost(current_room)
	if ShopState.gold < cost:
		escape_message_label.text = "골드가 부족합니다 (%d G 필요)" % cost
		return

	ShopState.gold -= cost
	escape_message_label.text = ""
	SceneTransitionState.set_spawn(EXTERIOR_SPAWN_FROM_DUNGEON)
	FadeTransition.transition(func():
		get_tree().change_scene_to_file("res://scenes/exterior/exterior_scene.tscn")
	)
