class_name GradeInfo
extends RefCounted
## 등급 이름·설명 카드(docs/superpowers/specs/2026-11-19-3-score-design.md §3.6). 문구는 작업 5에서 실제 문제에 맞춰 고쳤다(2026-11-21).

## 2026-11-26 사용자 "각도가 난이도가 되고있어. 다양하게 조합해서": 벽 각도는 문제마다 다르다(누운 벽·수직·처마가 섞임).
## 등급 설명은 각도 대신 홀드 크기·기술·쉴 곳으로 쓴다.
const TEXTS := {
	"V0": "입문 · 큰 홀드 계단. 손발을 하나씩 옮기세요",
	"V1": "입문 · 발을 먼저 올리세요",
	"V2": "쉬움 · 발 위에 서서 몸을 옮기세요",
	"V3": "쉬움 · 매치나 하이스텝 한 번",
	"V4": "보통 · 하이스텝, 작은 홀드에서 힘 아끼기",
	"V5": "보통 · 작은 홀드, 쉴 곳 하나",
	"V6": "어려움 · 기술 두 개를 이어 쓰세요",
	"V7": "어려움 · 가파르고 작은 홀드, 힘 아끼기",
	"V8": "어려움 · 쉴 곳 없음, 힘 아끼기",
}


static func _n(grade: String) -> int:
	return grade.substr(1).to_int()


static func name_of(grade: String) -> String:
	var n := _n(grade)
	if n <= 1:
		return "입문"
	if n <= 3:
		return "쉬움"
	if n <= 5:
		return "보통"
	if n <= 8:
		return "어려움"
	return "극한"


static func label(grade: String) -> String:
	return "%s · %s" % [grade, name_of(grade)]


static func text(grade: String) -> String:
	return TEXTS.get(grade, "극한 · 아주 작은 홀드, 몸 전체로")


## 벽 각도(오버행 실험 앱, 2026-11-22 사용자: "기울기에 따라 난이도가 달라져야 해. 알아서 판단해서 난이도별 기울기를 적용해").
## V0은 수직, V1 10°, 그 뒤 등급마다 5°씩 더 머리 위로 넘어온다(V7 40°, V8 이상 45°). 수업·튜토리얼은 수직(RouteDef).
## 2026-11-26부터 새 문제는 벽 각도 구간(wall_sections)을 직접 가진다. 이 표는 구간이 없는 옛 문제에만 쓴다(다시 만들 때까지).
const WALL_DEG := {"V0": 0.0, "V1": 10.0, "V2": 15.0, "V3": 20.0, "V4": 25.0, "V5": 30.0, "V6": 35.0, "V7": 40.0}


static func wall_deg(grade: String) -> float:
	return float(WALL_DEG.get(grade, 45.0 if _n(grade) >= 8 else 0.0))


## 홀드 수 상한(2026-11-22 사용자: "손발 홀드가 너무 많으면 안 돼"). 손홀드(정상 제외)·발 전용 홀드.
## 쉬운 등급(V0~V2)은 손 6·발 5, V3부터 손 5·발 4: 높은 등급은 동작이 멀고 손홀드를 발로도 딛는다.
## 높이(탑 높이, m)에 비례(2026-12-02 사용자 "높이에 비례해서 바꾸는게 맞아 … 한두개 더 추가해도 돼"): 3m까지 그대로,
## 넘으면 넘은 1m마다(올림) 하나에 둘을 더한다(5m +4, 6m +5). 손홀드 사이 0.4m 안팎이라 5m는 손홀드 9개가 든다.
static func height_extra(height: float) -> int:
	return 0 if height <= 3.0 else ceili(height - 3.0 - 0.0001) + 2


static func max_hands(grade: String, height := 0.0) -> int:
	return (6 if _n(grade) <= 2 else 5) + height_extra(height)


static func max_feet(grade: String, height := 0.0) -> int:
	return (5 if _n(grade) <= 2 else 4) + height_extra(height)


static func tip_id(grade: String) -> String:
	return "grade_" + grade
