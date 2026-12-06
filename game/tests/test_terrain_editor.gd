extends RefCounted
## 만들기 화면 지형 도구(docs/superpowers/specs/2026-11-29-rock-terrain-design.md "만들기 화면"):
## 튀어나옴·들어감, 크기 S·M·L, 놓기·옮기기·지우기·되돌리기, 저장·문제 데이터, 옛 초안 열기.

var runner


func _draft() -> RouteDraft:
	var d := RouteDraft.new()
	d.route_id = "U_TE"
	d.name = "지형 만들기"
	var ids := [d.place("jug", -0.3, 1.5), d.place("jug", 0.3, 1.5), d.place("crimp", -0.15, 0.1, "foot"), d.place("crimp", 0.18, 0.1, "foot")]
	for i in 4:
		d.set_start([&"LH", &"RH", &"LF", &"RF"][i], ids[i])
	for f in [[-0.2, 0.55], [0.2, 0.55], [-0.2, 0.95], [0.2, 0.95]]:
		d.place("crimp", f[0], f[1], "any", "L")  # 공용: 봇이 손으로도 잠깐 잡는다(쓰임이 표시이던 때 만든 시험)
	d.place("jug", 0.0, 2.1)
	d.place("jug", 0.0, 2.55, "top")
	return d


func test_place_move_remove_terrain() -> void:
	var d := _draft()
	var id := d.place_terrain("bump", 0.4, 2.0, "M")
	var t: Array = d.to_route_dict().terrain
	runner.check(id != "" and t.size() == 1 and is_equal_approx(float(t[0].rx), 0.6) and is_equal_approx(float(t[0].d), 0.3), "M 튀어나옴: 반지름 0.6, 깊이 0.3 %s" % [t])
	var dent := d.place_terrain("dent", -0.5, 3.0, "S")
	runner.check(is_equal_approx(float(d.terrain_item(dent).d), -0.10) and is_equal_approx(float(d.terrain_item(dent).rx), 0.3), "S 들어감: 반지름 0.3, 깊이 −0.10")
	runner.check(d.terrain_at(Vector2(0.45, 2.1)) == id and d.terrain_at(Vector2(1.2, 0.5)) == "", "누른 자리의 지형")
	d.move_terrain(id, 0.1, 1.8)
	runner.check(is_equal_approx(float(d.terrain_item(id).x), 0.1) and is_equal_approx(float(d.terrain_item(id).y), 1.8), "옮기기")
	d.remove_terrain(id)
	runner.check(d.terrain_item(id).is_empty() and d.terrain.size() == 1, "지우기")
	d.undo()
	runner.check(not d.terrain_item(id).is_empty(), "되돌리면 다시")
	var back := RouteDraft.from_dict(d.to_dict())
	runner.check(back.terrain.size() == 2 and back.build().terrain.size() == 2, "저장했다 열어도 지형 둘, 문제에도 둘")


func test_draft_without_terrain_loads() -> void:
	var old := _draft().to_dict()
	old.erase("terrain")
	var d := RouteDraft.from_dict(old)
	runner.check(d.terrain.is_empty() and d.build().terrain.is_empty() and d.build().errors.is_empty(), "terrain 키 없는 옛 초안: 빈 지형, 오류 없음")


func test_terrain_limit() -> void:
	var d := _draft()
	for i in Terrain.MAX:
		d.place_terrain("bump", -1.0 + (i % 4) * 0.6, 1.0 + int(i / 4) * 1.2, "S")
	runner.check(d.terrain.size() == Terrain.MAX and d.place_terrain("bump", 0.0, 5.0, "S") == "", "%d개까지" % Terrain.MAX)


## 움푹한 곳 깊이 놓은 홀드에 손이 안 닿으면 [봇으로 확인](경로 탐색)이 길을 못 찾는다. 평평하면 찾는다.
func test_unreachable_in_dent_reported() -> void:
	var d := _draft()
	runner.check(PathExplorer.explore(d.build(), {}, false, 15000).ok, "평평: 길 있음")
	d.place_terrain("dent", 0.0, 2.3, "M")
	runner.check(not PathExplorer.explore(d.build(), {}, false, 15000).ok, "움푹(−0.18) 안의 손홀드: 길 없음")


## 겹쳐 너무 가파른 지형은 막는 것(저장·올리기 막음)으로 알린다.
func test_steep_terrain_blocks() -> void:
	var d := _draft()
	d.place_terrain("bump", 0.0, 3.2, "L")
	runner.check(d.problems().is_empty(), "L 하나는 괜찮음 %s" % [d.problems()])
	d.place_terrain("bump", 0.05, 3.2, "S")
	d.place_terrain("bump", -0.05, 3.25, "S")
	runner.check(Array(d.problems()).any(func(p): return str(p).contains("가팔라")), "겹친 혹이 가파르면 막음 %s" % [d.problems()])


func test_editor_ui_places_terrain() -> void:
	var ui = load("res://scenes/editor_ui.gd").new()
	ui.draft = _draft()
	ui.tool = "edit"
	ui.sel_type = "terrain"
	ui.sel_kind = "dent"
	ui.sel_rx = 1.0
	ui.sel_depth = 0.25
	ui._tap_wall(Vector2(0.5, 3.0), "")
	runner.check(ui.draft.terrain.size() == 1 and is_equal_approx(float(ui.draft.terrain[0].d), -0.25) and ui.selected == ui.draft.terrain[0].id, "빈 벽을 누르면 고른 지형이 놓이고 골라짐")
	ui._tap_wall(Vector2(0.5, 3.0), "")
	runner.check(ui.selected == "" and ui.draft.terrain.size() == 1, "놓인 지형을 다시 누르면 해제(새로 놓지 않음)")
	ui.tool = "erase"
	ui._tap_wall(Vector2(0.55, 3.1), "")
	runner.check(ui.draft.terrain.is_empty(), "지우기 도구로 지움")
	ui.free()


## 너비·솟음(들어감) 정하기(2026-11-29 사용자 "드래그해서 조절", "최대 2배 더 넓게 … 2배 더 높게 솟거나 들어갈수있게").
func test_set_terrain_shape() -> void:
	var d := _draft()
	var id := d.place_terrain("bump", 0.0, 3.0, "M")
	var n := d._undo.size()
	d.set_terrain_shape(id, 2.5, 1.5)
	var t := d.terrain_item(id)
	runner.check(is_equal_approx(float(t.rx), 2.0) and is_equal_approx(float(t.ry), 2.0) and is_equal_approx(float(t.d), 0.9), "최대 너비 4m(반지름 2.0)·솟음 0.9m로 자름 %s" % [t])
	d.set_terrain_shape(id, 0.3, 0.9, false)
	runner.check(is_equal_approx(float(d.terrain_item(id).d), 0.33) and d._undo.size() == n + 1, "작은 혹은 경사 60° 한도까지, 기록 없이 바꾸면 되돌리기 하나")
	var dent := d.place_terrain("dent", 0.8, 1.2, "S")
	d.set_terrain_shape(dent, 1.5, -0.8)
	runner.check(is_equal_approx(float(d.terrain_item(dent).d), -0.5), "들어감은 0.5m까지")
	runner.check(d.problems().is_empty(), "막대로 정한 지형은 막는 것 없음 %s" % [d.problems()])


func test_editor_sliders() -> void:
	var ui = load("res://scenes/editor_ui.gd").new()
	ui.draft = _draft()
	ui.tool = "edit"
	ui.sel_type = "terrain"
	ui._apply_slider("width", 1.0, true)
	ui._apply_slider("depth", 1.0, false)
	runner.check(is_equal_approx(ui.sel_rx, 2.0) and is_equal_approx(ui.sel_depth, 0.9), "고른 지형 없을 때: 놓을 크기만(너비 4m·솟음 0.9m)")
	ui._tap_wall(Vector2(0.0, 3.5), "")
	var id: String = ui.selected
	ui._apply_slider("width", 0.0, true)
	var t: Dictionary = ui.draft.terrain_item(id)
	runner.check(is_equal_approx(float(t.rx), 0.2) and float(t.d) <= 0.221, "고른 지형: 너비를 줄이면 깊이도 경사 한도로 %s" % [t])
	ui.free()
