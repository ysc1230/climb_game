class_name GripCheck
extends RefCounted
## 잡기 후보와 거부 사유(docs/03 후보 선택, docs/25 거부 피드백). 노드 의존 없음.
## 사유 우선순위(25): 종류·점유 → 거리 → 관절/몸통 → 접촉 방향 → 하중/체중 이동.

const NO_TARGET := &"NO_TARGET"
const TYPE_MISMATCH := &"TYPE_MISMATCH"
const OCCUPIED := &"OCCUPIED"
const NOT_ARRIVED := &"NOT_ARRIVED"
const OUT_OF_REACH := &"OUT_OF_REACH"
const JOINT_LIMIT := &"JOINT_LIMIT"
const NEED_WEIGHT_SHIFT := &"NEED_WEIGHT_SHIFT"
const POSE_CONFLICT := &"POSE_CONFLICT"

## 사용자 문구(05/25). NO_TARGET은 과도한 실패 안내를 하지 않는다(빈 문자열).
const MESSAGES := {
	NO_TARGET: "",
	TYPE_MISMATCH: "",  # 손/발에 따라 아래 함수에서 채움
	OCCUPIED: "다른 홀드를 잡으세요",
	NOT_ARRIVED: "홀드에 닿으면 놓으세요",
	OUT_OF_REACH: "몸을 가까이 옮기세요",
	JOINT_LIMIT: "몸을 옮긴 뒤 잡으세요",
	NEED_WEIGHT_SHIFT: "몸을 먼저 옮기세요",
	POSE_CONFLICT: "몸을 옮긴 뒤 모아 잡으세요",
}
const AIM_RADIUS := 0.25
## v7(2026-11-05): 홀드는 선분(손 잡기 영역·발 디딤 면)이 아니라 두께가 있는 몸체다. 선분에서 수직으로
## 이만큼 안의 점도 그 홀드를 잡은 것으로 본다. 화면의 홀드 모양도 이 크기로 그린다(play_3d).
const HAND_HOLD_THICKNESS := 0.04
const FOOT_HOLD_HALF_WIDTH := 0.06
const REACH_SAMPLES := 8  # 투영점이 닿지 않으면 영역 위 점을 이만큼 나눠 닿는 점을 찾는다
const GRIP_TIE_MARGIN := 0.02  # 28 §4.3: 방식 간 균형 비용 차이가 이 미만이면 grip_modes 앞쪽(떨림 방지)


static func radius_of(limb: StringName) -> float:
	return Tuning.HAND_CANDIDATE_RADIUS if PoseSolver.is_hand(limb) else Tuning.FOOT_CANDIDATE_RADIUS


## 이 홀드의 잡기 반경(v8, 2026-11-05 사용자: "잡기 힘들 정도로 작은 홀드도 좋다, 크기가 여러 개여야").
## 작은 홀드일수록 손끝을 더 가까이 가져가야 잡힌다: 손 0.06 + 0.9·반폭(최대 0.17), 발 0.05 + 1.5·발 반폭(최대 0.14).
static func radius_for(limb: StringName, slot: Dictionary) -> float:
	if PoseSolver.is_hand(limb):
		if not slot.has("hand_area"):
			return Tuning.HAND_CANDIDATE_RADIUS
		return minf(Tuning.HAND_CANDIDATE_RADIUS, 0.06 + 0.9 * float(slot.hand_area.half_width))
	return minf(Tuning.FOOT_CANDIDATE_RADIUS, 0.05 + 1.5 * foot_half_width(slot))


## 손홀드 몸체 두께(선분 수직 반폭): 0.01 + 0.3·반폭, 최대 0.04. 아주 작은 홀드는 얇다.
static func hand_thickness(slot: Dictionary) -> float:
	if not slot.has("hand_area"):
		return HAND_HOLD_THICKNESS
	return minf(HAND_HOLD_THICKNESS, 0.01 + 0.3 * float(slot.hand_area.half_width))


## 발판 좌우 반폭: foot_area.half_width(없으면 0.06).
static func foot_half_width(slot: Dictionary) -> float:
	return float(slot.get("foot_area", {}).get("half_width", FOOT_HOLD_HALF_WIDTH))


const FOOT_MATCH_OFFSET := 0.05  # 합발 때 두 번째 발을 옆으로 비키는 거리(m)


## 합손(v0.9.3): 반대 손이 이미 잡은 손홀드는 hand_area.matchable(파란 홀드)일 때만 같이 잡을 수 있다.
static func match_blocked(slot: Dictionary, limb: StringName, entries: Array) -> bool:
	if not PoseSolver.is_hand(limb) or slot.hand_area.get("matchable", false):
		return false
	return entries.any(func(e): return e.limb != limb and PoseSolver.is_hand(e.limb))


## 구간 겹침(맞닿음은 겹침이 아님).
## 손 영역에서 잡은 자리의 품질. t = 가운데에서 반폭까지 0~1. 보통 홀드는 가운데가 가장 좋고 끝은 0.
## 볼륨 모서리는 어디든 같다(2026-12-02 사용자 "잡을 수 있으면 어디든"): 힘 방향·무게중심은 판정이 따로 본다.
static func area_quality(slot: Dictionary, t: float) -> float:
	if str(slot.get("hold_type", "")) == "volume":
		return 1.0
	return 1.0 - t * t


static func overlaps(a: Vector2, b: Vector2) -> bool:
	return a.x < b.y - 0.0001 and b.x < a.y - 0.0001


## 이 슬롯에서 limb이 쓸 수 있는 접점. 영역에 투영하고, 손은 점유 구간과 겹치면 가장 가까운 빈 구간으로 옮긴다.
## 반환 {point, quality} 또는 {}(빈 자리 없음). max_dist: 말단에서 접점까지 허용 거리(INF면 제한 없음).
static func contact_point(slot: Dictionary, limb: StringName, endpoint: Vector2, entries: Array, max_dist: float) -> Dictionary:
	var others := entries.filter(func(e): return e.limb != limb)
	if not PoseSolver.is_hand(limb):
		# 합발(2026-11-13): 합손이 되는 홀드(matchable)는 두 발이 같이 딛는다. 손이 잡고 있으면 딛지 않는다.
		if others.any(func(e): return PoseSolver.is_hand(e.limb)):
			return {}
		if not others.is_empty() and not slot.get("hand_area", {}).get("matchable", false):
			return {}
		var pf := HoldArea.project_foot(slot, endpoint)
		var fp: Vector2 = pf.point
		if not others.is_empty():  # 두 번째 발은 옆으로 비켜 딛는다(왼발 왼쪽, 오른발 오른쪽)
			fp += Vector2(PoseSolver.side_sign(limb) * minf(FOOT_MATCH_OFFSET, foot_half_width(slot)), 0)
		if endpoint.distance_to(fp) > max_dist:
			return {}
		return {"point": fp, "quality": pf.quality}
	if others.any(func(e): return not PoseSolver.is_hand(e.limb)):
		return {}  # 발이 딛고 있는 홀드는 손으로 잡지 않는다
	if match_blocked(slot, limb, entries):
		return {}
	var area: Dictionary = slot.hand_area
	var hw: float = area.half_width
	var base := HoldArea.project_hand(slot, endpoint)
	var s0: float = (base.point - slot.pos).dot(area.dir)
	var taken: Array = []
	for e in others:
		taken.append(e.interval)
	var options: Array = [s0]
	for iv in taken:
		options.append(iv.y + HoldArea.HAND_INTERVAL_HALF)
		options.append(iv.x - HoldArea.HAND_INTERVAL_HALF)
	var best := {}
	var best_d := INF
	for s in options:
		if absf(s) > hw + 0.0001:
			continue
		var iv := Vector2(s - HoldArea.HAND_INTERVAL_HALF, s + HoldArea.HAND_INTERVAL_HALF)
		var free := true
		for o in taken:
			if overlaps(iv, o):
				free = false
				break
		if not free:
			continue
		var p: Vector2 = slot.pos + area.dir * s
		var d := endpoint.distance_to(p)
		if d > max_dist or d >= best_d:
			continue
		var t := absf(s) / hw
		best_d = d
		best = {"point": p, "quality": area_quality(slot, t)}
	if best.is_empty() and area.get("matchable", false) and not taken.is_empty():
		# 좁은 합손 홀드(크림프·포켓 큰 것 등, 2026-11-26 사용자 합손 크기): 빈 구간이 없으면 두 손을 겹쳐 잡는다
		var sf := clampf(s0, -hw, hw)
		var pf: Vector2 = slot.pos + area.dir * sf
		if endpoint.distance_to(pf) <= max_dist:
			best = {"point": pf, "quality": area_quality(slot, absf(sf) / hw)}
	return best


## 홀드 몸체 안에서 말단에 가장 가까우면서 valid(점)가 참인 접점(v7). 먼저 투영점(contact_point)을 몸체 두께만큼
## 말단 쪽으로 옮겨 보고, 안 되면 영역 위를 REACH_SAMPLES로 나눈 점들(빈 구간만)을 같은 식으로 본다.
## 손이 팔 길이 끝에서 홀드 가장자리에 닿아 보이는데 가운데 선 점은 닿지 않아 못 잡던 문제(사용자 보고)를 없앤다.
## 반환 {point, quality} 또는 {}.
static func reachable_contact(slot: Dictionary, limb: StringName, endpoint: Vector2, entries: Array, max_dist: float, valid: Callable) -> Dictionary:
	var hand := PoseSolver.is_hand(limb)
	var tries: Array = []
	var base := contact_point(slot, limb, endpoint, entries, INF)
	if not base.is_empty():
		tries.append(base)
	if hand and not match_blocked(slot, limb, entries):
		var hw: float = slot.hand_area.half_width
		for i in REACH_SAMPLES + 1:
			var s := lerpf(-hw, hw, float(i) / REACH_SAMPLES)
			if _hand_free(s, limb, entries):
				var t := absf(s) / hw
				tries.append({"point": slot.pos + slot.hand_area.dir * s, "quality": area_quality(slot, t)})
	else:
		var occupied_by_other := entries.any(func(e): return e.limb != limb)
		if not occupied_by_other:
			var hh: float = slot.foot_area.half_height
			for i in 5:
				var pf := HoldArea.project_foot(slot, slot.pos + slot.foot_area.up * lerpf(-hh, hh, i / 4.0))
				tries.append(pf)
	var best := {}
	var best_d := INF
	for c in tries:
		var p := _thicken(slot, hand, c.point, endpoint)
		var d := endpoint.distance_to(p)
		if d > max_dist or d >= best_d or not valid.call(p):
			continue
		best = {"point": p, "quality": c.quality}
		best_d = d
	return best


## 영역 위 점 p를 몸체 두께 안에서 말단 쪽(영역에 수직)으로 옮긴다.
static func _thicken(slot: Dictionary, hand: bool, p: Vector2, endpoint: Vector2) -> Vector2:
	var along: Vector2 = slot.hand_area.dir if hand else slot.foot_area.up
	var n := along.orthogonal()
	var lim := hand_thickness(slot) if hand else foot_half_width(slot)
	return p + n * clampf((endpoint - p).dot(n), -lim, lim)


static func _hand_free(s: float, limb: StringName, entries: Array) -> bool:
	var iv := Vector2(s - HoldArea.HAND_INTERVAL_HALF, s + HoldArea.HAND_INTERVAL_HALF)
	for e in entries:
		if e.limb != limb and overlaps(iv, e.interval):
			return false
	return true


const CULL_PAD := 0.4  # 접점이 홀드 자리에서 떨어질 수 있는 거리 위한(손: 반폭+두께 ≤ 0.16, 발: 반폭·반높이+비킴+두께 ≤ 0.35)


## 실제 말단 기준 잡기 후보. occupied: 슬롯 키 → [{limb, interval}] (발 interval은 ZERO).
## previous: 직전에 보여준 후보 키(히스테리시스 0.03m). 반환 {key, point, quality} 또는 {}.
## reject: (key, point) → true면 그 목표를 후보에서 뺀다(검증기 금지 플래그, 28 §7.4). 비면 쓰지 않는다.
static func candidate(slots: Dictionary, limb: StringName, endpoint: Vector2, pelvis: Vector2, angle_deg: float, attached: Dictionary, occupied: Dictionary, previous: String = "", yaw_deg: float = 0.0, reject: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := INF
	var prev := {}
	var prev_d := INF
	for key in slots:
		var slot: Dictionary = slots[key]
		if not slot.allowed.has(limb):
			continue
		# 접점은 홀드 자리에서 CULL_PAD 안이라, 그보다 먼 홀드는 잡을 수 없다: 계산 없이 건너뛴다(홀드 300개, 2026-11-26 최적화)
		if endpoint.distance_squared_to(slot.pos) > pow(radius_for(limb, slot) + CULL_PAD, 2):
			continue
		if PoseSolver.is_hand(limb) and slot.has("hand_area") and not GripDir.any_ok(slot, limb, pelvis, angle_deg, yaw_deg):
			continue  # 그 손으로는 못 잡는 면 방향(GripDir)
		var ok := func(p: Vector2) -> bool:
			if reject.is_valid() and reject.call(key, p):
				return false
			var with_new := attached.duplicate()
			with_new[limb] = p
			return PoseSolver.is_valid(pelvis, angle_deg, with_new, yaw_deg)
		var c := reachable_contact(slot, limb, endpoint, occupied.get(key, []), radius_for(limb, slot), ok)
		if c.is_empty():
			continue
		var d := endpoint.distance_to(c.point)
		var found := {"key": key, "point": c.point, "quality": c.quality}
		if key == previous:
			prev = found
			prev_d = d
		if d < best_d:
			best = found
			best_d = d
	if prev_d < INF and best.key != previous and best_d > prev_d - Tuning.CANDIDATE_HYSTERESIS:
		return prev
	return best


## 접점 정보(품질·그립 방식). 손은 grip_modes[0], 발은 foot/inside.
## pelvis를 주면 손은 그 자세에서 잡을 수 있는 첫 그립 방식으로(면 방향, GripDir), 방식에 따라 손 힘 배율을 곱한다.
static func contact_for(slot_key: String, slots: Dictionary, limb: StringName, point: Vector2, pelvis := Vector2(NAN, NAN), angle := 0.0, yaw := 0.0) -> ContactInfo:
	var slot: Dictionary = slots[slot_key]
	if PoseSolver.is_hand(limb):
		var q: float = HoldArea.project_hand(slot, point).quality
		if is_finite(pelvis.x):
			for gm in slot.grip_modes:
				var k := GripDir.kind(limb, gm.axis, slot.pos, pelvis, angle, yaw)
				if k != &"":
					return _hand_contact(slot_key, slot, point, q, gm, k)
		return _hand_contact(slot_key, slot, point, q, slot.grip_modes[0])
	var qf: float = HoldArea.project_foot(slot, point).quality
	return ContactInfo.make(slot_key, point, qf, &"foot", &"inside").apply_slot(slot)


## k: 면 방향 잡기 방식(GripDir.kind). 비면 그립 방식 이름 그대로, 배율 없음.
static func _hand_contact(slot_key: String, slot: Dictionary, point: Vector2, q: float, gm: Dictionary, k := &"") -> ContactInfo:
	var ci := ContactInfo.make(slot_key, point, q, GripDir.mode_name(k) if k != &"" else gm.mode, &"")
	ci.axis = gm.axis
	ci.half_angle = gm.half_angle
	ci.half_width = float(slot.hand_area.half_width)
	ci.apply_slot(slot)
	ci.grip_kind = k
	ci.fatigue_mult *= float(gm.get("fatigue", 1.0)) * float(GripDir.FATIGUE.get(k, 1.0))
	return ci


## 패드 잡기 방향 자동 선택(docs/28 §4.3). 손은 홀드의 grip_modes마다 접점을 만들어 지금 자세에서 힘 계산을 하고,
## 성립하는(힘 해 FEASIBLE·barn door 아님·하중 자격 손 ≥ 1·방식 자세 조건 통과) 방식 중 균형 비용(ClimbRules.flag_cost)이
## 가장 작은 것을 쓴다. 최소와의 차이가 GRIP_TIE_MARGIN 미만이면 목록 앞쪽. 성립하는 방식이 없거나 forbid_auto면 grip_modes[0].
## 발은 contact_for와 같다. attached: 지금 붙은 접점(이 limb 제외 가능), meta: limb → ContactInfo, endpoints: 말단 위치.
## 하중 받는 발은 이 방식으로 잡은 자세의 힘 해에서 정한다(언더클링 자격·높은 발 조건).
static func contact_for_pose(slot_key: String, slots: Dictionary, limb: StringName, point: Vector2, pelvis: Vector2, angle: float, yaw: float, attached: Dictionary, meta: Dictionary, endpoints: Dictionary, forbid_auto := false) -> ContactInfo:
	var slot: Dictionary = slots[slot_key]
	var modes: Array = slot.grip_modes.filter(func(gm): return GripDir.kind(limb, gm.axis, slot.pos, pelvis, angle, yaw) != &"") \
		if PoseSolver.is_hand(limb) and slot.has("hand_area") else slot.grip_modes
	if modes.is_empty():
		modes = slot.grip_modes
	if not PoseSolver.is_hand(limb) or forbid_auto or modes.size() < 2:
		return contact_for(slot_key, slots, limb, point, pelvis, angle, yaw)
	var q: float = HoldArea.project_hand(slot, point).quality
	var with_new := attached.duplicate()
	with_new[limb] = point
	var eps := {}
	for l in endpoints:
		if not with_new.has(l):
			eps[l] = endpoints[l]
	var feet := PoseSolver.supporting_feet(pelvis, angle, with_new, [], yaw)
	var costs: Array[float] = []
	var best := INF
	for gm in modes:
		var m := meta.duplicate()
		m[limb] = _hand_contact(slot_key, slot, point, q, gm, GripDir.kind(limb, gm.axis, slot.pos, pelvis, angle, yaw))
		var r := ClimbRules.evaluate_pose(pelvis, angle, yaw, with_new, eps, m, feet, feet)
		var loaded := ClimbRules.loaded_from(r, [])
		var ok: bool = r.status == SupportSolver.Status.FEASIBLE and not ClimbRules.barn_exceeded(r) \
			and PoseSolver.eligible_hands(pelvis, angle, with_new, m, loaded, yaw) >= 1 \
			and TechniqueJudge.grip_mode_ok(gm.mode, limb, slot.pos, q, pelvis, angle, yaw, with_new, loaded)
		var c := ClimbRules.flag_cost(r) if ok else INF
		costs.append(c)
		best = minf(best, c)
	var pick := 0
	if best < INF:
		for i in costs.size():
			if costs[i] < best + GRIP_TIE_MARGIN:
				pick = i
				break
	return _hand_contact(slot_key, slot, point, q, modes[pick], GripDir.kind(limb, modes[pick].axis, slot.pos, pelvis, angle, yaw))


## 요청 목표 근처에서 노린 슬롯(종류 무관, 가장 가까운 것).
static func aimed_slot(slots: Dictionary, requested: Vector2) -> String:
	var best := ""
	var best_d := AIM_RADIUS
	for key in slots:
		var d := requested.distance_to(slots[key].pos)
		if d < best_d:
			best = key
			best_d = d
	return best


## 잡기 거부 사유. 잡을 수 있으면 &"".
static func reject_reason(slots: Dictionary, limb: StringName, endpoint: Vector2, requested: Vector2, pelvis: Vector2, angle_deg: float, attached: Dictionary, occupied: Dictionary, feet: Array, yaw_deg: float = 0.0) -> StringName:
	var key := aimed_slot(slots, requested)
	if key.is_empty():
		key = aimed_slot(slots, endpoint)
	if key.is_empty():
		return NO_TARGET
	if not slots[key].allowed.has(limb):
		return TYPE_MISMATCH
	var found := contact_point(slots[key], limb, endpoint, occupied.get(key, []), INF)
	if found.is_empty():
		return OCCUPIED
	var sp: Vector2 = found.point
	var with_new := attached.duplicate()
	with_new[limb] = sp
	if not PoseSolver.direction_ok(pelvis, angle_deg, limb, sp, yaw_deg):
		return JOINT_LIMIT
	if not PoseSolver.can_reach(pelvis, angle_deg, limb, sp, yaw_deg):
		# 남은 접점을 유지한 채 몸통을 옮기면 닿는가(점선 영역, 25)
		var t := PoseSolver.find_target(pelvis, angle_deg, attached, feet, {}, {limb: sp}, NAN, 0.0, yaw_deg)
		var tp := Vector2(t.x, t.y)
		if PoseSolver.can_reach(tp, t.z, limb, sp, yaw_deg) and PoseSolver.is_valid(tp, t.z, with_new, yaw_deg):
			return NEED_WEIGHT_SHIFT
		return OUT_OF_REACH
	if not PoseSolver.is_valid(pelvis, angle_deg, with_new, yaw_deg):
		return POSE_CONFLICT
	if endpoint.distance_to(sp) > radius_for(limb, slots[key]):
		return NOT_ARRIVED
	return &""


static func message(reason: StringName, limb: StringName) -> String:
	if reason == TYPE_MISMATCH:
		return "발로 디디세요" if PoseSolver.is_hand(limb) else "손으로 잡으세요"
	return MESSAGES.get(reason, "")
