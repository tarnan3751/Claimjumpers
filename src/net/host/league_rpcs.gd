class_name LeagueRpcs
extends RefCounted
## The server's function for the league's board (docs/reference/online.md, **The league's board**), beside the online
## game's others (OnlineRpcs, which makes this). The players' cards are the board: nothing else is kept, so a row
## is right the moment an attack is settled. Reading them all is the stand-in's way; a real server asks its
## leaderboard. Plain logic, like the host.

const BOARD := "league_board"

## Whether raids of a player's time away are still to be fought: is_raided(user_id: String, at: int) -> bool.
var is_raided: Callable
## Closes the attacks past their time that some players have a part in: close_late(user_ids: Array, at: int).
var close_late: Callable

var _host: OnlineHost
var _catalog: Catalog
var _objects: OnlineObjects


func _init(host: OnlineHost, catalog: Catalog, objects: OnlineObjects) -> void:
	_host = host
	_catalog = catalog
	_objects = objects
	host.add_rpc(BOARD, _board)


## The board as the player sees it (LeagueRules.board). It takes nothing, so it holds what it holds whatever is
## asked. The attacks and the raids that would still move the player's points go first: the raids are the host's
## to fight between requests, so until they are the board is refused, as whatever else waits for them is.
func _board(user_id: String, _body: Dictionary, at: int) -> Dictionary:
	_objects.begin()
	if _catalog.online.is_empty():
		return OnlineHost.failure(BackendResult.REJECTED, AttackRules.ERR_NO_RULES)
	if _objects.read(AttackRules.PLAYER, user_id, user_id).is_empty():
		return OnlineHost.failure(BackendResult.REJECTED, OnlineApi.ERR_NO_BASE)
	close_late.call([user_id], at)
	if is_raided.call(user_id, at):
		return OnlineHost.failure(BackendResult.REJECTED, OnlineApi.ERR_RAIDED)
	var cards := _host.storage.all(AttackRules.PLAYER).map(func(object: Dictionary) -> Dictionary: return object["value"])
	return OnlineHost.success(LeagueRules.board(_catalog, cards, user_id, OnlineApi.BOARD_TOP, OnlineApi.BOARD_AROUND))
