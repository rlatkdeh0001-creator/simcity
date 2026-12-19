extends Node
## F7b background music: the six tracks the user supplied (assets/audio/music), shuffled
## and repeated, never the same track twice in a row, a short fade in/out at each track's
## edges. The node lives directly under the tree root (not in a scene), so changing scene
## from the main menu to the game and back keeps the same track playing. No autoload, so
## project.godot stays untouched. Volume comes from the "Music" bus (GameSettings).
const Settings = preload("res://core/game_settings.gd")
const DIR := "res://assets/audio/music/"
const TRACKS := ["nocturnal_pulse", "quiet_city_night", "steady_motif", "steady_motif_2", "warm_districts", "city_rhythm"]
const FADE := 2.0 # seconds of fade at the start and end of every track
const NODE_NAME := "MusicPlayer"

var player: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var bag: Array = [] # remaining shuffled track indices of the current round
var current := -1
var history: Array = [] # every track index started, in order (tests)

## The one player under the root; made on first call (main menu start).
static func ensure(tree: SceneTree) -> Node:
	var found := tree.root.get_node_or_null(NODE_NAME)
	if found != null: return found
	var music: Node = load("res://core/music_player.gd").new()
	music.name = NODE_NAME
	tree.root.add_child.call_deferred(music)
	return music

static func track_path(index: int) -> String: return DIR + TRACKS[index] + ".ogg"

## Imported resource when the editor has imported the folder; otherwise the raw ogg
## (fresh checkout without .import files, headless test runs).
static func load_track(index: int) -> AudioStream:
	var path := track_path(index)
	var stream: AudioStream = null
	if ResourceLoader.exists(path): stream = load(path) as AudioStream
	if stream == null and FileAccess.file_exists(path): stream = AudioStreamOggVorbis.load_from_file(path)
	if stream is AudioStreamOggVorbis: stream.loop = false
	return stream

## Gain at `position` of a track `length` seconds long: 0 at both ends, 1 between the fades.
static func fade_gain(position: float, length: float) -> float:
	if length <= 0.0: return 1.0
	return clampf(minf(position / FADE, (length - position) / FADE), 0.0, 1.0)

func _init():
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()

func _ready():
	Settings.ensure_buses()
	player = AudioStreamPlayer.new()
	player.name = "Track"
	player.bus = "Music"
	add_child(player)
	player.finished.connect(play_next)
	if current == -1: play_next()

## Next index from the shuffled round; a new round never starts with the track just played.
func next_index() -> int:
	if bag.is_empty():
		bag = range(TRACKS.size())
		for i in range(bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap: int = bag[i]; bag[i] = bag[j]; bag[j] = swap
		if bag.size() > 1 and bag[0] == current:
			var swap: int = bag[0]; bag[0] = bag[1]; bag[1] = swap
	return bag.pop_front()

func play_next():
	current = next_index()
	history.append(current)
	player.stream = load_track(current)
	player.volume_db = linear_to_db(0.001)
	player.play()

## Restart the shuffle from a seed (tests: the same seed gives the same order).
func reseed(seed_value: int):
	rng.seed = seed_value
	bag.clear()
	current = -1
	history.clear()

func _process(_delta):
	if player == null or not player.playing or player.stream == null: return
	var gain := fade_gain(player.get_playback_position(), player.stream.get_length())
	player.volume_db = linear_to_db(maxf(gain, 0.001))
