class_name FightAudio
extends Node
## Liga o som de uma luta contra chefão: abre os bancos de efeitos (jogador + chefão), toca a música de cada fase
## no compasso dos ataques e fecha com vitória ou derrota. Basta pôr este nó na cena da luta.
## Sons que ele procura no banco do chefão (todos opcionais): tuning (antes do primeiro ataque), crash (entrada
## de uma música nova) e break_down (chefão vencido).

const PLAYER_SOUNDS := "res://core/audio/sounds"
## Depois de vencer: quando entram a fanfarra e os aplausos (segundos).
const VICTORY_AT := 1.0
const APPLAUSE_AT := 2.1
const DEFEAT_AT := 0.9

@export var boss_path: NodePath
@export var fight_path: NodePath
## Pasta com os efeitos do chefão.
@export_dir var boss_sounds := ""
## Uma música por fase; repetir a mesma faz ela continuar na troca de fase.
@export var songs: Array[AudioStream] = []
@export var beat := 0.6

var music := FightMusic.new()

var _intro: AudioStreamPlayer
var _ended := false

@onready var boss: BossBrain = get_node(boss_path)


func _ready() -> void:
	var folders: Array[String] = [PLAYER_SOUNDS]
	if not boss_sounds.is_empty():
		folders.append(boss_sounds)
	Sound.open_bank(folders)
	music.name = "Music"
	music.beat = beat
	add_child(music)
	# No navegador a música é decodificada inteira antes de tocar: adianta isso para o carregamento da luta.
	if Device.is_web():
		for song in songs:
			if not AudioServer.is_stream_registered_as_sample(song):
				AudioServer.register_stream_as_sample(song)
	boss.attack_started.connect(_on_attack_started)
	boss.defeated.connect(_on_boss_defeated)
	(get_node(fight_path) as Fight).ended.connect(_on_fight_ended)
	_intro = Sound.play(&"tuning")


func _exit_tree() -> void:
	Sound.close_bank()


func _on_attack_started(attack_name: StringName, skip: float) -> void:
	if _ended or songs.is_empty():
		return
	var song := songs[mini(boss.phase, songs.size() - 1)]
	var changing := music.is_playing() and music.current_song() != song
	if changing and boss.phase_intros.has(attack_name):
		# A troca de fase abre um silêncio; a música nova entra com o primeiro ataque.
		music.stop()
		return
	if changing or not music.is_playing():
		_stop_intro()
		music.start(song, skip)
		if boss.phase > 0:
			Sound.play(&"crash")
		return
	music.sync_to(skip)


func _on_boss_defeated() -> void:
	_ended = true
	_stop_intro()
	music.stop(0.08)
	Sound.play(&"break_down")


func _on_fight_ended(victory: bool) -> void:
	_ended = true
	if victory:
		_later(VICTORY_AT, &"victory")
		_later(APPLAUSE_AT, &"applause")
	else:
		music.wind_down(DEFEAT_AT)
		_later(DEFEAT_AT, &"defeat")


## Preso a este nó: se a cena trocar antes, o som não toca na cena seguinte.
func _later(seconds: float, sound: StringName) -> void:
	create_tween().tween_callback(func() -> void: Sound.play(sound)).set_delay(seconds)


func _stop_intro() -> void:
	if _intro == null:
		return
	var intro := _intro
	_intro = null
	var tween := create_tween()
	tween.tween_property(intro, "volume_db", -40.0, 0.25)
	tween.tween_callback(intro.stop)
