extends RefCounted
## 지형이 판정에 들어간다(docs/superpowers/specs/2026-11-29-rock-terrain-design.md): 손발 닿기·몸 깊이·벽 각도·발 각도.

var runner
const FIXTURE := "res://tests/fixtures/G_V0_01.json"
const PELVIS := Vector2(0.0, 1.0)


## 오른손이 평면에서 닿는 가장 먼 거리와 그 방향의 점.
func _far_point(extra: float) -> Vector2:
	Terrain.current = []
	var joint := PoseSolver.joint_position(PELVIS, 0.0, PoseSolver.RH)
	var dz := PoseSolver.contact_dz_range(PELVIS, joint) + Vector2.ONE * PoseSolver.joint_depth_offset(PoseSolver.RH)
	var far := PoseSolver.planar_range(PoseSolver.RH, dz.x, dz.y).y
	return joint + Vector2(0.4, 1.0).normalized() * (far + extra)


func test_hold_on_bump_reachable() -> void:
	var p := _far_point(0.006)
	runner.check(not PoseSolver.can_reach(PELVIS, 0.0, PoseSolver.RH, p), "평면: 6mm 멀어 못 닿음")
	Terrain.current = [Terrain.make("T01", p.x, p.y, 0.3, 0.3, 0.3)]
	runner.check(Terrain.body_depth(PELVIS) == 0.0, "혹은 몸 아래에 없음")
	runner.check(PoseSolver.can_reach(PELVIS, 0.0, PoseSolver.RH, p), "혹 위 홀드: 몸 쪽으로 나와 닿음")
	Terrain.current = []


func test_hold_in_dent_unreachable() -> void:
	var p := _far_point(-0.02)
	runner.check(PoseSolver.can_reach(PELVIS, 0.0, PoseSolver.RH, p), "평면: 2cm 여유로 닿음")
	Terrain.current = [Terrain.make("T01", p.x, p.y, 0.3, 0.3, -0.18)]
	runner.check(not PoseSolver.can_reach(PELVIS, 0.0, PoseSolver.RH, p), "움푹 들어간 곳: 못 닿음")
	Terrain.current = []


func test_body_pushed_out() -> void:
	Terrain.current = [Terrain.make("T01", PELVIS.x, PELVIS.y, 0.5, 0.5, 0.3)]
	var r := PoseSolver.body_depth_range(PELVIS, 0.0, {})
	runner.check(r.x >= Tuning.PELVIS_DEPTH_RANGE.x + 0.3 - 0.001, "골반 아래 혹 0.3: 몸이 그만큼 밀림 %s" % r)
	runner.check(PoseSolver.body_depth(PELVIS, 0.0, {}) >= r.x, "판정 몸 깊이도 밀림")
	Terrain.current = []


func test_underside_is_steeper() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	d.terrain = [{"id": "T01", "x": 0.0, "y": 2.0, "rx": 0.6, "ry": 0.6, "d": 0.3}]
	var r := RouteDef.from_dict(d)
	var under := Vector2(0, 1.5)
	var over := Vector2(0, 2.2)
	runner.check(r.body_angle_at(under) > r.body_angle(under.y) + 5.0, "혹 아랫면: 더 가파름 %.1f > %.1f" % [r.body_angle_at(under), r.body_angle(under.y)])
	runner.check(r.body_angle_at(over) < r.body_angle(over.y) - 5.0, "혹 윗면: 더 누움 %.1f" % r.body_angle_at(over))
	d.erase("terrain")
	var flat := RouteDef.from_dict(d)
	runner.check(flat.body_angle_at(under) == flat.body_angle(under.y), "지형 없으면 같음")


func test_foot_on_bump_top_supports_more() -> void:
	ClimbRules.wall_deg = 0.0
	Terrain.current = [Terrain.make("T01", 0.0, 0.6, 0.4, 0.4, 0.3)]
	var top := ClimbRules.foot_angle_factor(Vector2(0.0, 0.85), PELVIS)
	var under := ClimbRules.foot_angle_factor(Vector2(0.0, 0.35), PELVIS)
	runner.check(top > under + 0.1, "혹 윗면에 디딘 발이 아랫면보다 많이 받침 %.2f > %.2f" % [top, under])
	Terrain.current = []
	runner.check(is_equal_approx(ClimbRules.foot_angle_factor(Vector2(0, 0.5), PELVIS), 1.0), "지형 없고 수직이면 1")


func test_current_reset_on_new_session() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	d.terrain = [{"id": "T01", "x": 0.8, "y": 3.0, "rx": 0.3, "ry": 0.3, "d": 0.15}]
	ClimbSession.new(RouteDef.from_dict(d))
	runner.check(Terrain.current.size() == 1, "지형 문제를 열면 current에 지형")
	d.erase("terrain")
	ClimbSession.new(RouteDef.from_dict(d))
	runner.check(Terrain.current.is_empty(), "지형 없는 문제를 열면 비움")


## 큰 혹 꼭대기 홀드(접촉면 0.57)는 옆에 선 몸(골반 깊이 최대 0.42)보다 앞으로 나온다: 그래도 잡은 자세가 성립한다.
func test_hold_in_front_of_body_valid() -> void:
	var joint := PoseSolver.joint_position(PELVIS, 0.0, PoseSolver.RH)
	var p := joint + Vector2(0.3, 0.4)
	Terrain.current = [Terrain.make("T01", p.x, p.y, 0.5, 0.5, 0.45)]
	runner.check(Terrain.body_depth(PELVIS) < 0.05 and PoseSolver.contact_depth(p) > 0.5, "몸 옆 큰 혹, 홀드는 몸보다 앞")
	runner.check(PoseSolver.can_reach(PELVIS, 0.0, PoseSolver.RH, p), "닿음")
	runner.check(not is_nan(PoseSolver.body_depth(PELVIS, 0.0, {PoseSolver.RH: p})), "잡은 자세가 성립(몸 깊이 있음)")
	Terrain.current = []


## 다른 문제의 세션이 중간에 열려도(시범·길 찾기 등), 지형 문제 세션이 한 틱 진행하면 판정은 다시 그 문제의 지형을 쓴다
## (벽 각도처럼 틱마다 정함, 최종 검토 2026-11-29).
func test_current_follows_stepping_session() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	d.terrain = [{"id": "T01", "x": 0.8, "y": 3.0, "rx": 0.3, "ry": 0.3, "d": 0.15}]
	var a := ClimbSession.new(RouteDef.from_dict(d))
	d.erase("terrain")
	ClimbSession.new(RouteDef.from_dict(d))
	runner.check(Terrain.current.is_empty(), "평평한 문제 세션이 열리면 비었다")
	a.step()
	runner.check(Terrain.current.size() == 1, "지형 문제 세션이 진행하면 다시 그 지형")
	Terrain.current = []
