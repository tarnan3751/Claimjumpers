class_name AtomicFile
extends RefCounted
## Writes a file whole or not at all: the text goes to a temporary file beside it, which takes its
## name once it has been read back and found whole. A game killed, or a disk filled, in the middle of
## a write leaves the file as it was, where writing over it would leave it cut short and unreadable.
## A temporary file a killed write left behind is never read, and the next write replaces it.
##
## The reading back is what finds a full disk: the last part of a text is written as the file closes,
## and the engine reports no failure of that. All of it is compared, not its length alone, because it
## costs next to nothing (a 50 KB save read back and compared in under 0.1 ms on the development Mac)
## and says the very thing that matters.
##
## It is no guard against the power failing: nothing makes the disk hold the temporary file before the
## name moves to it, and what is read back may come from the system's memory.

const TEMPORARY := ".tmp"


## OK, or why the file is as it was.
static func write(path: String, text: String) -> Error:
	var temporary := path + TEMPORARY
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var bytes := text.to_utf8_buffer()
	file.store_buffer(bytes)
	file.close()
	return put_in_place(temporary, path, bytes)


## Gives `temporary` the name `path` if it holds `bytes` and nothing else; else removes it. Apart from
## write() so that a test can cut the file short between the two.
static func put_in_place(temporary: String, path: String, bytes: PackedByteArray) -> Error:
	if FileAccess.get_file_as_bytes(temporary) != bytes:
		DirAccess.remove_absolute(temporary)
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(temporary, path)
