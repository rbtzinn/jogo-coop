class_name FightMusic
extends Node
## Toca a música da luta presa ao compasso do chefão: quem manda no tempo é a luta, e a música acompanha.
## Usa dois tocadores para trocar de ponto (ou de música) com uma emenda curta, sem estalo.
## Cada PC acerta só a música dele; nada aqui passa pela rede.

const BLEND := 0.05

## Diferença entre a batida da música e a da luta que ainda não vale corrigir (segundos).
var tolerance := 0.07

## Duração de um tempo do compasso (segundos). Todas as músicas da luta batem nesta grade.
var beat := 0.6

var _players: Array[AudioStreamPlayer] = []
var _active := 0
## Navegador: a Godot 4.7 informa a posição com até 1 s de erro (o medidor dela nasce depois da música). Lá a conta
## é nossa: de que ponto a música saiu e quando (o relógio desconta o jogo pausado).
var _own_clock := Device.is_web()
var _started_from := 0.0
var _started_at := 0
var _paused_at := 0
var _tweens: Array[Tween] = [null, null]


func _ready() -> void:
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = Sound.MUSIC_BUS
		add_child(player)
		_players.append(player)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_paused_at = Time.get_ticks_usec()
	elif what == NOTIFICATION_UNPAUSED:
		_started_at += Time.get_ticks_usec() - _paused_at


func is_playing() -> bool:
	return _players[_active].playing and _players[_active].stream != null


func current_song() -> AudioStream:
	return _players[_active].stream if is_playing() else null


## Troca para `song`, para se OUVIR o ponto `from` (segundos) agora: adianta o atraso do aparelho.
func start(song: AudioStream, from := 0.0) -> void:
	from += AudioServer.get_output_latency()
	_fade_out(_active, BLEND)
	_active = 1 - _active
	var player := _players[_active]
	_stop_tween(_active)
	player.stream = song
	player.pitch_scale = 1.0
	player.volume_db = 0.0
	player.play(maxf(from, 0.0))
	_started_from = maxf(from, 0.0)
	_started_at = Time.get_ticks_usec()


func stop(fade := 0.3) -> void:
	_fade_out(_active, fade)


## Fim triste: a música perde a corda como uma vitrola desligada.
func wind_down(seconds := 1.0) -> void:
	if not is_playing():
		return
	_stop_tween(_active)
	var player := _players[_active]
	var tween := create_tween()
	_tweens[_active] = tween
	tween.tween_property(player, "pitch_scale", 0.35, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(player, "volume_db", -30.0, seconds).set_ease(Tween.EASE_IN)
	tween.tween_callback(player.stop)


## A luta está a `clock` segundos de uma batida: se a música saiu do compasso, pula para a batida mais perto.
func sync_to(clock: float) -> void:
	if not is_playing():
		return
	var error := beat_error(clock)
	if absf(error) > tolerance:
		start(_players[_active].stream, _heard_position() - error)


## Quanto a música que se ouve está adiantada (+) ou atrasada (-) em relação à batida da luta.
func beat_error(clock: float) -> float:
	return wrapf(_heard_position() - clock, -beat * 0.5, beat * 0.5)


func _raw_position() -> float:
	if _own_clock:
		var song := _players[_active].stream as AudioStreamOggVorbis
		var position := _started_from + (Time.get_ticks_usec() - _started_at) / 1000000.0
		if song.loop and position > song.get_length():
			position = song.loop_offset + fposmod(position - song.loop_offset, song.get_length() - song.loop_offset)
		return position
	return _players[_active].get_playback_position() + AudioServer.get_time_since_last_mix()


## O que sai do alto-falante agora: o aparelho toca com um pequeno atraso.
func _heard_position() -> float:
	return _raw_position() - AudioServer.get_output_latency()


func _fade_out(index: int, seconds: float) -> void:
	var player := _players[index]
	if not player.playing:
		return
	_stop_tween(index)
	var tween := create_tween()
	_tweens[index] = tween
	tween.tween_property(player, "volume_db", -50.0, seconds).set_ease(Tween.EASE_IN)
	tween.tween_callback(player.stop)


func _stop_tween(index: int) -> void:
	if _tweens[index] != null:
		_tweens[index].kill()
		_tweens[index] = null
