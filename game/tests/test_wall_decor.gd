extends RefCounted
## 벽 판은 모든 홀드를 덮는다(2026-11-18 사용자: "오른쪽에 발판이 안 보여. 홀드가 아닌 것은 벽 밖에 두거나 홀드와 절대 겹치지 않게").
## 클라이밍 벽에는 장식 볼륨이 없다(2026-11-29 사용자 "벽에 홀드를 옮길때마다 혹은 벽길이를 연장할 때 볼륨비슷하게생긴게 생기는데 안생기게 없애줘":
## 가장자리 홀드가 바뀔 때마다 다시 놓이던 잡을 수 없는 상자·삼각).

var runner

const P3 := preload("res://scenes/play_3d.gd")


func test_wall_covers_holds() -> void:
	var idx := ContentIndex.load_all()
	for r in idx.all_routes():
		var half_w := P3.wall_half_width(r.slots)
		for key in r.slots:
			runner.check(absf((r.slots[key].pos as Vector2).x) <= half_w - 0.45 + 0.0001, "%s 홀드 %s가 벽 판 안" % [r.route_id, key])


func test_no_decor_volumes_on_wall() -> void:
	var n: Node = P3.new()
	runner.check(not n.has_method("deco_spots") and not n.has_method("_add_volume"), "벽 장식 볼륨(deco_spots·_add_volume)이 없다")
	n.free()
