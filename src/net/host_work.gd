class_name HostWork
extends RefCounted
## One piece of a server's work, run on a WorkerThreadPool task because it would stall whatever
## called for it (a battle run again to verify it takes hundreds of milliseconds): the reading of the
## host's file, a request, its text in and its answer's out, with what it changed written to the file
## before there is an answer to give, or something of the server's own, like a raid that is due. The host itself is pure and knows no file or thread; this does.
## Used by whatever stands in front of an OnlineHost, the in-process
## fake and the loopback server; one runs at a time, and nothing else touches the host meanwhile.

## With a raid due (OnlineRpcs.has_raids), how many requests go before it at most: raids give way to whoever
## waits, but not for ever.
const REQUESTS_BEFORE_RAID := 4

## The request as text (OnlineHost.answer), and something of the server's own in a request's place
## (OnlineHost.run_own).
var text: String = ""
var work: Callable
## The connection the request came on, as whatever runs this names it (OnlineHost.answer).
var session: String = ""
## What it runs on: the host (null to read the file), its file ("" for none), the simulated world's
## upkeep and the server's time.
var host: OnlineHost = null
var path: String = ""
var tidy: Callable
var at: int = 0
## What the task alone writes: the answer, "" for one that must not be given, since what it says is not
## in the file; or the host read, null for a file no host wrote.
var answer: String = ""
var read: OnlineHost = null


func run() -> void:
	if host == null:
		read = read_file(path)
	elif work.is_valid():
		answer = host.run_own(work, at)
		_keep()
	else:
		serve(OnlineHost.read_request(text))


## Answers a request read (OnlineHost.read_request), and writes what it changed.
func serve(given: Dictionary) -> void:
	answer = host.answer_read(given, at, session)
	_keep()


## Writes what the host has changed, the simulated world tidied first; no answer when it cannot be.
func _keep() -> void:
	if host.changed and tidy.is_valid():
		tidy.call()
	if not write_file(path, host):
		answer = ""


static func read_file(from: String) -> OnlineHost:
	return OnlineHost.from_dict(Backend.read_json(FileAccess.get_file_as_string(from), Backend.MAX_HOST_DEPTH))


## Writes what the host has changed since it was last written; whether the file holds everything now
## (always for no file). Nothing is written that could not be read back (OnlineHost.to_text): the file as
## it was loses only what changed since.
static func write_file(to: String, from: OnlineHost) -> bool:
	if to == "":
		from.changed = false
	if not from.changed:
		return true
	var whole := from.to_text()
	var error := AtomicFile.write(to, whole) if whole != "" else ERR_INVALID_DATA
	if error != OK:
		push_warning("Could not save the server's file: %s" % error_string(error))
	from.changed = error != OK
	return error == OK
