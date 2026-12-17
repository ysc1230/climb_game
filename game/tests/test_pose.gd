extends RefCounted
## docs/04·19의 수치 계약과 자세 계산 성질.

var runner


func _near(a: float, b: float, eps: float = 0.0005) -> bool:
	return absf(a - b) <= eps


func test_reach_ranges_follow_joint_limits() -> void:
	var leg := Tuning.leg_range()
	var arm := Tuning.arm_range()
	# 2026-11-13 더미 몸(docs/39, 팔 0.35/0.38, 다리 0.41/0.40): 무릎 145°에서 다리 최소 0.2438
	runner.check(_near(leg.x, 0.2438), "다리 최소 %.4f" % leg.x)
	# 2026-12-18 팔 0.305/0.43(docs/60 §9): 팔꿈치 5°는 0.7343이라 명목 0.73에 묶임, 155°는 0.2005
	runner.check(_near(arm.y, 0.73), "팔 최대는 명목 0.73(팔꿈치 5°의 0.7343보다 작음) %.4f" % arm.y)
	runner.check(_near(arm.x, 0.2005), "팔 최소는 팔꿈치 155°의 0.2005(명목 0.16보다 큼) %.4f" % arm.x)


func test_doc19_start_pose_arithmetic() -> void:
	# 2026-11-13 더미 몸(어깨 (0.175, 0.49), 고관절 0.095) + 테스트용 사다리(tests/fixtures/G_V0_01.json) 시작 홀드
	var p := Vector2(0, 0.83)
	runner.check(_near(PoseSolver.limb_distance(p, 0, PoseSolver.LH, Vector2(-0.405, 1.8)), 0.532259, 0.000001), "어깨→손 0.532259")
	runner.check(_near(PoseSolver.limb_distance(p, 0, PoseSolver.LF, Vector2(-0.27, 0.1)), 0.750683, 0.000001), "고관절→발 0.750683")
	runner.check(PoseSolver.is_foot_supporting(p, 0, PoseSolver.LF, Vector2(-0.27, 0.1)), "시작 발은 지지 발")


func test_dt16_v05_common_depth_required() -> void:
	# v0.5: 거리는 실제 3D. 벽면 0.28m 다리는 골반이 벽에서 떨어지면 무릎 한계(0.303m)를 만족한다.
	var leg_only := {PoseSolver.LF: Vector2(-0.14, -0.28)}
	runner.check(PoseSolver.is_valid(Vector2.ZERO, 0, leg_only), "벽면 0.28m 다리는 3D로 성립")
	var depth := PoseSolver.body_depth(Vector2.ZERO, 0, leg_only)
	runner.check(Vector3(0, 0.28, depth - Tuning.CONTACT_DEPTH).length() >= Tuning.leg_range().x - 0.0001, "선택 깊이에서 3D 다리 길이 ≥ 최소")
	# 먼 손(얕은 골반 필요)과 가까운 발(깊은 골반 필요)은 공통 깊이가 없어 거부
	var conflict := {PoseSolver.LF: Vector2(-0.14, -0.10), PoseSolver.LH: Vector2(-0.20, 0.55 + 0.76)}
	runner.check(is_nan(PoseSolver.body_depth(Vector2.ZERO, 0, conflict)), "공통 깊이 없음")
	runner.check(not PoseSolver.is_valid(Vector2.ZERO, 0, conflict), "충돌하는 두 팔다리는 무효")


func test_foot_above_hip_is_not_support() -> void:
	runner.check(not PoseSolver.is_foot_supporting(Vector2(0, 1.0), 0, PoseSolver.LF, Vector2(-0.3, 1.2)), "골반보다 높은 발은 지지 아님")


func test_fixed_contacts_converge_without_drift() -> void:
	# PH02 성격: 접점 고정 30초 동안 몸통이 수렴하고 계속 상승하지 않는다.
	var attached := {PoseSolver.LH: Vector2(-0.405, 1.8), PoseSolver.RH: Vector2(0.405, 1.8), PoseSolver.LF: Vector2(-0.27, 0.1), PoseSolver.RF: Vector2(0.27, 0.1)}
	var body := BodyState.new(Vector2(0, 0.80))  # B안 몸·테스트용 사다리
	var feet := PoseSolver.supporting_feet(body.pos, body.angle, attached)
	var y_at_5s := 0.0
	for i in 30 * Tuning.TICK_HZ:
		PoseSolver.step_body(body, attached, feet)
		feet = PoseSolver.supporting_feet(body.pos, body.angle, attached, feet)
		runner.check(PoseSolver.is_valid(body.pos, body.angle, attached), "틱 %d 제약 위반" % i)
		if i == 10 * Tuning.TICK_HZ:  # B안 몸은 약 8초에 수렴(쪼그려 앉았다가 한 번 옆으로 옮김, 2026-11-11 측정)
			y_at_5s = body.pos.y
	runner.check(absf(body.pos.y - y_at_5s) < 0.001, "10초 이후 상하 이동 %.4f" % (body.pos.y - y_at_5s))
	runner.check(body.vel.length() < 0.001, "30초 뒤 속도 %.4f" % body.vel.length())


func test_body_speed_limit() -> void:
	var attached := {PoseSolver.LH: Vector2(-0.45, 1.80), PoseSolver.RH: Vector2(0.45, 1.80), PoseSolver.LF: Vector2(-0.30, 0.10), PoseSolver.RF: Vector2(0.30, 0.10)}
	var body := BodyState.new(Vector2(0, 1.05))
	for i in 60:
		PoseSolver.step_body(body, attached, [PoseSolver.LF, PoseSolver.RF])
		runner.check(body.vel.length() <= Tuning.ROOT_SPEED_LIMIT + 0.0001, "속도 상한 초과")


func test_fatigue_table_v05() -> void:
	# (rebalancing, platform, rest_ok, loaded_feet, hands, u, low_load)
	runner.check(Fatigue.attached_hand_rate(true, false, false, 2, 2, 0.2, true) == -30.0, "Rebalancing -30, 배율 없음")
	runner.check(Fatigue.attached_hand_rate(false, true, true, 2, 2, 0.1, true) == 15.0, "플랫폼 휴식 +15")
	runner.check(Fatigue.attached_hand_rate(false, false, true, 2, 2, 0.1, true) == 10.0, "발 2·휴식·저하중 +10")
	runner.check(Fatigue.attached_hand_rate(false, false, false, 2, 2, 0.1, true) == -2.0, "발 2·휴식 조건 미충족 -2")
	runner.check(is_equal_approx(Fatigue.attached_hand_rate(false, false, false, 0, 1, 0.91, false), -30.0 * 1.41), "발 0·손 1, u=0.91 → -30×1.41")
	# docs/48 R1: 발 몫 합으로 사이 값
	runner.check(is_equal_approx(Fatigue.attached_hand_rate(false, false, false, 1.0, 2, 0.1, false), -3.0), "발 몫 1·손 2 → -3")
	runner.check(is_equal_approx(Fatigue.attached_hand_rate(false, false, false, 1.5, 2, 0.1, false), -2.5), "발 몫 1.5 → -2.5")
	runner.check(is_equal_approx(Fatigue.attached_hand_rate(false, false, false, 0.5, 2, 0.1, false), -9.0), "발 몫 0.5 → -9")
	runner.check(is_equal_approx(Fatigue.attached_hand_rate(false, false, true, 1.4, 2, 0.1, true), -2.6), "발 몫 1.4는 쉬어도 회복 안 함")
	runner.check(Fatigue.attached_hand_rate(false, false, true, 1.7, 2, 0.1, true) == 10.0, "발 몫 1.7·휴식 → +10")
	runner.check(Fatigue.apply(50, -30, 1.0, true) == 50.0, "피로 끄기는 감소만 0")
	runner.check(Fatigue.size_multiplier(0.13) == 1.0 and Fatigue.size_multiplier(0.0) == 1.0, "큰 홀드·모름 ×1")
	runner.check(is_equal_approx(Fatigue.size_multiplier(0.04), 2.0) and Fatigue.size_multiplier(0.02) == 2.5, "반폭 0.04 ×2, 상한 2.5")


## docs/48 R1: 발 하나의 몫 — 고관절 바로 아래 1, 옆으로 60° 넘게 또는 다리가 다 펴지면 0.3.
func test_foot_weight() -> void:
	var p := Vector2(0, 1.0)
	var hip := PoseSolver.joint_position(p, 0.0, &"LF")
	var leg := PoseSolver.reach_of(&"LF").y
	runner.check(is_equal_approx(ClimbRules.foot_weight(p, 0.0, 0.0, &"LF", hip + Vector2(0, -0.5)), 1.0), "바로 아래 1")
	runner.check(is_equal_approx(ClimbRules.foot_weight(p, 0.0, 0.0, &"LF", hip + Vector2(0, -0.5).rotated(deg_to_rad(70))), Tuning.FOOT_LOAD_MIN), "옆으로 70° → 최소")
	var mid := ClimbRules.foot_weight(p, 0.0, 0.0, &"LF", hip + Vector2(0, -0.5).rotated(deg_to_rad(45)))
	runner.check(is_equal_approx(mid, 1.0 - 0.7 * 0.5), "45° → 중간 %.3f" % mid)
	runner.check(is_equal_approx(ClimbRules.foot_weight(p, 0.0, 0.0, &"LF", hip + Vector2(0, -leg)), Tuning.FOOT_LOAD_MIN), "다리 다 펴짐 → 최소")
