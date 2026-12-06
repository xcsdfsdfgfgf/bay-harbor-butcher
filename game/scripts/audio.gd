extends Node
## Музыка и звуки. Если рядом с .exe есть папка music/ с mp3/ogg — в городе играет она.

var music: AudioStreamPlayer
var music_b: AudioStreamPlayer
var pool: Array[AudioStreamPlayer] = []
var current := ""
var user_tracks: Array[String] = []
var user_index := 0
var sfx_cache := {}
var music_volume := 0.7

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	music = AudioStreamPlayer.new(); add_child(music)
	music_b = AudioStreamPlayer.new(); add_child(music_b)
	music.finished.connect(_on_music_finished)
	for i in 8:
		var p := AudioStreamPlayer.new(); add_child(p); pool.append(p)
	_scan_user_music()

func _scan_user_music() -> void:
	var dirs := [OS.get_executable_path().get_base_dir().path_join("music"), ProjectSettings.globalize_path("res://").path_join("../music")]
	for d in dirs:
		var da := DirAccess.open(d)
		if da == null:
			continue
		for f in da.get_files():
			var lf := f.to_lower()
			if lf.ends_with(".mp3") or lf.ends_with(".ogg"):
				user_tracks.append(d.path_join(f))
		if user_tracks.size() > 0:
			user_tracks.shuffle()
			return

func _load_user(path: String) -> AudioStream:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	if path.to_lower().ends_with(".mp3"):
		var s := AudioStreamMP3.new()
		s.data = bytes
		return s
	return AudioStreamOggVorbis.load_from_buffer(bytes)

func play_music(name: String) -> void:
	if name == current:
		return
	current = name
	var stream: AudioStream = null
	if name == "city" and user_tracks.size() > 0:
		stream = _load_user(user_tracks[user_index % user_tracks.size()])
		user_index += 1
	if stream == null and name != "":
		stream = load("res://assets/audio/music_%s.ogg" % name)
		if stream is AudioStreamOggVorbis:
			stream.loop = true
	var tw := create_tween()
	tw.tween_property(music, "volume_db", -40.0, 0.6)
	tw.tween_callback(func():
		music.stream = stream
		if stream:
			music.play()
		)
	tw.tween_property(music, "volume_db", linear_to_db(music_volume), 0.8)

func _on_music_finished() -> void:
	if current == "city" and user_tracks.size() > 0:
		current = ""
		play_music("city")

func sfx(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not sfx_cache.has(name):
		var path := "res://assets/audio/sfx_%s.wav" % name
		if not ResourceLoader.exists(path):
			return
		sfx_cache[name] = load(path)
	for p in pool:
		if not p.playing:
			p.stream = sfx_cache[name]
			p.volume_db = vol_db
			p.pitch_scale = pitch
			p.play()
			return
