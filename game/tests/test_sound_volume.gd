extends RefCounted
## 소리 크기 설정(2026-11-29 사용자 "소리를 조정할 수 있게 … 배경음과 효과음 두개로 조정할수있게 하고 마스터 볼륨도 따로 둬"):
## 마스터·배경음·효과음 0~10, 저장되고 버스(Master·Music·SFX)에 걸린다. 0이면 소리 끔.

var runner


func test_defaults_and_clamp() -> void:
	var p := Progress.new()
	runner.check(int(p.control_get("vol_master")) == 10 and int(p.control_get("vol_music")) == 10 and int(p.control_get("vol_sfx")) == 10, "기본 10")
	p.set_control("vol_sfx", 14)
	p.set_control("vol_music", -3)
	runner.check(int(p.control_get("vol_sfx")) == 10 and int(p.control_get("vol_music")) == 0, "0~10으로 자름")
	var q := Progress.from_dict(p.to_dict())
	runner.check(int(q.control_get("vol_music")) == 0, "저장했다 읽어도 그대로")


func test_apply_to_buses() -> void:
	var p := Progress.new()
	p.set_control("vol_master", 5)
	p.set_control("vol_sfx", 0)
	SoundBus.apply(p)
	var m := AudioServer.get_bus_index("Master")
	var sfx := AudioServer.get_bus_index(SoundBus.SFX)
	var mus := AudioServer.get_bus_index(SoundBus.MUSIC)
	runner.check(sfx > 0 and mus > 0 and AudioServer.get_bus_send(sfx) == &"Master" and AudioServer.get_bus_send(mus) == &"Master", "효과음·배경음 버스는 마스터로")
	runner.check(is_equal_approx(AudioServer.get_bus_volume_db(m), linear_to_db(0.5)) and not AudioServer.is_bus_mute(m), "마스터 5 → 절반")
	runner.check(AudioServer.is_bus_mute(sfx), "효과음 0 → 끔")
	runner.check(is_equal_approx(AudioServer.get_bus_volume_db(mus), 0.0) and not AudioServer.is_bus_mute(mus), "배경음 10 → 0dB")
	SoundBus.apply(Progress.new())
