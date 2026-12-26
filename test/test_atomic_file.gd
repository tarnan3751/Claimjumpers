extends TestCase
## A file written whole or not at all.

var path: String


func before_each() -> void:
	path = OS.get_cache_dir().path_join("space-game-test-atomic-%d.json" % OS.get_process_id())
	DirAccess.remove_absolute(path)


func _clean() -> void:
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)


func test_it_writes_and_writes_over() -> void:
	assert_eq(AtomicFile.write(path, "a long first text"), OK)
	assert_eq(FileAccess.get_file_as_string(path), "a long first text")
	assert_eq(AtomicFile.write(path, "second"), OK, "over the file there")
	assert_eq(FileAccess.get_file_as_string(path), "second")
	assert_false(FileAccess.file_exists(path + AtomicFile.TEMPORARY), "nothing left beside it")
	_clean()


func test_a_killed_writes_leftover_is_replaced() -> void:
	AtomicFile.write(path, "whole")
	var cut := FileAccess.open(path + AtomicFile.TEMPORARY, FileAccess.WRITE)
	cut.store_string("a longer text than the next, cut sho")
	cut.close()
	assert_eq(FileAccess.get_file_as_string(path), "whole", "the file is as it was")
	assert_eq(AtomicFile.write(path, "next"), OK)
	assert_eq(FileAccess.get_file_as_string(path), "next")
	assert_false(FileAccess.file_exists(path + AtomicFile.TEMPORARY))
	_clean()


## As a disk filled in the last part of a write leaves it, which the engine reports nothing of.
func test_a_short_write_leaves_the_file() -> void:
	var temporary := path + AtomicFile.TEMPORARY
	var text := "0123456789".repeat(5000)
	AtomicFile.write(path, "whole")
	for written: String in ["", text.left(1), text.left(text.length() - 1), text + "0", text.left(text.length() - 1) + "x"]:
		var file := FileAccess.open(temporary, FileAccess.WRITE)
		file.store_string(written)
		file.close()
		assert_eq(AtomicFile.put_in_place(temporary, path, text.to_utf8_buffer()), ERR_FILE_CANT_WRITE,
			"%d of %d bytes" % [written.length(), text.length()])
		assert_eq(FileAccess.get_file_as_string(path), "whole")
		assert_false(FileAccess.file_exists(temporary), "and nothing is left of it")
	assert_eq(AtomicFile.write(path, "é…😀"), OK, "bytes are compared, not characters")
	assert_eq(FileAccess.get_file_as_string(path), "é…😀")
	_clean()


func test_a_write_that_fails_leaves_the_file() -> void:
	AtomicFile.write(path, "whole")
	# A directory where the temporary file goes: it cannot be opened.
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	assert_true(AtomicFile.write(path, "next") != OK)
	assert_eq(FileAccess.get_file_as_string(path), "whole")
	_clean()
