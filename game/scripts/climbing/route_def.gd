class_name RouteDef
extends RefCounted
## docs/09 RouteDefinition의 MVP 부분집합. JSON에서 읽고 docs/09 "로드 전 불변 조건"을 검사한다.

var route_id := ""
var content_version := 0
var validation_status := "Draft"
var slots := {}          # 전체 슬롯 키 -> {pos, allowed, hand_area?, foot_area?, grip_modes, pivot_allowed, hook, hold_type, size, rot_deg, fatigue_mult, foot_share, window}
var platforms := []      # {platform_id, x_range: Vector2, foot_slot_keys: Array}
var start_pelvis := Vector2.ZERO
var start_angle := 0.0
var start_slots := {}    # limb -> slot key
var goal_slots: Array = []
var time_medal_seconds := 0.0
var fail_line_y := -0.5  # 이 아래로 떨어지면 추락 연출 종료
var wall_deg := 0.0      # 벽 기울기(도, 0 수직, + 오버행). 실험(experiment/overhang, docs/48 R2). 등급이 정한다(GradeInfo.wall_deg)
## 꺾이는 벽(docs/57, 2026-11-24 사용자 "하나의 문제에 여러 각도"): [{from_y, deg}] 오름차순. 비면 wall_deg 하나.
## from_y는 벽면을 따라 잰 높이(판정 y). 첫 구간은 그 아래(매트 쪽)까지. 있으면 wall_deg = 가장 큰 구간 각도.
var wall_sections: Array = []
## 볼륨(2026-11-28, Volumes): [{id, shape, x, y, size, rot}]. 모서리 칸은 holds에 들어 있다(hold_type volume). 표현·몸 깊이가 쓴다.
var volumes: Array = []
## 자연 암벽 지형 [Terrain.make 사전](2026-11-29): 벽면 깊이 d(x, y). 판정·화면이 따른다.
var terrain: Array = []
## 구간 경계 ±이 거리(m) 안에서 각도를 부드럽게 바꾼다(힘 계산·벽 모양이 갑자기 꺾이지 않게).
const WALL_BLEND := 0.15
## 벽 꾸밈(표현만, 2026-11-25): "gym" 실내 암장(기본) / "rock" 자연 암벽.
var wall_style := "gym"
var intended_moves: Array = []  # [[limb, slot key], ...] — 기술 단계는 [limb, ...나머지 원본 항목] 그대로(steps_raw와 같은 인덱스)
var steps_raw: Array = []  # JSON intended_moves 원본(docs/28 §7.4 단계 형식, Task 5 검증기용)
## docs/28 §8.1 문제 필드. mode가 빈 문자열이면 시험 전용 루트(TX_*)다.
var mode := ""  # "general" / "course"
var grade := ""  # "V0" ~
var order := 0
var name_ko := ""
var required_techniques: Array[StringName] = []
var course_id := ""
var course_slot := ""  # "tutorial" / "easy" / "normal" / "hard"
var tutorial_steps: Array = []
var crux_steps := {}  # 기술 ID(StringName) -> intended_moves 인덱스
var check_swapped := false  # 좌우 손 순서를 바꾼 재생도 검증할지
## 점수(작업 3 §3.1): 검사 봇이 정답 순서로 오른 1m당 쓴 손 힘·잡기 수. 비면 힘 아끼기·잡기 초과를 재지 않는다.
var score_ref := {}
## 기술 관문 [{technique: StringName, slot: String}](crux_steps에서 옮겨 적음, tools/score_ref.gd).
var score_gates: Array = []
var errors: PackedStringArray = []

const MODES := ["general", "course", "custom"]  # custom: 문제 만들기(작업 6)
const COURSE_SLOTS := ["tutorial", "easy", "normal", "hard"]
static var _technique_ids := {}  # 기술 ID -> true (techniques.json, 처음 쓸 때 읽음)


static func load_json(path: String) -> RouteDef:
	var route := RouteDef.new()
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		route.errors.append("JSON 파싱 실패: %s" % path)
		return route
	route._read(data)
	route._validate()
	return route


## 이미 파싱한 사전에서 읽고 검사한다(테스트·도구용).
static func from_dict(data: Dictionary) -> RouteDef:
	var route := RouteDef.new()
	route._read(data)
	route._validate()
	return route


func _read(d: Dictionary) -> void:
	route_id = d.get("route_id", "")
	content_version = int(d.get("content_version", 0))
	validation_status = d.get("validation_status", "Draft")
	for hold in d.get("holds", []):
		for s in hold.get("slots", []):
			var key := "%s/%s/%s" % [route_id, hold.hold_id, s.slot_id]
			if slots.has(key):
				errors.append("중복 슬롯 키 %s" % key)
			var allowed: Array[StringName] = []
			for l in s.get("allowed", []):
				allowed.append(StringName(l))
			slots[key] = _read_slot(s, allowed)
	for p in d.get("platforms", []):
		platforms.append({"platform_id": p.platform_id, "x_range": Vector2(p.x_range[0], p.x_range[1]), "foot_slot_keys": p.foot_slot_keys})
	var sp: Dictionary = d.get("start_pose", {})
	start_pelvis = Vector2(sp.pelvis[0], sp.pelvis[1]) if sp.has("pelvis") else Vector2.ZERO
	start_angle = float(sp.get("angle", 0.0))
	for limb in sp.get("slots", {}):
		start_slots[StringName(limb)] = sp.slots[limb]
	goal_slots = d.get("goal_slots", [])
	time_medal_seconds = float(d.get("time_medal_seconds", 0.0))
	fail_line_y = float(d.get("fail_line_y", -0.5))
	for m in d.get("intended_moves", []):
		steps_raw.append(m)
		if m is Array and not m.is_empty():
			intended_moves.append([StringName(str(m[0]))] + m.slice(1))
		else:
			intended_moves.append([])
	mode = str(d.get("mode", ""))
	grade = str(d.get("grade", ""))
	order = int(d.get("order", 0))
	# 벽 각도는 등급이 정한다(일반·만든 문제, 2026-11-22 사용자). 수업·튜토리얼은 수직.
	wall_deg = GradeInfo.wall_deg(grade) if mode in ["general", "custom"] else 0.0
	wall_style = "rock" if str(d.get("wall_style", "")) == "rock" else "gym"
	wall_sections = []
	if mode in ["general", "custom"]:
		for w in d.get("wall_sections", []):
			wall_sections.append({"from_y": float(w.get("from_y", 0.0)), "deg": clampf(float(w.get("deg", 0.0)), -120.0, 90.0)})  # 90 = 천장, −120 = 뒤로 120°(만들기 화면 90~300°, 2026-11-26)
		wall_sections.sort_custom(func(a, b): return a.from_y < b.from_y)
		if not wall_sections.is_empty():
			wall_deg = wall_sections.reduce(func(m, w): return maxf(m, w.deg), 0.0)
	for v in d.get("volumes", []):
		if v is Dictionary:
			volumes.append(Volumes.make(str(v.get("id", "")), str(v.get("shape", "box")), float(v.get("x", 0.0)), float(v.get("y", 1.0)), str(v.get("size", "M")), int(v.get("rot", 0))))
	for t in d.get("terrain", []):
		if t is Dictionary:
			terrain.append(Terrain.make(str(t.get("id", "")), float(t.get("x", 0.0)), float(t.get("y", 1.0)), float(t.get("rx", 0.6)), float(t.get("ry", 0.6)), float(t.get("d", 0.0))))
	name_ko = str(d.get("name_ko", ""))
	for t in d.get("required_techniques", []):
		required_techniques.append(StringName(t))
	course_id = str(d.get("course_id", ""))
	course_slot = str(d.get("course_slot", ""))
	var ts = d.get("tutorial_steps", [])
	if ts is Array:
		tutorial_steps = ts
	else:
		errors.append("tutorial_steps는 배열이어야 함")
	var crux = d.get("crux_steps", {})
	if crux is Dictionary:
		for t in crux:
			crux_steps[StringName(t)] = crux[t]
	else:
		errors.append("crux_steps는 사전이어야 함")
	check_swapped = bool(d.get("check_swapped", false))
	var sr = d.get("score_ref", {})
	if sr is Dictionary and not sr.is_empty():
		score_ref = {"spent_per_m": float(sr.get("spent_per_m", 0.0)), "grabs": int(sr.get("grabs", 0))}
		if sr.has("quality"):  # 정답 순서 재생의 잡은 자리 품질 평균(2026-11-20, 정확한 손발 품질 몫의 기준)
			score_ref["quality"] = float(sr.quality)
	for g in d.get("score_gates", []):
		if g is Dictionary and slots.has(str(g.get("slot", ""))):
			score_gates.append({"technique": StringName(str(g.get("technique", ""))), "slot": str(g.slot)})
		else:
			errors.append("score_gates 항목이 잘못됨: %s" % [g])


static func _vec(a, fallback: Vector2) -> Vector2:
	if a is Array and a.size() == 2:
		return Vector2(a[0], a[1])
	return fallback


## 슬롯 JSON을 읽고 영역·그립 방식 기본값(docs/19 v0.6)을 채운다. 손 허용 슬롯만 hand_area, 발 허용 슬롯만 foot_area.
## 발은 모든 홀드를 딛는다(2026-11-13 사용자): 손홀드 슬롯에도 LF·RF를 더하고, 발 영역은 손 영역 폭을 따른다.
func _read_slot(s: Dictionary, allowed: Array[StringName]) -> Dictionary:
	var hand := allowed.any(func(l): return PoseSolver.is_hand(l))
	if hand and not bool(s.get("no_feet", false)):  # no_feet: 아래를 보는 볼륨 모서리(디딜 윗면이 없음, 2026-11-28)
		for f in [PoseSolver.LF, PoseSolver.RF]:
			if not allowed.has(f):
				allowed.append(f)
	var slot := {"pos": Vector2(s.pos[0], s.pos[1]), "allowed": allowed}
	if hand:
		var ha: Dictionary = s.get("hand_area", {})
		slot.hand_area = {"dir": _vec(ha.get("dir"), Vector2(1, 0)).normalized(), "half_width": float(ha.get("half_width", 0.08)), "matchable": bool(ha.get("matchable", false))}
	var fa: Dictionary = s.get("foot_area", {})
	var fw := float(fa.get("half_width", maxf(0.04, float(slot.hand_area.half_width)) if hand else 0.06))
	slot.foot_area = {"up": _vec(fa.get("up"), Vector2(0, 1)).normalized(), "half_height": float(fa.get("half_height", 0.04)), "half_width": fw}
	var modes: Array = []
	for g in s.get("grip_modes", [{"mode": "pull", "axis": [0, 1], "half_angle": 65}]):
		modes.append({"mode": StringName(g.get("mode", "")), "axis": _vec(g.get("axis"), Vector2(0, 1)).normalized(), "half_angle": float(g.get("half_angle", 65))})
	slot.grip_modes = modes
	slot.pivot_allowed = bool(s.get("pivot_allowed", true))
	slot.hook = bool(s.get("hook", false))
	# 작업 4: 종류·크기·방향(새 필드)이 있으면 영역·그립 방식을 그것으로 만든다(옛 필드보다 우선). 없으면 옛 형식 그대로.
	slot.hold_type = &""
	slot.size = ""
	slot.rot_deg = 0
	slot.fatigue_mult = 1.0
	slot.foot_share = 1.0
	slot.window = []
	if s.has("hold_type"):
		var err := HoldTypes.field_error(s, hand)
		if err != "":
			errors.append("슬롯 %s: %s" % [s.get("slot_id", "?"), err])
		else:
			HoldTypes.fill(slot, s, hand)
			if hand and not fa.has("half_width"):
				slot.foot_area.half_width = maxf(0.04, float(slot.hand_area.half_width))
	return slot


func _validate() -> void:
	for e in Terrain.errors(terrain):
		errors.append("지형: " + e)
	for limb in PoseSolver.LIMBS:
		if not start_slots.has(limb):
			errors.append("시작 자세에 %s 슬롯 없음" % limb)
	var used := {}
	for limb in start_slots:
		var key: String = start_slots[limb]
		_check_slot_for(limb, key, "시작 자세")
		if used.has(key):
			errors.append("시작 자세 슬롯 중복 %s" % key)
		used[key] = true
	# 정상: 서로 다른 칸 둘(일반 문제) 또는 두 손이 같이 잡는 합손 칸 하나(만든 문제의 탑 하나, 2026-11-26 사용자 "탑홀드는 무조건 하나")
	if goal_slots.size() == 1:
		if slots.has(goal_slots[0]) and not slots[goal_slots[0]].get("hand_area", {}).get("matchable", false):
			errors.append("정상 칸 하나는 합손 칸이어야 함")
	elif goal_slots.size() != 2 or goal_slots[0] == goal_slots[1]:
		errors.append("정상 슬롯은 서로 다른 2개(또는 합손 칸 1개)여야 함")
	for key in goal_slots:
		if not slots.has(key) or not (slots[key].allowed.has(PoseSolver.LH) and slots[key].allowed.has(PoseSolver.RH)):
			errors.append("정상 슬롯 %s 없음 또는 양손 비허용" % key)
	for p in platforms:
		if p.foot_slot_keys.size() != 2 or p.foot_slot_keys[0] == p.foot_slot_keys[1]:
			errors.append("플랫폼 %s 발 슬롯은 서로 다른 2개여야 함" % p.platform_id)
		for key in p.foot_slot_keys:
			if not slots.has(key):
				errors.append("플랫폼 %s 참조 슬롯 없음 %s" % [p.platform_id, key])
	for i in intended_moves.size():
		_check_step(i, intended_moves[i])
	_validate_meta()
	for key in slots:
		var pos: Vector2 = slots[key].pos
		if not (is_finite(pos.x) and is_finite(pos.y)):
			errors.append("유한하지 않은 좌표 %s" % key)
		var slot: Dictionary = slots[key]
		if slot.has("hand_area") and not (slot.hand_area.half_width > 0.0 and slot.hand_area.dir.length() > 0.0):
			errors.append("손 영역 반폭/방향 오류 %s" % key)
		if slot.has("foot_area") and not (slot.foot_area.half_height > 0.0 and slot.foot_area.up.length() > 0.0):
			errors.append("발 영역 반높이/방향 오류 %s" % key)
		if slot.grip_modes.is_empty():
			errors.append("grip_modes 비어 있음 %s" % key)
		for g in slot.grip_modes:
			if g.mode == &"" or g.axis.length() == 0.0 or not (g.half_angle > 0.0 and g.half_angle <= 180.0):
				errors.append("그립 방식 오류 %s" % key)


## docs/28 §8.1 문제 필드 검사. mode가 없으면(시험 전용 루트) 과정·등급 필드만 형식 검사한다.
func _validate_meta() -> void:
	if mode != "" and not MODES.has(mode):
		errors.append("mode는 general/course/custom: %s" % mode)
	var grade_re := RegEx.create_from_string("^V\\d+$")
	if (mode != "" or grade != "") and grade_re.search(grade) == null:
		errors.append("grade 형식 오류(V0, V1, …): '%s'" % grade)
	if mode != "" and name_ko == "":
		errors.append("name_ko 비어 있음")
	if mode == "course":
		if course_id == "":
			errors.append("과정 문제는 course_id 필수")
		if not COURSE_SLOTS.has(course_slot):
			errors.append("과정 문제 course_slot은 tutorial/easy/normal/hard: '%s'" % course_slot)
	elif course_id != "" or course_slot != "":
		errors.append("과정 문제가 아니면 course_id·course_slot 없음")
	for t in required_techniques:
		if not _technique_exists(t):
			errors.append("required_techniques에 없는 기술 %s" % t)
	for t in crux_steps:
		if not required_techniques.has(t):
			errors.append("crux_steps 키 %s가 required_techniques에 없음" % t)
		var idx = crux_steps[t]
		if not (idx is int or idx is float) or int(idx) != idx or idx < 0 or idx >= intended_moves.size():
			errors.append("crux_steps %s 인덱스 범위 밖: %s" % [t, idx])
		else:
			crux_steps[t] = int(idx)
	if course_slot == "tutorial":
		if tutorial_steps.is_empty():
			errors.append("튜토리얼은 tutorial_steps 필수")
	elif not tutorial_steps.is_empty():
		errors.append("튜토리얼이 아니면 tutorial_steps 없음")


## docs/28 §7.4 단계 형식: [limb, slot], [limb, T_ID], [limb, T_ID, slot], [foot, "flag", [x, y]].
func _check_step(i: int, m) -> void:
	var where := "의도 경로 #%d" % i
	if not (m is Array) or m.size() < 2 or m.size() > 3 or not (m[0] is String or m[0] is StringName) or not (m[1] is String):
		errors.append("%s: 단계 형식 오류 %s" % [where, m])
		return
	var limb := StringName(m[0])
	if limb == &"REST":
		# 쉬기(docs/48 R1): ["REST", "rest", 초] — 그 자리에서 손을 떼지 않고 기다린다(두 발이 잘 실리면 회복)
		if m.size() != 3 or str(m[1]) != "rest" or not (m[2] is float or m[2] is int) or float(m[2]) <= 0.0:
			errors.append("%s: 쉬기는 [\"REST\", \"rest\", 초] %s" % [where, m])
		return
	if limb == &"BODY":
		# 몸통 끌기(docs/03 v0.9): ["BODY", "body", [dx, dy]] — 골반 목표를 그만큼 옮긴다
		if m.size() != 3 or str(m[1]) != "body" or not (m[2] is Array and m[2].size() == 2):
			errors.append("%s: 몸통 끌기는 [\"BODY\", \"body\", [dx, dy]] %s" % [where, m])
		return
	if not PoseSolver.LIMBS.has(limb):
		errors.append("%s: 모르는 팔다리 %s" % [where, limb])
		return
	var second: String = m[1]
	if m.size() == 2:
		if second.begins_with("T_"):
			_check_technique(second, where)
		else:
			_check_slot_for(limb, second, where)
		return
	var third = m[2]
	if second == "flag":
		if PoseSolver.is_hand(limb):
			errors.append("%s: 플래그는 발만 %s" % [where, limb])
		if not (third is Array and third.size() == 2 and third.all(func(v): return (v is float or v is int) and is_finite(v))):
			errors.append("%s: 플래그 위치는 [x, y] %s" % [where, third])
	elif second == "dyno":
		# 다이노(docs/45): [잡을 손, "dyno", [끄는 벡터 x, y](월드 m)] — 그 방향·길이로 뛰고 그 손이 닿으면 잡는다
		if not PoseSolver.is_hand(limb):
			errors.append("%s: 다이노로 잡는 것은 손만 %s" % [where, limb])
		if not (third is Array and third.size() == 2 and third.all(func(v): return (v is float or v is int) and is_finite(v))):
			errors.append("%s: 다이노 끄는 벡터는 [x, y] %s" % [where, third])
	elif second.begins_with("T_") and third is String:
		_check_technique(second, where)
		_check_slot_for(limb, third, where)
	else:
		errors.append("%s: 단계 형식 오류 %s" % [where, m])


func _check_technique(id: String, where: String) -> void:
	if not _technique_exists(StringName(id)):
		errors.append("%s: 없는 기술 %s" % [where, id])


static func _technique_exists(id: StringName) -> bool:
	if _technique_ids.is_empty():
		for t in TechniqueDefs.load_all():
			_technique_ids[t] = true
	return _technique_ids.has(id)


## 미리보기 표시(0.84): 손 종류인데 발만, 또는 발이 못 딛는 손만 칸이면 "발만"·"손만". 발판·볼륨·종류 없는 칸은 모양으로 보이니 "".
static func only_label(slot: Dictionary) -> String:
	var ht := String(slot.get("hold_type", ""))
	if ht == "" or ht == "volume" or HoldTypes.is_foot(ht):
		return ""
	var hand: bool = slot.allowed.has(PoseSolver.LH) or slot.allowed.has(PoseSolver.RH)
	var foot: bool = slot.allowed.has(PoseSolver.LF) or slot.allowed.has(PoseSolver.RF)
	return "손만" if hand and not foot else ("발만" if foot and not hand else "")


func _check_slot_for(limb: StringName, key: String, where: String) -> void:
	if not slots.has(key):
		errors.append("%s: 없는 슬롯 %s" % [where, key])
	elif not slots[key].allowed.has(limb):
		errors.append("%s: %s는 %s 비허용" % [where, key, limb])


## 판정에 쓰는 몸의 벽 각도: 골반 높이의 각도. 가슴(골반 위 CHEST_UP)이 더 누운 벽(−)에 걸치면 그 각도 — 턱 위에 윗몸을 엎드리면
## 무게가 턱을 누른다(2026-11-27 사용자 화면: 골반은 꺾인 곳 아래 수직, 윗몸은 누운 턱 위인데 수직 벽처럼 떨어짐).
const CHEST_UP := 0.3


func body_angle(pelvis_y: float) -> float:
	var a := angle_at(pelvis_y)
	var c := angle_at(pelvis_y + CHEST_UP)
	return c if c < a and c < 0.0 else a


## 몸이 받는 벽 각도에 지형 경사를 더한 것(2026-11-29): 혹 아랫면(위로 갈수록 나옴)은 더 가파르고 윗면은 누운 벽처럼.
func body_angle_at(pelvis: Vector2) -> float:
	return body_angle(pelvis.y) + Terrain.body_slope_deg_of(terrain, pelvis)


## 벽면 높이 y(판정 좌표)의 벽 각도(도). 구간 경계 ±WALL_BLEND 안은 smoothstep으로 섞는다. 구간이 없으면 wall_deg.
func angle_at(y: float) -> float:
	if wall_sections.is_empty():
		return wall_deg
	# 경계 + WALL_BLEND가 y 아래인 마지막 구간까지는 섞임이 다 끝나 그 구간 각도 그대로다: 거기서부터 섞는다(1m마다 100구간도 빠르게)
	var lo := 0
	var hi := wall_sections.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if float(wall_sections[mid].from_y) + WALL_BLEND <= y:
			lo = mid
		else:
			hi = mid - 1
	var a: float = wall_sections[lo].deg
	for i in range(lo + 1, wall_sections.size()):
		var b: float = wall_sections[i].from_y
		if b - WALL_BLEND >= y:
			break
		a = lerpf(a, float(wall_sections[i].deg), smoothstep(b - WALL_BLEND, b + WALL_BLEND, y))
	return a


## 벽 각도 설명, 만들기 화면과 같은 땅 기준(180° 수직, 90° 천장, 180° 넘으면 뒤로 누움, 2026-11-26):
## "145°" 또는 꺾이는 벽 "150° → 120°"(작은 글자에서 화살표가 ">"로 읽히지 않게 띄움).
func wall_desc() -> String:
	if wall_sections.is_empty():
		return "%d°" % (180 - roundi(wall_deg))
	return " → ".join(wall_sections.map(func(w): return "%d°" % (180 - roundi(w.deg))))


func slot_pos(key: String) -> Vector2:
	return slots[key].pos
