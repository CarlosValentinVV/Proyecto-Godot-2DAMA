extends Node
## Efectos de sonido sintetizados por código (sin archivos de audio externos).
## Cada sonido se genera una vez como AudioStreamWAV de 16 bits.

const RATE := 22050

var _streams := {}


func _ready() -> void:
	_streams["alert"] = _make([[988.0, 0.07], [1319.0, 0.22]], 0.35, "square")
	_streams["suspicious"] = _make([[660.0, 0.12], [520.0, 0.12]], 0.2, "sine")
	_streams["knock"] = _make([[180.0, 0.05], [0.0, 0.06], [180.0, 0.05]], 0.5, "noise_low")
	_streams["shot"] = _make([[0.0, 0.12]], 0.35, "noise")
	_streams["hit"] = _make([[140.0, 0.1]], 0.4, "square")
	_streams["takedown"] = _make([[220.0, 0.06], [110.0, 0.12]], 0.45, "square")
	_streams["pickup"] = _make([[784.0, 0.08], [1047.0, 0.08], [1568.0, 0.16]], 0.3, "sine")
	_streams["door"] = _make([[300.0, 0.15], [450.0, 0.2]], 0.3, "sine")
	_streams["evasion"] = _make([[523.0, 0.15], [440.0, 0.25]], 0.25, "sine")
	_streams["clear"] = _make([[523.0, 0.12], [659.0, 0.12], [784.0, 0.3]], 0.25, "sine")
	_streams["fail"] = _make([[392.0, 0.25], [311.0, 0.25], [196.0, 0.6]], 0.3, "square")
	# Pasos: golpe grave corto (andar), más fuerte y seco (correr), roce suave (arrastrarse).
	_streams["step"] = _make([[95.0, 0.07]], 0.55, "thump")
	_streams["step_run"] = _make([[120.0, 0.08]], 0.75, "thump")
	_streams["crawl"] = _make([[1.0, 0.22]], 0.45, "rustle")


## segments: lista de [frecuencia, duración]. Frecuencia 0 = silencio (o ruido en "noise").
func _make(segments: Array, volume: float, wave: String) -> AudioStreamWAV:
	var data := PackedByteArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var low := 0.0
	for seg in segments:
		var freq: float = seg[0]
		var count := int(RATE * float(seg[1]))
		var start := data.size()
		data.resize(start + count * 2)
		for i in count:
			var t := float(i) / RATE
			var env := 1.0 - float(i) / count
			var s := 0.0
			match wave:
				"square":
					s = 1.0 if sin(TAU * freq * t) >= 0.0 else -1.0
					if freq == 0.0:
						s = 0.0
				"sine":
					s = sin(TAU * freq * t)
				"noise":
					s = rng.randf_range(-1.0, 1.0) * env * env
				"noise_low":
					low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.15)
					s = 0.0 if freq == 0.0 else low * 3.0
				"thump":
					# Tono grave que cae rápido + un poco de ruido de suela.
					low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.3)
					s = sin(TAU * freq * t * (1.0 - 0.4 * t / float(seg[1]))) * pow(env, 3.0) + low * 1.5 * pow(env, 6.0)
				"rustle":
					# Ruido filtrado con envolvente que sube y baja (tela contra el suelo).
					low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.08)
					s = low * 4.0 * sin(PI * float(i) / count)
			var v := int(clampf(s * volume * (0.4 + 0.6 * env), -1.0, 1.0) * 32767.0)
			data.encode_s16(start + i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


func play(sound_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _streams.has(sound_name):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _streams[sound_name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
