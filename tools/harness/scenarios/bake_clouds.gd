extends HarnessScenario
## The cloud catalog's generator (docs/reference/art-style.md, **Liquids**): draws the twenty-six
## pieces a gas giant's top clouds are laid out from (CloudSea) and writes their sheet,
## `assets/textures/cloud_pieces.png` (CloudSea.PIECE_SHEET), with a copy and a picture to look at in
## the output directory. Rendered only, and only when asked: `tools/harness/run.sh bake_clouds
## --rendered`; the sheet is committed with its `.import`, so the game never draws one.
##
## Each piece is a place in the sea of the mock-up the maintainer chose from (Cumulus Sea's top layer),
## cut out by a soft window (cloud_piece.gdshader, which holds the mock-up's lines): PIECES gives
## each its place in that sea, its window's two half lengths, the window's turn and the two phases of
## its edge's wander. The first fourteen are banks (the first five with a tower near the middle), the
## next six puffs, the last six large clouds, each twice a bank's reach. The sheet keeps each piece's
## shape from straight above, its top's and its underside's heights, 16 bits each.
##
## Checked: every piece holds cloud and stands clear of its cell's edge, and no top stands over
## TALLEST, so that pieces joined in a layout stay under the land's level (CloudSea.SINK). Each
## piece's measure is logged.

const PIECE_SHADER := preload("res://src/game/cloud_piece.gdshader")
const SHEET_SIZE := 2048
## The sheet: in its upper two thirds the banks and puffs (left) and four large clouds (right); its
## lower third a row of large clouds' cells, the first two filled.
const SHEET := Vector2i(SHEET_SIZE * 2, SHEET_SIZE * 3 / 2)
const PIECES: Array[Array] = [
	[-141.0, 170.9, 12.5, 10.0, 4.00, 3.85, 4.95],
	[-12.6, 38.0, 15.5, 15.0, 1.50, 2.52, 5.05],
	[-64.1, -295.6, 14.1, 11.4, 4.59, 6.22, 4.96],
	[-300.0, 116.4, 12.3, 11.2, 3.80, 2.16, 5.08],
	[116.6, -168.0, 15.5, 14.1, 6.12, 0.51, 0.64],
	[-364.1, -262.2, 15.4, 13.1, 3.03, 6.19, 3.83],
	[115.5, 218.1, 10.9, 9.2, 2.16, 4.04, 5.24],
	[-328.4, -138.4, 13.8, 11.5, 4.47, 1.25, 5.59],
	[-7.1, -40.5, 15.2, 11.5, 0.55, 5.94, 4.54],
	[157.3, -239.9, 12.3, 9.2, 0.53, 1.00, 6.24],
	[-307.6, -200.9, 13.3, 10.3, 2.92, 4.12, 3.84],
	[-9.3, 140.8, 15.5, 12.9, 5.89, 0.98, 3.44],
	[74.1, -98.7, 11.0, 9.2, 4.56, 0.65, 4.71],
	[-107.2, 15.8, 13.9, 10.3, 1.22, 5.49, 0.18],
	[22.2, 167.1, 5.7, 4.6, 5.64, 4.16, 5.12],
	[8.4, 163.6, 7.6, 7.2, 0.95, 3.21, 5.48],
	[138.0, -175.1, 5.9, 4.9, 0.76, 0.39, 4.29],
	[138.2, 191.6, 5.6, 5.5, 0.27, 0.61, 2.84],
	[-218.3, -87.2, 7.6, 6.9, 1.25, 1.74, 3.19],
	[188.0, 213.9, 7.6, 6.2, 1.27, 2.81, 2.62],
	[240.0, -430.0, 30.0, 26.0, 4.18, 1.51, 0.58],
	[370.0, -410.0, 30.0, 25.0, 0.95, 3.66, 4.41],
	[-200.0, -450.0, 30.0, 24.5, 0.14, 2.46, 2.29],
	[-480.0, 460.0, 29.5, 25.0, 0.34, 3.11, 3.68],
	[420.0, 0.0, 30.0, 21.0, 4.25, 3.17, 0.27],
	[270.0, 520.0, 28.5, 26.0, 0.87, 2.08, 0.95],
]
## The heights the sheet keeps (cloud_piece.gdshader's FROM and RANGE), and the highest a top may
## stand.
const FROM := -14.0
const RANGE := 20.0
const TALLEST := 0.0


func run(main: MainScript) -> void:
	check(PIECES.size() == 26, "the catalog has twenty-six pieces (%d)" % PIECES.size())
	if harness.headless:
		check(ResourceLoader.exists(CloudSea.PIECE_SHEET), "the sheet %s is committed" % CloudSea.PIECE_SHEET)
		say("the sheet is not baked (headless: nothing is drawn)")
		return
	var at: Array[Vector4] = []
	var window: Array[Vector4] = []
	for piece: Array in PIECES:
		at.append(Vector4(piece[0], piece[1], piece[2], piece[3]))
		window.append(Vector4(piece[4], piece[5], piece[6], 0.0))
	var material := ShaderMaterial.new()
	material.shader = PIECE_SHADER
	material.set_shader_parameter("piece_at", at)
	material.set_shader_parameter("piece_window", window)
	var picture := SubViewport.new()
	picture.disable_3d = true
	picture.transparent_bg = true
	picture.size = SHEET
	picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet := ColorRect.new()
	sheet.size = Vector2(SHEET)
	sheet.material = material
	picture.add_child(sheet)
	main.add_child(picture)
	await frames(4)
	var image := picture.get_texture().get_image()
	check(image.get_format() == Image.FORMAT_RGBA8, "the sheet is read back in 8 bits a channel (format %d)" % image.get_format())
	main.remove_child(picture)
	picture.queue_free()
	var path := ProjectSettings.globalize_path(CloudSea.PIECE_SHEET)
	check(image.save_png(path) == OK, "the sheet is written to %s" % path)
	image.save_png(harness.out_dir.path_join("cloud_pieces.png"))
	_report(image)


## Each piece's measure (its tallest top, the share of its cell it covers, how near its cloud comes
## to the cell's edge), and a picture of the tops as light to look at.
func _report(image: Image) -> void:
	var seen := Image.create(SHEET.x, SHEET.y, false, Image.FORMAT_RGB8)
	seen.fill(Color(0.1, 0.1, 0.25))
	var tallest := -100.0
	for k: int in PIECES.size():
		var cell := piece_cell(k)
		var top_most := -100.0
		var covered := 0
		var edge := 0
		for y: int in range(0, cell.size.y, 2):
			for x: int in range(0, cell.size.x, 2):
				var c := image.get_pixel(cell.position.x + x, cell.position.y + y)
				var top := FROM + RANGE * (c.r8 * 256 + c.g8) / 65535.0
				var under := FROM + RANGE * (c.b8 * 256 + c.a8) / 65535.0
				if top > under:
					covered += 1
					top_most = maxf(top_most, top)
					if x < 3 or y < 3 or x >= cell.size.x - 3 or y >= cell.size.y - 3:
						edge += 1
					var light := clampf((top + 12.0) / 17.0, 0.0, 1.0)
					seen.set_pixel(cell.position.x + x, cell.position.y + y, Color(light, light, light))
				else:
					seen.set_pixel(cell.position.x + x, cell.position.y + y, Color(0.1, 0.1, 0.25))
		tallest = maxf(tallest, top_most)
		say("piece %d: tallest %.2f, covers %d%% of its cell, %d texels on the cell's edge" % [k, top_most, 400 * covered / (cell.size.x * cell.size.y), edge])
		check(covered > 0, "piece %d holds cloud" % k)
		check(edge == 0, "piece %d stands clear of its cell's edge" % k)
	check(tallest <= TALLEST, "no top stands over %.1f (the tallest at %.2f)" % [TALLEST, tallest])
	seen.save_png(harness.out_dir.path_join("cloud_pieces-tops.png"))


## Piece k's cell on the sheet (cloud_piece.gdshader's layout).
static func piece_cell(k: int) -> Rect2i:
	var bank := SHEET_SIZE / 4
	if k >= 24:
		return Rect2i(Vector2i((k - 24) * bank * 2, SHEET_SIZE), Vector2i(bank * 2, bank * 2))
	if k >= 20:
		return Rect2i(Vector2i(SHEET_SIZE, 0) + Vector2i((k - 20) % 2, (k - 20) / 2) * bank * 2, Vector2i(bank * 2, bank * 2))
	if k < 14:
		return Rect2i(Vector2i(k % 4, k / 4) * bank, Vector2i(bank, bank))
	var slot := 14 + (k - 14) / 4
	var quarter := (k - 14) % 4
	return Rect2i(Vector2i(slot % 4, slot / 4) * bank + Vector2i(quarter % 2, quarter / 2) * (bank / 2), Vector2i(bank / 2, bank / 2))
