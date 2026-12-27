class_name FaultPlan
extends RefCounted
## What goes wrong between a stand-in backend and its host, the in-process fake or the loopback server
## (docs/reference/online.md, **Faults**): how long each request takes, and which fail. Both are drawn
## from one SeededRng as a request is sent, in the order they are sent, so a seed gives the same faults
## for the same requests however their answers overlap. A new plan has none.

## A request goes through; never reaches the server (`offline`); or takes effect there and its
## answer is lost (`timeout`).
enum Outcome { NONE, FAIL, LOSE }

## Every request's latency is drawn between these, in milliseconds.
var latency_min: int = 0
var latency_max: int = 0
## Requests in a thousand that fail, and whose answers are lost.
var fail_per_mille: int = 0
var lose_per_mille: int = 0
## No server at all while set, whatever is drawn (LocalBackend.set_down): every request fails.
var down: bool = false
## Outcomes the next requests sent take, one each, before any is drawn: a test's or a scenario's
## script.
var next: Array[Outcome] = []

var _rng: SeededRng


func _init(seed_value: int = 1) -> void:
	_rng = SeededRng.new(seed_value)


## A connection as a phone has it, for playing on the fake: slow enough to show where a screen has
## to wait, and nothing failing.
static func played() -> FaultPlan:
	var plan := FaultPlan.new()
	plan.latency_min = 80
	plan.latency_max = 250
	return plan


## A plan from its text, "seed=7,latency=80-250,fail=20,lose=10" (all optional, the last two in a
## thousand); an entry it does not know is told as a warning and left out.
static func parse(text: String) -> FaultPlan:
	var values: Dictionary[String, String] = {}
	for entry: String in text.split(",", false):
		var parts := entry.split("=")
		if parts.size() == 2 and ["seed", "latency", "fail", "lose"].has(parts[0]):
			values[parts[0]] = parts[1]
		else:
			push_warning("Unknown backend fault '%s'" % entry)
	var plan := FaultPlan.new(str(values.get("seed", "1")).to_int())
	var range_ms := str(values.get("latency", "0")).split("-")
	plan.latency_min = range_ms[0].to_int()
	plan.latency_max = range_ms[range_ms.size() - 1].to_int()
	plan.fail_per_mille = str(values.get("fail", "0")).to_int()
	plan.lose_per_mille = str(values.get("lose", "0")).to_int()
	return plan


func latency() -> int:
	return _rng.range_int(latency_min, latency_max)


func outcome() -> Outcome:
	if not next.is_empty():
		return next.pop_front()
	var drawn := _rng.range_int(0, 999)
	if drawn < fail_per_mille:
		return Outcome.FAIL
	if drawn < fail_per_mille + lose_per_mille:
		return Outcome.LOSE
	return Outcome.NONE
