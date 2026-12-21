class_name GameAudio
extends Node
## Builds every sound effect and the background music in code.
## No audio files are shipped with the game.

const RATE := 22050

var sound_on: bool = true

var _music: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sd: Dictionary = {}
var _next := 0


func _ready() -> void:
	_build_all()
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.stream = _sd["music"]
	_music.volume_db = -13.0
	add_child(_music)
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.name = "Sfx%d" % i
		add_child(p)
		_sfx_pool.append(p)


func start_music() -> void:
	if sound_on and not _music.playing:
		_music.play()


func set_sound(on: bool) -> void:
	sound_on = on
	if not _music:
		return
	if on:
		_music.play()
	else:
		_music.stop()


func play(sfx_name: String, volume_db: float = -7.0) -> void:
	if not sound_on:
		return
	if not _sd.has(sfx_name):
		return
	if _sfx_pool.is_empty():
		return
	var p: AudioStreamPlayer = _sfx_pool[_next]
	_next = (_next + 1) % _sfx_pool.size()
	p.stream = _sd[sfx_name]
	p.volume_db = volume_db
	p.play()


# ---------------------------------------------------------------------------
# Sample synthesis
# ---------------------------------------------------------------------------

func _note(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


func _osc(wave: String, phase: float) -> float:
	var ph: float = phase - floorf(phase)
	match wave:
		"triangle":
			return 4.0 * absf(ph - 0.5) - 1.0
		"square":
			return 1.0 if ph < 0.5 else -1.0
		"soft_square":
			return 0.6 if ph < 0.5 else -0.6
		_:
			return sin(TAU * ph)


func _tone(midi: float, dur: float, wave: String = "sine", vol: float = 0.5, attack: float = 0.008, decay: float = 1.6) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var f := _note(midi)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += f / RATE
		var env := 1.0
		if t < attack:
			env = t / attack
		env *= pow(1.0 - float(i) / float(n), decay)
		out[i] = _osc(wave, phase) * vol * env
	return out


func _chirp(m0: float, m1: float, dur: float, wave: String = "sine", vol: float = 0.5, decay: float = 1.2) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var f0 := _note(m0)
	var f1 := _note(m1)
	var phase := 0.0
	for i in n:
		var k := float(i) / float(n)
		phase += lerpf(f0, f1, k) / RATE
		var env := pow(1.0 - k, decay)
		if i < 60:
			env *= float(i) / 60.0
		out[i] = _osc(wave, phase) * vol * env
	return out


func _mix(dst: PackedFloat32Array, src: PackedFloat32Array, at_sec: float, gain: float = 1.0) -> PackedFloat32Array:
	var start := int(at_sec * RATE)
	var need := start + src.size()
	if dst.size() < need:
		dst.resize(need)
	for i in src.size():
		dst[start + i] += src[i] * gain
	return dst


func _finish(buf: PackedFloat32Array, length_sec: float = 0.0, loop: bool = false, gain: float = 1.0) -> AudioStreamWAV:
	var n := buf.size()
	if length_sec > 0.0:
		n = int(length_sec * RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var v := 0.0
		if i < buf.size():
			v = buf[i] * gain
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


func _build_all() -> void:
	# --- small interface and battle sounds -------------------------------
	_sd["tap"] = _finish(_chirp(76, 79, 0.05, "sine", 0.35, 1.5), 0.0, false, 0.8)

	var b := PackedFloat32Array()
	b = _mix(b, _tone(67, 0.08, "triangle", 0.45, 0.004, 1.0), 0.0)
	b = _mix(b, _tone(72, 0.12, "triangle", 0.45, 0.004, 1.4), 0.07)
	_sd["build"] = _finish(b, 0.0, false, 0.75)

	b = PackedFloat32Array()
	b = _mix(b, _tone(72, 0.1, "triangle", 0.4, 0.004, 1.0), 0.0)
	b = _mix(b, _tone(76, 0.1, "triangle", 0.4, 0.004, 1.0), 0.08)
	b = _mix(b, _tone(79, 0.1, "triangle", 0.4, 0.004, 1.0), 0.16)
	b = _mix(b, _tone(84, 0.24, "triangle", 0.42, 0.004, 1.3), 0.24)
	_sd["upgrade"] = _finish(b, 0.0, false, 0.75)

	b = PackedFloat32Array()
	b = _mix(b, _tone(79, 0.08, "triangle", 0.4, 0.004, 1.0), 0.0)
	b = _mix(b, _tone(72, 0.14, "triangle", 0.4, 0.004, 1.4), 0.07)
	_sd["sell"] = _finish(b, 0.0, false, 0.7)

	b = PackedFloat32Array()
	b = _mix(b, _tone(88, 0.05, "square", 0.22, 0.002, 1.0), 0.0)
	b = _mix(b, _tone(93, 0.1, "square", 0.22, 0.002, 1.6), 0.05)
	_sd["coin"] = _finish(b, 0.0, false, 0.55)

	_sd["shoot_archer"] = _finish(_chirp(84, 91, 0.07, "soft_square", 0.32, 1.6), 0.0, false, 0.55)
	_sd["shoot_frost"] = _finish(_chirp(96, 88, 0.16, "sine", 0.4, 1.4), 0.0, false, 0.6)
	_sd["shoot_stone"] = _finish(_chirp(45, 33, 0.18, "triangle", 0.7, 1.2), 0.0, false, 0.8)

	_sd["hit"] = _finish(_chirp(70, 60, 0.07, "sine", 0.35, 1.5), 0.0, false, 0.6)

	b = PackedFloat32Array()
	b = _mix(b, _chirp(76, 64, 0.12, "triangle", 0.5, 1.5), 0.0)
	b = _mix(b, _chirp(64, 52, 0.1, "triangle", 0.3, 1.5), 0.06)
	_sd["poof"] = _finish(b, 0.0, false, 0.55)

	b = PackedFloat32Array()
	b = _mix(b, _chirp(48, 36, 0.22, "triangle", 0.6, 0.9), 0.0)
	b = _mix(b, _chirp(55, 40, 0.25, "soft_square", 0.2, 1.4), 0.02)
	_sd["castle_hit"] = _finish(b, 0.0, false, 0.8)

	b = PackedFloat32Array()
	b = _mix(b, _tone(62, 0.35, "triangle", 0.4, 0.03, 0.7), 0.0)
	b = _mix(b, _tone(67, 0.35, "triangle", 0.4, 0.03, 0.7), 0.16)
	b = _mix(b, _tone(74, 0.55, "triangle", 0.42, 0.03, 1.0), 0.32)
	_sd["wave"] = _finish(b, 0.0, false, 0.7)

	b = PackedFloat32Array()
	b = _mix(b, _tone(62, 0.45, "triangle", 0.4, 0.02, 1.4), 0.0)
	b = _mix(b, _tone(60, 0.45, "triangle", 0.4, 0.02, 1.4), 0.26)
	b = _mix(b, _tone(57, 0.9, "triangle", 0.42, 0.02, 1.3), 0.52)
	_sd["lose"] = _finish(b, 0.0, false, 0.7)

	b = PackedFloat32Array()
	b = _mix(b, _tone(72, 0.16, "triangle", 0.42, 0.01, 1.0), 0.0)
	b = _mix(b, _tone(76, 0.16, "triangle", 0.42, 0.01, 1.0), 0.14)
	b = _mix(b, _tone(79, 0.16, "triangle", 0.42, 0.01, 1.0), 0.28)
	b = _mix(b, _tone(84, 0.3, "triangle", 0.45, 0.01, 1.0), 0.42)
	b = _mix(b, _tone(79, 0.16, "triangle", 0.38, 0.01, 1.0), 0.7)
	b = _mix(b, _tone(84, 0.7, "triangle", 0.45, 0.01, 1.0), 0.84)
	b = _mix(b, _tone(76, 0.5, "sine", 0.3, 0.02, 1.0), 0.84)
	b = _mix(b, _tone(48, 0.9, "sine", 0.35, 0.02, 1.0), 0.84)
	_sd["win"] = _finish(b, 0.0, false, 0.8)

	# --- background music: gentle 8 second loop in C major ----------------
	var beat := 0.5
	var loop_len := 16.0 * beat
	b = PackedFloat32Array()
	b.resize(int(loop_len * RATE))
	# melody (soft triangle)
	var melody := [
		[72, 0.0, 1.0], [76, 1.0, 0.5], [76, 1.5, 0.5], [74, 2.0, 1.0], [72, 3.0, 0.5], [74, 3.5, 0.5],
		[76, 4.0, 1.0], [79, 5.0, 1.0], [76, 6.0, 1.0], [72, 7.0, 1.0],
		[69, 8.0, 1.0], [72, 9.0, 0.5], [72, 9.5, 0.5], [74, 10.0, 1.0], [76, 11.0, 1.0],
		[74, 12.0, 1.0], [72, 13.0, 0.5], [69, 13.5, 0.5], [67, 14.0, 2.0],
	]
	for m in melody:
		b = _mix(b, _tone(m[0], m[2] * beat * 1.15, "triangle", 0.2, 0.02, 1.2), m[1] * beat)
	# bass (sine)
	var bass := [
		[48, 0.0, 1.8], [43, 2.0, 1.8], [45, 4.0, 1.8], [43, 6.0, 1.8],
		[48, 8.0, 1.8], [43, 10.0, 1.8], [45, 12.0, 1.8], [43, 14.0, 1.8],
	]
	for m in bass:
		b = _mix(b, _tone(m[0], m[2] * beat, "sine", 0.26, 0.03, 0.8), m[1] * beat)
	# soft arpeggio layer (short plucks every half beat)
	var arps := [
		[60, 64, 67, 72, 67, 64, 67, 64],
		[55, 59, 62, 67, 62, 59, 62, 59],
		[57, 60, 64, 69, 64, 60, 64, 60],
		[55, 59, 62, 67, 62, 59, 62, 59],
	]
	for bar in 4:
		for step in 16:
			var note: int = arps[bar][step % 8]
			b = _mix(b, _tone(note + 12, 0.22, "triangle", 0.07, 0.004, 2.4), (bar * 4.0 + step * 0.25) * beat)
	_sd["music"] = _finish(b, loop_len, true, 0.9)
