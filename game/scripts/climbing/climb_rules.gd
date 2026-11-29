class_name ClimbRules
extends RefCounted
## 한 틱의 지지·몸통 이동·피로·유예 규칙(docs/04 §4·§7, docs/15 확정 순서 5~7).
## 게임 장면(PlayTest)과 경로 검증기(RouteBot)가 같은 규칙을 쓰도록 한 곳에 둔다. 노드 의존 없음.
##
## 상태: STABLE(힘 해 있음, 모든 u≤0.80) / STRAINED(해 있음, 일부 u>0.80) /
##       REBALANCING(손·플랫폼 자격은 있으나 힘 해 없음, 18틱 예산) / GRACE(유효 손·플랫폼 없음, 9틱)
## 미구현(docs/23 참고): 무브 단계·무브별 선호 거리, 손 하중의 목표 자세 비용, 경로 sweep, yaw/pitch.

enum Phase { STABLE, STRAINED, REBALANCING, GRACE }

const IMBALANCE_BUDGET_TICKS := 18
const BALANCE_CONFIRM_TICKS := 6
const REST_CONFIRM_TICKS := 6
const LOADED_FOOT_ENTER := 0.05
const LOADED_FOOT_EXIT := 0.03
const REBALANCE_LATERAL_WEIGHT := 5.0
const ACCEPT_EPSILON := 0.0005

var stamina := {PoseSolver.LH: 100.0, PoseSolver.RH: 100.0}
## 벽 기울기(도). 실험(experiment/overhang, docs/48 R2): 판정은 벽면 그대로, 힘 계산만 벽면 안 무게 cosθ와 벽 밖 sinθ로 나눈다.
## 정적: 한 번에 문제 하나만 오르므로 세션·봇·탐색기가 문제를 열 때 정한다(정적 판정 함수들도 같은 값을 쓴다).
static var wall_deg := 0.0
var foot_support := 0.0  # 실린 발 몫의 합 0~2(docs/48 R1). 손 피로 계산에 쓴다
var drain_scale := 1.0  # 두 손 피로 감소 배율(다이노로 잡은 뒤 2초 0.5, docs/45). 세션이 틱마다 정한다
var feet_eligible: Array[StringName] = []
var loaded_feet: Array[StringName] = []
var unsupported_ticks := 0
var imbalance_ticks := 0
## 떨어지기까지의 예산(틱). 기본은 docs/04 값. 초급은 호출 측이 BEGINNER_BUDGET_MULT배로 늘린다
## (2026-11-09: 시간을 늦추는 슬로우모션은 조작도 같이 늦어져 도움이 안 됐다 → 조작 속도는 그대로, 버틸 시간만 늘림).
const BEGINNER_BUDGET_MULT := 10
var imbalance_budget := IMBALANCE_BUDGET_TICKS  # 초급은 apply_beginner로 10배
var grace_budget := Tuning.UNSUPPORTED_GRACE_TICKS
var balance_confirm_ticks := 0
var rest_confirm_ticks := 0
var phase := Phase.STABLE
var imbalance_cause: StringName = &""  # &""/&"FORCE"/&"BARN_DOOR": REBALANCING의 원인(04 §10.4)
var last := {}            # 마지막 확정 힘 계산 결과
var fatigue_disabled := false
var slipped: Array[StringName] = []
var moves := MoveClassifier.new()   # 무브 라벨·무브별 선호 거리(docs/25)
var contact_meta := {}    # limb → ContactInfo (접점 품질·방식, 없으면 pull·q=1)
var yaw_target := NAN     # 도. NAN이면 0으로 복귀(04 §10.1, 기술만 설정)
var yaw_guard := false   # yaw 기술 실행 중: yaw를 키우는 한 걸음이 힘 균형(FEASIBLE)·barn door를 깨면 그 걸음을 멈춘다
## 플레이어가 끌어 정한 골반 목표(docs/03 v0.9). NAN이면 없음(자동 자세).
var body_goal := Vector2(NAN, NAN)
var flag_ready: Array[StringName] = []  # 지금 놓으면 균형 발(Free/Flag)로 남는 드래그 발
var profile_override := {}  # limb → 선호 거리. 기술 실행 중 무브 프로필 위에 덮어씀(docs/27 §10, 비면 영향 없음)
var load_scale := 1.0  # 접점 최대 하중 배율(기본 1.0)
var fatigue_multiplier := {}  # 손 → 피로(음수 변화율) 배율. 록오프 중 그 손 ×1.5(docs/27 §10)
var forbid := {}  # 검증기 전용 금지 플래그(ClimbSession.forbid, 28 §7.4). &"flag"면 균형 발 후보를 만들지 않는다. 무브 판별에도 넘긴다

# accept 콜백용 틱 문맥
var _ctx_attached := {}
var _ctx_endpoints := {}
var _ctx_platform := false
var _ctx_yaw := 0.0
var _ctx_prev_feasible := false
var _ctx_prev_residual := INF
var _ctx_prev_barn := false          # 직전 확정 결과가 barn door 초과였는가
var _ctx_prev_barn_excess := -INF    # 직전 τ − 용량(적용 안 되면 −INF)
var _eval_sig := []
var _eval := {}
var _target_sig := []
var _target := Vector3.ZERO
var _target_from_pos := Vector2(INF, INF)
var _target_from_angle := 0.0


func reset(body: BodyState, attached: Dictionary, endpoints: Dictionary, platform: bool) -> void:
	stamina = {PoseSolver.LH: 100.0, PoseSolver.RH: 100.0}
	unsupported_ticks = 0
	imbalance_ticks = 0
	balance_confirm_ticks = BALANCE_CONFIRM_TICKS  # 새 시작은 사전 검증된 균형 자세(docs/04)
	rest_confirm_ticks = 0
	feet_eligible = PoseSolver.supporting_feet(body.pos, body.angle, attached, [], body.yaw)
	last = evaluate(body.pos, body.angle, attached, endpoints, platform, feet_eligible, body.yaw)
	loaded_feet = _loaded_from(last, [])
	_apply_phase(last)


func balance_confirmed() -> bool:
	return balance_confirm_ticks >= BALANCE_CONFIRM_TICKS


func phase_name() -> String:
	return ["Stable", "Strained", "Rebalancing", "Grace"][phase]


## 하중을 받을 자격이 있는 접점 목록. 손: 하중 자격, 발: 지지 원뿔(플랫폼 발 포함).
## yaw 한 틱. is_valid 게이트는 PoseSolver.step_yaw가 맡고, yaw 기술 실행 중에는 |yaw|를 키우는 걸음에 한해
## 다음 yaw의 힘 해가 FEASIBLE이 아니거나 barn door 초과면 이전 yaw를 유지한다(복귀 방향은 막지 않는다).
func _step_yaw(body: BodyState, attached: Dictionary, endpoints: Dictionary, platform: bool) -> void:
	if not yaw_guard:
		PoseSolver.step_yaw(body, yaw_target, attached)
		return
	var probe := BodyState.new(body.pos, body.angle)
	probe.yaw = body.yaw
	probe.yaw_vel = body.yaw_vel
	PoseSolver.step_yaw(probe, yaw_target, attached)
	if absf(probe.yaw) > absf(body.yaw) + 1e-9:
		var feet := PoseSolver.supporting_feet(body.pos, body.angle, attached, feet_eligible, probe.yaw)
		var r := evaluate(body.pos, body.angle, attached, endpoints, platform, feet, probe.yaw)
		if r.status != SupportSolver.Status.FEASIBLE or barn_exceeded(r):
			body.yaw_vel = 0.0
			return
	body.yaw = probe.yaw
	body.yaw_vel = probe.yaw_vel


func contacts_for(pelvis: Vector2, angle_deg: float, attached: Dictionary, feet: Array, yaw_deg: float = 0.0) -> Array:
	var out := []
	for limb in PoseSolver.LIMBS:
		if not attached.has(limb):
			continue
		if PoseSolver.is_hand(limb):
			if _hand_eligible(pelvis, angle_deg, limb, attached[limb], yaw_deg):
				out.append(_contact_of(limb, attached[limb], pelvis.x, pelvis, angle_deg, yaw_deg))
		elif feet.has(limb):
			out.append(_contact_of(limb, attached[limb], pelvis.x))
	return out


func _mode_of(limb: StringName) -> StringName:
	return contact_meta[limb].mode if contact_meta.has(limb) else &"pull"


func _quality_of(limb: StringName) -> float:
	return contact_meta[limb].quality if contact_meta.has(limb) else 1.0


## 몸 위치를 반영한 접점 품질: 슬로퍼는 몸 창 배율(HoldArea.window_factor)을 곱한다. pelvis_x가 NAN이면 그대로.
## pelvis를 주면 면 방향 잡기(GripDir)도 다시 본다: 그 손으로 못 잡는 자세가 되면 SLIP_QUALITY배.
func quality_at(limb: StringName, pelvis_x: float, pelvis := Vector2(NAN, NAN), angle := 0.0, yaw := 0.0) -> float:
	if not contact_meta.has(limb):
		return 1.0
	var c: ContactInfo = contact_meta[limb]
	var q := c.quality * HoldArea.window_factor(c.window, c.hold_x, pelvis_x)
	return q * (GripDir.SLIP_QUALITY if grip_lost(limb, pelvis, angle, yaw) else 1.0)


## 잡은 손이 지금 자세에서는 그 면을 잡을 수 없는가(GripDir). 방식을 모르는 접점·pelvis 없음은 false.
func grip_lost(limb: StringName, pelvis: Vector2, angle := 0.0, yaw := 0.0) -> bool:
	if not is_finite(pelvis.x) or not contact_meta.has(limb):
		return false
	var c: ContactInfo = contact_meta[limb]
	return c.grip_kind != &"" and is_finite(c.hold_pos.x) and GripDir.kind(limb, c.axis, c.hold_pos, pelvis, angle, yaw) == &""


## 손 하중 자격. 언더클링은 하중 받는 발이 1개 이상 있어야 한다(docs/04 §10).
func _hand_eligible(pelvis: Vector2, angle_deg: float, limb: StringName, slot: Vector2, yaw_deg: float = 0.0) -> bool:
	return PoseSolver.hand_counts_for_support(pelvis, angle_deg, limb, slot, _mode_of(limb), loaded_feet, yaw_deg)


func _eligible_hand_count(pelvis: Vector2, angle_deg: float, attached: Dictionary, yaw_deg: float = 0.0) -> int:
	return PoseSolver.eligible_hands(pelvis, angle_deg, attached, contact_meta, loaded_feet, yaw_deg)


## 품질·방식을 반영한 접점: 최대 하중 × (0.5+0.5q), 반각 × (0.6+0.4q).
func _contact_of(limb: StringName, pos: Vector2, pelvis_x: float = NAN, pelvis := Vector2(NAN, NAN), angle := 0.0, yaw := 0.0) -> Dictionary:
	var base := SupportSolver.contact(limb, pos)
	if not contact_meta.has(limb):
		return SupportSolver.contact_with(limb, pos, base.axis, base.half_angle, base.max_load * load_scale)
	var info: ContactInfo = contact_meta[limb]
	var q := quality_at(limb, pelvis_x, pelvis, angle, yaw)
	var half: float = info.half_angle if info.half_angle > 0.0 else base.half_angle
	return SupportSolver.contact_with(limb, pos, info.axis, half * (0.6 + 0.4 * q), base.max_load * (0.5 + 0.5 * q) * load_scale)


func evaluate(pelvis: Vector2, angle_deg: float, attached: Dictionary, endpoints: Dictionary, _platform: bool, feet: Array = feet_eligible, yaw_deg: float = 0.0) -> Dictionary:
	var eps := endpoints.duplicate()
	for limb in attached:
		eps[limb] = attached[limb]
	var com := SupportSolver.com_proxy(pelvis, angle_deg, eps, yaw_deg)
	var contacts := contacts_for(pelvis, angle_deg, attached, feet, yaw_deg)
	var th := deg_to_rad(clampf(wall_deg, -90.0, 90.0))  # 뒤로 누운 벽(−): 벽면 안 무게가 줄고 벽 밖으로 빠지지 않는다. −90 넘게(화면 270°~300°) 꺾여도 누운 벽과 같다
	var r := SupportSolver.solve(contacts, com, in_plane_load(), sin(th))
	r["com"] = com
	# 기운 벽은 벽 밖으로 빠지는 힘에 버티는 힘(용량)이 준다. 누운 벽은 벽면 안 무게가 cos로 줄어 몸을 돌리는 힘(τ)이 줄고,
	# 벽을 누르는 무게(sin)만큼 마찰로 버티는 힘이 는다(2026-11-27 고침: 누운 벽도 용량을 cos로 줄여 늘 "문처럼 돌아가요"였다)
	var cap := cos(th) if th > 0.0 else 1.0 + Tuning.BARN_SLAB_PRESS * sin(-th)
	var tau := 1.0 if th > 0.0 else cos(th)
	r["barn"] = SupportSolver.barn_door(contacts, r.loads, com, contact_meta, cap, tau) if r.status == SupportSolver.Status.FEASIBLE else SupportSolver.barn_door_none()
	return r


## 한 틱. attached: limb→접점 위치, endpoints: 자유 말단 위치, platform: 플랫폼 지지 성립,
## moving: 활성 이동 목표(드래그 중 말단)가 있는지. 반환: "" | "NO_SUPPORT" | "BALANCE_LOST" | "UNRESOLVED".
## slipped에 피로 0으로 미끄러진 손을 담는다(호출 측이 접점을 해제).
## intents: limb → 활성(드래그) 말단의 요청 목표. hints: limb → 호출 측이 아는 무브 단서(HandMatch/FootSwap).
## flag_probe: 잡을 후보가 없는 드래그 발 목록. 균형 발 조건을 통과하면 flag_ready에 담는다(25 MV06).
func tick(body: BodyState, attached: Dictionary, endpoints: Dictionary, platform: bool, moving: bool, intents: Dictionary = {}, hints: Dictionary = {}, flag_probe: Array = []) -> String:
	slipped.clear()
	moves.forbid = forbid
	_update_flags(body, attached, endpoints, flag_probe)
	var all_hints := hints.duplicate()
	for foot in flag_ready:
		if intents.has(foot) and not all_hints.has(foot):
			all_hints[foot] = MoveClassifier.FLAG
	moves.update(body.pos, body.angle, attached, intents, endpoints, all_hints, body.yaw)
	var rest := resting_on_wall()
	# 두 손이 모두 떨어지면 유예·경고 없이 그 틱에 떨어진다(2026-11-20 사용자: "경고 없이 무조건"). 누운 벽에 기대 있으면 안 떨어진다
	if no_hands(attached) and not rest:
		phase = Phase.GRACE
		imbalance_cause = &""
		unsupported_ticks = maxi(unsupported_ticks + 1, 1)
		return "NO_SUPPORT"
	var has_hand := _eligible_hand_count(body.pos, body.angle, attached, body.yaw) > 0
	var result: Dictionary
	if has_hand or platform_holds(platform, attached) or rest:
		unsupported_ticks = 0
		_ctx_attached = attached
		_ctx_endpoints = endpoints
		_ctx_platform = platform
		_ctx_yaw = body.yaw
		_ctx_prev_feasible = last.get("status", -1) == SupportSolver.Status.FEASIBLE
		_ctx_prev_residual = last.get("residual", INF)
		_ctx_prev_barn = barn_exceeded(last)
		_ctx_prev_barn_excess = _barn_excess(last)
		var lateral := NAN
		var weight := 0.0
		if phase == Phase.REBALANCING:
			# 무게중심이 지지점 평균 X 아래로 오도록 골반 목표를 옮긴다(몸이 손 아래로 정렬)
			var com_offset: float = (last.get("com", body.pos) as Vector2).x - body.pos.x
			lateral = _support_center_x(body.pos, body.angle, attached, body.yaw) - com_offset
			weight = REBALANCE_LATERAL_WEIGHT
		PoseSolver.move_body(body, _target_for(body, attached, intents, lateral, weight), attached, Tuning.DT, Callable(self, "_accept"), body.yaw)
		# yaw는 몸통 이동 뒤에 적분한다(탐색 변수가 아님). 이후 평가는 새 yaw를 쓴다.
		_step_yaw(body, attached, endpoints, platform)
		_ctx_yaw = body.yaw
		feet_eligible = PoseSolver.supporting_feet(body.pos, body.angle, attached, feet_eligible, body.yaw)
		result = _evaluate_cached(body.pos, body.angle)
		if result.status == SupportSolver.Status.UNRESOLVED:
			return "UNRESOLVED"
		_apply_phase(result)
		if rest:
			_rest_phase()
	else:
		unsupported_ticks += 1
		result = {"status": SupportSolver.Status.INFEASIBLE, "loads": {}, "u": {}, "residual": INF}
		phase = Phase.GRACE
		imbalance_cause = &""
		_step_yaw(body, attached, endpoints, platform)
	loaded_feet = _loaded_from(result, loaded_feet)
	last = result
	_apply_fatigue(result, attached, platform, moving, body.vel.length(), body)
	# 미끄러진 손을 뺀 상태로 같은 틱에 지지 재평가(시간·몸통 적분은 다시 하지 않음)
	if not slipped.is_empty():
		var remain := attached.duplicate()
		for hand in slipped:
			remain.erase(hand)
		if no_hands(remain) and not rest:  # 마지막 손이 미끄러지면 바로 떨어진다
			phase = Phase.GRACE
			imbalance_cause = &""
			last = {"status": SupportSolver.Status.INFEASIBLE, "loads": {}, "u": {}, "residual": INF}
			return "NO_SUPPORT"
		if _eligible_hand_count(body.pos, body.angle, remain, body.yaw) == 0 and not platform_holds(platform, remain) and not rest:
			if phase != Phase.GRACE:
				unsupported_ticks += 1
			phase = Phase.GRACE
			imbalance_cause = &""
			result = {"status": SupportSolver.Status.INFEASIBLE, "loads": {}, "u": {}, "residual": INF}
		else:
			result = evaluate(body.pos, body.angle, remain, endpoints, platform, feet_eligible, body.yaw)
			if result.status == SupportSolver.Status.UNRESOLVED:
				return "UNRESOLVED"
			_apply_phase(result)
			if rest:
				_rest_phase()
		loaded_feet = _loaded_from(result, loaded_feet)
		last = result
	# 무지지·불균형 카운터(docs/04 §4 정확한 카운터 정의)
	if phase == Phase.STABLE or phase == Phase.STRAINED:
		balance_confirm_ticks += 1
		if balance_confirm_ticks >= BALANCE_CONFIRM_TICKS:
			imbalance_ticks = 0
	else:
		balance_confirm_ticks = 0
		if phase == Phase.REBALANCING:
			imbalance_ticks += 1  # 지지 없음(GRACE)은 unsupported_ticks만 센다(두 예산이 겹쳐 짧은 쪽으로 떨어지지 않게, 2026-11-10)
	if unsupported_ticks >= grace_budget:
		return "NO_SUPPORT"
	if imbalance_ticks >= imbalance_budget:
		return "BALANCE_LOST"
	return ""


## 피로(docs/04 §7) 한 틱. 문 열림 부담(docs/30 §4.1): 부담 배율이 1보다 크면 그 자세에서는 쉬어 회복하지 못하고,
## 하중 받는 손의 감소량에 배율을 곱한다. 피로 0이 된 붙은 손은 slipped에 담는다.
func _apply_fatigue(result: Dictionary, attached: Dictionary, platform: bool, moving: bool, speed: float, body: BodyState = null) -> void:
	foot_support = 0.0
	for foot in loaded_feet:
		if attached.has(foot):
			var w := foot_weight(body.pos, body.angle, body.yaw, foot, attached[foot]) if body != null else 1.0
			var share := float(contact_meta[foot].foot_share) if contact_meta.has(foot) else 1.0  # 작은 발판 0.85(작업 4)
			var part := ((1.0 - Tuning.FOOT_LOAD_BLEND) + Tuning.FOOT_LOAD_BLEND * w) * share
			foot_support += part if Terrain.current.is_empty() or body == null else part * foot_angle_factor(attached[foot], body.pos)
	if Terrain.current.is_empty() or body == null:
		foot_support *= cos(deg_to_rad(clampf(wall_deg, 0.0, 90.0)))  # 기운 벽: 발이 받는 몫이 줄어 손이 더 지친다(45°면 두 발 1.41 → 쉬지 못함). 누운 벽은 줄지 않는다
	if resting_on_wall():  # 누운 벽에 기대 있으면 벽이 몸을 받친다: 두 발로 선 만큼(하중이 0이라 발 몫도 0으로 쳐 손이 빨리 지쳤다, 2026-11-28)
		foot_support = maxf(foot_support, 2.0)
	var strain := barn_strain(result)
	var still := phase == Phase.STABLE and speed <= Fatigue.STABLE_SPEED and not moving and strain <= 1.0
	rest_confirm_ticks = rest_confirm_ticks + 1 if still else 0
	var rest_ok := rest_confirm_ticks >= REST_CONFIRM_TICKS
	var hands_attached := int(attached.has(PoseSolver.LH)) + int(attached.has(PoseSolver.RH))
	var low_load := true
	for hand in [PoseSolver.LH, PoseSolver.RH]:
		if result.u.get(hand, 0.0) > SupportSolver.RECOVER_HAND_LOAD_RATIO:
			low_load = false
	for hand in [PoseSolver.LH, PoseSolver.RH]:
		var rate := Fatigue.FREE_HAND_RATE
		if attached.has(hand):
			rate = Fatigue.attached_hand_rate(phase == Phase.REBALANCING, platform, rest_ok, foot_support, hands_attached, result.u.get(hand, 0.0), low_load,
				quality_at(hand, body.pos.x if body != null else NAN, body.pos if body != null else Vector2(NAN, NAN), body.angle if body != null else 0.0, body.yaw if body != null else 0.0))
		if rate < 0.0:
			rate *= float(fatigue_multiplier.get(hand, 1.0)) * drain_scale
			if contact_meta.has(hand):
				rate *= Fatigue.size_multiplier(contact_meta[hand].half_width) * contact_meta[hand].fatigue_mult
				if body != null and grip_lost(hand, body.pos, body.angle, body.yaw):
					rate *= GripDir.SLIP_DRAIN  # 그 손으로 못 잡는 자세: 손 힘이 확 빠져 미끄러진다
			if attached.has(hand) and result.get("loads", {}).get(hand, 0.0) >= SupportSolver.BARN_MIN_LOAD:
				rate *= strain
		stamina[hand] = Fatigue.apply(stamina[hand], rate, Tuning.DT, fatigue_disabled)
		if attached.has(hand) and stamina[hand] <= 0.0:
			slipped.append(hand)


## 문 열림 부담 배율(docs/30 §4.1). 적용되고 초과하지 않았을 때 r = τ/용량이 BARN_STRAIN_START를 넘으면
## 1 → BARN_STRAIN_MAX_MULT(r = 1)로 선형 증가. 적용 안 됨·초과(REBALANCING이 맡음)는 1.
static func barn_strain(r: Dictionary) -> float:
	var b: Dictionary = r.get("barn", {})
	if not b.get("applies", false) or b.get("exceeded", false) or b.get("capacity", 0.0) <= 0.0:
		return 1.0
	var ratio: float = b.tau / b.capacity
	var t := clampf((ratio - Tuning.BARN_STRAIN_START) / (1.0 - Tuning.BARN_STRAIN_START), 0.0, 1.0)
	return 1.0 + (Tuning.BARN_STRAIN_MAX_MULT - 1.0) * t


## 몸통 이동 후보 검사: 균형이 있던 틱에는 균형을 유지하는 이동만, 불균형 중에는 잔차를 줄이는 이동만.
func _accept(p: Vector2, a: float) -> bool:
	var r := _evaluate_cached(p, a)
	if r.status == SupportSolver.Status.UNRESOLVED:
		return false
	if _ctx_prev_feasible:
		if r.status != SupportSolver.Status.FEASIBLE:
			return false
		if not _ctx_prev_barn:
			return not barn_exceeded(r)  # 안정이던 자세는 barn door를 만드는 이동 불가
		# barn door 재균형 중: 초과분(τ−용량)이 늘지 않는 이동만
		return not barn_exceeded(r) or _barn_excess(r) <= _ctx_prev_barn_excess + ACCEPT_EPSILON
	return r.status == SupportSolver.Status.FEASIBLE or r.residual <= _ctx_prev_residual + ACCEPT_EPSILON


## 같은 자세·접점·자유 말단·지지 발 후보에 대한 힘 계산은 다시 풀지 않는다(결과 동일).
func _evaluate_cached(p: Vector2, a: float) -> Dictionary:
	var feet := PoseSolver.supporting_feet(p, a, _ctx_attached, feet_eligible, _ctx_yaw)
	var key := [p, a, _ctx_yaw, _signature(_ctx_attached), _signature(_ctx_endpoints), feet, _meta_signature(), loaded_feet.duplicate()]
	if key != _eval_sig:
		_eval = evaluate(p, a, _ctx_attached, _ctx_endpoints, _ctx_platform, feet, _ctx_yaw)
		_eval_sig = key
	return _eval


## 목표 자세 재사용: 접점·지지 발·정렬 목표가 같고 탐색 시작점이 직전 탐색과 거의 같으면 그대로 쓴다.
## find_target은 시작점 근방의 국소 탐색이라 시작점이 3mm·0.3° 안이면 같은 수렴 목표로 본다.
func _target_for(body: BodyState, attached: Dictionary, intents: Dictionary, lateral: float, weight: float) -> Vector3:
	var profile := effective_profile()
	var sig := [_signature(attached), _meta_signature(), feet_eligible.duplicate(), lateral, weight, _signature(intents), profile, body.yaw, body_goal if body_goal.is_finite() else Vector2.INF]  # NAN은 자기 자신과도 같지 않아 캐시가 깨진다
	if sig == _target_sig and body.pos.distance_to(_target_from_pos) < 0.003 and absf(body.angle - _target_from_angle) < 0.3:
		return _target
	_target = PoseSolver.find_target(body.pos, body.angle, attached, feet_eligible, profile, intents, lateral, weight, body.yaw, body_goal)
	_target_sig = sig
	_target_from_pos = body.pos
	_target_from_angle = body.angle
	return _target


## 목표 탐색에 쓰는 선호 거리: 무브 프로필 위에 기술의 profile_override를 덮어쓴 것.
func effective_profile() -> Dictionary:
	if profile_override.is_empty():
		return moves.profile.duplicate()
	return moves.profile.merged(profile_override, true)


func _meta_signature() -> Array:
	var out := []
	for limb in PoseSolver.LIMBS:
		var c = contact_meta.get(limb)
		# 접점 종류가 제자리에서 바뀌어도(inside → drop_knee) 평가 캐시가 무효화되도록 edge·axis·반각도 넣는다
		out.append([_quality_of(limb), _mode_of(limb), c.edge if c != null else &"", c.axis if c != null else Vector2.ZERO, c.half_angle if c != null else 0.0])
	return out


static func _signature(d: Dictionary) -> Array:
	var out := []
	for limb in PoseSolver.LIMBS:
		out.append(d.get(limb, Vector2(INF, INF)))
	return out


## 난이도별 떨어지기까지의 예산(2026-11-10 사용자).
## - 손이 하나도 없음(GRACE): 초급·중급 1.5초(90틱). 고급은 원래 0.15초(9틱).
## - 몸이 기울어 균형을 잃음(REBALANCING): 초급 10배(3초), 중급·고급 0.3초(18틱).
const LEVEL_GRACE_SECONDS := 1.5


static func apply_level(r: ClimbRules, level: String) -> void:
	r.imbalance_budget = IMBALANCE_BUDGET_TICKS * (BEGINNER_BUDGET_MULT if level == "beginner" else 1)
	r.grace_budget = Tuning.UNSUPPORTED_GRACE_TICKS if level == "advanced" else int(LEVEL_GRACE_SECONDS * Tuning.TICK_HZ)


## 바닥 발판(플랫폼) 지지는 손이 하나라도 홀드를 잡고 있을 때만 인정한다(2026-11-10 사용자: "아무 손 홀드도 잡고 있지
## 않은데 떨어지지 않는다"). 두 손을 모두 놓으면 바닥 발판 위에서도 지지 없음(GRACE) → 떨어진다.
static func platform_holds(platform: bool, attached: Dictionary) -> bool:
	return platform and (attached.has(PoseSolver.LH) or attached.has(PoseSolver.RH))


## 발 하나가 받는 몫의 벽 각도 배율(지형, 2026-11-29): 몸 각도에서 몸 아래 지형 경사를 빼고 발 자리 경사를 더한 각도의 cos(0~90°).
## 혹 윗면에 디딘 발은 누운 벽처럼 많이 받치고, 아랫면은 덜 받친다. 지형이 없으면 몸 각도 그대로(합친 뒤 한 번 곱하던 것과 같다).
static func foot_angle_factor(foot: Vector2, pelvis: Vector2) -> float:
	return cos(deg_to_rad(clampf(wall_deg - Terrain.body_slope_deg(pelvis) + Terrain.slope_deg(foot), 0.0, 90.0)))


## 벽면 안으로 끌어내리는 무게(체중 비율): 수직·기운 벽은 cos, 누운 벽은 cos − 마찰 × sin(무게가 벽을 눌러 붙잡힘), 0 이상.
static func in_plane_load() -> float:
	var th := deg_to_rad(clampf(wall_deg, -90.0, 90.0))
	return cos(th) if th >= 0.0 else maxf(0.0, cos(th) - Tuning.SLAB_FRICTION * sin(-th))


## 누운 벽에 기대 붙잡히는가(끌어내리는 무게가 SLAB_REST_LOAD 이하): 손을 다 떼도, 균형을 잃어도 떨어지지 않는다.
static func resting_on_wall() -> bool:
	return in_plane_load() <= Tuning.SLAB_REST_LOAD


## 벽에 기대 있으면 위험 상태가 아니다(예산·원인 지움).
func _rest_phase() -> void:
	phase = Phase.STABLE
	imbalance_cause = &""
	imbalance_ticks = 0
	unsupported_ticks = 0


## 붙은 손이 하나도 없는가(Attached·Armed 손 없음). 이때는 바로 떨어진다.
static func no_hands(attached: Dictionary) -> bool:
	return not attached.has(PoseSolver.LH) and not attached.has(PoseSolver.RH)


## 지금 위험 상태의 남은 예산 비율(1 → 0)과 남은 틱. 위험이 아니면 [1.0, -1].
func budget_left() -> Array:
	if phase == Phase.GRACE:
		return [clampf(1.0 - float(unsupported_ticks) / grace_budget, 0.0, 1.0), maxi(0, grace_budget - unsupported_ticks)]
	if phase == Phase.REBALANCING:
		return [clampf(1.0 - float(imbalance_ticks) / imbalance_budget, 0.0, 1.0), maxi(0, imbalance_budget - imbalance_ticks)]
	return [1.0, -1]


## 지지점(손발 접점) 평균 X. 균형을 잃었을 때 몸을 옮길 방향 안내에도 쓴다.
func support_center_x(pelvis: Vector2, angle_deg: float, attached: Dictionary, yaw_deg: float = 0.0) -> float:
	return _support_center_x(pelvis, angle_deg, attached, yaw_deg)


func _support_center_x(pelvis: Vector2, angle_deg: float, attached: Dictionary, yaw_deg: float = 0.0) -> float:
	var cs := contacts_for(pelvis, angle_deg, attached, feet_eligible, yaw_deg)
	if cs.is_empty():
		return pelvis.x
	var sx := 0.0
	for c in cs:
		sx += c.pos.x
	return sx / cs.size()


## 25 MV06: 잡을 후보가 없는 드래그 발을 현재 위치에 두는 것이 휴식 위치에 두는 것보다
## 균형 비용(손 하중 Σ2u², 불균형이면 잔차²×10, barn door 초과분×10; flag_cost)을 0.02 이상 줄이면 균형 발 후보.
func _update_flags(body: BodyState, attached: Dictionary, endpoints: Dictionary, probe: Array) -> void:
	flag_ready.clear()
	if probe.is_empty() or forbid.has(&"flag") or _eligible_hand_count(body.pos, body.angle, attached, body.yaw) == 0:
		return
	for foot in probe:
		if not endpoints.has(foot):
			continue
		var here := evaluate(body.pos, body.angle, attached, endpoints, false, feet_eligible, body.yaw)
		var rest_eps := endpoints.duplicate()
		rest_eps[foot] = PoseSolver.clamp_endpoint(body.pos, body.angle, foot, endpoints[foot], body.pos + Vector2(0.25 * PoseSolver.side_sign(foot), -0.70), body.yaw)
		var rest := evaluate(body.pos, body.angle, attached, rest_eps, false, feet_eligible, body.yaw)
		if flag_cost(rest) - flag_cost(here) >= Tuning.FLAG_COST_IMPROVEMENT:
			flag_ready.append(foot)


## 실린 발 하나의 몫 0.3~1(docs/48 R1): 고관절 바로 아래·덜 펴진 다리일수록 크다. 방향 몫과 펴짐 몫 중 작은 값.
static func foot_weight(pelvis: Vector2, angle_deg: float, yaw_deg: float, foot: StringName, point: Vector2) -> float:
	var hip := PoseSolver.joint_position(pelvis, angle_deg, foot, yaw_deg)
	var to_hip := hip - point
	var dist := to_hip.length()
	if dist < 0.001:
		return 1.0
	var ang := absf(rad_to_deg(to_hip.angle_to(Tuning.FOOT_SUPPORT_DIR)))
	var a := 1.0 - (1.0 - Tuning.FOOT_LOAD_MIN) * clampf((ang - Tuning.FOOT_LOAD_FULL_ANGLE) / (Tuning.FOOT_LOAD_MIN_ANGLE - Tuning.FOOT_LOAD_FULL_ANGLE), 0.0, 1.0)
	var ext := dist / PoseSolver.reach_of(foot).y
	var e := 1.0 - (1.0 - Tuning.FOOT_LOAD_MIN) * clampf((ext - Tuning.FOOT_LOAD_FULL_EXT) / (Tuning.FOOT_LOAD_MIN_EXT - Tuning.FOOT_LOAD_FULL_EXT), 0.0, 1.0)
	return minf(a, e)


## barn door 초과 여부(적용되지 않으면 false).
static func barn_exceeded(r: Dictionary) -> bool:
	return r.get("barn", {}).get("exceeded", false)


## τ − 용량. barn door가 적용되지 않으면 −INF.
static func _barn_excess(r: Dictionary) -> float:
	var b: Dictionary = r.get("barn", {})
	return b.tau - b.capacity if b.get("applies", false) else -INF


## 결과로 phase와 불균형 원인을 정한다. 힘 해가 있어도 barn door 초과면 REBALANCING.
func _apply_phase(r: Dictionary) -> void:
	phase = _phase_of(r)
	if r.status == SupportSolver.Status.UNRESOLVED:
		imbalance_cause = &""
	elif r.status != SupportSolver.Status.FEASIBLE:
		imbalance_cause = &"FORCE"
	elif barn_exceeded(r):
		imbalance_cause = &"BARN_DOOR"
	else:
		imbalance_cause = &""


## 가정한 자세·접점의 힘 계산(패드 잡기 방향 비교, docs/28 §4.3). TechniqueJudge.support_reason과 같은 evaluate 경로.
## eps: 붙지 않은 팔다리의 말단, loaded: 하중 받는 발(언더클링 손 자격), feet: 지지 발 자격.
static func evaluate_pose(pelvis: Vector2, angle_deg: float, yaw_deg: float, att: Dictionary, eps: Dictionary, meta: Dictionary, loaded: Array, feet: Array) -> Dictionary:
	var rules := ClimbRules.new()
	rules.contact_meta = meta
	rules.loaded_feet.assign(loaded)
	return rules.evaluate(pelvis, angle_deg, att, eps, false, feet, yaw_deg)


## 플래그 이득 비교용 비용: 균형 비용 + barn door 초과분×10. 패드 균형 발 예고와 플래그 기술 판단이 같이 쓴다(TA11).
static func flag_cost(r: Dictionary) -> float:
	var c := balance_cost(r)
	if r.get("barn", {}).get("applies", false):
		c += 10.0 * maxf(0.0, r.barn.tau - r.barn.capacity)
	return c


static func balance_cost(r: Dictionary) -> float:
	if r.get("status", -1) != SupportSolver.Status.FEASIBLE:
		return 10.0 * pow(r.get("residual", 1.0), 2) + 4.0
	var c := 0.0
	for limb in r.u:
		if PoseSolver.is_hand(limb):
			c += SupportSolver.LOAD_COST_HAND * pow(r.u[limb], 2)
	return c


func _phase_of(r: Dictionary) -> Phase:
	if r.status != SupportSolver.Status.FEASIBLE or barn_exceeded(r):
		return Phase.REBALANCING
	return Phase.STABLE if SupportSolver.max_u(r) <= SupportSolver.STABLE_LOAD_RATIO else Phase.STRAINED


func _loaded_from(r: Dictionary, previous: Array) -> Array[StringName]:
	return loaded_from(r, previous)


## 힘 계산 결과에서 하중 받는 발(진입 0.05 / 유지 0.03 히스테리시스).
static func loaded_from(r: Dictionary, previous: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	if r.get("status", -1) != SupportSolver.Status.FEASIBLE:
		return out
	for foot in [PoseSolver.LF, PoseSolver.RF]:
		var load: float = r.loads.get(foot, 0.0)
		var threshold := LOADED_FOOT_EXIT if previous.has(foot) else LOADED_FOOT_ENTER
		if load >= threshold:
			out.append(foot)
	return out
