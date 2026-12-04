extends Node
## Звуки и новогодняя музыка. Всё синтезируется кодом при запуске — файлы не нужны.
## Звуки: выстрел, пушка, взрыв, ракета, подарок, монеты, колокольчики саней,
## салют, щелчок кнопки, победа, поражение.
## Музыка: «Jingle Bells» (народная мелодия 1857 года) звоном музыкальной шкатулки.

const RATE := 22050
const BEAT := 0.36  # длительность одной доли в музыке, секунды

var sounds: Dictionary = {}
var players: Array = []
var music_players: Array = []
var last_play: Dictionary = {}
var sound_on := true
var music_on := true
var tone: AudioStreamWAV
var song: Array = []  # события музыки: [время, полутоны от «до», громкость]
var song_len := 0.0
var mus_t := 0.0
var mus_i := 0
var mus_next := 0
var rng := RandomNumberGenerator.new()

const MIN_GAP := {"shot": 0.05, "cannon": 0.08, "boom": 0.08, "rocket": 0.1, "pop": 0.06}


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	for i in 5:
		var p := AudioStreamPlayer.new()
		add_child(p)
		music_players.append(p)
	_make_sounds()
	_make_song()


# ---------------------------------------------------------------- синтез

func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func _noise(dur: float, decay: float, smooth: float, attack: float = 0.0) -> PackedFloat32Array:
	# Шум с затуханием; smooth (0..1) — чем меньше, тем глуше звук.
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		y += (rng.randf_range(-1.0, 1.0) - y) * smooth
		var env := exp(-t * decay)
		if attack > 0.0 and t < attack:
			env *= t / attack
		out[i] = y * env
	return out


func _tone(f0: float, f1: float, dur: float, decay: float, harm: float = 0.0) -> PackedFloat32Array:
	# Тон, плавно меняющий частоту от f0 к f1, с затуханием и обертоном.
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / dur)
		ph += TAU * f / RATE
		out[i] = (sin(ph) + harm * sin(ph * 2.0)) * exp(-t * decay) / (1.0 + harm)
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array, kb: float, offset: float = 0.0) -> PackedFloat32Array:
	var off := int(offset * RATE)
	var n := maxi(a.size(), b.size() + off)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := 0.0
		if i < a.size():
			v += a[i]
		if i >= off and i - off < b.size():
			v += b[i - off] * kb
		out[i] = v
	return out


func _make_sounds() -> void:
	rng.seed = 12345
	sounds["shot"] = _wav(_mix(_noise(0.07, 55.0, 0.6), _tone(900.0, 300.0, 0.04, 60.0), 0.3))
	sounds["cannon"] = _wav(_mix(_tone(140.0, 40.0, 0.45, 7.0), _noise(0.4, 12.0, 0.25), 0.8))
	sounds["boom"] = _wav(_mix(_noise(0.8, 4.5, 0.09), _noise(0.12, 30.0, 0.7), 0.6))
	sounds["rocket"] = _wav(_noise(0.5, 4.0, 0.35, 0.12))
	var gift := _tone(880.0, 880.0, 0.35, 7.0, 0.3)
	gift = _mix(gift, _tone(1175.0, 1175.0, 0.35, 7.0, 0.3), 1.0, 0.08)
	gift = _mix(gift, _tone(1568.0, 1568.0, 0.45, 6.0, 0.3), 1.0, 0.16)
	sounds["gift"] = _wav(gift)
	sounds["coin"] = _wav(_mix(_tone(988.0, 988.0, 0.08, 20.0, 0.5), _tone(1319.0, 1319.0, 0.3, 9.0, 0.5), 1.0, 0.07))
	sounds["click"] = _wav(_tone(1400.0, 1000.0, 0.04, 70.0))
	var bells := PackedFloat32Array()
	for k in 6:
		var b := _tone(2600.0 + k * 180.0, 2600.0 + k * 180.0, 0.25, 14.0, 0.4)
		bells = _mix(bells, b, 0.6, k * 0.12)
	sounds["bells"] = _wav(bells)
	sounds["pop"] = _wav(_mix(_noise(0.25, 16.0, 0.5), _tone(600.0, 200.0, 0.1, 30.0), 0.5))
	var win := PackedFloat32Array()
	var notes := [523.0, 659.0, 784.0, 1047.0]
	for k in notes.size():
		win = _mix(win, _tone(notes[k], notes[k], 0.5, 4.0, 0.3), 0.8, k * 0.14)
	sounds["win"] = _wav(win)
	var lose := PackedFloat32Array()
	var lnotes := [392.0, 330.0, 262.0]
	for k in lnotes.size():
		lose = _mix(lose, _tone(lnotes[k], lnotes[k] * 0.97, 0.5, 4.0, 0.2), 0.8, k * 0.22)
	sounds["lose"] = _wav(lose)
	# Нота музыкальной шкатулки («до» второй октавы) — из неё играется вся мелодия.
	var n := int(1.3 * RATE)
	var mb := PackedFloat32Array()
	mb.resize(n)
	var f := 523.25
	for i in n:
		var t := float(i) / RATE
		var ph := TAU * f * t
		mb[i] = (sin(ph) + 0.45 * sin(ph * 2.0) + 0.2 * sin(ph * 3.01)) * exp(-t * 3.2) * minf(1.0, t * 400.0) / 1.65
	tone = _wav(mb)


func _make_song() -> void:
	# «Jingle Bells», припев. Полутоны от «до»: до=0 ре=2 ми=4 фа=5 соль=7. Длительности в долях.
	var b1 := [[4, 1], [4, 1], [4, 2]]
	var b3 := [[4, 1], [7, 1], [0, 1.5], [2, 0.5]]
	var b4 := [[4, 4]]
	var b5 := [[5, 1], [5, 1], [5, 1.5], [5, 0.5]]
	var b6 := [[5, 1], [4, 1], [4, 1], [4, 0.5], [4, 0.5]]
	var b7 := [[4, 1], [2, 1], [2, 1], [4, 1]]
	var b8 := [[2, 2], [7, 2]]
	var b15 := [[7, 1], [7, 1], [5, 1], [2, 1]]
	var b16 := [[0, 4]]
	var bars := [b1, b1, b3, b4, b5, b6, b7, b8, b1, b1, b3, b4, b5, b6, b15, b16]
	var bass := [-24, -24, -24, -24, -19, -24, -22, -17, -24, -24, -24, -24, -19, -24, -17, -24]
	var t := 0.0
	for bi in bars.size():
		var bar: Array = bars[bi]
		song.append([t, int(bass[bi]), -20.0])
		song.append([t + 2.0 * BEAT, int(bass[bi]) + 7, -22.0])
		for note in bar:
			song.append([t, int(note[0]), -13.0])
			t += float(note[1]) * BEAT
	song_len = t + 2.0 * BEAT
	song.sort_custom(func(a, b): return float(a[0]) < float(b[0]))


# ---------------------------------------------------------------- воспроизведение

func play(name: String, volume_db: float = -6.0) -> void:
	if not sound_on or not sounds.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var gap := float(MIN_GAP.get(name, 0.0))
	if gap > 0.0 and now - float(last_play.get(name, -10.0)) < gap:
		return
	last_play[name] = now
	# Свободный плеер, иначе — тот, что играет дольше всех.
	var best: AudioStreamPlayer = players[0]
	for p in players:
		var ap: AudioStreamPlayer = p
		if not ap.playing:
			best = ap
			break
	best.stream = sounds[name]
	best.volume_db = volume_db
	best.pitch_scale = rng.randf_range(0.92, 1.08) if gap > 0.0 else 1.0
	best.play()


func set_music(on: bool) -> void:
	music_on = on
	if not on:
		for p in music_players:
			(p as AudioStreamPlayer).stop()


func _process(delta: float) -> void:
	if not music_on or song.is_empty():
		return
	mus_t += delta
	var guard := 0
	while guard < 16 and float(song[mus_i][0]) <= mus_t:
		guard += 1
		var ev: Array = song[mus_i]
		var p: AudioStreamPlayer = music_players[mus_next]
		mus_next = (mus_next + 1) % music_players.size()
		p.stream = tone
		p.pitch_scale = pow(2.0, float(ev[1]) / 12.0)
		p.volume_db = float(ev[2])
		p.play()
		mus_i += 1
		if mus_i >= song.size():
			mus_i = 0
			mus_t -= song_len
