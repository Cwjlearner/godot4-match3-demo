extends Node

## 音效管理器：运行时合成 Chip-tone 风格短音效（无外部素材）。
## 订阅 EventBus.sfx_requested，使用对象池并发播放，避免切断连锁音。

const MIX_RATE := 22050
## 正式落地音效（素材包提供）；其余音效暂无正式资源，先用合成音占位
const LAND_SFX: AudioStreamOggVorbis = preload("res://assets/audio/tile-land.ogg")
## 背景音乐：程序化生成的轻快和弦琶音循环（C - G - Am - F），无需外部素材
const BGM_VOLUME_DB := -14.0
const _BGM_CHORDS: Array = [
	[48, 55, 60, 64, 67],  # C
	[43, 50, 55, 59, 62],  # G
	[45, 52, 57, 60, 64],  # Am
	[41, 48, 53, 57, 60],  # F
]
const _BGM_ARP: Array[int] = [1, 2, 3, 4, 3, 2]

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	# 整体偏低音、圆润（避免尖锐感）
	_register(&"click", _make_tone([480.0], [0.05], 0.32))
	_register(&"swap", _make_tone([380.0, 560.0], [0.06, 0.06], 0.38))
	_register(&"swap_fail", _make_tone([110.0], [0.18], 0.38))
	_register(&"match", _make_tone([620.0], [0.09], 0.32))
	_register(&"special", _make_tone([90.0, 50.0], [0.20, 0.20], 0.55))
	_register(&"task", _make_tone([620.0, 830.0], [0.09, 0.14], 0.46))
	_register(&"win", _make_tone([392.0, 494.0, 587.0, 784.0], [0.12, 0.12, 0.12, 0.40], 0.46))
	_register(&"land", LAND_SFX)
	# TODO: 素材包暂无 click/swap/match/special/task/win 的正式音效，
	#       拿到后在此用 preload 替换对应合成音（如 _register(&"match", preload(...))）。
	for i in 6:
		var player := AudioStreamPlayer.new()
		player.volume_db = -6.0
		add_child(player)
		_players.append(player)
	EventBus.sfx_requested.connect(_on_sfx_requested)
	_setup_bgm()


func _register(sfx_id: StringName, stream: AudioStream) -> void:
	_streams[sfx_id] = stream


func _on_sfx_requested(sfx_id: StringName, pitch: float = 1.0) -> void:
	if not _streams.has(sfx_id):
		return
	for player in _players:
		if not player.playing:
			player.stream = _streams[sfx_id]
			# 轻微随机音高 + 调用方指定变调（连锁递增/按行变调/按类型变调），避免音效单调
			player.pitch_scale = pitch * randf_range(0.97, 1.03)
			player.play()
			return


## 背景音乐：独立播放器循环播放程序化 BGM
func _setup_bgm() -> void:
	var music_player := AudioStreamPlayer.new()
	music_player.volume_db = BGM_VOLUME_DB
	music_player.stream = _make_bgm_loop()
	add_child(music_player)
	music_player.play()


func _make_bgm_loop() -> AudioStreamWAV:
	var bytes := PackedByteArray()
	var eighth := 0.28  # 约 107 BPM 的八分音符
	for chord in _BGM_CHORDS:
		var chord_arr: Array = chord
		# 低音两拍
		_append_note(bytes, _midi_freq(chord_arr[0]), eighth * 2.0, 0.26)
		# 琶音六连八分音符
		for i in 6:
			var note_idx: int = _BGM_ARP[i % _BGM_ARP.size()]
			_append_note(bytes, _midi_freq(chord_arr[note_idx]), eighth, 0.2)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(round(bytes.size() / 2.0))
	stream.data = bytes
	return stream


func _midi_freq(midi: int) -> float:
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)


## 追加一个带短起音/衰减包络的单音
func _append_note(bytes: PackedByteArray, freq: float, duration: float, volume: float) -> void:
	var count := int(round(duration * MIX_RATE))
	var phase := 0.0
	var phase_delta := TAU * freq / MIX_RATE
	var attack := int(round(0.004 * MIX_RATE))
	var release := int(round(0.05 * MIX_RATE))
	for s in count:
		var env := 1.0
		if s < attack:
			env = float(s) / float(attack)
		var release_start := count - release
		if s > release_start:
			env *= 1.0 - float(s - release_start) / float(release)
		var v := sin(phase) * volume * env
		phase += phase_delta
		var sample := int(clampf(v, -1.0, 1.0) * 32767.0)
		bytes.append(sample & 0xFF)
		bytes.append((sample >> 8) & 0xFF)


## 生成 16-bit 单声道 PCM，支持多频音（频率数组）拼成一段音效
func _make_tone(frequencies: Array[float], durations: Array[float], volume: float) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	for i in frequencies.size():
		var freq: float = frequencies[i]
		var dur: float = durations[i]
		var count := int(round(dur * MIX_RATE))
		var phase := 0.0
		var phase_delta := TAU * freq / MIX_RATE
		var attack := int(round(0.01 * MIX_RATE))
		var release_start := count - int(round(0.05 * MIX_RATE))
		for s in count:
			var env := 1.0
			if s < attack:
				env = float(s) / float(attack)
			elif s > release_start:
				env = 1.0 - float(s - release_start) / float(count - release_start)
			var v := sin(phase) * volume * env
			phase += phase_delta
			var sample := int(clampf(v, -1.0, 1.0) * 32767.0)
			bytes.append(sample & 0xFF)
			bytes.append((sample >> 8) & 0xFF)
		if i < frequencies.size() - 1:
			_append_silence(bytes, 0.008)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	return stream


func _append_silence(bytes: PackedByteArray, seconds: float) -> void:
	var count := int(round(seconds * MIX_RATE))
	for i in count:
		bytes.append(0)
		bytes.append(0)
