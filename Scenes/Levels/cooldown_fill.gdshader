// cooldown_rect_radial_on_rect.shader
shader_type canvas_item;

/*
  progress : 남은 쿨다운 비율 (1.0 = 전체 덮임, 0.0 = 없음)
  start_angle_deg : 시작 각도(도). 0=오른쪽(+X), 90=아래(+Y), 180=왼쪽, 270=위(-Y)
                    "12시 방향 시작"이면 270 권장.
  clockwise : 시계방향 여부 (true=시계방향, false=반시계)
  angular_feather : 각도 경계의 부드러움(0이면 날카로운 경계)
  use_circle_mask : true면 원(반지름) 안에만 그립니다. false면 사각형 전역에 "부채꼴 경계선"만 표시됨.
  radius_inset : 원 마스크의 안쪽 여백(0~0.45 정도 권장). 커질수록 원이 작아짐.
  radius_feather: 원 가장자리의 부드러움
  rect_size : 사각형의 실제 픽셀 크기(Aspect 보정용). 스크립트에서 ColorRect.size를 넣어주세요.
*/
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float start_angle_deg = 90.0; // 12시 시작
uniform bool  clockwise = true;

uniform float angular_feather : hint_range(0.0, 0.2) = 0.01;

uniform bool  use_circle_mask = false;
uniform float radius_inset    : hint_range(0.0, 0.45) = 0.0;
uniform float radius_feather  : hint_range(0.0, 0.2) = 0.0;

uniform vec2  rect_size = vec2(64.0, 64.0); // 스크립트에서 실제 사이즈로 갱신

uniform vec4  overlay_color : source_color = vec4(0.0, 0.0, 0.0, 0.65);


void fragment() {
    // 중심을 (0,0)로 이동. UV는 오른쪽이 +X, 아래가 +Y
    vec2 uv = UV - vec2(0.5);

    // 비정사각형일 때 원형 왜곡 방지: X축을 세로 길이에 맞춰 보정
    vec2 scale = vec2(rect_size.x / max(rect_size.y, 1.0), 1.0);
    vec2 uvs = uv * 2.0 * scale;  // [-? , ?], 중심 기준 좌표

    // 각도(0..1)로 변환
    float ang = atan(uvs.y, uvs.x);                     // [-PI, PI]
    float ang01 = (ang + PI) / (2.0 * PI);              // [0, 1)
    float start01 = fract(start_angle_deg / 360.0);     // [0, 1)

    // 시작각을 0으로 회전한 상대각 (CCW 기준 증가)
    float rel = fract(ang01 - start01);                 // [0, 1)

    // 시계방향이면 "끝에서부터" 줄어들도록 임계값 계산
    float target = clockwise ? (1.0 - progress) : progress;

    // 각도 경계(부드러움 포함). rel >= target이면 채워짐.
    float edge = rel - target;
    float fill_ang = smoothstep(0.0, angular_feather, edge); // 0→1 전환

    // (옵션) 원 마스크: 반지름이 1 - radius_inset 이하인 영역만 표시
    float fill_rad = 1.0;
    if (use_circle_mask) {
        float r = length(uvs); // 보정된 반지름
        float inner = 1.0 - radius_inset;
        // r <= inner 일 때 1, 바깥으로 갈수록 0
        fill_rad = 1.0 - smoothstep(inner - radius_feather, inner + radius_feather, r);
    }

    float fill = clamp(fill_ang * fill_rad, 0.0, 1.0);
    COLOR = vec4(overlay_color.rgb, overlay_color.a * fill);
}
