extends RefCounted
## 볼륨 돌리기·윗면 다이노(2026-12-03 사용자 "볼륨에 다이노 할 때 윗면에만 다이노가 가능하도록 해. 그리고 볼륨 회전이 가능하도록 해").

var runner


func _draft() -> RouteDraft:
	var d := RouteDraft.new()
	d.route_id = "U_VR"
	d.name = "볼륨 돌리기"
	var ids := [d.place("jug", -0.3, 1.5), d.place("jug", 0.3, 1.5), d.place("crimp", -0.15, 0.1, "foot"), d.place("crimp", 0.18, 0.1, "foot")]
	for i in 4:
		d.set_start([&"LH", &"RH", &"LF", &"RF"][i], ids[i])
	d.place("jug", 0.0, 3.2, "top")
	return d


func test_rotation_steps() -> void:
	runner.check(int(Volumes.make("V", "box", 0, 2, "M", 50).rot) == 45, "15° 단위로 맞춤(50 → 45)")
	runner.check(int(Volumes.make("V", "box", 0, 2, "M", -15).rot) == 345, "음수는 한 바퀴 안으로")


func test_rotated_shape() -> void:
	var v := Volumes.make("V", "box", 0.0, 2.0, "M", 45)  # 한 변 0.5, 마름모
	runner.check(not Volumes.contains(v, Vector2(0.24, 2.24)), "축 나란한 모서리 자리는 마름모 밖")
	runner.check(Volumes.contains(v, Vector2(0.0, 2.34)), "마름모 위 꼭짓점 쪽은 안")
	runner.check(is_equal_approx(Volumes.extent(v), 0.25 * sqrt(2.0)), "감싸는 반폭 = 반대각선")
	runner.check(Volumes.edges(v).any(func(e): return int(e.rot) == 45 and (e.n as Vector2).is_equal_approx(Vector2(1, 1).normalized())), "모서리도 45° 돎")
	var names := Volumes.edges(v).map(func(e): return e.slot_id)
	names.sort()
	runner.check(names == ["edge_b", "edge_l", "edge_r", "edge_t"], "이름 넷이 겹치지 않음 %s" % [names])
	var w := Volumes.make("W", "wedge", 0.0, 2.0, "M", 90)  # 두꺼운 쪽 오른쪽
	runner.check(Volumes.depth_at(w, Vector2(0.2, 2.0)) > Volumes.depth_at(w, Vector2(-0.2, 2.0)), "삼각 90°: 오른쪽이 두꺼움")
	var a := Volumes.make("A", "box", 0.0, 2.0, "M", 45)
	var b := Volumes.make("B", "box", 0.44, 2.44, "M", 0)
	runner.check(not Volumes.overlap(a, b) and Volumes.overlap(a, Volumes.make("C", "box", 0.3, 2.3, "M", 0)), "돌린 볼륨끼리 겹침 판단")


func test_dyno_only_to_top_edge() -> void:
	var d := _draft()
	var id := d.place_volume("box", 0.0, 2.5, "M", 0)
	var s := ClimbSession.new(d.build())
	runner.check(s._dyno_target_ok("U_VR/" + id + "/edge_t"), "위 모서리로는 다이노")
	for sid in ["edge_r", "edge_b", "edge_l"]:
		runner.check(not s._dyno_target_ok("U_VR/" + id + "/" + sid), "%s로는 다이노 안 됨" % sid)
	d.set_volume(id, "box", "M", 180)
	s = ClimbSession.new(d.build())
	var up: Dictionary = Volumes.edges(d.volume(id)).filter(func(e): return (e.n as Vector2).y > 0.9)[0]
	runner.check(up.slot_id == "edge_t" and s._dyno_target_ok("U_VR/" + id + "/edge_t") and not s._dyno_target_ok("U_VR/" + id + "/edge_b"), "뒤집어도 위를 보는 모서리(이름은 벽에서 보는 쪽)로")
	d.set_volume(id, "box", "M", 45)
	s = ClimbSession.new(d.build())
	var ok := Volumes.edges(d.volume(id)).filter(func(e): return s._dyno_target_ok("U_VR/" + id + "/" + e.slot_id))
	runner.check(ok.size() == 2 and ok.all(func(e): return (e.n as Vector2).y > 0.7), "45°: 위쪽 두 모서리만 %s" % [ok.map(func(e): return e.slot_id)])


func test_rotate_carries_holds() -> void:
	var d := _draft()
	var id := d.place_volume("box", 0.0, 2.5, "L", 0)
	var h := d.place("crimp", 0.2, 2.5)
	d.set_volume(id, "box", "L", 90)
	var hd := d.hold(h)
	runner.check(is_equal_approx(float(hd.x), 0.0) and is_equal_approx(float(hd.y), 2.3) and int(hd.rot) == 90, "면 위 홀드도 같이 돎 %s" % [hd])
	d.undo()
	runner.check(is_equal_approx(float(d.hold(h).x), 0.2) and int(d.volume(id).rot) == 0, "되돌리면 하나로 돌아옴")


## 플레이 화면 모서리 빛 띠(play_3d._add_volume_edge): x축 띠를 e.rot만큼 돌린다. 띠는 모서리를 따라야 하니 바깥 방향 n에 수직.
func test_edge_bar_along_edge() -> void:
	for shape in ["box", "wedge"]:
		for rot in range(0, 360, Volumes.ROT_STEP):
			var v := Volumes.make("V01", shape, 0.0, 2.0, "M", rot)
			for e in Volumes.edges(v):
				var bar := HoldTypes.rotate(Vector2(1, 0), float(e.rot))
				if absf(bar.dot(e.n as Vector2)) > 0.02:
					runner.check(false, "%s %d° %s: 띠 %s, 바깥 %s" % [shape, rot, e.slot_id, bar, e.n])
					return
	runner.check(true, "모든 각도에서 띠가 모서리를 따름")
