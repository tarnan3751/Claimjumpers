extends TestCase
## The client's session: signing in, renewing, losing the server and finding it again.

const Net := preload("res://test/support/net.gd")

var net: Net
var backend: LocalBackend
var client: OnlineClient
var time: TimeSource
var statuses: Array[OnlineClient.Status]
var device_path: String


func before_each() -> void:
	net = Net.new()
	time = TimeSource.new()
	time.override = net.clock
	backend = net.backend()
	device_path = OS.get_cache_dir().path_join("space-game-test-device-%d.json" % OS.get_process_id())
	DirAccess.remove_absolute(device_path)
	client = OnlineClient.new()
	client.setup(backend, time, device_path)
	statuses = []
	client.status_changed.connect(func(status: OnlineClient.Status) -> void: statuses.append(status))


func _done() -> void:
	client.free()
	DirAccess.remove_absolute(device_path)


## Runs what is due, whatever its time, to its end.
func _beat() -> void:
	client.wake()
	client.tick(Time.get_ticks_msec())
	Net.settle(backend, func() -> bool: return not client._busy)


func test_it_signs_in() -> void:
	_beat()
	assert_eq(statuses, [OnlineClient.Status.CONNECTING, OnlineClient.Status.ONLINE] as Array[OnlineClient.Status])
	assert_true(client.is_online() and client.session.user_id != "")
	var waits := client._next_at - Time.get_ticks_msec()
	assert_true(waits > (OnlineClient.BEAT_SECONDS - 5) * 1000, "the next beat in %d ms" % waits)
	_done()


func test_the_device_file_keeps_the_account() -> void:
	_beat()
	var first := client._device_id
	client.free()
	client = OnlineClient.new()
	client.setup(net.backend(), time, device_path)
	assert_eq(client._device_id, first)
	_done()


func test_a_device_file_no_server_would_take_is_replaced() -> void:
	for text: String in ["", "nonsense", "[1]", "{}", '{"device_id":"ab"}', '{"device_id":[1]}', '{"device_id":null}',
			'{"device_id":12345678901}', '{"device_id":"%s"}' % "x".repeat(200), '{"device_id":"a device id\\u000b"}']:
		client.free()
		var file := FileAccess.open(device_path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		backend = net.backend()
		client = OnlineClient.new()
		client.setup(backend, time, device_path)
		_beat()
		assert_true(client.is_online(), "signs in after %s" % text.left(30))
		assert_eq(OnlineClient._load_device_id(device_path), client._device_id, "and keeps the new id")
	_done()


func test_it_renews_its_token() -> void:
	_beat()
	var token := backend.token
	var user := client.session.user_id
	_beat()
	assert_eq(backend.token, token, "a fresh one is kept")
	net.at += OnlineHost.TOKEN_SECONDS - 5
	_beat()
	assert_true(backend.token != token, "renewed before it expires")
	net.at += OnlineHost.REFRESH_SECONDS * 2
	_beat()
	assert_true(client.is_online(), "signed in afresh once the refresh token has expired too")
	assert_eq(client.session.user_id, user)
	assert_eq(statuses.size(), 2, "with no break in the session")
	_done()


func test_it_survives_an_outage() -> void:
	_beat()
	var user := client.session.user_id
	backend.set_down(true)
	assert_eq(client.status, OnlineClient.Status.OFFLINE, "the socket's end tells at once")
	var waits: Array[int] = []
	for i: int in 7:
		client._next_at = 0
		client.tick(Time.get_ticks_msec())
		Net.settle(backend, func() -> bool: return not client._busy)
		waits.append(roundi((client._next_at - Time.get_ticks_msec()) / 1000.0))
	assert_eq(waits, [2, 4, 8, 16, 32, 60, 60] as Array[int])
	backend.set_down(false)
	_beat()
	assert_true(client.is_online())
	assert_eq(client.session.user_id, user)
	assert_eq(client._retry_seconds, OnlineClient.RETRY_MIN_SECONDS)
	_done()


func test_a_beat_with_no_answer_ends_the_session() -> void:
	_beat()
	backend.faults.next = [FaultPlan.Outcome.LOSE]
	_beat()
	assert_eq(client.status, OnlineClient.Status.OFFLINE)
	_beat()
	assert_true(client.is_online())
	_done()


func test_a_beat_refused_a_new_sign_in_ends_the_session() -> void:
	_beat()
	# The server knows neither token any more, and does not take the device's id.
	net.at += OnlineHost.REFRESH_SECONDS * 2
	client._device_id = "short"
	client.wake()
	client.tick(Time.get_ticks_msec())
	Net.settle(backend, func() -> bool: return client.status != OnlineClient.Status.ONLINE)
	assert_eq(client.status, OnlineClient.Status.OFFLINE)
	Net.settle(backend, func() -> bool: return not client._busy)
	client._device_id = "device-number-one"
	_beat()
	assert_true(client.is_online(), "and it finds its way back")
	_done()


func test_a_wake_during_an_attempt_is_kept() -> void:
	client.tick(Time.get_ticks_msec())
	client.wake()
	Net.settle(backend, func() -> bool: return not client._busy)
	assert_eq(client._next_at, 0)
	_done()


func test_without_a_backend_it_is_off() -> void:
	client.free()
	client = OnlineClient.new()
	client.setup(null, time, device_path)
	DirAccess.remove_absolute(device_path)
	client.tick(Time.get_ticks_msec())
	assert_eq(client.status, OnlineClient.Status.OFF)
	assert_false(FileAccess.file_exists(device_path), "and makes no file")
	client.free()
