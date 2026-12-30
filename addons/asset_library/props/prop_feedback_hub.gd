class_name PropFeedbackHub
extends Node3D
## Eight pooled synthetic impact voices, no audio asset/download dependency.
## Disable audio when the host game provides its own effects. Local RNG only.
@export var audio_enabled := true
@export var hit_dust_enabled := true
var voices: Array[AudioStreamPlayer3D] = []
var played := 0
var _next := 0
var _last: Dictionary = {}
var _streams: Dictionary = {}

func _ready() -> void:
	for i in 8:
		var voice := AudioStreamPlayer3D.new()
		voice.max_distance = 22.0
		voice.volume_db = -15.0
		add_child(voice)
		voices.append(voice)
	for material in ["generic", "glass", "ceramic", "metal", "plastic", "cardboard"]:
		_streams[material] = _tone(material)

func watch(body: PropReactiveBody) -> void:
	if not body.feedback.is_connected(on_feedback):
		body.feedback.connect(on_feedback)

func on_feedback(event: Dictionary) -> void:
	if not is_inside_tree():
		return
	var point: Vector3 = event.get("point", global_position)
	if not point.is_finite():
		return
	var key := str(event.get("kind", ""))
	var now := Time.get_ticks_msec()
	if event.get("effect", "hit") != "break" and now - int(_last.get(key, -1000)) < 80:
		return
	_last[key] = now
	if hit_dust_enabled and event.get("source", "") == "bullet" and event.get("effect", "") != "break":
		PropDust.burst(self, point, Color(0.7, 0.68, 0.62), 0.04, 0.25)
	if audio_enabled and not voices.is_empty():
		var voice := voices[_next]
		_next = (_next + 1) % voices.size()
		voice.stop()
		voice.global_position = point
		voice.stream = _streams.get(event.get("material", "generic"), _streams.generic)
		voice.pitch_scale = 0.8 if event.get("effect", "") == "break" else 1.0
		voice.play()
		played += 1

func _tone(material: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31921
	var freq := {"glass": 2200.0, "ceramic": 1300.0, "metal": 800.0, "plastic": 230.0, "cardboard": 100.0}.get(material, 330.0)
	var bytes := PackedByteArray()
	for i in 4410:
		var t := float(i) / 22050.0
		var value := (sin(TAU * float(freq) * t) * 0.4 + rng.randf_range(-0.2, 0.2)) * exp(-t * 32.0)
		var sample := int(clampf(value, -1.0, 1.0) * 32767.0)
		bytes.append(sample & 255)
		bytes.append((sample >> 8) & 255)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.data = bytes
	return stream
