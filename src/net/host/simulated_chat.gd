class_name SimulatedChat
extends RefCounted
## What simulated players say in their alliances' rooms (docs/reference/online.md, **The simulated world**), so a
## chat has somebody in it before there are other people. Nothing runs by itself: a room is brought up to date
## when a player in it asks for anything that shows it (AllianceChat), each line at the time it falls at.
##
## Time is cut into slots, and what is said in one, by whom and when, follows from the alliance, the slot and who
## is in it. What a room still lacks is what falls after its newest line, so nothing else is kept, and however
## often it is asked the same is said. Only the last SLOTS_BACK are looked at, however long the absence.
##
## The lines are the stand-in's content and no balance, so they are here and not in data/. None names or answers
## anybody: nobody is to take a simulated player for a person who speaks to them.

const SLOT_SECONDS := 300
const SPOKEN_PCT := 40
const SLOTS_BACK := 24
const SALT := 0x2C9A71E5
## Slots go through these STEP apart, so no line comes again within as many slots as there are lines.
const STEP := 7
const LINES := ["hey everyone", "need more metal", "ugh, walls again", "no free drones again",
	"one more upgrade and im done", "always out of crystal", "should be working lol", "so quiet today",
	"phone about to die", "brb", "wish upgrades were faster", "upgrading flak next, hate Gunships",
	"Turrets in the middle, trust me", "pushing league today", "antimatter takes forever", "silos are full again",
	"Titans are so good", "gtg, later all", "my base is such a mess", "hi", "ice planets look cool",
	"logged in and forgot to start an upgrade", "raiding eats so much shield time", "trying a new base layout",
	"lab is always busy", "finally got time to play", "wifi is awful today", "EMP Burst is underrated",
	"too much to upgrade", "Hover Tanks are so slow to train", "need a bigger Hangar", "Breachers just melt walls",
	"back"]

var _catalog: Catalog
var _alliances: AllianceRpcs
var _channels: HostChannels


func _init(host: OnlineHost, catalog: Catalog, alliances: AllianceRpcs) -> void:
	_channels = host.channels
	_catalog = catalog
	_alliances = alliances


## Says what the simulated members of an alliance would have said by `at` and the room lacks.
func catch_up(alliance: Dictionary, at: int) -> void:
	var talkers := (alliance["members"] as Array).filter(SimulatedWorld.is_simulated)
	if talkers.is_empty():
		return
	var alliance_id: String = alliance["alliance_id"]
	var channel_id := HostChannels.id_of(ChatRules.room_of(alliance_id))
	var newest := _channels.newest(channel_id, 1)
	var last: int = newest[0]["create_usec"] / 1_000_000 if not newest.is_empty() else 0
	var alliance_seed := Sector.mix(SALT, alliance_id.md5_text().left(8).hex_to_int())
	var now := at / SLOT_SECONDS
	for slot: int in range(maxi(now - SLOTS_BACK + 1, last / SLOT_SECONDS), now + 1):
		var rng := SeededRng.new(Sector.mix(alliance_seed, slot))
		var due := slot * SLOT_SECONDS + rng.range_int(0, SLOT_SECONDS - 1)
		if rng.range_int(0, 99) >= SPOKEN_PCT or due <= last or due > at:
			continue
		var talker: String = talkers[rng.range_int(0, talkers.size() - 1)]["user_id"]
		var text: String = LINES[posmod(alliance_seed + slot * STEP, LINES.size())]
		_channels.write(channel_id, talker, _alliances.card_of(talker)["name"], {"kind": ChatRules.SAY, "id": "talk-%d" % slot,
			"text": text.left(int(_catalog.online["chat"]["line_max"]))}, due)


## Lets go of the rooms no player is in any more, only simulated ones, so what the file holds goes with the players
## there are and not with the alliances they have been through.
func tidy() -> void:
	for channel_id: String in _channels.rooms():
		var alliance := _alliances.alliance_of(channel_id.trim_prefix(HostChannels.id_of(ChatRules.room_of(""))))
		if (alliance.get("members", []) as Array).all(SimulatedWorld.is_simulated):
			_channels.forget(channel_id)
