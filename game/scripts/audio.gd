extends Node
## Музыка (плейлисты по настроению, без повторов, кроссфейд), фоновые звуки, озвучка, эффекты.
## Своя музыка: mp3/ogg в папке music рядом с exe — заменяет городские плейлисты.

var a: AudioStreamPlayer
var b: AudioStreamPlayer
var amb: AudioStreamPlayer
var voice_p: AudioStreamPlayer
var pool: Array[AudioStreamPlayer] = []
var mood := ""
var amb_name := ""
var lists := {}          # mood -> [paths]
var queue := {}          # mood -> перемешанная очередь
var last := ""
var user_tracks: Array[String] = []
var sfx_cache := {}
var music_db := -9.0
var voice_on := true
var voice_files := {}

var vols := {"Music": 0.8, "SFX": 0.9, "Voice": 1.0}
var fullscreen := false
var fx_low := false      # «лёгкие эффекты» для слабых ноутбуков
const SETTINGS := "user://settings.cfg"

func _setup_buses() -> void:
	for n in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")

func set_vol(bus: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	vols[bus] = v
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)
	save_settings()

func save_settings() -> void:
	var c := ConfigFile.new()
	for k in vols: c.set_value("audio", k, vols[k])
	c.set_value("video", "fullscreen", fullscreen)
	c.set_value("audio", "voice_on", voice_on)
	c.set_value("video", "fx_low", fx_low)
	c.save(SETTINGS)

func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS) != OK: return
	for k in vols: vols[k] = float(c.get_value("audio", k, vols[k]))
	fullscreen = bool(c.get_value("video", "fullscreen", false))
	voice_on = bool(c.get_value("audio", "voice_on", true))
	fx_low = bool(c.get_value("video", "fx_low", false))

func apply_settings() -> void:
	for k in vols:
		var i := AudioServer.get_bus_index(k)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(vols[k], 0.0001)))
			AudioServer.set_bus_mute(i, vols[k] <= 0.001)
	Engine.max_fps = 60 if fx_low else 0
	if fullscreen and not OS.has_feature("headless") and DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_FULLSCREEN

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	load_settings()
	a = AudioStreamPlayer.new(); add_child(a); a.bus = "Music"
	b = AudioStreamPlayer.new(); add_child(b); b.bus = "Music"
	amb = AudioStreamPlayer.new(); add_child(amb); amb.volume_db = -14.0; amb.bus = "SFX"
	voice_p = AudioStreamPlayer.new(); add_child(voice_p); voice_p.volume_db = 2.0; voice_p.bus = "Voice"
	a.finished.connect(_next_track)
	b.finished.connect(_next_track)
	for i in 10:
		var p := AudioStreamPlayer.new(); add_child(p); p.bus = "SFX"; pool.append(p)
	apply_settings.call_deferred()
	if not _load_manifest():
		_scan_music()
		_scan_voice()
	_scan_user_music()

func _load_manifest() -> bool:
	var f := FileAccess.open("res://assets/audio_manifest.json", FileAccess.READ)
	if f == null: return false
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY: return false
	for k in d.music: lists[k] = Array(d.music[k])
	for v in d.voice: voice_files[v] = true
	return true

func _scan_music() -> void:
	var da := DirAccess.open("res://assets/music")
	if da == null: return
	for f in da.get_files():
		f = f.trim_suffix(".import").trim_suffix(".remap")
		if not f.ends_with(".ogg"): continue
		var cat := f.get_slice("__", 0)
		if not lists.has(cat): lists[cat] = []
		var path := "res://assets/music/" + f
		if not lists[cat].has(path): lists[cat].append(path)

func _scan_voice() -> void:
	var da := DirAccess.open("res://assets/voice")
	if da == null: return
	for f in da.get_files():
		f = f.trim_suffix(".import").trim_suffix(".remap")
		if f.ends_with(".ogg"): voice_files[f.get_basename()] = true

func _scan_user_music() -> void:
	var d := OS.get_executable_path().get_base_dir().path_join("music")
	var da := DirAccess.open(d)
	if da == null: return
	for f in da.get_files():
		var lf := f.to_lower()
		if lf.ends_with(".mp3") or lf.ends_with(".ogg"):
			user_tracks.append(d.path_join(f))

func _load_user(path: String) -> AudioStream:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty(): return null
	if path.to_lower().ends_with(".mp3"):
		var s := AudioStreamMP3.new(); s.data = bytes; return s
	return AudioStreamOggVorbis.load_from_buffer(bytes)

func _pick(m: String) -> AudioStream:
	if m in ["day", "night"] and user_tracks.size() > 0:
		var s := _load_user(user_tracks[randi() % user_tracks.size()])
		if s: return s
	if not lists.has(m) or lists[m].is_empty(): return null
	if not queue.has(m) or queue[m].is_empty():
		queue[m] = lists[m].duplicate(); queue[m].shuffle()
		if queue[m].size() > 1 and queue[m][0] == last: queue[m].reverse()
	var p: String = queue[m].pop_front()
	last = p
	var st: AudioStream = load(p)
	if st is AudioStreamOggVorbis: st.loop = false
	return st

func play_music(m: String) -> void:
	## m: day, night, bar, tension, ritual, title, ""
	if m == mood: return
	mood = m
	_crossfade(_pick(m) if m != "" else null)

func _crossfade(st: AudioStream) -> void:
	var cur := a if a.playing else b
	var nxt := b if cur == a else a
	if cur.playing:
		var tw := create_tween()
		tw.tween_property(cur, "volume_db", -50.0, 1.5)
		tw.tween_callback(cur.stop)
	if st:
		nxt.stream = st
		nxt.volume_db = -50.0
		nxt.play()
		create_tween().tween_property(nxt, "volume_db", music_db, 2.0)

func _next_track() -> void:
	if mood != "":
		_crossfade(_pick(mood))

func play_ambience(n: String) -> void:
	if n == amb_name: return
	amb_name = n
	if n == "":
		create_tween().tween_property(amb, "volume_db", -60.0, 1.0); return
	var st: AudioStream = load("res://assets/audio/%s.ogg" % n)
	if st is AudioStreamOggVorbis: st.loop = true
	amb.stream = st
	amb.volume_db = -40.0
	amb.play()
	var target: float = {"amb_room": -18.0, "amb_house": -9.0, "amb_lab": -8.0, "amb_carwash": -15.0, "amb_abandoned": -12.0, "amb_beach": -11.0}.get(n, -13.0)
	create_tween().tween_property(amb, "volume_db", target, 1.5)

func voice_key(who: String, text: String) -> String:
	return (who + "|" + text).md5_text()

func has_voice(who: String, text: String) -> bool:
	return voice_on and voice_files.has(voice_key(who, text))

func voice(who: String, text: String) -> float:
	## играет реплику, возвращает длительность (0 — нет озвучки)
	if not has_voice(who, text): return 0.0
	var st: AudioStream = load("res://assets/voice/%s.ogg" % voice_key(who, text))
	if st == null: return 0.0
	voice_p.stream = st
	voice_p.play()
	# музыка тише во время речи
	var cur := a if a.playing else b
	create_tween().tween_property(cur, "volume_db", music_db - 8.0, 0.3)
	var len := st.get_length()
	get_tree().create_timer(len + 0.2).timeout.connect(func():
		if not voice_p.playing:
			var c := a if a.playing else b
			create_tween().tween_property(c, "volume_db", music_db, 0.6)
		)
	return len

func stop_voice() -> void:
	voice_p.stop()

func voice_playing() -> bool:
	return voice_p.playing

var _ui_t := 0.0
var _quiet_until := 0.0

func ui_hover() -> void:
	## мягкий тик при наведении/переводе фокуса; без дребезга и без звука на авто-фокусе при открытии окна
	var now := Time.get_ticks_msec() / 1000.0
	if now - _ui_t < 0.06 or now < _quiet_until: return
	_ui_t = now
	sfx("ui_move", -14, randf_range(0.95, 1.05))

func ui_open() -> void:
	_quiet_until = Time.get_ticks_msec() / 1000.0 + 0.25
	sfx("ui_open", -10)

func ui_close() -> void:
	sfx("ui_close", -11)

func outcome(good: bool) -> void:
	sfx("good" if good else "bad", -7 if good else -5)

var engine_p: AudioStreamPlayer
func engine_near(k: float) -> void:
	## гул мотора ближайшей машины: k 0..1 (1 — вплотную)
	if engine_p == null:
		engine_p = AudioStreamPlayer.new(); engine_p.bus = "SFX"; add_child(engine_p)
		var st = load("res://assets/audio/sfx_engine_loop.wav")
		if st is AudioStreamWAV:
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD; st.loop_begin = 0
			st.loop_end = int(st.get_length() * st.mix_rate)
		engine_p.stream = st
	if k <= 0.01:
		if engine_p.playing: engine_p.stop()
		return
	if not engine_p.playing: engine_p.play()
	engine_p.volume_db = lerpf(-34.0, -12.0, k)
	engine_p.pitch_scale = 0.9 + k * 0.25

func danger() -> void:
	sfx("danger", -4)

func sfx(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not sfx_cache.has(name):
		var path := "res://assets/audio/sfx_%s.wav" % name
		if not ResourceLoader.exists(path): return
		sfx_cache[name] = load(path)
	for p in pool:
		if not p.playing:
			p.stream = sfx_cache[name]
			p.volume_db = vol_db
			p.pitch_scale = pitch
			p.play()
			return
