extends CharacterBody3D

@onready var animation_tree = get_node("AnimationTree")
@onready var animation_state = animation_tree.get("parameters/playback")

@export var move_speed: float = 6.0
@export var acceleration: float = 12.0
@export var deceleration: float = 14.0

# 카메라 참조
@export var camera_node: NodePath
@onready var cam: Camera3D = get_node(camera_node) as Camera3D

# (추가) AbilityManager 참조 및 신호 연결
@export var ability_manager_path: NodePath
@onready var ability_manager: AbilityManager = get_node(ability_manager_path) as AbilityManager if ability_manager_path != NodePath("") else null

# 모델 회전 관련
@export var model_pivot_path: NodePath                  # ModelPivot 지정
@onready var model_pivot: Node3D = get_node(model_pivot_path) as Node3D
@export var turn_speed: float = 10.0                    # 회전 보간 속도
@export var min_face_speed: float = 0.1                 # 이 속도 이상일 때만 회전
@export var forward_axis_is_minus_z: bool = true        # 모델 전방축(-Z 가 기본)

@export var run_threshold: float = 0.15  # 이 속도 이상이면 달리기 상태

# ---------------------------
# 애니메이션 연동(선택 항목)
# ---------------------------
# 1) BlendSpace1D를 사용하는 경우: Running_A의 speed 파라미터를 연동
@export var use_blendspace_1d: bool = false
@export var blend_param_path: StringName = &"parameters/Running_A/blend_position"  # 인스펙터에서 정확 경로 복사 권장
@export var sprint_multiplier: float = 1.0  # 달리기 사용 시 1.0보다 크게

# 2) TimeScale 노드를 사용하는 경우: Running_A 하위 TimeScale의 scale 연동
@export var use_timescale: bool = false
@export var timescale_param_path: StringName = &"parameters/Running_A/TimeScale/scale"  # 인스펙터에서 정확 경로 복사 권장
@export var base_run_speed: float = 4.0
@export var timescale_min: float = 0.7
@export var timescale_max: float = 1.6

# 전환 히스테리시스(튀는 전환 방지): 들어갈 때/나올 때 임계값 분리
@export var run_enter_speed: float = 0.20
@export var run_exit_speed: float = 0.10

# (추가) 캐스트 후 Locomotion으로 복귀하기 위한 타이머
@export var default_cast_duration: float = 0.6
var _cast_timer: Timer

# 내부 상태 캐시
var _is_running: bool = false
# (추가) 현재 캐스팅 중인지 플래그
var _is_casting: bool = false

func _ready() -> void:
	animation_tree.active = true
	# 안전 가드: 필수 노드 확인
	if cam == null:
		push_error("Camera3D not found from 'camera_node'.")
	if model_pivot == null:
		push_error("ModelPivot not found from 'model_pivot_path'.")
	if animation_state == null:
		push_error("AnimationTree playback not found at 'parameters/playback'.")

	# (추가) 캐스트 타이머 생성
	_cast_timer = Timer.new()
	_cast_timer.one_shot = true
	add_child(_cast_timer)
	_cast_timer.timeout.connect(_on_cast_recover)

	# (추가) AbilityManager 신호 연결
	if ability_manager != null:
		ability_manager.cast_success.connect(_on_ability_cast_success)

func _physics_process(delta: float) -> void:
	# --- 이동 입력 (카메라 기준) ---
	var iv := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	)
	if iv.length() > 1.0:
		iv = iv.normalized()

	var basis := cam.global_transform.basis
	var cam_forward := -basis.z; cam_forward.y = 0.0; cam_forward = cam_forward.normalized()
	var cam_right   :=  basis.x; cam_right.y = 0.0;   cam_right   = cam_right.normalized()
	var desired_dir: Vector3 = (cam_right * iv.x + cam_forward * iv.y)
	if desired_dir.length() > 1.0:
		desired_dir = desired_dir.normalized()

	var target_vel := desired_dir * move_speed

	# --- 가감속 (XZ) ---
	var vel := velocity
	var cur_xz := Vector2(vel.x, vel.z)
	var tgt_xz := Vector2(target_vel.x, target_vel.z)
	var rate := acceleration if tgt_xz.length() > cur_xz.length() else deceleration
	cur_xz = cur_xz.lerp(tgt_xz, clamp(rate * delta, 0.0, 1.0))
	vel.x = cur_xz.x
	vel.z = cur_xz.y
	vel.y = 0.0
	velocity = vel
	move_and_slide()

	# --- 모델을 진행 방향으로 회전 (몸체는 회전 X) ---
	var xz_speed := Vector2(velocity.x, velocity.z).length()
	if xz_speed > min_face_speed:
		# 진행 방향 (속도 기반으로 더 안정적으로 회전)
		var dir := Vector3(velocity.x, 0.0, velocity.z).normalized()
		# 모델 전방축에 따라 Yaw 계산
		var target_yaw := (
			atan2(-dir.x, -dir.z) if forward_axis_is_minus_z
			else atan2(dir.x, dir.z)
		)
		# 부드러운 보간 회전 (Y축만)
		var new_yaw := lerp_angle(model_pivot.rotation.y, target_yaw, clamp(turn_speed * delta, 0.0, 1.0))
		model_pivot.rotation = Vector3(0.0, new_yaw, 0.0)

	# 바디가 기울지 않도록 고정(선택)
	rotation = Vector3.ZERO

	# ---------------------------
	# (중요) 캐스팅 중에는 Locomotion 전환을 잠깐 막습니다.
	# ---------------------------
	if _is_casting:
		# 캐스팅 중이면 상태 전환/속도연동을 스킵 (AnimationTree에서 Cast 상태 유지)
		_update_speed_blend_only(xz_speed)  # 블렌드 파라미터만 갱신(필요 시)
		return

	# ---------------------------
	# 애니메이션 상태 전환 (Idle / Running_A)
	# ---------------------------
	# 히스테리시스: 현재 러닝 상태에 따라 다른 임계값 사용
	if _is_running:
		if xz_speed < run_exit_speed:
			_is_running = false
			if animation_state != null:
				animation_state.travel("Idle")
	else:
		if xz_speed > run_enter_speed:
			_is_running = true
			if animation_state != null:
				animation_state.travel("Running_A")

	# ---------------------------
	# 속도 연동 (선택: 둘 중 하나 사용)
	# ---------------------------
	_update_speed_blend_only(xz_speed)

# (추가) 속도 블렌드/타임스케일만 갱신하는 보조 함수
func _update_speed_blend_only(xz_speed: float) -> void:
	# 1) BlendSpace1D: blend_position에 정규화 속도 입력
	if use_blendspace_1d and animation_tree != null:
		var max_run := move_speed * (sprint_multiplier if Input.is_action_pressed("sprint") else 1.0)
		var norm_speed := 0.0
		if max_run > 0.0:
			norm_speed = clamp(xz_speed / max_run, 0.0, 1.0)
		animation_tree.set(blend_param_path, norm_speed)  # 경로 정확히!

	# 2) TimeScale: 러닝 클립 재생 속도를 이동 속도에 비례
	if use_timescale and animation_tree != null:
		var t := 1.0
		if base_run_speed > 0.0:
			t = clamp(xz_speed / base_run_speed, timescale_min, timescale_max)
		animation_tree.set(timescale_param_path, t)

# (추가) AbilityManager로부터 시전 성공 알림 수신
func _on_ability_cast_success(data: AbilityData) -> void:
	# 어떤 상태로 갈지 결정: 1) 데이터에 명시되었으면 그대로, 2) 아니면 이름/키로 추론
	var state: StringName = data.animation_state_name if ("animation_state_name" in data and data.animation_state_name != StringName("")) else _guess_cast_state(data)
	if animation_state != null and state != StringName(""):
		_is_casting = true
		animation_state.travel(state)

		# 시전 시간만큼 캐스트 유지 후 Locomotion 복귀
		var dur := default_cast_duration
		if ("cast_duration" in data and data.cast_duration > 0.0):
			dur = data.cast_duration
		_cast_timer.stop()
		_cast_timer.wait_time = dur
		_cast_timer.start()

# (추가) 캐스트 종료 → Idle/Run 복귀
func _on_cast_recover() -> void:
	_is_casting = false
	# 현재 속도로 Idle/Run 복귀
	var xz_speed := Vector2(velocity.x, velocity.z).length()
	if animation_state != null:
		if xz_speed > run_enter_speed:
			_is_running = true
			animation_state.travel("Running_A")
		else:
			_is_running = false
			animation_state.travel("Idle")

# (추가) AbilityData에 애니메이션 이름이 없다면, 이름/태그로 추론하는 예시
func _guess_cast_state(data: AbilityData) -> StringName:
	# 예: ability_name/핫키로 맵핑 (원하시는 규칙으로 변경 가능)
	if "ability_name" in data and typeof(data.ability_name) == TYPE_STRING:
		var n: String = data.ability_name.to_lower()
		if n.find("q") != -1: return &"Cast_Q"
		if n.find("e") != -1: return &"Cast_E"
		if n.find("r") != -1: return &"Cast_R"
		if n.find("f") != -1: return &"Cast_F"
	# 기본 캐스트
	return &"Cast_Generic"
