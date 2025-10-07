# AbilityBar.gd
extends HBoxContainer

@onready var slots: Array = [get_child(0), get_child(1), get_child(2), get_child(3)]

# 외부에서 연결 (플레이어 스탯/마나 등)
@export var ability_manager: AbilityManager

func _ready() -> void:
	for s in slots:
		s.request_cast.connect(_on_request_cast)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("skill_q"): _trigger_index(0)
	if event.is_action_pressed("skill_e"): _trigger_index(1)
	if event.is_action_pressed("skill_r"): _trigger_index(2)
	if event.is_action_pressed("skill_f"): _trigger_index(3)

func _trigger_index(i: int) -> void:
	if i < 0 or i >= slots.size(): return
	var slot: AbilitySlot = slots[i]
	if slot.data == null: return
	if slot.is_ready():
		_on_request_cast(slot, slot.data)
	
func _on_request_cast(slot: AbilitySlot, data: AbilityData) -> void:
	if ability_manager == null or data == null:
		print("[DBG] cast blocked: manager or data null")
		return
	var ok: bool = ability_manager.try_cast(data)   # call() 대신 직접 호출 권장
	print("[DBG] try_cast -> ", ok)
	if ok:
		for s in slots:
			if s.data == data:
				print("[DBG] start_cooldown on slot with ", data.ability_name)
				s.start_cooldown(data.base_cooldown)
				break
