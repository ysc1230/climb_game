extends RefCounted
## 지친 몸 연출(표현 전용, docs/62, 2026-12-17 사용자 "넣어": 지쳤을 때 숨이 가빠지고 팔다리가 떨리는 연출).
## 판정·접점은 바꾸지 않는다. play_3d가 표현용 관절 목표(ClimberPose 결과)에 더하기만 한다.
## class_name 없이 preload로 쓴다(새 전역 클래스 캐시 없이도 헤드리스 테스트가 불러오게).

const BREATH_HZ_REST := 0.25   # 손 힘 100일 때 숨(1분 15회)
const BREATH_HZ_TIRED := 0.8   # 손 힘 0일 때 숨(1분 48회)
const BREATH_AMP_REST := 0.003 # 가슴·어깨가 오르내리는 폭(m)
const BREATH_AMP_TIRED := 0.010
const BREATH_KEYS := ["chest", "neck", "head", "head_top", "shoulder_L", "shoulder_R"]
const KNEE_TREMBLE := Vector2(0.004, 10.0)  # 위험 단계 무릎 떨림(진폭 m, Hz). 발목·발끝(접점)은 그대로


## 지친 정도 0(손 힘 100) ~ 1(손 힘 0). 두 손 중 낮은 쪽을 넣는다.
static func tiredness(min_stamina: float) -> float:
	return clampf(1.0 - min_stamina / 100.0, 0.0, 1.0)


## 숨 빠르기(Hz). 지칠수록 빨라진다.
static func breath_hz(tired: float) -> float:
	return lerpf(BREATH_HZ_REST, BREATH_HZ_TIRED, tired)


## 숨 폭(m). 지칠수록 커진다.
static func breath_amp(tired: float) -> float:
	return lerpf(BREATH_AMP_REST, BREATH_AMP_TIRED, tired)


## 숨 위상을 한 프레임 진행한다(0~1 반복). 빠르기가 바뀌어도 위상이 튀지 않게 누적한다.
static func advance_phase(phase: float, tired: float, delta: float) -> float:
	return fposmod(phase + breath_hz(tired) * delta, 1.0)


## 숨으로 가슴·어깨·머리가 오르는 양(m, 몸 위 방향). 들이쉼은 짧고 내쉼은 길게 보이도록 위로 볼록한 모양.
static func breath_lift(phase: float, tired: float) -> float:
	var s := 0.5 - 0.5 * cos(TAU * phase)  # 0~1
	return breath_amp(tired) * sqrt(s)


## 관절 목표에 숨을 더한다(up: 몸 위 방향). 바뀐 키 수를 돌려준다.
static func apply_breath(t: Dictionary, up: Vector3, phase: float, tired: float) -> int:
	var lift := up.normalized() * breath_lift(phase, tired)
	var n := 0
	for key in BREATH_KEYS:
		if t.has(key):
			t[key] = (t[key] as Vector3) + lift
			n += 1
	return n


## 위험 단계(손 힘 경고)에서 붙어 있는 발의 무릎을 떨게 한다. 발목·발끝은 건드리지 않아 발이 홀드에서 미끄러져 보이지 않는다.
## attached: {"L": bool, "R": bool}. 바뀐 키 수를 돌려준다.
static func apply_knee_tremble(t: Dictionary, danger: bool, attached: Dictionary, time_s: float) -> int:
	if not danger:
		return 0
	var n := 0
	for side in ["L", "R"]:
		var key: String = "knee_" + side
		if not attached.get(side, false) or not t.has(key):
			continue
		var ph := 0.0 if side == "L" else 1.7
		var w := TAU * KNEE_TREMBLE.y * time_s + ph
		t[key] = (t[key] as Vector3) + Vector3(sin(w), 0.0, sin(w * 1.37 + 0.4)) * KNEE_TREMBLE.x
		n += 1
	return n
