extends RefCounted

var runner


func _session(id := "G_V0_11") -> ClimbSession:
	var s := ClimbSession.new(RouteDef.load_json("res://data/routes/general/" + id + ".json"))
	for i in 15:
		s.step()
	return s


func test_hand_double_tap_and_cancel() -> void:
	var router := InputRouter.new()
	var pos := Vector2(260, 160)
	var hand := PoseSolver.RH
	router.set_pad(hand, pos, 100)
	runner.check(router.touch_down(0, pos, false, 1.0, true).is_empty(), "빈손 첫 탭은 잡기를 만들지 않는다")
	runner.check(router.touch_up(0, 1.02).is_empty(), "첫 탭 완료")
	router.touch_down(0, pos, false, 1.20, true)
	var cmds := router.touch_drag(0, pos + Vector2(-24, 60), 1.25)
	runner.check(cmds.size() == 2 and cmds[0].type == "lunge_start" and cmds[1].drag.is_equal_approx(Vector2(-0.24, -0.60)), "두 번째 탭 드래그는 패드 지름으로 정규화")
	var s := _session()
	s.apply_input(cmds)
	runner.check(not s.lunge_preview().is_empty(), "준비가 시작된다")
	s.apply_input(router.cancel_all())
	runner.check(s.lunge.is_empty() and not s.lunge_used and s.attached().has(hand), "OS 취소는 발사 없이 원래 접점을 복구한다")
	router.touch_down(0, pos, true, 2.0, true)
	var drag := router.touch_drag(0, pos + Vector2(30, 2), 2.1)
	runner.check(drag[0].type == "detach" and drag[1].type == "move", "단일 드래그는 기본 조작")


func test_marked_hold_and_pivot() -> void:
	for settings in [["G_V0_11", PoseSolver.RH, Vector2(-0.25, -0.6), "H04"], ["G_V7_11", PoseSolver.LH, Vector2(-0.25, -0.6), "H03"]]:
		var s := _session(settings[0])
		var hand: StringName = settings[1]
		var pivot := TechniqueJudge.other_of(hand)
		var pivot_point: Vector2 = s.limbs[pivot].grab
		var power: float = s.rules.stamina[pivot]
		var record := ScoreRecorder.new()
		record.begin(s)
		s.apply_input([{"type": "lunge_start", "limb": hand}, {"type": "lunge_move", "limb": hand, "drag": settings[2]}])
		var target: String = s.lunge_preview().get("target", "")
		runner.check(target.get_base_dir().get_file() == settings[3], "조준 홀드 " + target)
		s.apply_input([{"type": "lunge_end", "limb": hand}])
		for i in Tuning.LUNGE_TICKS:
			if s.lunge.is_empty():
				break
			s.step()
			record.tick(s, "")
			runner.check(s.limbs[pivot].grab == pivot_point and s.attached().has(pivot), "지지 손 고정")
		runner.check(s.lunge_used and not s.dyno_used and s.limbs[hand].key == target and s.attached().has(hand), "표시한 홀드에 한 손만 붙는다")
		runner.check(record.route_records(s.route, 1.0).moves == 1 and s.rules.stamina[pivot] < power, "잡기 1회와 지지 손 비용")
		s.apply_input([{"type": "detach", "limb": hand}])
		runner.check(s.limbs[hand].state == "Dragging", "잡은 직후 다시 조작 가능")


func test_route_records_use_distinct_holds_and_keep_best_per_level() -> void:
	var s := _session()
	var rec := ScoreRecorder.new()
	rec.events = [
		{"type": "grab", "limb": &"LH", "key": "r/start/1"},
		{"type": "grab", "limb": &"RH", "key": "r/A/1"},
		{"type": "grab", "limb": &"LH", "key": "r/A/2"},
		{"type": "grab", "limb": &"RH", "key": "r/A/1"},
		{"type": "grab", "limb": &"LF", "key": "r/B/1"},
		{"type": "dyno_catch", "limb": &"LH", "key": "r/A/1"},
	]
	s.route.start_slots[&"LH"] = "r/start/1"
	var first := rec.route_records(s.route, 5.15)
	runner.check(first.holds == 1 and first.moves == 4, "합손·재잡기·다이노 사건 중복 제거")
	var p := Progress.new()
	p.record_clear(s.route, 5.15, 0, {"route_records": first, "level": "advanced"})
	runner.check(p.route_records(s.route, "beginner").is_empty(), "다른 난이도는 별도 기록")
	var faster := first.duplicate()
	faster.seconds = 4.7
	faster.holds = 2
	p.record_clear(s.route, 4.7, 0, {"route_records": faster, "level": "advanced"})
	p.record_clear(s.route, 1.0, 0, {"route_records": {"seconds": 1.0}, "level": "advanced", "helped": true})
	var best := p.route_records(s.route, "advanced")
	runner.check(is_equal_approx(best.seconds, 4.7) and best.holds == 1, "종목별 최고와 도움 제외")
	s.route.content_version += 1
	runner.check(p.route_records(s.route, "advanced").is_empty(), "문제 버전이 달라지면 기록을 이월하지 않는다")
