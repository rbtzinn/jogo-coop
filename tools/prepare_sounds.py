#!/usr/bin/env python3
"""Recorta, mixa e nivela os efeitos sonoros baixados do Freesound (todos CC0) para WAV mono de 44,1 kHz.

Uso: python3 tools/prepare_sounds.py <pasta com os originais: 202230.mp3, 221091.mp3...>
Precisa de numpy, scipy e soundfile (pip) e do ffmpeg. Os números são os ids do Freesound
(https://freesound.org/s/<id>/); autores em CREDITOS.md.

Receita: nome -> (nível em dB, duração máxima em s, camadas). Camada: (id, início em s, atraso em s,
ganho em dB, semitons). O nível é o RMS do trecho de 50 ms mais forte, para todos soarem na altura planejada:
tiro e passos baixos (repetem o tempo todo), avisos do chefão no meio, dano e parry por cima.
"""
import os
import subprocess
import sys

import numpy as np
import soundfile as sf

RATE = 44100
PLAYER = "core/audio/sounds"
MAESTRO = "bosses/rust_maestro/sounds"
RECIPES = {
	PLAYER: {
		"shoot_cork": (-29, 0.14, [(221091, 0.02, 0, 0, 0)]),
		"shoot_confetti": (-27, 0.2, [(506545, 0, 0, 0, -3), (582895, 0.02, 0, -6, 4)]),
		"shoot_club": (-25, 0.3, [(786514, 0, 0, 0, 0)]),
		"shoot_bubble": (-28, 0.14, [(447910, 0, 0, 0, 3)]),
		"shoot_ex": (-15, 0.5, [(186950, 0.05, 0, 0, -3), (202230, 0.18, 0, 0, -5)]),
		"hit_boss": (-26, 0.2, [(362506, 0.02, 0, 0, 2), (784157, 0, 0, -8, 5)]),
		"hit_weak": (-20, 0.4, [(784157, 0, 0, -4, 7), (732950, 0.15, 0, 2, 0)]),
		"jump": (-24, 0.3, [(618961, 0, 0, 0, 3)]),
		"land": (-26, 0.15, [(496187, 0.05, 0, 0, -2)]),
		"dash": (-22, 0.35, [(427823, 0.12, 0, 0, 2)]),
		"hurt": (-13, 0.7, [(411693, 0, 0, 0, -2), (157544, 0.2, 0, -8, -3)]),
		"shield": (-17, 0.65, [(188039, 0.02, 0, 0, 0)]),
		"parry": (-15, 1.1, [(373369, 0, 0, 0, 0), (373369, 0, 0.07, 0, 7), (696198, 0, 0, -9, 0)]),
		"grand": (-13, 1.8, [(265179, 0.5, 0, -3, 0), (264532, 0, 0.72, 2, 0)]),
		"downed": (-17, 1.15, [(497093, 0, 0, 0, 0)]),
		"revive": (-17, 1.2, [(878616, 0, 0, 0, 0)]),
		"victory": (-15, 2.6, [(878609, 0, 0, 0, 0)]),
		"applause": (-20, 7.0, [(637159, 0.9, 0, 0, 0), (432333, 0, 0, -4, 0)]),
		"defeat": (-17, 4.6, [(175409, 0.25, 0, 0, 0)]),
	},
	MAESTRO: {
		"tuning": (-21, 9.0, [(677124, 8.0, 0, 0, 0)]),
		"tap": (-19, 0.2, [(218460, 0, 0, 0, 4)]),
		"tick": (-21, 0.15, [(53403, 0, 0, 0, 0)]),
		"note_low": (-15, 0.6, [(374248, 0, 0, 0, 0)]),
		"note_mid": (-18, 0.4, [(374000, 0, 0, 0, 7)]),
		"note_high": (-20, 0.45, [(374125, 0, 0, 0, 0)]),
		"note_parry": (-20, 0.9, [(373369, 0, 0, 0, -1)]),
		"baton": (-15, 0.6, [(352719, 0.08, 0, 0, 0), (157544, 0.18, 0.02, 0, 0)]),
		"ratchet": (-21, 0.3, [(193058, 0.07, 0, 0, 0)]),
		"swing": (-19, 0.45, [(719637, 0.02, 0, 0, -7)]),
		"steam": (-22, 1.2, [(479296, 0.6, 0, 0, 0)]),
		"organ_low": (-15, 1.0, [(441062, 0, 0, 0, -7), (396027, 0, 0, -6, 0)]),
		"fall": (-21, 1.17, [(497093, 0, 0, 0, 0)]),
		"piano": (-15, 0.8, [(190821, 0, 0, 0, -5), (411693, 0, 0, -8, -4)]),
		"pipe": (-14, 1.0, [(244983, 0, 0, 0, 0), (441062, 0, 0, -4, 0), (90143, 0, 0, -10, 0)]),
		"music_box": (-19, 0.9, [(732943, 0.15, 0, 0, 5)]),
		"roll": (-15, 2.6, [(578574, 0, 0, 0, 0)]),
		"crash": (-14, 2.0, [(264532, 0, 0, 0, 0), (373932, 0, 0, 0, 0)]),
		"break_down": (-13, 2.4, [(340582, 0, 0, 0, -4), (846887, 0.4, 0.15, 0, 0), (159399, 0, 0.3, -6, -5)]),
	},
}


def load(folder, sound_id, semitones):
	"""Original em mono; mudar os semitons muda também a duração (como tocar o disco mais rápido)."""
	raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(folder, "%d.mp3" % sound_id), "-ac", "1",
		"-af", "asetrate=%d*%f,aresample=%d" % (RATE, 2 ** (semitones / 12), RATE) if semitones else "anull",
		"-ar", str(RATE), "-f", "f32le", "-"], check=True, capture_output=True).stdout
	return np.frombuffer(raw, np.float32).astype(np.float64)


def loudest(data):
	size = int(0.05 * RATE)
	power = np.convolve(data ** 2, np.ones(size) / size, "same" if len(data) >= size else "full")
	return np.sqrt(power.max())


def build(folder, level, length, layers):
	out = np.zeros(int(length * RATE))
	for sound_id, start, delay, gain, semitones in layers:
		data = load(folder, sound_id, semitones)
		# O início é medido no original; com outra afinação ele anda junto.
		data = data[int(start / 2 ** (semitones / 12) * RATE):]
		data = data / max(loudest(data), 1e-6) * 10 ** (gain / 20)
		at = int(delay * RATE)
		data = data[:max(len(out) - at, 0)]
		out[at:at + len(data)] += data
	out *= 10 ** (level / 20) / loudest(out)
	# Sem estalo no começo nem corte seco no fim.
	fade_in, fade_out = int(0.002 * RATE), int(min(0.25 * length, 0.3) * RATE)
	out[:fade_in] *= np.linspace(0, 1, fade_in)
	out[-fade_out:] *= np.linspace(1, 0, fade_out) ** 1.5
	peak = np.abs(out).max()
	if peak > 0.89:
		out = np.tanh(out / peak * 1.2) / np.tanh(1.2) * 0.89
	return out


for target, recipes in RECIPES.items():
	os.makedirs(target, exist_ok=True)
	for name, recipe in recipes.items():
		data = build(sys.argv[1], *recipe)
		sf.write(os.path.join(target, name + ".wav"), data, RATE, subtype="PCM_16")
		print("%-15s %.2fs pico %.2f" % (name, len(data) / RATE, np.abs(data).max()))
