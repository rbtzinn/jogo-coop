class_name MaestroCues
## Sons e tremores de cada ataque do Maestro, nos mesmos tempos da linha do tempo (maestro_attack.gd).
## Todo aviso tem som próprio: batidinhas da batuta na estante (pauta e batutada), catraca (metrônomo), vapor
## (ondas e tubos) e apito caindo (colcheias).
## Na pauta o som diz a altura da nota: tuba = chão, trombone = meio, trompete = alta, sininho = parry.

const B := RustMaestroBoss.BEAT
const LANE_SOUNDS := [&"note_low", &"note_mid", &"note_high"]
## As notas foram gravadas em fá: semitons até o tom da música de cada fase (lá menor, lá menor, si menor).
## Trocou a música, mudar aqui.
const KEYS := [4.0, 4.0, -6.0]
## Caixinha de música gravada em dó: semitons até o fá das notas.
const MUSIC_BOX_TO_F := 5.0
const MUSIC_BOX_TUNE := [0.0, 3.0, 7.0, 12.0, 7.0, 3.0]


static func fill(cues: AttackCues, attack: Node) -> void:
	cues.clear()
	var key: float = KEYS[attack.boss.phase]
	match attack.pattern:
		attack.Pattern.STAFF:
			_staff(cues, attack.notes, key)
		attack.Pattern.BATON:
			_baton(cues, [2, 5])
		attack.Pattern.METRONOME:
			_metronome(cues)
		attack.Pattern.WAVES:
			_waves(cues, 0.0, [2, 4, 6], key)
		attack.Pattern.EIGHTHS:
			_eighths(cues, 0.0)
		attack.Pattern.PIPES:
			_pipes(cues, key)
		attack.Pattern.STAFF_WAVES:
			_staff(cues, attack.notes, key)
			_waves(cues, B, [2, 5], key)
		attack.Pattern.STAFF_EIGHTHS:
			_staff(cues, attack.notes, key)
			_eighths(cues, B)
		attack.Pattern.BATON_WAVES:
			_baton(cues, [2, 6])
			_waves(cues, B, [3, 7], key)
		attack.Pattern.INTRO_ORGAN:
			cues.sound(0.0, &"steam", 3.0)
			cues.sound(0.0, &"organ_low", 3.0, key)
			cues.sound(2 * B, &"organ_low", 3.0, key + 3.0)
			cues.shake(0.0, 9.0, 0.7)
			cues.shake(2 * B, 9.0, 0.7)
		attack.Pattern.INTRO_FINALE:
			cues.sound(0.0, &"roll")
			cues.shake(0.0, 6.0, 0.5)
			cues.shake(3 * B, 10.0, 0.8)
	if attack.bows():
		_bow(cues, attack.BEATS[attack.pattern] * B, key)
	cues.sort()


static func _staff(cues: AttackCues, notes: Array, key: float) -> void:
	for i in 3:
		cues.sound(i * 0.5 * B, &"tap")
	for note: Array in notes:
		cues.sound(note[0] * B, LANE_SOUNDS[note[1]], -5.0 if note[2] else 0.0, key)
		if note[2]:
			cues.sound(note[0] * B, &"note_parry", 0.0, key)


static func _baton(cues: AttackCues, strikes: Array) -> void:
	for beat: int in strikes:
		cues.sound((beat - 1.5) * B, &"tap")
		cues.sound((beat - 1.0) * B, &"tap", 0.0, 3.0)
		cues.sound(beat * B, &"baton")
		cues.shake(beat * B, 6.0, 0.22)


static func _metronome(cues: AttackCues) -> void:
	for i in 8:
		cues.sound(i * 0.25 * B, &"ratchet", -2.0, i * 0.5)
	for beat in range(2, 9):
		cues.sound(beat * B, &"tick", 0.0, 0.0 if beat % 2 == 0 else -5.0)
	# O peso cruza o meio do palco nestes tempos; o sopro começa um pouco antes.
	for beat: float in [3.5, 6.5]:
		cues.sound(beat * B - 0.1, &"swing")


static func _waves(cues: AttackCues, start: float, beats: Array, key: float) -> void:
	cues.sound(start, &"steam")
	for beat: int in beats:
		cues.sound(start + beat * B, &"organ_low", 0.0, key)
		cues.shake(start + beat * B, 4.0, 0.25)


static func _eighths(cues: AttackCues, start: float) -> void:
	for k in 3:
		var land := start + (2 * k + 2) * B
		cues.sound(land - 2 * B, &"fall")
		cues.sound(land, &"piano")
		cues.shake(land, 6.0, 0.22)


static func _pipes(cues: AttackCues, key: float) -> void:
	for r in 2:
		cues.sound(r * 3 * B, &"steam")
		cues.sound((r * 3 + 2) * B, &"pipe", 0.0, key)
		cues.shake((r * 3 + 2) * B, 9.0, 0.35)


## Reverência: a caixa de música toca sozinha enquanto está aberta.
static func _bow(cues: AttackCues, start: float, key: float) -> void:
	for i in MUSIC_BOX_TUNE.size():
		cues.sound(start + (i + 1) * 0.5 * B, &"music_box", 0.0, MUSIC_BOX_TUNE[i] + key + MUSIC_BOX_TO_F)
