extends RefCounted
## 화면 팔꿈치가 거꾸로 솟지 않는다(2026-12-02 사용자 V8 봉우리 시작 사진 "또 불가능한 각도로 팔꿈치가 꺾여 이거 제한못해??",
## "팔꿈치가 반대로 꺾여있는것처럼"). 판정 자세는 괜찮았고, 화면용으로 몸을 접은 뒤 벽 속 팔꿈치를 벽 밖으로 돌리는 곳(play_3d._clear_mid)이
## 해부학을 보지 않아 위로 솟은 쪽(위쪽 성분 0.8~0.99, 한계 0.35)을 골랐다.

var runner
const P3 := preload("res://scenes/play_3d.gd")


func _worst_elbow_up(id: String) -> float:
	var r: RouteDef = RouteDef.load_json(ContentIndex.route_path(id))
	var cp := ClimberPose.new()
	var f := WallProfile.new(r, -1.0, 8.0)
	var worst := [-2.0]
	SessionBot.run(r, r.intended_moves, {}, null, func(ss, _res):
		var t := cp.compute(ss, Tuning.DT)
		var held := {}
		for l in PoseSolver.LIMBS:
			held[l] = ss.limbs[l].state in ["Attached", "Armed"]
		var m: Dictionary = P3.climber_to_char(t, f, held, r.volumes)
		var up: Vector3 = ((m.shoulder_L + m.shoulder_R) * 0.5 - m.pelvis).normalized()  # 화면 몸통 위쪽(윗몸은 접힌 벽 쪽으로 기운다)
		var fr := Basis(Vector3.RIGHT, up, Vector3.BACK)  # elbow_up은 frame × UP만 쓴다
		for side in ["L", "R"]:
			worst[0] = maxf(worst[0], Anatomy.elbow_up(m["shoulder_" + side], m["elbow_" + side], m["wrist_" + side], fr)))
	return worst[0]


func test_rendered_elbow_not_raised() -> void:
	for id in ["G_V8_11", "G_V3_11"]:
		var w := _worst_elbow_up(id)
		runner.check(w <= Anatomy.ELBOW_UP_MAX + 0.1, "%s 화면 팔꿈치 위쪽 최대 %.2f(한계 %.2f)" % [id, w, Anatomy.ELBOW_UP_MAX])


## 무릎도 같은 곳(_clear_mid)에서 뒤(카메라 쪽)로 꺾였다(2026-12-02 사용자 "무릎도 그런게 없는지 확인해": V6_12 0.75·V7_12 0.72·V8 0.54, 한계 0.25).
## 아랫몸은 따로 돌려 놓으므로 그 틀(_part_basis × 몸 틀)로 잰다.
func _worst_knee_back(id: String) -> float:
	var r: RouteDef = RouteDef.load_json(ContentIndex.route_path(id))
	var cp := ClimberPose.new()
	var f := WallProfile.new(r, -1.0, 8.0)
	var worst := [-2.0]
	SessionBot.run(r, r.intended_moves, {}, null, func(ss, _res):
		var t := cp.compute(ss, Tuning.DT)
		var held := {}
		for l in PoseSolver.LIMBS:
			held[l] = ss.limbs[l].state in ["Attached", "Armed"]
		var m: Dictionary = P3.climber_to_char(t, f, held, r.volumes)
		var fi := f.frame((t.pelvis as Vector3).y).affine_inverse()
		var pel: Vector3 = fi * f.point(t.pelvis)
		var feet := PoseSolver.LIMBS.filter(func(l): return not PoseSolver.is_hand(l) and held.get(l, false))
		var fr: Basis = P3._part_basis(t, f, fi, pel, feet, []) * Anatomy.body_basis(ss.body.angle, ss.body.yaw)
		for side in ["L", "R"]:
			worst[0] = maxf(worst[0], Anatomy.knee_back(m["hip_" + side], m["knee_" + side], m["ankle_" + side], fr)))
	return worst[0]


func test_rendered_knee_not_back() -> void:
	for id in ["G_V7_12", "G_V8_11"]:
		var w := _worst_knee_back(id)
		runner.check(w <= Anatomy.KNEE_BACK_MAX + 0.15, "%s 화면 무릎 뒤쪽 최대 %.2f(한계 %.2f)" % [id, w, Anatomy.KNEE_BACK_MAX])
