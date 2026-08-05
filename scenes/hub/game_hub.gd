extends Control
## 통합 허브 씬 — 메뉴형 통합 (상점/던전 탭 전환)
## 참고: 구현 기획서 §1~§8 전체 통합
##
## 알려진 단순화: 공간형 이동이 아니라 탭 전환이라, §2의 "왕복 리스크"(걸어서 되돌아오는 시간)는
## 이번 통합 단계에서는 구현되지 않음. 추후 공간형 허브로 갈 때 다시 다룰 부분.

const ITEM_SLOT_SCENE: PackedScene = preload("res://scenes/shop/item_slot.tscn")
const DIALOGUE_BOX_SCENE: PackedScene = preload("res://scenes/dialogue/dialogue_box.tscn")
const CRAFTING_MINIGAME_SCENE: PackedScene = preload("res://scenes/crafting/crafting_minigame.tscn")
const PLAYER_DUNGEON_SCENE: PackedScene = preload("res://scenes/dungeon/player_dungeon.tscn")

const ITEM_TYPES := ["HELMET", "ARMOR", "ARM", "LEG", "RING"]
const RARITY_TO_DIFFICULTY := {"COMMON": "EASY", "RARE": "NORMAL", "EPIC": "HARD"}

const VISITOR_TIMEOUT_SECONDS: float = 90.0   # 길게 잡음 (요청 반영)

# ---- 상단 바 ----
@onready var clock_label: Label = $TopBar/ClockLabel
@onready var gold_label: Label = $TopBar/GoldLabel
@onready var cargo_label: Label = $TopBar/CargoLabel

# ---- 탭 ----
@onready var shop_tab_button: Button = $TabRow/ShopTabButton
@onready var dungeon_tab_button: Button = $TabRow/DungeonTabButton

# ---- 상점 패널 ----
@onready var shop_panel: Control = $ShopPanel
@onready var shelf_slots: Array = [
	$ShopPanel/ShelfGrid/ShelfSlot0, $ShopPanel/ShelfGrid/ShelfSlot1,
	$ShopPanel/ShelfGrid/ShelfSlot2, $ShopPanel/ShelfGrid/ShelfSlot3,
	$ShopPanel/ShelfGrid/ShelfSlot4, $ShopPanel/ShelfGrid/ShelfSlot5,
]
@onready var inventory_container: HBoxContainer = $ShopPanel/InventoryScroll/InventoryContainer
@onready var craft_button: Button = $ShopPanel/ButtonRow/CraftButton
@onready var guestbook_button: Button = $ShopPanel/ButtonRow/GuestbookButton

@onready var material_picker_popup: Panel = $ShopPanel/MaterialPickerPopup
@onready var material_picker_list: VBoxContainer = $ShopPanel/MaterialPickerPopup/VBox/MaterialList
@onready var material_picker_cancel: Button = $ShopPanel/MaterialPickerPopup/VBox/CancelButton

@onready var visitor_panel: Panel = $ShopPanel/VisitorNotification
@onready var visitor_label: Label = $ShopPanel/VisitorNotification/VBox/VisitorLabel
@onready var visitor_respond_button: Button = $ShopPanel/VisitorNotification/VBox/RespondButton
@onready var visitor_timeout_bar: ProgressBar = $ShopPanel/VisitorNotification/VBox/TimeoutBar

@onready var guestbook_popup: Panel = $GuestbookPopup
@onready var guestbook_label: Label = $GuestbookPopup/VBox/HBox/GuestbookLabel
@onready var ledger_label: Label = $GuestbookPopup/VBox/HBox/LedgerLabel
@onready var guestbook_archive_button: Button = $GuestbookPopup/VBox/ButtonRow/ArchiveButton
@onready var guestbook_close_button: Button = $GuestbookPopup/VBox/ButtonRow/CloseButton

# ---- 던전 패널 ----
@onready var dungeon_panel: Node2D = $DungeonPanel
@onready var dungeon_tile_container: Node2D = $DungeonPanel/TileContainer
@onready var dungeon_cargo_label: Label = $DungeonPanel/UI/CargoLabel
@onready var dungeon_escape_button: Button = $DungeonPanel/UI/EscapeButton
@onready var dungeon_escape_result: Label = $DungeonPanel/UI/EscapeResultLabel

var _dungeon_player: Node2D
var _dungeon_tile_visuals: Dictionary = {}

var current_location: String = "SHOP"
var pending_visitor: Variant = null
var _visitor_timer: Timer


func _ready() -> void:
	shop_tab_button.pressed.connect(func(): _switch_location("SHOP"))
	dungeon_tab_button.pressed.connect(func(): _switch_location("DUNGEON"))
	craft_button.pressed.connect(_on_craft_pressed)
	material_picker_cancel.pressed.connect(func(): material_picker_popup.visible = false)
	guestbook_button.pressed.connect(_open_guestbook)
	guestbook_close_button.pressed.connect(func(): guestbook_popup.visible = false)
	guestbook_archive_button.pressed.connect(_on_archive_pressed)
	visitor_respond_button.pressed.connect(_on_visitor_respond_pressed)
	dungeon_escape_button.pressed.connect(_on_escape_pressed)

	for b in [shop_tab_button, dungeon_tab_button, craft_button, material_picker_cancel,
			guestbook_button, guestbook_close_button, guestbook_archive_button,
			visitor_respond_button, dungeon_escape_button]:
		b.focus_mode = Control.FOCUS_NONE

	ShopState.state_changed.connect(_refresh_shop)
	GuestbookState.guestbook_updated.connect(_refresh_guestbook_popup)
	GuestbookState.ledger_updated.connect(_refresh_guestbook_popup)

	_visitor_timer = Timer.new()
	_visitor_timer.one_shot = true
	_visitor_timer.wait_time = VISITOR_TIMEOUT_SECONDS
	_visitor_timer.timeout.connect(_on_visitor_timeout)
	add_child(_visitor_timer)

	_setup_dungeon_visuals()
	_switch_location("SHOP")
	_refresh_shop()
	_refresh_guestbook_popup()


func _process(_delta: float) -> void:
	clock_label.text = "%s (Day %d, %s)" % [
		GameClock.get_time_string(), GameClock.current_day,
		("Night" if GameClock.is_night else "Day"),
	]
	gold_label.text = "골드: %d" % ShopState.gold
	cargo_label.text = "카고: %d / %d" % [DungeonState.cargo.size(), DungeonState.CARGO_CAPACITY]

	if current_location == "DUNGEON":
		dungeon_cargo_label.text = "카고: %d / %d" % [DungeonState.cargo.size(), DungeonState.CARGO_CAPACITY]
		_update_dungeon_visuals()

	if visitor_panel.visible and not _visitor_timer.is_stopped():
		visitor_timeout_bar.value = (1.0 - _visitor_timer.time_left / VISITOR_TIMEOUT_SECONDS) * 100.0

	_check_for_due_visitor()


func _switch_location(new_location: String) -> void:
	# §4-7: 플레이어가 상점을 벗어나면, 응대 대기 중이던 방문도 즉시 부재(MISSED) 처리
	if pending_visitor != null and new_location != "SHOP":
		_resolve_visitor_missed(pending_visitor)

	current_location = new_location
	shop_panel.visible = (new_location == "SHOP")
	dungeon_panel.visible = (new_location == "DUNGEON")
	shop_tab_button.button_pressed = (new_location == "SHOP")
	dungeon_tab_button.button_pressed = (new_location == "DUNGEON")

	# 던전 패널이 안 보일 때 백그라운드에서 입력을 계속 처리해버리는 문제 방지
	# (Godot은 visible=false여도 _process/입력을 계속 실행하므로, process_mode로 아예 멈춰야 함)
	dungeon_panel.process_mode = Node.PROCESS_MODE_INHERIT if new_location == "DUNGEON" else Node.PROCESS_MODE_DISABLED


## §4-7: 상점에 있을 때만 방문 시도가 응대 가능한 상태로 노출됨
func _check_for_due_visitor() -> void:
	if pending_visitor != null:
		return
	if current_location != "SHOP":
		return

	var due: Variant = VisitSchedule.get_next_due_visitor(GameClock.day_minute)
	if due == null:
		return

	pending_visitor = due
	_show_visitor_notification(due)


func _show_visitor_notification(visitor: Dictionary) -> void:
	var named_tag: String = "[단골]" if visitor["is_named"] else "[일반]"
	visitor_label.text = "%s %s 방문 — %s" % [named_tag, visitor["npc_name"], visitor["reason"]]
	visitor_panel.visible = true
	visitor_timeout_bar.value = 0.0
	_visitor_timer.start(VISITOR_TIMEOUT_SECONDS)


func _on_visitor_timeout() -> void:
	if pending_visitor != null:
		_resolve_visitor_missed(pending_visitor)


func _resolve_visitor_missed(visitor: Dictionary) -> void:
	VisitSchedule.mark_resolved(visitor)
	var npc: Dictionary = NpcDatabase.get_npc(visitor["npc_id"])
	GuestbookState.record_visit(visitor["npc_id"], npc["name"], visitor["reason"], "MISSED")
	_clear_visitor_notification()


func _clear_visitor_notification() -> void:
	pending_visitor = null
	visitor_panel.visible = false
	_visitor_timer.stop()


func _on_visitor_respond_pressed() -> void:
	if pending_visitor == null:
		return

	var visitor: Dictionary = pending_visitor
	VisitSchedule.mark_resolved(visitor)
	_visitor_timer.stop()
	visitor_panel.visible = false
	pending_visitor = null

	var npc_id: String = visitor["npc_id"]
	var reason: String = visitor["reason"]

	match reason:
		"NEW_PURCHASE":
			var result: Dictionary = ShopState.simulate_npc_purchase_by_npc(npc_id)   # §7-4 연결됨
			var tree: Dictionary = DialogueController.select_dialogue_tree(npc_id, reason)
			_launch_dialogue(npc_id, tree, result["outcome"])
		"REPAIR":
			var worn: Variant = DurabilitySystem.find_most_worn_equipment(npc_id)
			if worn != null:
				DurabilitySystem.repair_item(npc_id, worn["item_instance_id"])
			var tree: Dictionary = DialogueController.select_dialogue_tree(npc_id, reason)
			_launch_dialogue(npc_id, tree, "REPAIRED")
		"CHAT_ONLY":
			var tree: Dictionary = DialogueController.select_dialogue_tree(npc_id, reason)
			_launch_dialogue(npc_id, tree, "CHAT_ONLY")


func _launch_dialogue(npc_id: String, tree: Dictionary, outcome: String) -> void:
	var box: DialogueBox = DIALOGUE_BOX_SCENE.instantiate()
	add_child(box)
	box.dialogue_closed.connect(_refresh_shop)
	box.start(npc_id, tree, outcome)


# ---- 제작 (§1 ↔ §2 ↔ §3 연결) ----

func _on_craft_pressed() -> void:
	_populate_material_picker()
	material_picker_popup.visible = true


func _populate_material_picker() -> void:
	for child in material_picker_list.get_children():
		child.queue_free()

	if DungeonState.cargo.is_empty():
		var empty_label: Label = Label.new()
		empty_label.text = "(카고에 재료가 없습니다. 던전에서 채집해오세요)"
		material_picker_list.add_child(empty_label)
		return

	for i in range(DungeonState.cargo.size()):
		var mat: Dictionary = DungeonState.cargo[i]
		var button: Button = Button.new()
		button.text = "%s (%s) → %s 난이도" % [mat["material_id"], mat["rarity"], RARITY_TO_DIFFICULTY[mat["rarity"]]]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_material_selected.bind(i))
		material_picker_list.add_child(button)


## §1-3: 재료 등급이 제작 난이도를 자동 결정 (COMMON→EASY, RARE→NORMAL, EPIC→HARD)
func _on_material_selected(cargo_index: int) -> void:
	material_picker_popup.visible = false
	var material: Dictionary = DungeonState.remove_from_cargo(cargo_index)
	var difficulty: String = RARITY_TO_DIFFICULTY[material["rarity"]]
	var item_type: String = ITEM_TYPES[randi() % ITEM_TYPES.size()]   # 레시피 시스템 전까지는 랜덤

	var crafting: Node = CRAFTING_MINIGAME_SCENE.instantiate()
	crafting.difficulty = difficulty
	crafting.show_difficulty_buttons = false
	add_child(crafting)
	crafting.crafting_finished.connect(_on_crafting_finished.bind(material, item_type, crafting))


func _on_crafting_finished(result: Dictionary, material: Dictionary, item_type: String, crafting_node: Node) -> void:
	if not result["failed"]:
		ShopState.create_item_instance(result["quality"], material["material_id"], 1, item_type)
	crafting_node.queue_free()


# ---- 방문록 ----

func _open_guestbook() -> void:
	guestbook_popup.visible = true
	_refresh_guestbook_popup()


func _on_archive_pressed() -> void:
	GuestbookState.archive_all()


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


# ---- 상점 UI 갱신 ----

func _refresh_shop() -> void:
	for i in range(ShopState.SHELF_SIZE):
		shelf_slots[i].set_item(ShopState.shelf[i])

	for child in inventory_container.get_children():
		child.queue_free()
	for item in ShopState.player_inventory:
		var slot: ItemSlot = ITEM_SLOT_SCENE.instantiate()
		inventory_container.add_child(slot)
		slot.is_shelf_slot = false
		slot.set_item(item)


# ---- 던전 (플레이스홀더 시각화, §2) ----

func _setup_dungeon_visuals() -> void:
	_dungeon_player = PLAYER_DUNGEON_SCENE.instantiate()
	dungeon_panel.add_child(_dungeon_player)

	for tile_index in range(0, DungeonState.TOTAL_TILES + 1):
		var rect: ColorRect = ColorRect.new()
		rect.size = Vector2(28, 28)
		rect.position = Vector2(tile_index * 32.0 - 14.0, -14.0)
		rect.color = _zone_color(DungeonState.get_zone_for_tile(tile_index))
		dungeon_tile_container.add_child(rect)
		_dungeon_tile_visuals[tile_index] = rect


func _update_dungeon_visuals() -> void:
	for tile_index in DungeonState.node_instances.keys():
		var data: Dictionary = DungeonState.node_instances[tile_index]
		var rect: ColorRect = _dungeon_tile_visuals[tile_index]
		match data["status"]:
			"AVAILABLE":
				rect.color = _rarity_color(data["rarity"])
			"IN_PROGRESS":
				rect.color = Color.WHITE
			"DEPLETED":
				rect.color = Color(0.2, 0.2, 0.2)


func _zone_color(zone_name: String) -> Color:
	match zone_name:
		"SHALLOW":
			return Color(0.35, 0.55, 0.35)
		"MID":
			return Color(0.35, 0.35, 0.55)
		"DEEP":
			return Color(0.55, 0.35, 0.35)
	return Color.GRAY


func _rarity_color(rarity: String) -> Color:
	match rarity:
		"COMMON":
			return Color(0.8, 0.8, 0.8)
		"RARE":
			return Color(0.3, 0.5, 1.0)
		"EPIC":
			return Color(1.0, 0.6, 0.0)
	return Color.WHITE


func _on_escape_pressed() -> void:
	var cost: int = DungeonState.get_emergency_escape_cost(_dungeon_player.current_tile_index)
	dungeon_escape_result.text = "긴급 탈출: %d 골드 소모 (타일 %d) — 상점으로 복귀" % [cost, _dungeon_player.current_tile_index]
	_switch_location("SHOP")
