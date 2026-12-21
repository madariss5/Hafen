class_name AudioBank
extends RefCounted

static func ensure() -> void:
	pass

static func stream(kind: String) -> AudioStream:
	var path := "res://assets/audio/%s.wav" % kind
	if ResourceLoader.exists(path):
		var s = load(path)
		if s is AudioStreamWAV:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		return s
	return null

static func _write_loop(path: String, kind: String) -> void:
	var rate := 22050
	var seconds := 1.2
	var frames := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var base := 72.0
	var harm := [1.0, 0.45, 0.22, 0.1]
	match kind:
		"i4t":
			base = 84.0
			harm = [1.0, 0.5, 0.28, 0.16]
		"v6":
			base = 64.0
			harm = [1.0, 0.62, 0.3, 0.12]
		"v8":
			base = 52.0
			harm = [1.0, 0.7, 0.38, 0.18]
		"diesel":
			base = 38.0
			harm = [1.0, 0.35, 0.55, 0.2]
	for i in range(frames):
		var t := float(i) / float(rate)
		var sample := 0.0
		for h in range(harm.size()):
			sample += sin(TAU * base * float(h + 1) * t) * harm[h]
		if kind == "diesel":
			sample += sin(TAU * 18.0 * t) * 0.25
		sample = clampf(sample * 0.28, -1.0, 1.0)
		var v := int(sample * 32767.0)
		data[i * 2] = v & 255
		data[i * 2 + 1] = (v >> 8) & 255
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = frames
	wav.save_to_wav(path)
