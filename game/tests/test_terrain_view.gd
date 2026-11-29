extends RefCounted
## 지형 화면(docs/superpowers/specs/2026-11-29-rock-terrain-design.md "화면"): 벽 격자가 지형 깊이를 따르고,
## 홀드·몸·카메라·떨어지는 몸이 지형 겉면 앞에 있다.

var runner
const P3 := preload("res://scenes/play_3d.gd")
const BUMP := {"id": "T01", "x": 0.0, "y": 2.2, "rx": 0.6, "ry": 0.6, "d": 0.3}


func _draft() -> RouteDraft:
	var d := RouteDraft.new()
	d.route_id = "U_T"
	d.name = "지형"
	var ids := [d.place("jug", -0.3, 1.5), d.place("jug", 0.3, 1.5), d.place("crimp", -0.15, 0.1, "foot"), d.place("crimp", 0.18, 0.1, "foot")]
	for i in 4:
		d.set_start([&"LH", &"RH", &"LF", &"RF"][i], ids[i])
	return d


func _route(d: RouteDraft) -> RouteDef:
	var r := d.build()
	r.terrain = [Terrain.make(BUMP.id, BUMP.x, BUMP.y, BUMP.rx, BUMP.ry, BUMP.d)]  # 만들기 지형(Task 4) 전: 문제에 바로 넣는다
	return r


func test_grid_follows_depth() -> void:
	var r := _route(_draft())
	var f := WallProfile.new(r, -1.0, 5.0)
	var m: ArrayMesh = P3.terrain_mesh(f, r.terrain, Vector2(0.9, -0.02), Vector2(-0.9, -0.02), -0.6, 4.0)
	var best := INF
	var z := 0.0
	for v in (m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		var dd := Vector2(v.x - BUMP.x, v.y - BUMP.y).length()  # 수직 벽: 월드 = 판정 좌표
		if dd < best:
			best = dd
			z = v.z
	runner.check(best < 0.04 and absf(z - (BUMP.d - 0.02)) < 0.02, "혹 가운데 격자 깊이 %.3f(거리 %.3f)" % [z, best])


func test_camera_and_fall_pushed_out() -> void:
	var r := _route(_draft())
	Terrain.current = r.terrain
	var f := WallProfile.new(r, -1.0, 5.0)
	var inside := Vector3(0.0, 2.2, 0.1)  # 혹 속(겉면 0.3)
	var p := f.push_in_front(inside, 0.2)
	runner.check(p.z >= 0.49, "카메라: 혹 겉면 + 0.2 앞으로 %s" % p)
	var fs := FallSim.new()
	fs.set_volumes(f, [])
	runner.check(fs._clamp_point(inside).z >= 0.35, "떨어지는 관절도 혹 앞으로")
	Terrain.current = []


## 혹을 넘어 오르는 동안 몸통 중심(골반·가슴·머리)이 지형 겉면 앞에 있다.
func test_body_stays_out_of_terrain() -> void:
	var d := _draft()
	for fpos in [[-0.2, 0.55], [0.2, 0.55], [-0.2, 0.95], [0.2, 0.95]]:
		d.place("crimp", fpos[0], fpos[1], "foot", "L")
	for h in [[-0.3, 1.85], [0.3, 1.85], [-0.25, 2.25], [0.25, 2.25]]:  # 혹(가운데 2.2) 아랫면·윗면
		d.place("jug", h[0], h[1])
	d.place("jug", 0.0, 2.7, "top")
	var r := _route(d)
	var ex := PathExplorer.explore(r, {}, false, 15000)
	var cp := ClimberPose.new()
	var worst := {"body": INF, "at": "", "n": 0, "f": null}
	var on_tick := func(s: ClimbSession, _res) -> void:
		worst.n += 1
		if worst.n % 3 != 0:
			return
		var t0 := cp.compute(s, 1.0 / 20.0)
		var held := {}
		for l in PoseSolver.LIMBS:
			held[l] = s.limbs[l].state in ["Attached", "Armed"]
		var fo: WallProfile = WallProfile.new(r, -1.0, 5.0) if worst.f == null else worst.f
		worst.f = fo
		var m: Dictionary = P3.climber_to_char(t0, fo, held, r.volumes)
		var fr: Transform3D = fo.frame((t0.pelvis as Vector3).y)
		for k in ["pelvis", "chest", "head"]:
			var w: Vector3 = fr * (m[k] as Vector3)
			var gap := w.z - Terrain.depth_of(r.terrain, Vector2(w.x, w.y))
			if gap < worst.body:
				worst.body = gap
				worst.at = "%s 틱 %d" % [k, worst.n]
	var bot := SessionBot.run(r, ex.steps, {}, null, on_tick, true)
	runner.check(ex.ok and bot.ok() and worst.body > 0.10, "%d틱 완등 %s, 몸통 중심이 지형 겉면에서 %.3fm(%s)" % [worst.n, bot.ok(), worst.body, worst.at])
