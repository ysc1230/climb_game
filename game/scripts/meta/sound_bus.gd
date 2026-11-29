class_name SoundBus
extends RefCounted
## 소리 크기(설정 탭 "소리"): 마스터·배경음·효과음 0~10을 오디오 버스에 건다. 0은 끔.
## 버스는 코드로 만든다(Music·SFX → Master). 효과음 AudioStreamPlayer는 bus = SFX, 배경음은 MUSIC.

const MUSIC := &"Music"
const SFX := &"SFX"
const MAX := 10


static func bus(name: StringName) -> int:
	var i := AudioServer.get_bus_index(name)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, &"Master")
	return i


static func apply(p: Progress) -> void:
	for pair in [[&"Master", "vol_master"], [MUSIC, "vol_music"], [SFX, "vol_sfx"]]:
		var i := bus(pair[0])
		var v := float(p.control_get(pair[1])) / MAX
		AudioServer.set_bus_mute(i, v <= 0.0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))
