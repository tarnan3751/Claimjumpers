extends TestCase
## The versions a request's writes are held to (docs/reference/online.md, **The RPCs**): two servers on one store,
## the second's request falling between the first's reads.

var storage: HostStorage
var one: OnlineObjects
var other: OnlineObjects


func before_each() -> void:
	storage = HostStorage.new()
	one = OnlineObjects.new(storage)
	other = OnlineObjects.new(storage)
	assert_eq(_write(one, "ann", {"n": 1}), "")
	one.begin(1)


func _write(objects: OnlineObjects, user: String, value: Dictionary) -> String:
	return objects.commit([{"collection": "guard", "key": user, "user_id": user, "value": value}], [], 5)


func test_a_write_is_held_to_the_first_read() -> void:
	assert_eq(one.read("guard", "ann", "ann"), {"n": 1})
	other.read("guard", "ann", "ann")
	assert_eq(_write(other, "ann", {"n": 2}), "")
	assert_eq(one.read("guard", "ann", "ann"), {"n": 2}, "read again it is as it is")
	assert_eq(_write(one, "ann", {"n": 3}), BackendResult.CONFLICT, "but what came of the first look is not stored")
	one.begin(1)
	one.read("guard", "ann", "ann")
	assert_eq(_write(one, "ann", {"n": 3}), "", "begun again it is")


func test_a_request_goes_on_from_its_own_writes() -> void:
	one.read("guard", "ann", "ann")
	assert_eq(_write(one, "ann", {"n": 2}), "")
	assert_eq(_write(one, "ann", {"n": 3}), "")
	one.remove("guard", "ann", "ann")
	assert_eq(one.read("guard", "ann", "ann"), {})
	assert_eq(_write(one, "ann", {"n": 4}), "", "and may make anew what it let go of")
	assert_eq(_write(one, "bob", {"n": 1}), "")


func test_what_was_not_read_is_only_created() -> void:
	assert_eq(_write(other, "ann", {"n": 9}), BackendResult.CONFLICT)
