extends Node
## Persistent player settings & loud normalized UI / gameplay audio controller.
## Persists Sound, Music, and Haptics flags to user://save.cfg via SaveManager.

const KEY_HAPTICS := "haptics"
const KEY_SOUND := "sound"
const KEY_MUSIC := "music"

const STREAM_UI_CLICK := preload("res://assets/audio/ui_click.wav")
const STREAM_AMBIENT_LOOP := preload("res://assets/audio/ambient_loop.wav")
const STREAM_BUS_GO := preload("res://assets/audio/bus_go.wav")
const STREAM_BUS_BLOCKED := preload("res://assets/audio/bus_blocked.wav")
const STREAM_PASSENGER_POP := preload("res://assets/audio/passenger_pop.wav")
const STREAM_BUS_DEPART := preload("res://assets/audio/bus_depart.wav")
const STREAM_BOOSTER_MAGIC := preload("res://assets/audio/booster_magic.wav")
const STREAM_LEVEL_WIN := preload("res://assets/audio/level_win.wav")
const STREAM_LEVEL_FAIL := preload("res://assets/audio/level_fail.wav")

const SFX_STREAMS := {
	"ui_click": STREAM_UI_CLICK,
	"bus_go": STREAM_BUS_GO,
	"bus_blocked": STREAM_BUS_BLOCKED,
	"passenger_pop": STREAM_PASSENGER_POP,
	"bus_depart": STREAM_BUS_DEPART,
	"booster_magic": STREAM_BOOSTER_MAGIC,
	"level_win": STREAM_LEVEL_WIN,
	"level_fail": STREAM_LEVEL_FAIL,
}

var _haptics: bool = true
var _sound: bool = true
var _music: bool = true

var _sfx_player: AudioStreamPlayer = null
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _last_pop_ms: int = 0
var _music_player: AudioStreamPlayer = null
var _app_suspended := false

@onready var _save: Node = get_node_or_null("/root/SaveManager")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _save != null and _save.has_method("apply_defaults"):
		_save.apply_defaults({
			KEY_HAPTICS: true,
			KEY_SOUND: true,
			KEY_MUSIC: true,
		})
	if _save != null and _save.has_method("get_bool"):
		_haptics = _save.get_bool(KEY_HAPTICS, true)
		_sound = _save.get_bool(KEY_SOUND, true)
		_music = _save.get_bool(KEY_MUSIC, true)
	_init_audio_players()
	_apply_audio_settings.call_deferred()


# Playback mode is configured before the iOS native audio driver starts.
# On background/foreground transitions retain saved preferences, stop stale
# effects, and resume the one looping soundtrack without duplicating players.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_app_suspended = true
		for player in _sfx_pool:
			if is_instance_valid(player): player.stop()
		if is_instance_valid(_music_player):
			_music_player.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_app_suspended = false
		_apply_audio_settings.call_deferred()

func set_haptics(enabled: bool) -> void:
	_haptics = enabled
	if _save != null and _save.has_method("set_value"):
		_save.set_value(KEY_HAPTICS, enabled)
	if enabled and DisplayServer.get_name() != "headless":
		var gc := get_node_or_null("/root/GameController")
		if gc != null and gc.has_method("haptic_medium"):
			gc.haptic_medium()


func haptics_enabled() -> bool:
	return _haptics


func set_sound(enabled: bool) -> void:
	_sound = enabled
	if _save != null and _save.has_method("set_value"):
		_save.set_value(KEY_SOUND, enabled)
	_apply_audio_settings()


func sound_enabled() -> bool:
	return _sound


func set_music(enabled: bool) -> void:
	_music = enabled
	if _save != null and _save.has_method("set_value"):
		_save.set_value(KEY_MUSIC, enabled)
	_apply_audio_settings()


func music_enabled() -> bool:
	return _music


func play_ui_click() -> void:
	play_sfx("ui_click")


func play_sfx(key: String) -> void:
	if not _sound or _app_suspended or DisplayServer.get_name() == "headless":
		return
	var stream: AudioStream = SFX_STREAMS.get(key, null)
	if stream == null or _sfx_pool.is_empty():
		return
	if key == "passenger_pop":
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_pop_ms < 68:
			return
		_last_pop_ms = now_ms
	var p := _sfx_pool[_sfx_pool_idx]
	_sfx_pool_idx = (_sfx_pool_idx + 1) % _sfx_pool.size()
	if p == null or not is_instance_valid(p):
		return
	p.stream = stream
	p.volume_db = 2.5 if key == "ui_click" else 0.0
	p.pitch_scale = randf_range(0.95, 1.07) if key == "passenger_pop" else 1.0
	p.play()


func _apply_audio_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, false)
		AudioServer.set_bus_volume_db(master_idx, -1.5)
	var sfx_idx := AudioServer.get_bus_index("SFX")
	if sfx_idx >= 0:
		AudioServer.set_bus_mute(sfx_idx, not _sound)
		AudioServer.set_bus_send(sfx_idx, "Master")
		AudioServer.set_bus_volume_db(sfx_idx, 0.5)
	if not _sound:
		for player in _sfx_pool:
			if is_instance_valid(player): player.stop()
	var sound_idx := AudioServer.get_bus_index("Sound")
	if sound_idx >= 0:
		AudioServer.set_bus_mute(sound_idx, not _sound)
	var mus_idx := AudioServer.get_bus_index("Music")
	if mus_idx >= 0:
		AudioServer.set_bus_mute(mus_idx, not _music)
		AudioServer.set_bus_send(mus_idx, "Master")
		AudioServer.set_bus_volume_db(mus_idx, -4.0)

	if _music_player != null and is_instance_valid(_music_player):
		if _music and not _app_suspended:
			_music_player.stream_paused = false
			if not _music_player.playing:
				_music_player.play()
		elif not _music:
			_music_player.stop()
			_music_player.stream_paused = false
		else:
			_music_player.stream_paused = true


func _init_audio_players() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if AudioServer.get_bus_index("SFX") < 0:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")
	if AudioServer.get_bus_index("Music") < 0:
		var m_idx := AudioServer.bus_count
		AudioServer.add_bus(m_idx)
		AudioServer.set_bus_name(m_idx, "Music")
		AudioServer.set_bus_send(m_idx, "Master")

	_sfx_pool.clear()
	for i in range(6):
		var s_player := AudioStreamPlayer.new()
		s_player.name = "SfxPlayer_%d" % i
		s_player.bus = "SFX"
		s_player.volume_db = 0.0
		s_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(s_player)
		_sfx_pool.append(s_player)
	_sfx_player = _sfx_pool[0]

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "AmbientMusicPlayer"
	_music_player.bus = "Music"
	_music_player.volume_db = 0.0
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player.stream = STREAM_AMBIENT_LOOP
	_music_player.finished.connect(func():
		if _music and not _app_suspended and is_instance_valid(_music_player):
			_music_player.play()
	)
	add_child(_music_player)
