# AbilitySlot.gd
extends Control
class_name AbilitySlot

signal request_cast(slot: AbilitySlot, data: AbilityData)  # 상위(AbilityBar)로 "시전 요청" 알림

@export var data: AbilityData
@onready var btn: Button = $Button
@onready var icon: TextureRect = $Button/TextureRect
@onready var keycap: Label = $Label
@onready var cooldown_rect: ColorRect = $ColorRect
@onready var cooldown_text: Label = $CooldownText

var cooldown_left := 0.0
var cooldown_total := 0.0
var cooldown_mat: ShaderMaterial

func _ready() -> void:
	assert(data != null, "AbilitySlot: data(AbilityData)가 설정되어야 합니다.")
	icon.texture = data.icon
	keycap.text = data.hotkey_label
	btn.flat = true
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.pressed.connect(_on_pressed)

	# 툴팁 (간단 모드)
	tooltip_text = "%s\nCost: %d MP\nCooldown: %.1fs\n\n%s" % [
		data.ability_name, data.mana_cost, data.base_cooldown, data.description
	]

	cooldown_total = data.base_cooldown
	cooldown_mat = cooldown_rect.material as ShaderMaterial
	_update_cooldown_ui()

func _process(delta: float) -> void:
	if cooldown_left > 0.0:
		cooldown_left = max(cooldown_left - delta, 0.0)
		_update_cooldown_ui()

func start_cooldown(sec: float = -1.0) -> void:
	if sec > 0.0:
		cooldown_total = sec
	cooldown_left = cooldown_total
	_update_cooldown_ui()

func is_ready() -> bool:
	return cooldown_left <= 0.0

func _update_cooldown_ui() -> void:
	var p := 0.0
	if cooldown_total > 0.0:
		p = clamp(cooldown_left / cooldown_total, 0.0, 1.0)
	# 셰이더에 남은 비율 전달 (1=가득 덮임)
	if cooldown_mat:
		cooldown_mat.set_shader_parameter("progress", p)
	# 숫자 표기
	cooldown_text.visible = cooldown_left > 0.0
	if cooldown_text.visible:
		cooldown_text.text = str(roundf(cooldown_left * 10.0) / 10.0)
	# 비활성화(색 바램 등)
	btn.disabled = cooldown_left > 0.0
	modulate = Color(1,1,1,1) if is_ready() else Color(0.8,0.8,0.8,1)

func _on_pressed() -> void:
	if data:
		emit_signal("request_cast", self, data)   # ← self 포함
