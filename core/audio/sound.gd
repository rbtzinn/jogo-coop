extends Node
## Efeitos sonoros e barramentos de volume (autoload "Sound").
## Quem joga chama `Sound.play(&"jump")` sem saber se há som: só toca o que estiver num banco aberto. Quem abre
## o banco é o FightAudio da luta; cena sem ele continua muda (o som entra chefão por chefão).
## Um banco é uma pasta de .wav; o nome do som é o nome do arquivo.

const MUSIC_BUS := &"Musica"
const EFFECTS_BUS := &"Efeitos"
## Quantos efeitos podem soar juntos.
const VOICES := 24
## O mesmo efeito não repete antes disto (ms): dois tiros no mesmo quadro soariam como um só, mais alto.
const MIN_GAP := 35
const HEADROOM_DB := -3.0
## Sons que repetem muito mudam um pouco de afinação a cada vez (em semitons), para não cansar.
const VARIATION := {&"shoot_cork": 1.2, &"shoot_confetti": 1.0, &"shoot_club": 1.0, &"shoot_bubble": 1.5,
	&"hit_boss": 1.5, &"jump": 0.7, &"land": 1.0, &"dash": 0.7}

var _bank := {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _last_played := {}


func _ready() -> void:
	# Folga geral: música e vários golpes juntos não passam do limite (o limitador da Godot não vale no navegador).
	AudioServer.set_bus_volume_db(0, HEADROOM_DB)
	for bus in [MUSIC_BUS, EFFECTS_BUS]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = EFFECTS_BUS
		add_child(voice)
		_voices.append(voice)
	Settings.changed.connect(_apply_volumes)
	_apply_volumes()


## Abre as pastas de sons de uma cena (troca o que estava aberto).
func open_bank(folders: Array[String]) -> void:
	close_bank()
	for folder in folders:
		for file in ResourceLoader.list_directory(folder):
			if file.get_extension() == "wav":
				_bank[StringName(file.get_basename())] = load(folder.path_join(file))


func close_bank() -> void:
	_bank.clear()
	for voice in _voices:
		voice.stop()


func has_sound(sound: StringName) -> bool:
	return _bank.has(sound)


## Toca um efeito e devolve quem está tocando (nulo se o som não está no banco).
func play(sound: StringName, volume_db := 0.0, semitones := 0.0) -> AudioStreamPlayer:
	if not _bank.has(sound):
		return null
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -MIN_GAP)) < MIN_GAP:
		return null
	_last_played[sound] = now
	var voice := _free_voice()
	var variation: float = VARIATION.get(sound, 0.0)
	voice.stream = _bank[sound]
	voice.volume_db = volume_db
	voice.pitch_scale = pow(2.0, (semitones + randf_range(-variation, variation)) / 12.0)
	voice.play()
	return voice


## Uma voz livre; se todas estão tocando, corta a mais antiga.
func _free_voice() -> AudioStreamPlayer:
	for i in VOICES:
		var voice := _voices[(_next_voice + i) % VOICES]
		if not voice.playing:
			_next_voice = (_next_voice + i + 1) % VOICES
			return voice
	_next_voice = (_next_voice + 1) % VOICES
	return _voices[_next_voice]


func _apply_volumes() -> void:
	_set_volume(MUSIC_BUS, Settings.music_volume_index)
	_set_volume(EFFECTS_BUS, Settings.effects_volume_index)


func _set_volume(bus: StringName, index: int) -> void:
	var amount := float(index) / (Settings.VOLUME_NAMES.size() - 1)
	var bus_index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(bus_index, index == 0)
	# O ouvido percebe volume em curva: 60% no menu soa como 60%, e não como "quase igual a 100%".
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(amount * amount, 0.0001)))
