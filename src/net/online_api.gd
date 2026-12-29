class_name OnlineApi
extends RefCounted
## The words the client and the server's functions share (docs/reference/online.md, **The RPCs**):
## what base_sync answers, the server's own refusals beside the rules', a notification's codes and how
## many battles a log holds.

## base_sync's statuses: in step; the client has events to apply first; the server's base is not one
## this device's follows from; another device is the active one.
const OK := "ok"
const EVENTS := "events"
const CONFLICT := "conflict"
const SUPERSEDED := "superseded"
## The server's own refusals.
const ERR_UPDATE := "update_required"
const ERR_BAD_BASE := "bad_base"
const ERR_NO_BASE := "no_base"
const ERR_NO_BATTLE := "no_battle"
## Raids of the time this player was away are still being fought, so their base is not in step yet.
const ERR_RAIDED := "base_under_attack"
## Why an attack ended on this device alone: another base has taken the place of the one that fought it.
const TAKEN_OVER := "taken_over"
## Why there is no session with a server that answers (OnlineClient.offline_reason): its clock and this
## device's disagree by more than either could be right about (TimeSource.BELIEVED_SECONDS).
const ERR_CLOCK := "clocks_disagree"
## A notification's code: this player's base was attacked.
const NOTICE_ATTACKED := 1
## And one that is pushed and never kept: something of this player's alliance, content's `alliance_id`, has changed.
const NOTICE_ALLIANCE := 2
const ALLIANCE_NUDGE := "alliance_changed"
## The same of the alliance's war.
const NOTICE_WAR := 3
const WAR_NUDGE := "war_changed"
## The most events one answer brings, the oldest first: a base left for long has the rest with the next.
const EVENTS_SENT := 500
## What a player is told of what others did to their alliance (AllianceRules.TOLD_*, a notice's subject), and
## the code of each.
const ALLIANCE_NOTICES := {"accepted": 10, "declined": 11, "kicked": 12, "promoted": 13, "demoted": 14, "leader": 15,
	"dissolved": 16, "asked": 17}
## The most alliances a page of a search holds.
const ALLIANCES_SENT := 20
## The most players a league's board shows from the top, and before and after the player who asks.
const BOARD_TOP := 50
const BOARD_AROUND := 10
## The most pushes that wait for a write of the server's file to work, the newest: as many as Nakama lets wait for
## one session (socket.outgoing_queue_size).
const PUSHES_WAITING := 64
## The lines of an alliance's chat a client holds and a stand-in keeps, the newest: a page of a list at its longest.
const CHAT_KEPT := Backend.MAX_PAGE
## The most requests for units an answer has, and gifts a request: more than an alliance has members.
const REQUESTS_MOST := 100
## The most members of a side a war's answer has: more than an alliance has members.
const WAR_ROSTER_MOST := 100
## The battles kept a player, newest first.
const LOG_KEPT := 20
