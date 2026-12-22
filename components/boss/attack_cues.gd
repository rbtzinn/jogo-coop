class_name AttackCues
extends RefCounted
## Sons e tremores de um ataque, marcados na linha do tempo dele. Como os ataques são iguais nos dois PCs, cada
## um toca os seus na hora certa, sem mandar nada pela rede.

## Chegou depois disto (cliente que entrou com o ataque andando): o som já passou, não toca atrasado.
const LATE := 0.15

var _list: Array[Dictionary] = []
var _next := 0


func clear() -> void:
	_list.clear()
	_next = 0


func sound(time: float, id: StringName, volume_db := 0.0, semitones := 0.0) -> void:
	_list.append({"time": time, "sound": id, "volume": volume_db, "semitones": semitones})


func shake(time: float, strength: float, seconds: float) -> void:
	_list.append({"time": time, "shake": strength, "seconds": seconds})


## Chamar depois de marcar tudo.
func sort() -> void:
	_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)


func advance(now: float) -> void:
	while _next < _list.size() and _list[_next].time <= now:
		var cue := _list[_next]
		_next += 1
		if now - cue.time > LATE:
			continue
		if cue.has("sound"):
			Sound.play(cue.sound, cue.volume, cue.semitones)
		else:
			FightImpact.shake(cue.shake, cue.seconds)


func sound_times(id: StringName) -> Array[float]:
	var times: Array[float] = []
	for cue in _list:
		if cue.get("sound", &"") == id:
			times.append(cue.time)
	return times
