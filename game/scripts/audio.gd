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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	a = AudioStreamPlayer.new(); add_child(a)
	b = AudioStreamPlayer.new(); add_child(b)
	amb = AudioStreamPlayer.new(); add_child(amb); amb.volume_db = -14.0
	voice_p = AudioStreamPlayer.new(); add_child(voice_p); voice_p.volume_db = 2.0
	a.finished.connect(_next_track)
	b.finished.connect(_next_track)
	for i in 10:
		var p := AudioStreamPlayer.new(); add_child(p); pool.append(p)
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
	var tw := create_tween().set_parallel(true)
	if cur.playing:
		tw.tween_property(cur, "volume_db", -50.0, 1.5)
		tw.chain().tween_callback(cur.stop)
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
	create_tween().tween_property(amb, "volume_db", -13.0 if n != "amb_room" else -18.0, 1.5)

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
