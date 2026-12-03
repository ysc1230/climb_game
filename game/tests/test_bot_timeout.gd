extends RefCounted
## [봇으로 확인] 시간이 모자란 것과 길이 없는 것을 나눈다(2026-12-04: 시간이 다 돼도 "길을 못 찾았어요"라고 해 문제에 길이 없는 줄 알게 했다).

var runner
const T := preload("res://tests/test_terrain_editor.gd")


func test_timeout_flag() -> void:
	var d: RouteDraft = T.new()._draft()
	var ex := PathExplorer.explore(d.build(), {}, false, 1)
	runner.check(not ex.ok and ex.get("timeout", false), "1ms 한도: 못 찾음 + 시간 모자람 %s" % [ex.log])
	d.place_terrain("dent", 0.0, 2.3, "M")
	var none := PathExplorer.explore(d.build(), {}, false, 15000)
	runner.check(not none.ok and not none.get("timeout", true), "길이 없음: 시간 모자람이 아님 %s" % [none.log])
	var ok := PathExplorer.explore(T.new()._draft().build(), {}, false, 15000)
	runner.check(ok.ok and not ok.get("timeout", true), "찾음 %s" % [ok.log])


func test_editor_message() -> void:
	var ui = load("res://scenes/editor_ui.gd").new()
	ui.draft = T.new()._draft()
	ui._bot_ok = 2
	var texts: Array = ui._check_items().map(func(i): return str(i.text))
	runner.check(texts.any(func(t): return t.contains("시간")), "시간이 모자라면 그렇게 알림 %s" % [texts])
	ui.free()
