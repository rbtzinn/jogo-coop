extends Node
## Rodar: Godot --headless --path . res://tests/test_fight_audio.tscn (SEM --fixed-fps: a música anda no relógio real)
## Som e peso dos golpes na luta do Maestro: bancos, todo ataque com aviso sonoro e sons que existem, música no
## compasso e sem escorregar, troca de música na fase 3, congelada sem engolir botão, tremor que some, volumes,
## fim da luta e as outras lutas ainda mudas.

const FIGHT := "res://bosses/rust_maestro/rust_maestro_fight.tscn"
const OTHER_FIGHT := "res://bosses/madame_carretel/madame_carretel_fight.tscn"

## O driver de som falso (headless) mistura em blocos de 93 ms, diz que o atraso é zero e perde uns 5 ms por segundo:
## a folga aqui é maior que a do jogo. O alinhamento fino foi medido no navegador, com som de verdade.
const FAKE_BLOCK := 4096.0 / 44100.0

var failures := 0
var fixture: Node
var boss: RustMaestroBoss
var audio: FightAudio


func _ready() -> void:
	get_tree().create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL timeout")
		get_tree().quit(99))
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	print(("OK   " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func seconds(time: float) -> void:
	await get_tree().create_timer(time).timeout


func spawn(path: String) -> void:
	if fixture != null:
		fixture.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	fixture = load(path).instantiate()
	get_tree().root.add_child(fixture)
	get_tree().current_scene = fixture
	await get_tree().physics_frame


func _run() -> void:
	await spawn(FIGHT)
	boss = fixture.get_node("RustMaestroBoss")
	audio = fixture.get_node("FightAudio")
	audio.music.tolerance = FAKE_BLOCK + 0.1
	for player: Player in get_tree().get_nodes_in_group(&"players"):
		player.player_health._invincible_timer = 100000.0
	_check_banks()
	_check_cues()
	await _check_first_phase()
	await _check_freeze_and_shake()
	await _check_phases()
	await _check_end()
	_check_volumes()
	await _check_other_fight()
	print("RESULTADO: %d falhas" % failures)
	get_tree().quit(failures)


func _check_banks() -> void:
	check(Sound.has_sound(&"jump") and Sound.has_sound(&"organ_low"), "bancos do jogador e do chefão abertos")
	check(audio._intro != null and audio._intro.playing and not audio.music.is_playing(),
		"antes do primeiro ataque: orquestra afinando, sem música")
	for song in audio.songs:
		var ogg := song as AudioStreamOggVorbis
		check(ogg.loop and ogg.loop_offset > 0.0 and _on_grid(ogg.loop_offset) and _on_grid(ogg.get_length()),
			"%s repete e a volta cai na batida" % song.resource_path.get_file())


func _on_grid(time: float) -> bool:
	return absf(wrapf(time, -boss.BEAT * 0.5, boss.BEAT * 0.5)) < 0.01


func _check_cues() -> void:
	var missing := {}
	for attack in boss.get_node("Attacks").get_children():
		for phase in 3:
			attack.boss = boss
			attack.rng.seed = 7
			boss.phase = phase
			attack.notes = attack._build_notes()
			attack._bows = phase == 2 and not String(attack.name).begins_with("Intro")
			MaestroCues.fill(attack.cues, attack)
			var first := 99.0
			for cue in attack.cues._list:
				if cue.has("sound"):
					first = minf(first, cue.time)
					if not Sound.has_sound(cue.sound):
						missing[cue.sound] = true
			check(first < boss.BEAT, "%s (fase %d): som de aviso no primeiro tempo" % [attack.name, phase + 1])
	boss.phase = 0
	check(missing.is_empty(), "todos os sons dos ataques existem %s" % [missing.keys()])


func _check_first_phase() -> void:
	var starts: Array[float] = []
	var errors: Array[float] = []
	boss.attack_started.connect(func(_name: StringName, _skip: float) -> void: starts.append(boss._phase_clock))
	while starts.is_empty():
		await get_tree().process_frame
	check(audio.music.current_song() == audio.songs[0], "a música entra com o primeiro ataque")
	var switches := 0
	var active := audio.music._active
	while starts.size() < 4:
		await get_tree().process_frame
		if audio.music._active != active:
			active = audio.music._active
			switches += 1
		errors.append(audio.music.beat_error(boss.beat_clock))
	errors.sort()
	check(maxf(absf(errors[0]), absf(errors[-1])) < audio.music.tolerance + 0.08, "a música fica junto da batida (de %+.0f a %+.0f ms)" % [
		errors[0] * 1000.0, errors[-1] * 1000.0])
	check(switches == 0, "nenhum salto na música em 3 ataques (%d)" % switches)
	var worst := 0.0
	for start in starts:
		worst = maxf(worst, absf(wrapf(start, -boss.BEAT * 0.5, boss.BEAT * 0.5)))
	check(worst < 0.02, "todo ataque sai na batida, sem acumular atraso (pior %.0f ms)" % (worst * 1000.0))


func _check_freeze_and_shake() -> void:
	var player: Player = get_tree().get_first_node_in_group(&"players")
	player.velocity = Vector2(400, -900)
	player.global_position = Vector2(600, 500)
	player.freeze(0.1)
	var held := player.global_position
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(player.global_position.is_equal_approx(held), "congelado: o corpo fica no lugar")
	player._frozen_presses[&"dash_pressed"] = true
	var dashed := false
	for i in 12:
		await get_tree().physics_frame
		dashed = dashed or player.is_dashing()
	check(dashed, "dash apertado na congelada sai assim que o corpo solta")
	FightImpact.shake(12.0, 0.2)
	await get_tree().process_frame
	await get_tree().process_frame
	var moved := get_viewport().canvas_transform != Transform2D.IDENTITY
	await seconds(0.35)
	check(moved and get_viewport().canvas_transform.is_equal_approx(Transform2D.IDENTITY), "tremor mexe a tela e volta ao lugar")
	Settings.screen_shake = false
	FightImpact.shake(12.0, 0.2)
	check(FightImpact._current.current_strength() == 0.0, "tremor desligado nas configurações")
	Settings.screen_shake = true


func _check_phases() -> void:
	boss.health.set_current(boss.phase_end_health())
	await seconds(0.4)
	check(boss.phase == 1 and audio.music.current_song() == audio.songs[1], "fase 2: a música continua")
	await _check_beat("fase 2")
	boss.health.set_current(boss.phase_end_health())
	await seconds(0.5)
	check(boss.phase == 2 and not audio.music.is_playing(), "troca para a fase 3: silêncio com o rufo")
	await seconds(3.2)
	check(audio.music.current_song() == audio.songs[2], "fase 3: a música rápida entra com o ataque")
	await _check_beat("fase 3")


## Mediana de um segundo: um quadro isolado mede também o engasgo da máquina.
func _check_beat(label: String) -> void:
	var errors: Array[float] = []
	for i in 60:
		await get_tree().process_frame
		errors.append(audio.music.beat_error(boss.beat_clock))
	errors.sort()
	check(absf(errors[30]) < FAKE_BLOCK + 0.1, "%s: música no compasso (mediana %+.0f ms, de %+.0f a %+.0f)" % [label,
		errors[30] * 1000.0, errors[3] * 1000.0, errors[56] * 1000.0])


func _check_end() -> void:
	boss.health.set_current(0)
	await seconds(0.3)
	check(boss.is_defeated and not audio.music.is_playing(), "vitória: a música para com a queda dele")


func _check_volumes() -> void:
	var music_index := Settings.music_volume_index
	Settings.music_volume_index = 0
	Sound._apply_volumes()
	var bus := AudioServer.get_bus_index(Sound.MUSIC_BUS)
	check(AudioServer.is_bus_mute(bus), "música desligada fica muda")
	Settings.music_volume_index = 5
	Sound._apply_volumes()
	check(not AudioServer.is_bus_mute(bus) and absf(AudioServer.get_bus_volume_db(bus)) < 0.1, "música em 100%")
	Settings.music_volume_index = music_index
	Sound._apply_volumes()


func _check_other_fight() -> void:
	await spawn(OTHER_FIGHT)
	check(not Sound.has_sound(&"jump") and FightImpact._current == null,
		"as outras lutas continuam sem som nem tremor até a aprovação")
