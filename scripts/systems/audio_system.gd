extends Node
## audio_system.gd — BGM player lifecycle and catalogued music switching.
## SFX/ambience cues stay in the Audio autoload and data/catalog.scm.
var main: Node

func setup(main_node: Node) -> void:
	main = main_node

## BGM player is created early; the stream is loaded from the catalog once
## the Scheme bridge is up (see _start_bgm). This keeps asset paths in
## data/catalog.scm — changing the track needs no GDScript edit.
func setup_audio() -> void:
	# Be defensive: a scene reload must never leave two BGM players running
	# (that used to sound like the track overlapping itself after a restart).
	for child in main.get_children():
		if child.name == "BGM":
			child.queue_free()
	var bgm := AudioStreamPlayer.new()
	bgm.name = "BGM"
	bgm.bus = "Music"
	bgm.volume_db = -10.0
	main.add_child(bgm)
	# One-shot cues, ambience beds and bus routing all live in the Audio
	# autoload. This shell only owns the map's BGM player; everything else is
	# fired by key so the cue table stays in data/catalog.scm.

## Play a catalogued sound effect once. Delegated to the Audio autoload so the
## death/quest jingles and every other cue share one mixer and one bus split.
func play_sfx(key: String) -> void:
	Audio.play(key)

## Kick off BGM for the starting map once the bridge is up.
func start_bgm() -> void:
	await play_music_for_map(main.current_map_id())

## Switch the BGM stream if `map_id` declares a different track than the one
## currently playing. No-op when the track is unchanged (e.g. the same peaceful
## theme inside the smithy and out in the village).
func play_music_for_map(map_id: String) -> void:
	var key_v: Variant = await Game.call_async("game:map-music", [map_id])
	var key := str(key_v) if key_v != null else ""
	if key == "" or key == main._current_music:
		return
	main._current_music = key
	var path: Variant = await Game.call_async("game:catalog-music", [key])
	if path == null or str(path) == "":
		return
	var theme_stream: AudioStream = load("res://" + str(path))
	if theme_stream == null:
		return
	if theme_stream is AudioStreamOggVorbis:
		theme_stream.loop = true
	var bgm: AudioStreamPlayer = main.get_node_or_null("BGM")
	if bgm == null:
		return
	bgm.stop()  # never let two streams of the same track overlap
	bgm.stream = theme_stream
	bgm.play()
