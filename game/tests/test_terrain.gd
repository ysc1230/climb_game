extends RefCounted
## 자연 암벽 지형(docs/superpowers/specs/2026-11-29-rock-terrain-design.md): 혹 목록으로 정한 벽면 깊이 d(x, y).

var runner
const FIXTURE := "res://tests/fixtures/G_V0_01.json"


func _bump(d := 0.3) -> Array:
	return [Terrain.make("T01", 0.0, 2.0, 0.6, 0.6, d)]


func test_shape() -> void:
	var b := _bump()
	runner.check(is_equal_approx(Terrain.depth_of(b, Vector2(0, 2)), 0.3), "가운데 깊이 0.3")
	runner.check(absf(Terrain.depth_of(b, Vector2(0.3, 2)) - 0.15) < 0.001, "반지름 절반에서 0.15")
	runner.check(Terrain.depth_of(b, Vector2(0.7, 2)) == 0.0, "반지름 밖 0")
	runner.check(absf(Terrain.slope_deg_of(b, Vector2(0, 2))) < 0.01, "가운데 경사 0")
	runner.check(Terrain.slope_deg_of(b, Vector2(0, 1.7)) > 0.0, "아랫면: 위로 갈수록 나옴(+)")
	runner.check(Terrain.slope_deg_of(b, Vector2(0, 2.3)) < 0.0, "윗면: 위로 갈수록 들어감(−)")
	var g := Terrain.gradient_of(b, Vector2(0.2, 1.8))
	var e := 0.0005
	var num := Vector2(Terrain.depth_of(b, Vector2(0.2 + e, 1.8)) - Terrain.depth_of(b, Vector2(0.2 - e, 1.8)),
		Terrain.depth_of(b, Vector2(0.2, 1.8 + e)) - Terrain.depth_of(b, Vector2(0.2, 1.8 - e))) / (2 * e)
	runner.check(g.distance_to(num) < 0.001, "기울기는 수치 미분과 같음 %s %s" % [g, num])


func test_empty_is_zero() -> void:
	var p := Vector2(0.1, 1.5)
	runner.check(Terrain.depth_of([], p) == 0.0 and Terrain.gradient_of([], p) == Vector2.ZERO and Terrain.slope_deg_of([], p) == 0.0
		and Terrain.body_depth_of([], p) == 0.0 and Terrain.body_slope_deg_of([], p) == 0.0, "지형 없으면 모두 0")


func test_body_depth() -> void:
	var b := [Terrain.make("T01", 0.0, 1.5 + RouteDef.CHEST_UP, 0.25, 0.25, 0.2)]
	runner.check(is_equal_approx(Terrain.body_depth_of(b, Vector2(0, 1.5)), 0.2), "가슴 아래 혹: 몸 깊이는 가슴 깊이")


func test_terrain_validation() -> void:
	var many := []
	for i in 13:
		many.append(Terrain.make("T%02d" % i, -1.2 + i * 0.2, 1.0 + (i % 3), 0.3, 0.3, 0.15))
	runner.check(not Terrain.errors(many).is_empty(), "13개 → 오류")
	runner.check(not Terrain.errors([Terrain.make("T01", 0, 2, 0.1, 0.3, 0.15)]).is_empty(), "반지름 0.1 → 오류")
	runner.check(not Terrain.errors([Terrain.make("T01", 0, 2, 1.0, 1.0, 1.0)]).is_empty(), "깊이 1.0(최대 0.9 넘음) → 오류")
	runner.check(not Terrain.errors([Terrain.make("T01", 0, 2, 2.2, 2.2, 0.3)]).is_empty(), "반지름 2.2(최대 2.0 넘음) → 오류")
	runner.check(Terrain.errors([Terrain.make("T01", 0, 2, 2.0, 2.0, 0.9), Terrain.make("T02", 0, 7, 1.0, 1.0, -0.5)]).is_empty(), "2배: 너비 4m·솟음 0.9m, 들어감 0.5m는 됨")
	runner.check(not Terrain.errors([Terrain.make("T01", 0, 2, 0.6, 0.6, 0.02)]).is_empty(), "깊이 0.02(너무 얕음) → 오류")
	var two := [Terrain.make("T01", 0, 2, 1.0, 1.0, 0.9), Terrain.make("T02", 0, 2, 0.3, 0.3, 0.3)]
	runner.check(is_equal_approx(Terrain.depth_of(two, Vector2(0, 2)), 1.0), "겹치면 1.0으로 자름")
	runner.check(not Terrain.errors(two).is_empty(), "겹쳐 60° 넘게 가파르면 오류 %s" % [Terrain.errors(two)])
	var ok := []
	var i := 0
	for s in Terrain.SIZES:
		ok.append(Terrain.make("T%02d" % i, -2.0 + i * 2.2, 2.0, Terrain.SIZES[s][0], Terrain.SIZES[s][0], Terrain.SIZES[s][1]))
		i += 1
		ok.append(Terrain.make("T%02d" % i, -2.0 + (i - 1) * 2.2, 4.5, Terrain.SIZES[s][0], Terrain.SIZES[s][0], Terrain.SIZES[s][2]))
	runner.check(Terrain.errors(ok).is_empty(), "S·M·L 튀어나옴·들어감은 오류 없음 %s" % [Terrain.errors(ok)])


func test_route_reads_terrain() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	d.terrain = [{"id": "T01", "x": 0.0, "y": 2.0, "rx": 0.6, "ry": 0.6, "d": 0.3}]
	var r := RouteDef.from_dict(d)
	runner.check(r.terrain.size() == 1 and r.errors.is_empty(), "지형 하나 읽음 %s" % [r.errors])
	d.terrain = [{"id": "T01", "x": 0.0, "y": 2.0, "rx": 0.6, "ry": 0.6, "d": 1.2}]
	var bad := RouteDef.from_dict(d)
	runner.check(Array(bad.errors).any(func(e): return str(e).begins_with("지형:")), "잘못된 깊이 → 지형 오류 %s" % [bad.errors])


## 만들기 막대의 깊이 한도: 면 경사 60°를 넘지 않게 반지름의 1.1배까지.
func test_max_depth_for() -> void:
	runner.check(is_equal_approx(Terrain.max_depth_for(0.3, true), 0.33) and is_equal_approx(Terrain.max_depth_for(2.0, true), 0.9) and is_equal_approx(Terrain.max_depth_for(2.0, false), 0.5), "작은 혹은 경사로, 큰 혹은 최대치로")
	runner.check(Terrain.errors([Terrain.make("T01", 0, 2, 0.3, 0.3, Terrain.max_depth_for(0.3, true))]).is_empty(), "한도 깊이는 오류 없음")
