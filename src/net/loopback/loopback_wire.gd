class_name LoopbackWire
extends RefCounted
## What the loopback server and its client agree on (docs/reference/online.md, **The wire**): JSON
## text frames on a WebSocket, a request {"id", "call", "args", "token"} answered by {"id", "ok",
## "code", "message", "payload", "server_time"}, and a push, {"notice"} or {"message"} (a channel's line), which
## has no id.

## The only address either end uses: nothing here is made to be reached from another machine.
const HOST := "127.0.0.1"
const URL_START := "ws://" + HOST + ":"
## The longest frame each way. A request over Backend.MAX_HTTP_BYTES is still read, so it can be told
## that it is too large; one over this ends its connection. An answer is Backend.MAX_ANSWER_BYTES and
## its envelope. One less than a power of two is what the engine's buffers of that size hold.
const REQUEST_BYTES := 2 * Backend.MAX_HTTP_BYTES - 1
const ANSWER_BYTES := 512 * 1024 - 1

## The high bit of each of eight bytes: none set, and all of them are ASCII.
const _HIGH_BITS := -0x7F7F7F7F7F7F7F80


## Whether `url` is a loopback server's: URL_START, a port from 1 to 65535 in plain digits, and nothing
## else. The engine reads more into a URL than that ("ws://127.0.0.1:x@example.com:80" is a name, a
## password and another machine).
static func is_url(url: String) -> bool:
	if not url.begins_with(URL_START):
		return false
	var port := url.trim_prefix(URL_START)
	return port.length() <= 5 and str(port.to_int()) == port and port.to_int() >= 1 and port.to_int() <= 65535


## Whether `bytes` are UTF-8 with no NUL in them, so the engine can make them text: it logs a line for
## each byte it cannot. The engine's WebSocket closes on a text frame that is not UTF-8, but lets a NUL
## through, and this holds whatever brought the bytes. A quarter of a megabyte of ASCII takes 2 ms on
## the development Mac.
static func is_text(bytes: PackedByteArray) -> bool:
	if bytes.has(0):
		return false
	var size := bytes.size()
	var i := 0
	while i < size:
		if i + 8 <= size and bytes.decode_s64(i) & _HIGH_BITS == 0:
			i += 8
			continue
		var lead := bytes[i]
		i += 1
		if lead < 0x80:
			continue
		# How many bytes follow, and the bounds of the first of them, which rule out a character
		# written longer than it need be, half of a surrogate pair, and anything past U+10FFFF.
		var follow := 0
		var least := 0x80
		var most := 0xBF
		if lead >= 0xC2 and lead <= 0xDF:
			follow = 1
		elif lead >= 0xE0 and lead <= 0xEF:
			follow = 2
			least = 0xA0 if lead == 0xE0 else 0x80
			most = 0x9F if lead == 0xED else 0xBF
		elif lead >= 0xF0 and lead <= 0xF4:
			follow = 3
			least = 0x90 if lead == 0xF0 else 0x80
			most = 0x8F if lead == 0xF4 else 0xBF
		else:
			return false
		if i + follow > size:
			return false
		for k: int in follow:
			if bytes[i] < least or bytes[i] > most:
				return false
			least = 0x80
			most = 0xBF
			i += 1
	return true
