extends Node
## 程序化音效（Autoload: SfxManager）
## 无需外部素材：运行时合成 16bit PCM 波形，作为"有没有声音反馈"的兜底方案。
## 后续有真实音频素材时，只需替换 _sounds 里的资源即可。

const MIX_RATE := 22100
const BGM_MIX := 16000           ## 背景乐采样率（低一半，省内存也够用）
const BGM_BASE_DB := -18.0       ## 正常背景乐音量
const BGM_DUCK_DB := -30.0       ## 暂停/结算时压低（不静音，保留氛围）

var _players: Array[AudioStreamPlayer] = []
var _sounds: Dictionary = {}
var _cursor: int = 0
var _bgm: AudioStreamPlayer = null
var _bgm_ducked: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_players.append(p)

	_sounds["hit"] = _tone(520.0, 300.0, 0.09, 0.30, 1)
	_sounds["crit"] = _tone(820.0, 420.0, 0.13, 0.36, 1)
	_sounds["hurt"] = _tone(190.0, 90.0, 0.18, 0.40, 2)
	_sounds["attack"] = _tone(300.0, 470.0, 0.07, 0.20, 0)
	_sounds["shoot"] = _tone(700.0, 260.0, 0.10, 0.18, 0)
	_sounds["coin"] = _tone(880.0, 1330.0, 0.09, 0.24, 0)
	_sounds["buy"] = _tone(520.0, 1040.0, 0.16, 0.26, 0)
	_sounds["die"] = _tone(240.0, 60.0, 0.30, 0.34, 2)
	_sounds["wave"] = _tone(330.0, 660.0, 0.32, 0.30, 1)
	_sounds["ui"] = _tone(620.0, 640.0, 0.05, 0.18, 0)
	# v7.7 限时道具：两段上滑音，和金币（880→1330）区分开
	_sounds["pickup"] = _tone(660.0, 1180.0, 0.12, 0.26, 0)

	# 程序化背景乐：不随暂停停止（AudioStreamPlayer 默认不暂停），
	# 暂停时由 PauseManager 调 set_bgm_ducked(true) 压低音量
	# 调试/自动化时可用 `-- --no-bgm` 关掉（便于区分"退出时泄漏警告"是否来自 BGM）
	if not OS.get_cmdline_user_args().has("--no-bgm"):
		_bgm = AudioStreamPlayer.new()
		_bgm.name = "BGM"
		_bgm.process_mode = Node.PROCESS_MODE_ALWAYS
		_bgm.stream = _make_bgm()
		_bgm.volume_db = BGM_BASE_DB
		add_child(_bgm)
		_bgm.play()

## 播放音效：sound 为键名，pitch_variance 制造轻微差异避免机械感
func play(sound: String, pitch_variance: float = 0.08, volume_db: float = 0.0) -> void:
	if not _sounds.has(sound):
		return
	if _players.is_empty():
		return
	var p := _players[_cursor]
	_cursor = (_cursor + 1) % _players.size()
	p.stream = _sounds[sound]
	p.pitch_scale = 1.0 + randf_range(-pitch_variance, pitch_variance)
	p.volume_db = volume_db
	p.play()

## 合成一段带扫频与包络的单音
## wave_type: 0=正弦 1=方波 2=噪声
func _tone(f0: float, f1: float, duration: float, amp: float, wave_type: int) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var k := float(i) / float(count)
		var freq := lerpf(f0, f1, k)
		phase += TAU * freq / float(MIX_RATE)
		var s := 0.0
		match wave_type:
			1:
				s = 0.7 if sin(phase) >= 0.0 else -0.7
			2:
				s = randf_range(-1.0, 1.0)
			_:
				s = sin(phase)
		# 快起慢落包络，避免爆音
		var env := minf(1.0, k * 14.0) * pow(1.0 - k, 1.8)
		var v := int(clampf(s * env * amp, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav

# ============================================================
# 背景乐（程序化循环）
# ============================================================
## 暂停/结算时压低 BGM 音量（文档 6.5：不静音，只轻压，突出菜单）
func set_bgm_ducked(ducked: bool) -> void:
	_bgm_ducked = ducked
	if _bgm:
		_bgm.volume_db = BGM_DUCK_DB if ducked else BGM_BASE_DB

func is_bgm_ducked() -> bool:
	return _bgm_ducked

## 退出时主动停止播放并释放节点：避免强制退出（--quit-after / 关窗口）时
## AudioStreamWAV 与其 Playback 被 ObjectDB 记为泄漏（实测 `-- --no-bgm` 时无此警告）
func _exit_tree() -> void:
	if _bgm != null and is_instance_valid(_bgm):
		_bgm.stop()
		_bgm.stream = null
		_bgm.free()
		_bgm = null
	for p in _players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null

func bgm_volume_db() -> float:
	return _bgm.volume_db if _bgm else -80.0

## 4 小节 Am-F-C-G 循环：低音铺底 + 8 分音符琶音
func _make_bgm() -> AudioStreamWAV:
	var bpm := 112.0
	var beat := 60.0 / bpm
	var bar := beat * 4.0
	var chords := [
		[220.00, 261.63, 329.63],  # Am
		[174.61, 220.00, 261.63],  # F
		[261.63, 329.63, 392.00],  # C
		[196.00, 246.94, 293.66],  # G
	]
	var bar_len := int(BGM_MIX * bar)
	var total := bar_len * chords.size()
	var buffer := PackedFloat32Array()
	buffer.resize(total)

	for ci in chords.size():
		var chord: Array = chords[ci]
		var start := ci * bar_len
		# 低音（根音低八度）整小节长音
		_add_note(buffer, start, bar_len, float(chord[0]) * 0.5, 0.26, 1.6)
		# 琶音：每小节的 8 分音符按三和弦循环
		var arp_len := int(bar_len / 2.0)
		for b in 8:
			var note_start := start + int(bar_len * float(b) / 8.0)
			var freq: float = chord[b % 3]
			_add_note(buffer, note_start, arp_len, freq, 0.10, 5.5)

	var data := PackedByteArray()
	data.resize(total * 2)
	for i in total:
		var v := int(clampf(buffer[i], -1.0, 1.0) * 32767.0 * 0.55)
		data.encode_s16(i * 2, v)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = BGM_MIX
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	return wav

## 往缓冲区叠加一个正弦音符：快起包络 + 指数衰减
func _add_note(buffer: PackedFloat32Array, offset: int, length: int, freq: float, amp: float, decay: float) -> void:
	if length <= 0:
		return
	var end := mini(offset + length, buffer.size())
	var phase := 0.0
	var step := TAU * freq / float(BGM_MIX)
	for i in range(offset, end):
		var k := float(i - offset) / float(length)
		phase += step
		var env := minf(1.0, k * 18.0) * exp(-decay * k)
		buffer[i] += sin(phase) * env * amp
