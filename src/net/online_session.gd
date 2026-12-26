class_name OnlineSession
extends RefCounted
## A signed-in session: the token every call carries, the token that renews it, and who it is for.
## The user id, the name and the expiries are claims inside Nakama's tokens; a backend reads them
## out, so nothing above it parses a token.

var token: String = ""
var refresh_token: String = ""
var user_id: String = ""
var username: String = ""
## Unix seconds, on the server's clock.
var expires_at: int = 0
var refresh_expires_at: int = 0


## From an authenticate or refresh answer's payload.
static func from_payload(data: Dictionary) -> OnlineSession:
	var session := OnlineSession.new()
	session.token = str(data.get("token", ""))
	session.refresh_token = str(data.get("refresh_token", ""))
	session.user_id = str(data.get("user_id", ""))
	session.username = str(data.get("username", ""))
	session.expires_at = int(data.get("expires_at", 0))
	session.refresh_expires_at = int(data.get("refresh_expires_at", 0))
	return session
