class_name OutpostLayouts
extends Node
## The expedition fields laid out off the main thread (docs/reference/hud.md, **System map**,
## **Layouts**), for a screen that shows them: a node the screen adds under itself, asked for a
## state's sector (request) and told when that is no longer wanted (release).
##
## A field (OutpostGenerator.generate_field, up to 25 ms for a hard field, about 100 ms for six of an
## epoch's five to seven at Command Center 10) is laid out by one WorkerThreadPool task (LayoutJob),
## started in _process while the fields are wanted and collected there as it finishes, one a frame;
## field_ready says each one kept. They are kept for the sector's seed and epoch, so a scan or
## another base lays them out again (a task of an older epoch is collected and dropped). The generator touches only
## its own state, its SeededRng and the Catalog, which nothing writes after loading, and a task is
## handed the sector's numbers, not the BaseState. field_now gives a field at once, waiting for
## its task or laying it out then if none is running. Released, the tasks running are left to
## finish and be collected, and none starts; leaving the tree waits for every one and drops its
## result, so the game quits cleanly with tasks in flight. Nothing is laid out per frame once they
## are all in, and processing stops. The fields kept outlast a release, so a screen closed and
## opened again within an epoch finds them laid out.
##
## Threading: every call, and field_ready, happens on the main thread (the node must be in the tree
## for its _process); only the tasks run elsewhere, on copies of the sector's numbers. A field
## handed out is the one kept, shared with every caller: read it, never change it
## (OutpostGenerator.battle_setup copies what it keeps).
##
## A sector that moved on (a scan, another base) is not followed until the next request: while its
## seed or epoch differs from the last request's, no task starts and field_now lays nothing out
## (it gives {}), so a field of one epoch is never kept in another's slot.

## Field `index` of the sector requested has been laid out and kept: field(index) gives it.
signal field_ready(index: int)

var _catalog: Catalog
## The state of the last request; its sector is read as each task starts.
var _state: BaseState
## Whether the fields are wanted (requested and not released): only then do tasks start; and the
## one field wanted, -1 for all.
var _wanted: bool = false
var _only: int = -1
## The fields laid out, by index ({} until laid out), one per field of the sector's seed and epoch
## below.
var _layouts: Array[Dictionary] = []
var _layouts_seed: int = -1
var _layouts_epoch: int = -1
## The layout tasks running or finished and not collected yet, oldest first.
var _jobs: Array[LayoutJob] = []


## One field laid out on a WorkerThreadPool thread: its inputs, copied from the sector on the main
## thread, and, once the task has finished, its layout. Only the task writes `field`, and the main
## thread reads it only after wait_for_task_completion.
class LayoutJob:
	var catalog: Catalog
	var sector_seed: int
	var epoch: int
	var index: int
	var cc: int
	var capacity: Dictionary[String, int]
	var task: int = -1
	var field: Dictionary = {}

	func run() -> void:
		field = OutpostGenerator.generate_field(catalog, sector_seed, epoch, index, cc, capacity)


func setup(catalog: Catalog) -> void:
	_catalog = catalog
	set_process(false)


## Wants the fields of `state`'s sector laid out, all of them or field `index` alone: their tasks
## start from the next _process. True when the sector's seed or epoch has changed since the last
## request, and every field kept was dropped.
func request(state: BaseState, index: int = -1) -> bool:
	_state = state
	_wanted = true
	_only = index
	var changed := state.sector.sector_seed != _layouts_seed or state.sector.epoch != _layouts_epoch
	if changed:
		_layouts_seed = state.sector.sector_seed
		_layouts_epoch = state.sector.epoch
		_layouts.resize(state.sector.field_count(_catalog))
		for i: int in _layouts.size():
			_layouts[i] = {}
	set_process(not _jobs.is_empty() or _layouts.has({}))
	return changed


## No more tasks start until the next request; those running finish and are collected.
func release() -> void:
	_wanted = false


## Field `index` of the sector requested, {} until it is laid out (or for an index that is not a
## field).
func field(index: int) -> Dictionary:
	if index < 0 or index >= _layouts.size():
		return {}
	return _layouts[index]


## Field `index` now: kept, or its task's result waited for, or laid out here with none running
## (field_ready says so either way); {} for an index that is not a field, before any request, or
## while the sector has moved on since the last request.
func field_now(index: int) -> Dictionary:
	if _state == null or index < 0 or index >= _layouts.size() or not _current():
		return {}
	if _layouts[index].is_empty():
		var running := _running(index)
		if running >= 0:
			_collect(running)
		else:
			_layouts[index] = OutpostGenerator.generate(_catalog, _state, index)
			field_ready.emit(index)
	return _layouts[index]


## Whether every field of the sector requested is laid out.
func is_done() -> bool:
	return not _layouts.has({})


## While the fields are wanted with some missing, or tasks run: the missing fields' tasks started,
## and one finished task a frame collected; it stops once none is left.
func _process(_delta: float) -> void:
	if _wanted and _state != null and _current():
		_start_jobs()
	for i: int in _jobs.size():
		if WorkerThreadPool.is_task_completed(_jobs[i].task):
			_collect(i)
			break
	if _jobs.is_empty():
		set_process(false)


## Every task waited for and its result dropped, saying nothing: the node is going.
func _exit_tree() -> void:
	for job: LayoutJob in _jobs:
		WorkerThreadPool.wait_for_task_completion(job.task)
	_jobs.clear()


## Whether the state's sector is still the one the last request kept the fields for.
func _current() -> bool:
	return _state.sector.sector_seed == _layouts_seed and _state.sector.epoch == _layouts_epoch


## A task for every field of the sector requested (or the one field) that is not laid out and has no
## task running.
func _start_jobs() -> void:
	var sector := _state.sector
	for index: int in _layouts.size():
		if _layouts[index].is_empty() and _running(index) == -1 and (_only < 0 or _only == index):
			var job := LayoutJob.new()
			job.catalog = _catalog
			job.sector_seed = sector.sector_seed
			job.epoch = sector.epoch
			job.index = index
			job.cc = sector.cc
			job.capacity = sector.capacity.duplicate()
			job.task = WorkerThreadPool.add_task(job.run, false, "Lay out an expedition field")
			_jobs.append(job)


## The position in _jobs of field `index`'s task for the sector requested, -1 for none.
func _running(index: int) -> int:
	for i: int in _jobs.size():
		var job := _jobs[i]
		if job.index == index and job.sector_seed == _layouts_seed and job.epoch == _layouts_epoch:
			return i
	return -1


## Waits for task `i` of _jobs (at once when it has finished) and takes it out; its field is kept,
## and said, when it is of the sector requested and still missing.
func _collect(i: int) -> void:
	var job := _jobs[i]
	_jobs.remove_at(i)
	WorkerThreadPool.wait_for_task_completion(job.task)
	if job.sector_seed == _layouts_seed and job.epoch == _layouts_epoch and _layouts[job.index].is_empty():
		_layouts[job.index] = job.field
		field_ready.emit(job.index)
