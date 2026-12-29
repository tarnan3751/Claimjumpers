extends HostStorage
## A store on which another server's request runs whole behind the read `left` counts down to: two servers on one
## store, for tests.
## Use with: const Between := preload("res://test/support/between.gd")

const World := preload("res://test/support/online_world.gd")

var left: int = 0
var then: Callable


func _init(store: HostStorage) -> void:
	_objects = store._objects
	_texts = store._texts


func find(collection: String, key: String, user_id: String) -> Dictionary:
	var found := super(collection, key, user_id).duplicate(true)
	left -= 1
	if left == 0:
		then.call()
	return found


## Runs `outer`, a function of the world's host, with `inner`, one of another server's on the same store, behind each of
## its reads in turn, the world as it was each time; each is given its server's functions. An `outer` told of a conflict
## is begun again, as the real server's functions are. `after` looks at what came of each, given how the two were
## answered and where. Some are told of one, or with `is_told` false none, the
## host having begun them again itself or passed over what could not be stored.
static func at_every_read(test: TestCase, world: World, outer: Callable, inner: Callable, after: Callable, is_told: bool = true) -> void:
	var file := world.host.to_text()
	var tokens := world.host._tokens
	var saves := {}
	for user: String in world.bases:
		saves[user] = world.bases[user].to_dict()
	var conflicts := 0
	for k: int in range(1, 200):
		_put_back(world, file, tokens)
		for user: String in saves:
			world.bases[user] = BaseState.from_dict(world.catalog, saves[user])
		var second := OnlineHost.new("another server")
		second.storage = world.host.storage
		var others := OnlineRpcs.new(second, world.catalog)
		var said := {}
		var store: HostStorage = new(world.host.storage)
		store.left = k
		store.then = func() -> void: said["inner"] = inner.call(others)
		world.rpcs._objects._storage = store
		var first: Dictionary = outer.call(world.rpcs)
		world.rpcs._objects._storage = world.host.storage
		if store.left > 0:
			test.assert_true(k > 5, "%d reads" % (k - 1))
			test.assert_eq(conflicts > 0, is_told, "some of them were in the way of each other")
			# As it was before the first of them, for what comes next.
			_put_back(world, file, tokens)
			return
		if not first["ok"] and first["code"] == BackendResult.CONFLICT:
			conflicts += 1
			first = outer.call(world.rpcs)
		after.call(first, said["inner"], "behind read %d" % k)
	test.assert_true(false, "it never came to an end")


static func _put_back(world: World, file: String, tokens: Dictionary) -> void:
	world.host = OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH))
	world.host._tokens = tokens
	world.rpcs = OnlineRpcs.new(world.host, world.catalog)
