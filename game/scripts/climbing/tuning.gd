class_name Tuning
extends RefCounted
## docs/04 초기 조정표의 판정 수치. 04와 값이 달라지면 04를 같은 변경에서 고친다.
## 모든 값은 조정용 초깃값이며 검증된 값이 아니다.

## 조정 버전(docs/09 tuning_version). 판정 수치·규칙이 바뀌면 올린다.
## 1: v0.4 거리 기반, 2: v0.5 방향·3D 거리·지지 하중, 3: v0.5 무브별 선호·의도 비용, 4: v0.6 접점 품질·그립 방식
## 7: 데드포인트 규칙 제거(2026-11-05 사용자 결정)
const TUNING_VERSION := 12  # 한 손 런지 추가

const TICK_HZ := 60
const DT := 1.0 / TICK_HZ

# 체형 (좌표·크기 계약)
# 2026-11-13 더미 몸(docs/39, 사용자 더미 temp/reference_climber.glb): 키 1.71m, 어깨 골반 위 0.49, 팔 0.35/0.38(손 접점),
# 다리 0.41/0.40. B안 값: 팔 0.20/0.35, 다리 0.41/0.375, 어깨 (0.18, 0.67), 고관절 0.10.
# 2026-11-11 사용자 결정 B안(docs/35 §6): Tripo 캐릭터 비율에 게임 몸을 맞춤. 키 1.99m 유지, 팔 ×0.71, 다리 ×0.78,
# 몸통 김(어깨가 골반 위 0.67), 머리 1.4배. 이전 값: 팔 0.40/0.38, 다리 0.52/0.48, 어깨 (0.20, 0.55), 고관절 0.14.
const ARM_UPPER := 0.35   # 어깨→팔꿈치
const ARM_LOWER := 0.38   # 팔꿈치→손 접점(손가락 뿌리). 아래팔 0.29 + 손바닥 0.09
const LEG_UPPER := 0.41
const LEG_LOWER := 0.40
const SHOULDER_OFFSET := Vector2(0.175, 0.49) # X는 좌우 부호 적용
const HIP_OFFSET := Vector2(0.095, 0.0)
const ARM_REACH_NOMINAL := Vector2(0.16, 0.73)
const LEG_REACH_NOMINAL := Vector2(0.24, 0.81)
const ELBOW_BEND_DEG := Vector2(5.0, 155.0)
const KNEE_BEND_DEG := Vector2(5.0, 145.0)
const BODY_ANGLE_LIMIT_DEG := 25.0
const PELVIS_YAW_LIMIT_DEG := 40.0   # 04 §3, §10.1
const SHOULDER_YAW_DEPTH := 0.155    # 04 §10.1 어깨 깊이 계수
const HIP_YAW_DEPTH := 0.095         # 04 §10.1 고관절 깊이 계수

# 목표 자세 비용
const PREF_ARM := 0.49
const PREF_LEG := 0.63
const W_HAND := 1.00
const W_FOOT := 1.25
const W_ANGLE := 0.20
const W_LATERAL := 0.10

# v0.5 목표 자세 비용(docs/04 §5). 손 하중 u² 항은 후보마다 힘 계산이 필요해 미적용(docs/23).
const W_INTENT := 1.0       # 활성 말단의 조작 목표 오차
const W_PREF_V05 := 0.5     # 무브별 선호 팔다리 거리
const W_ANGLE_V05 := 0.2    # 몸통 각도 여유
const W_CHANGE := 0.1       # 직전 자세와의 변화
const CHANGE_POS_SCALE := 0.30
const CHANGE_ANGLE_SCALE := 15.0
const PREF_ARM_REST := 0.60  # 더미: 벽면 도달 최대 약 0.70(3D 0.73, 어깨-벽 깊이 0.21)보다 여유를 두게(B안 0.46)
const PREF_ARM_REACH := 0.57
const PREF_ARM_LOCKOFF := 0.39
const PREF_LEG_DEFAULT := 0.63
const PREF_LEG_STAND := 0.69
# 손 하중 u² 항의 저비용 대체(구현 편차, docs/23): 골반이 하중 발 X 범위(StandUp이면 올린 발) 위에 있도록
const W_LOAD_PROXY := 1.0
const LOAD_PROXY_SCALE := 0.30
const LOAD_PROXY_MARGIN := 0.05

# 무브 판별(docs/04 §5 표)
const HIGH_STEP_BELOW_HIP := 0.17  # 더미 다리(B안 0.16)
const FLAG_COST_IMPROVEMENT := 0.02
# v0.9 몸통 끌기(docs/03): 가운데 영역을 끌어 정한 골반 목표 쪽으로 당기는 비용 가중치(1/m²)와 최대 거리(m)
const BODY_GOAL_WEIGHT := 30.0
const BODY_GOAL_MAX := 0.45
## 다이노(docs/45): 몸을 두 번 빠르게 누르고 끌어 준비(끈 반대 방향으로 뛴다, 새총), 떼면 네 손발을 떼고 뛴다.
## 세기: 똑바로 위로 뛸 때 꼭대기 골반 = 다리를 쭉 편 골반 높이 + 덤(끈 길이 비례, 홀드가 좋을수록 큼). 비스듬하면 같은 속력으로.
## 준비 중에는 그 궤적에서 팔이 닿는 손홀드를 표시한다. 날아가는 동안 팔은 닿는 홀드로 쭉 뻗고, 그 손 패드를 누르면 잡는다.
## 표시한 가장 높은 홀드에 손이 닿으면 느린 화면(0.3~1초, 홀드가 클수록 김). 잡으면 닿는 발판을 딛고, 2초 동안 손 힘이 절반만 빠진다.
const DYNO_DOUBLE_TAP := 0.1     # 첫 탭을 뗀 뒤 두 번째로 누르기까지(초)
const DYNO_DRAG_MIN := 0.15      # 이만큼(월드 m, 패드 지름 = 1m) 끌지 않으면 취소
const DYNO_DRAG_MAX := 0.8       # 이만큼 끌면 최대
const DYNO_MAX_ANGLE := 70.0     # 뛰는 방향은 위에서 좌우로 이 각도까지(도)
const DYNO_EXTRA_MIN := 0.10     # 다리를 쭉 편 골반 높이보다 더 뛰는 높이(좋은 홀드, 최소 끌기)
const DYNO_EXTRA_MAX := 0.50     # (좋은 홀드, 최대 끌기)
const DYNO_BAD_DROP := 0.30      # 홀드가 나쁠수록(품질 0) 덜 뛴다: 덤 × 품질 − 이 값 × (1 − 품질)
const DYNO_COST_MIN := 10.0      # 두 손 에너지 소모(2026-11-16 사용자: 10~20)
const DYNO_COST_MAX := 20.0
const DYNO_CROUCH := 0.15        # 준비할 때 골반을 끈 쪽으로 옮기는 최대 거리(m)
const DYNO_REACH := 0.98         # 날아가는 동안 팔을 뻗는 길이(팔 최대 길이 비율). 이 안의 손홀드를 잡을 수 있다
## 잡기 직전 줄어드는 원(2026-11-25 사용자): 손이 합손 홀드에 닿으면 느린 화면으로 화면 가운데 원이 2초 동안 가운데로 줄어든다.
## 원이 도넛(성공 구간) 안일 때 누르면 두 손이 같이 잡고, 밖에서 누르거나 2초 안에 안 누르면 놓쳐 떨어진다.
const DYNO_RING_SEC := 2.0       # 원이 다 줄어드는 시간(초, 실제 시간)
const DYNO_ZONE_MID := 0.4       # 성공 구간 가운데(원 반지름 비율, 1 = 처음 크기)
const DYNO_ZONE_WIDTH := 0.26    # 성공 구간 폭(반지름 비율): V0·좋은 홀드에서 뛰어 큰 홀드를 잡을 때. 등급·두 홀드로 좁아진다
const DYNO_ZONE_MIN := 0.06
## 이른 누르기 인정(원 반지름 비율, 보이는 노란 구간은 그대로): 줄어드는 원 선 굵기(반지름의 약 0.024)만큼 선이 구간에 먼저 닿아 보이고,
## 사람은 조금 일찍 누른다(약 0.05초). 합쳐 0.05 ≈ 0.1초(2026-11-27 사용자 "사람들은 조금 빨리 누르기도 하니까 … 인정하는 수치를 조정")
const DYNO_EARLY_GRACE := 0.05
## 누운 벽에서 벽을 누르는 무게(W·sin)가 더하는 barn door 버팀(1 + 이 값 × sin). 240°(30° 경사)면 2.7배, 200°면 1.7배
const BARN_SLAB_PRESS := 2.0
## 누운 벽: 무게가 벽을 누르는 만큼(sin) 몸·신발 마찰이 붙잡는다. 벽면 안으로 끌어내리는 무게 = cos − 이 값 × sin(2026-11-27 사용자
## "벽 각도가 밑에 있을때는 절대 떨어질수없는 각도인데 떨어지게 돼. 중력의 영향을 받지않는것같아"). 0.7이면 235°부터 0
const SLAB_FRICTION := 0.7
## 끌어내리는 무게가 이 값(체중 비율) 이하면 벽에 기대 붙잡힌다: 손을 다 떼도, 균형을 잃어도 떨어지지 않는다(약 228°부터)
const SLAB_REST_LOAD := 0.15
const DYNO_FOOT_GAP := 18        # 잡은 뒤 발을 하나씩 딛는 간격(틱, 0.3초)
const DYNO_CANCEL_ZONE := 0.25   # 준비 중 처음 누른 자리에서 이만큼(패드 지름 비율) 안에서 떼면 취소(화면 "취소" 원)
const DYNO_SWAY := 0.12          # 잡을 때 몸이 흔들리는 폭: 날던 옆 속도(m/s) × 이 값(최대 0.15m) + 잡은 손 쪽 0.05m
const DYNO_SWAY_HZ := 1.3        # 흔들림 빠르기(번/초), 0.35초마다 절반으로 줄어듦
const DYNO_SLOW := 0.12          # 느린 화면 배속
const DYNO_MISS_DROP := 0.25     # 출발 높이보다 이만큼 내려오면 놓친 것(추락)
const DYNO_HANG_TICKS := 60      # 잡은 뒤 이만큼(1초)은 균형을 잃어도 떨어지지 않음. 그동안 다른 손 패드를 누르면 닿는 홀드를 잡음
const DYNO_RELIEF_TICKS := 120   # 잡은 뒤 이만큼(2초) 손 힘이 덜 빠짐
const DYNO_RELIEF_SCALE := 0.5
# v0.7 문 열림 부담(docs/30 §4.1, 04 §10.4): r = τ/용량이 이 값을 넘으면 하중 받는 손이 더 빨리 지친다
const BARN_STRAIN_START := 0.5
const BARN_STRAIN_MAX_MULT := 4.0  # r = 1에서의 피로 배율
const MOVE_SWITCH_CONFIRM_TICKS := 6

# 목표 탐색
const SEARCH_POS_STEP := 0.04
const SEARCH_ANGLE_STEP := 3.0
const SEARCH_ROUNDS := 8
const SEARCH_POS_EXTENT := 0.30
const SEARCH_ANGLE_EXTENT := 15.0
const COST_EPSILON := 0.00001
const DISTANCE_EPSILON := 0.00001

# 골반 운동
const ROOT_POS_GAIN := 40.0
const ROOT_POS_DAMPING := 12.0
const ROOT_SPEED_LIMIT := 1.2
const ROOT_ACCEL_LIMIT := 12.0
const ROOT_ANGLE_GAIN := 30.0
const ROOT_ANGLE_DAMPING := 10.0
const ROOT_ANGULAR_SPEED := 90.0
const ROOT_ANGULAR_ACCEL := 360.0

# 발 지지
const FOOT_SUPPORT_DIR := Vector2(0.0, 1.0)
const FOOT_SUPPORT_HALF_ANGLE := 60.0
const FOOT_SUPPORT_MIN_HEIGHT := 0.05
## 발 하중 나누기(docs/48 R1·docs/43 A안, 2026-11-19): 실린 발 하나의 몫 0.3~1. 손 피로는 몫의 합으로 계산한다.
## 고관절에서 발까지 방향이 바로 아래에서 FULL_ANGLE 안이면 1, MIN_ANGLE에서 FOOT_LOAD_MIN(선형).
## 다리 펴짐(고관절~발 / 다리 최대 길이)이 FULL_EXT 이하면 1, MIN_EXT에서 FOOT_LOAD_MIN. 둘 중 작은 값.
const FOOT_LOAD_FULL_ANGLE := 30.0
const FOOT_LOAD_MIN_ANGLE := 60.0
const FOOT_LOAD_FULL_EXT := 0.85
const FOOT_LOAD_MIN_EXT := 1.0
const FOOT_LOAD_MIN := 0.3
const REST_FOOT_SUPPORT := 1.6   # 쉬어 회복(+10/초)하려면 발 몫 합이 이 이상
## 예전(실린 발 = 1)과 섞는 비율(2026-11-19 사용자: "짧은 볼더링인데 중간중간 쉬어야 한다. 기존과 지금의 중간으로").
## 실린 발 하나의 몫 = (1 − BLEND) + BLEND × 발 몫 → 0.65~1
const FOOT_LOAD_BLEND := 0.5
const SUPPORT_EXIT_ANGLE := 5.0
const SUPPORT_EXIT_HEIGHT := 0.01

# v0.5 방향 영역(docs/04 §3). 몸통 roll을 제거한 관절→말단 벡터 v, s=왼쪽 -1·오른쪽 +1
# 손: atan2(s·v.x, v.y), 발: atan2(s·v.x, -v.y). 양수 = 몸 바깥쪽.
const HAND_DIR_RANGE_DEG := Vector2(-100.0, 170.0)
const FOOT_DIR_RANGE_DEG := Vector2(-60.0, 110.0)

# v0.5 깊이(docs/04 §3). 판정은 실제 3D 관절→말단 거리.
const PELVIS_DEPTH_RANGE := Vector2(0.20, 0.42)
const PELVIS_DEPTH_PREFERRED := 0.28
const CONTACT_DEPTH := 0.07       # 홀드 접촉면의 Z
const FREE_ENDPOINT_LIFT := 0.12  # 자유 말단은 벽에서 이만큼 더 떨어짐

# v0.5 하중 자격(docs/04 §4): 손 접점이 어깨보다 이 값 이상 낮으면 하중을 받지 못함
const HAND_LOAD_MAX_BELOW_SHOULDER := 0.09  # 더미 팔(B안 0.07)

# 잡기
const HAND_CANDIDATE_RADIUS := 0.17  # v6(2026-11-04): 0.12 → 0.17, 잡기 여유(사용자 요청)
const FOOT_CANDIDATE_RADIUS := 0.14  # v6: 0.10 → 0.14
const CANDIDATE_HYSTERESIS := 0.03
const ATTACHED_POSITION_TOLERANCE := 0.02

# 규칙
const UNSUPPORTED_GRACE_TICKS := 9
const GOAL_DWELL_TICKS := 36


## 두 뼈 길이와 굽힘 제한(완전 펴짐=0°)에서 얻는 거리 범위와 명목 범위의 교집합.
static func reach_range(a: float, b: float, bend: Vector2, nominal: Vector2) -> Vector2:
	var far := sqrt(a * a + b * b + 2.0 * a * b * cos(deg_to_rad(bend.x)))
	var near := sqrt(a * a + b * b + 2.0 * a * b * cos(deg_to_rad(bend.y)))
	return Vector2(maxf(nominal.x, near), minf(nominal.y, far))


static func arm_range() -> Vector2:
	return reach_range(ARM_UPPER, ARM_LOWER, ELBOW_BEND_DEG, ARM_REACH_NOMINAL)


static func leg_range() -> Vector2:
	return reach_range(LEG_UPPER, LEG_LOWER, KNEE_BEND_DEG, LEG_REACH_NOMINAL)


const LUNGE_DOUBLE_TAP := 0.22
const LUNGE_DRAG_MIN := 0.20
const LUNGE_DRAG_MAX := 0.80
const LUNGE_CROUCH := 0.12
const LUNGE_TRAVEL := Vector2(0.12, 0.28)
const LUNGE_TICKS := 20
const LUNGE_COST := Vector2(6.0, 12.0)
