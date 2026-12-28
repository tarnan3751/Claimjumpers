class_name BackendResult
extends RefCounted
## The answer to one Backend call (docs/reference/online.md, **Errors**). Every call can fail, and
## every backend normalizes its own errors (Nakama's HTTP and socket ones differ) to one of the
## codes below, so nothing above the backend knows which one is behind it.

## The server was not reached, so the call did nothing.
const OFFLINE := "offline"
## No answer came: the call may have taken effect. A changing call is repeated with its
## `request_id`, never assumed lost.
const TIMEOUT := "timeout"
## No session, or an expired one.
const UNAUTHENTICATED := "unauthenticated"
const DENIED := "denied"
const NOT_FOUND := "not_found"
const EXISTS := "exists"
## A conditional write lost: the object is not at the version named.
const CONFLICT := "conflict"
const INVALID := "invalid"
const TOO_LARGE := "too_large"
const RATE_LIMITED := "rate_limited"
## A rule refused the call; `message` is the rule's own code.
const REJECTED := "rejected"
const INTERNAL := "internal"

var ok: bool = false
## One of the codes above, "" when `ok`.
var code: String = ""
var message: String = ""
## The answer's body, its whole numbers ints; {} on a failure.
var payload: Dictionary = {}
## The server's unix time, which only an RPC's answer carries; 0 for any other.
var server_time: int = 0


static func success(body: Dictionary = {}) -> BackendResult:
	var result := BackendResult.new()
	result.ok = true
	result.payload = body
	return result


static func failure(error: String, reason: String = "") -> BackendResult:
	var result := BackendResult.new()
	result.code = error
	result.message = reason
	return result


## A host's answer (OnlineHost.answer), as text; `internal` for one that is not an answer.
static func parse(text: String) -> BackendResult:
	var result := of(Backend.read_json(text, Backend.MAX_HOST_DEPTH))
	return result if result != null else failure(INTERNAL, "that is no answer")


## An answer already read: {"ok": true, "payload": an object} or {"ok": false, "code", "message"}, texts
## and the code not empty; null for anything else, whoever sent it.
static func of(answer: Dictionary) -> BackendResult:
	if typeof(answer.get("ok")) != TYPE_BOOL:
		return null
	if answer["ok"]:
		return success(answer["payload"]) if typeof(answer.get("payload")) == TYPE_DICTIONARY else null
	if typeof(answer.get("code")) != TYPE_STRING or answer["code"] == "" or typeof(answer.get("message")) != TYPE_STRING:
		return null
	return failure(answer["code"], answer["message"])
