
extends Node
class_name AbilityManager

# (추가) 시전 성공 신호: 플레이어가 듣고 애니메이션 전환
signal cast_success(data: AbilityData)

var current_mana: int = 300

func try_cast(data: AbilityData) -> bool:
    if current_mana < data.mana_cost:
        # 부족 사운드/플래시 등
        return false
    # TODO: 타겟/거리/쿨타임/상태이상 등 추가 체크
    current_mana -= data.mana_cost
    # 실제 스킬 발사/효과 재생
    _spawn_ability_effect(data)

    # (추가) 캐스트 성공을 외부로 알림 → Player가 이 신호를 받아 애니메이션 전환
    emit_signal("cast_success", data)

    return true

func _spawn_ability_effect(data: AbilityData) -> void:
    # 이펙트/피격 판정/프로젝타일 등
    pass
