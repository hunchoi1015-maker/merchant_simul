extends Node2D
## 상점 씬 — 구현 기획서 §9 (공간형 허브, 상점 파트)

const NPC_VISITOR_SCENE: PackedScene = preload("res://scenes/shop/npc_visitor.tscn")
const DIALOGUE_BOX_SCENE: PackedScene = preload("res://scenes/dialogue/dialogue_box.tscn")
const CRAFTING_MINIGAME_SCENE: PackedScene = preload("res://scenes/crafting/crafting_minigame.tscn")
const ITEM_SLOT_SCENE: PackedScene = preload("res://scenes/shop/item_slot.tscn")

const ITEM_TYPES := ["HELMET", "ARMOR", "ARM", "LEG", "RING"]
const RARITY_TO_DIFFICULTY := {"COMMON": "EASY", "RARE": "NORMAL", "EPIC": "HARD"}
const VISITOR_TIMEOUT_SECONDS: float = 90.0   # §4 확정값

const SHOP_LIMITS := {"left": 0.0, "top": 0.0, "right": 800.0, "bottom": 500.0}
const SHELF_POSITION := Vector2(150, 60)
const DOOR_POSITION := Vector2(650, 60)
const PLAYER_SPAWN := Vector2(400, 440)
const EXTERIOR_SPAWN_FROM_SHOP := Vector2(200, 230)   # 외부 씬의 ShopDoor 앞
const FLOOR_TINT := Color(0.25, 0.2, 0.18)   # 기존 Floor ColorRect 색과 동일 (§9-1-1 이후 타일 modulate 전략)

@onready var player: FreeMovePlayer = $Player
@onready var shelf_interact: InteractableArea = $Shelf/InteractArea
@onready var crafting_interact: InteractableArea = $CraftingTable/InteractArea
@onready var guestbook_interact: InteractableArea = $GuestbookStand/InteractArea
@onready var door_interact: InteractableArea = $DungeonDoor/InteractArea
@onready var npc_container: Node2D = $NpcContainer

@onready var shelf_panel: Panel = $UI/ShelfPanel
@onready var shelf_slots: Array = [
	$UI/ShelfPanel/VBox/ShelfGrid/ShelfSlot0, $UI/ShelfPanel/VBox/ShelfGrid/ShelfSlot1,
	$UI/ShelfPanel/VBox/ShelfGrid/ShelfSlot2, $UI/ShelfPanel/VBox/ShelfGrid/ShelfSlot3,
	$UI/ShelfPanel/VBox/ShelfGrid/ShelfSlot4, $UI/ShelfPanel/VBox/ShelfGrid/ShelfSlot5,
]
@onready var inventory_container: HBoxContainer = $UI/ShelfPanel/VBox/InventoryScroll/InventoryContainer
@onready var shelf_close_button: Button = $UI/ShelfPanel/VBox/CloseButton

@onready var material_picker_popup: Panel = $UI/MaterialPickerPopup
@onready var material_picker_list: VBoxContainer = $UI/MaterialPickerPopup/VBox/MaterialList
@onready var material_picker_cancel: Button = $UI/MaterialPickerPopup/VBox/CancelButton

@onready var guestbook_popup: Panel = $UI/GuestbookPopup
@onready var guestbook_label: Label = $UI/GuestbookPopup/VBox/HBox/GuestbookLabel
@onready var ledger_label: Label = $UI/GuestbookPopup/VBox/HBox/LedgerLabel
@onready var guestbook_archive_button: Button = $UI/GuestbookPopup/VBox/ButtonRow/ArchiveButton
@onready var guestbook_close_button: Button = $UI/GuestbookPopup/VBox/ButtonRow/CloseButton

@onready var visitor_panel: Panel = $UI/VisitorNotification
@onready var visitor_label: Label = $UI/VisitorNotification/VBox/VisitorLabel
@onready var visitor_timeout_bar: ProgressBar = $UI/VisitorNotification/VBox/TimeoutBar

var pending_visitor: Variant = null
var current_npc: NpcVisitor = null
var _visitor_timer: Timer


func _ready() -> void:
	player.position = PLAYER_SPAWN
	player.set_camera_limits(SHOP_LIMITS["left"], SHOP_LIMITS["top"], SHOP_LIMITS["right"], SHOP_LIMITS["bottom"])

	SpriteAssets.apply_sprite($Shelf/Body, SpriteAssets.object_path("shelf.png"))
	SpriteAssets.apply_sprite($CraftingTable/Body, SpriteAssets.object_path("crafting_table.png"))
	SpriteAssets.apply_sprite($GuestbookStand/Body, SpriteAssets.object_path("guestbook.png"))
	SpriteAssets.apply_sprite($DungeonDoor/Body, SpriteAssets.object_path("door_exit.png"))
	SpriteAssets.apply_tile_texture($FloorTile, SpriteAssets.tile_path("floor_tile.png"), FLOOR_TINT)

	shelf_interact.hint.text = "진열대 (좌클릭)"
	crafting_interact.hint.text = "제작대 (좌클릭)"
	guestbook_interact.hint.text = "방문록 (좌클릭)"
	door_interact.hint.text = "밖으로 나가기"

	shelf_interact.interacted.connect(_open_shelf)
	crafting_interact.interacted.connect(_open_material_picker)
	guestbook_interact.interacted.connect(_open_guestbook)
	door_interact.interacted.connect(_on_door_entered)

	shelf_close_button.pressed.connect(func():
		shelf_panel.visible = false
		UIModalState.close()
	)
	material_picker_cancel.pressed.connect(func():
		material_picker_popup.visible = false
		UIModalState.close()
	)
	guestbook_close_button.pressed.connect(func():
		guestbook_popup.visible = false
		UIModalState.close()
	)
	guestbook_archive_button.pressed.connect(func(): GuestbookState.archive_all())

	for b in [shelf_close_button, material_picker_cancel, guestbook_close_button, guestbook_archive_button]:
		b.focus_mode = Control.FOCUS_NONE

	ShopState.state_changed.connect(_refresh_shelf)
	GuestbookState.guestbook_updated.connect(_refresh_guestbook_popup)
	GuestbookState.ledger_updated.connect(_refresh_guestbook_popup)

	_visitor_timer = Timer.new()
	_visitor_timer.one_shot = true
	_visitor_timer.wait_time = VISITOR_TIMEOUT_SECONDS
	_visitor_timer.timeout.connect(_on_visitor_timeout)
	add_child(_visitor_timer)

	_refresh_shelf()
	_refresh_guestbook_popup()


func _process(_delta: float) -> void:
	if visitor_panel.visible and not _visitor_timer.is_stopped():
		visitor_timeout_bar.value = (1.0 - _visitor_timer.time_left / VISITOR_TIMEOUT_SECONDS) * 100.0

	_check_for_due_visitor()
	_check_npc_interact()


## §4-7: 상점 씬에 있을 때만(=이 씬이 실행 중일 때만) 방문이 응대 가능한 상태로 노출됨
func _check_for_due_visitor() -> void:
	if pending_visitor != null or current_npc != null:
		return
	var due: Variant = VisitSchedule.get_next_due_visitor(GameClock.day_minute)
	if due == null:
		return
	pending_visitor = due
	_spawn_npc(due)


func _spawn_npc(visitor: Dictionary) -> void:
	var npc: NpcVisitor = NPC_VISITOR_SCENE.instantiate()
	npc_container.add_child(npc)
	npc.setup(DOOR_POSITION, SHELF_POSITION, visitor)
	current_npc = npc

	var named_tag: String = "[단골]" if visitor["is_named"] else "[일반]"
	visitor_label.text = "%s %s 방문 — %s\n(다가가서 좌클릭으로 응대하세요)" % [named_tag, visitor["npc_name"], visitor["reason"]]
	visitor_panel.visible = true
	visitor_timeout_bar.value = 0.0
	_visitor_timer.start(VISITOR_TIMEOUT_SECONDS)


func _check_npc_interact() -> void:
	if current_npc == null or pending_visitor == null:
		return
	if FadeTransition.is_fading:
		return
	if not current_npc.can_interact(player.global_position):
		return
	if Input.is_action_just_pressed("interact"):
		_respond_to_visitor()


func _on_visitor_timeout() -> void:
	if pending_visitor != null:
		_resolve_visitor_missed()


func _resolve_visitor_missed() -> void:
	var visitor: Dictionary = pending_visitor
	VisitSchedule.mark_resolved(visitor)
	var npc: Dictionary = NpcDatabase.get_npc(visitor["npc_id"])
	GuestbookState.record_visit(visitor["npc_id"], npc["name"], visitor["reason"], "MISSED")

	pending_visitor = null
	visitor_panel.visible = false
	_visitor_timer.stop()

	if current_npc != null:
		var npc_ref: NpcVisitor = current_npc
		npc_ref.despawned.connect(func(): current_npc = null)
		npc_ref.start_leaving(DOOR_POSITION)


func _respond_to_visitor() -> void:
	var visitor: Dictionary = pending_visitor
	VisitSchedule.mark_resolved(visitor)
	_visitor_timer.stop()
	visitor_panel.visible = false
	pending_visitor = null

	var npc_ref: NpcVisitor = current_npc
	npc_ref.start_dialogue()

	var npc_id: String = visitor["npc_id"]
	var reason: String = visitor["reason"]

	match reason:
		"NEW_PURCHASE":
			var result: Dictionary = ShopState.simulate_npc_purchase_by_npc(npc_id)   # §7-4 연결됨
			var tree: Dictionary = DialogueController.select_dialogue_tree(npc_id, reason)
			_launch_dialogue(npc_id, tree, result["outcome"], npc_ref)
		"REPAIR":
			var worn: Variant = DurabilitySystem.find_most_worn_equipment(npc_id)
			if worn != null:
				DurabilitySystem.repair_item(npc_id, worn["item_instance_id"])
			var tree: Dictionary = DialogueController.select_dialogue_tree(npc_id, reason)
			_launch_dialogue(npc_id, tree, "REPAIRED", npc_ref)
		"CHAT_ONLY":
			var tree: Dictionary = DialogueController.select_dialogue_tree(npc_id, reason)
			_launch_dialogue(npc_id, tree, "CHAT_ONLY", npc_ref)


func _launch_dialogue(npc_id: String, tree: Dictionary, outcome: String, npc_ref: NpcVisitor) -> void:
	var box: DialogueBox = DIALOGUE_BOX_SCENE.instantiate()
	add_child(box)
	box.dialogue_closed.connect(func():
		_refresh_shelf()
		if is_instance_valid(npc_ref):
			npc_ref.despawned.connect(func(): current_npc = null)
			npc_ref.start_leaving(DOOR_POSITION)
	)
	box.start(npc_id, tree, outcome)


# ---- 진열대 ----

func _open_shelf() -> void:
	shelf_panel.visible = true
	UIModalState.open()
	_refresh_shelf()


func _refresh_shelf() -> void:
	for i in range(ShopState.SHELF_SIZE):
		shelf_slots[i].set_item(ShopState.shelf[i])
	for child in inventory_container.get_children():
		child.queue_free()
	for item in ShopState.player_inventory:
		var slot: ItemSlot = ITEM_SLOT_SCENE.instantiate()
		inventory_container.add_child(slot)
		slot.is_shelf_slot = false
		slot.set_item(item)


# ---- 제작대 (§9-8) ----

func _open_material_picker() -> void:
	UIModalState.open()

	for child in material_picker_list.get_children():
		child.queue_free()

	if DungeonState.cargo.is_empty():
		var empty_label: Label = Label.new()
		empty_label.text = "(카고에 재료가 없습니다. 던전에서 채집해오세요)"
		material_picker_list.add_child(empty_label)
	else:
		for i in range(DungeonState.cargo.size()):
			var mat: Dictionary = DungeonState.cargo[i]
			var button: Button = Button.new()
			button.text = "%s (%s) → %s 난이도" % [mat["material_id"], mat["rarity"], RARITY_TO_DIFFICULTY[mat["rarity"]]]
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(_on_material_selected.bind(i))
			material_picker_list.add_child(button)

	material_picker_popup.visible = true


func _on_material_selected(cargo_index: int) -> void:
	material_picker_popup.visible = false
	UIModalState.close()   # 재료선택 모달은 닫힘 (제작 미니게임이 이어서 자기 자신의 모달을 엶)

	var material: Dictionary = DungeonState.remove_from_cargo(cargo_index)
	var difficulty: String = RARITY_TO_DIFFICULTY[material["rarity"]]
	var item_type: String = ITEM_TYPES[randi() % ITEM_TYPES.size()]

	var crafting: Node = CRAFTING_MINIGAME_SCENE.instantiate()
	crafting.difficulty = difficulty
	crafting.show_difficulty_buttons = false
	add_child(crafting)
	crafting.crafting_finished.connect(_on_crafting_finished.bind(material, item_type, crafting))


func _on_crafting_finished(result: Dictionary, material: Dictionary, item_type: String, crafting_node: Node) -> void:
	if not result["failed"]:
		ShopState.create_item_instance(result["quality"], material["material_id"], 1, item_type)
	crafting_node.queue_free()
	player.camera.make_current()


# ---- 방문록 ----

func _open_guestbook() -> void:
	guestbook_popup.visible = true
	UIModalState.open()
	_refresh_guestbook_popup()


func _refresh_guestbook_popup() -> void:
	guestbook_archive_button.disabled = GuestbookState.entries.is_empty()

	var gb_lines: Array = ["=== 방문록 (%d건) ===" % GuestbookState.entries.size()]
	for e in GuestbookState.entries:
		gb_lines.append("%s %s — %s(%s): \"%s\"" % [
			e["timestamp"], e["npc_name"], e["outcome"], e["visit_reason"], e["comment"]
		])
	guestbook_label.text = "\n".join(gb_lines)

	var ledger_lines: Array = ["=== 손님 장부 ==="]
	for npc_id in GuestbookState.ledgers.keys():
		var ledger: Dictionary = GuestbookState.ledgers[npc_id]
		ledger_lines.append("-- %s (%d건) --" % [ledger["npc_name"], ledger["entries"].size()])
	ledger_label.text = "\n".join(ledger_lines)


# ---- 밖으로 나가기 (§9-5, 외부 씬을 거쳐 던전과 연결) ----

func _on_door_entered() -> void:
	# §4-7 연동: 응대 대기 중이던 방문은 즉시 부재(MISSED) 처리
	if pending_visitor != null:
		_resolve_visitor_missed()

	SceneTransitionState.set_spawn(EXTERIOR_SPAWN_FROM_SHOP)
	FadeTransition.transition(func():
		get_tree().change_scene_to_file("res://scenes/exterior/exterior_scene.tscn")
	)
