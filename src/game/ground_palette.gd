class_name GroundPalette
extends RefCounted
## The colours a landscape is drawn in (BaseView; docs/reference/art-style.md, **Environment**):
## the field's dust, light, dark and plate, the terrain's dust, light and dark, the rocks' sides
## and tops, and the crystal outcrops' three shards. new() gives the home base's, MaterialKit's
## roles, which the base, the practice raid and any battle with no planet keep; of_planet() gives
## a target planet's, of_player() another player's planet's, for a battle fought on it.
##
## A planet's palette is derived from its colours by rule, not copied (derive): every role keeps
## its place relative to the home's, moved in OKLCh (Oklab's perceptual lightness, chroma and hue)
## to the planet's hue. The ground roles follow the planet's ground colour, the rocks' (the
## terrain's steep faces and strata too) its second colour; its lit marks lean a little towards
## the second, and its outcrops glow in its glow colour. A planet's chroma scales the roles'
## (C_SHARE): a pale world's ground is greyer, a vivid one's never louder than the home's. Its
## lightness moves theirs only a little either way (L_FOLLOW, L_REACH), so on any planet the
## buildings' hulls stay the lightest things on screen and the ink and the units read as on the
## violet. Ground near the deploy mask's red is turned away from it (MASK_TURN), pink or coral, so
## the red zone shows and the ground keeps its colour; where its dust still lies near the red, the
## mask is drawn stronger on it (mask_boost, MASK_CONTRAST).
## A colour out of the screen's gamut loses chroma until it fits.

## How much of the planet's lightness (Oklab L), against the home reference's, the roles follow,
## and how far they move at most down and up.
const L_FOLLOW := 0.5
const L_REACH := Vector2(0.07, 0.18)
## The share of a role's chroma a planet leaves it, its chroma over the home reference's held
## within these: the least (a near-grey ice world's ground keeps a tint of its hue) and the most
## (no planet's ground is as loud as the home's violet).
const C_SHARE := Vector2(0.4, 0.6)
## A planet's ground hue within MASK_TURN of the deploy mask's red (turns) is turned away from it to
## MASK_TURN, towards the side its own hue lies on (pink or coral), its chroma kept.
const MASK_TURN := 0.07
## Yellow ground reads olive at a battlefield's lightness: a ground hue within YELLOW.y of YELLOW.x
## (OK hue, degrees) is turned YELLOW_WARM degrees towards amber, eased out to YELLOW.z, so a cream or
## yellow world gives warm sand or gold.
const YELLOW := Vector3(110.0, 15.0, 30.0)
const YELLOW_WARM := 18.0
## A planet colour of chroma under GREY_CHROMA has no hue to speak of (grey, black, white): the
## roles keep the reference's hue rather than one of float noise.
const GREY_CHROMA := 0.002
## The deploy mask is drawn stronger on a ground whose dust lies nearer its red than the home's,
## by what brings its contrast (the red's sRGB distance from the field's dust, times the strength)
## to MASK_CONTRAST of the home's, MASK_BOOST_MOST times the home's strength at most.
const MASK_CONTRAST := 0.6
const MASK_BOOST_MOST := 1.6
## The deploy mask's red (ground.gdshader's deploy_color).
const MASK_RED := Color(0.902, 0.224, 0.275)
## How far the lit marks' tones lean towards the second colour's lit rock.
const MARK_ACCENT := 0.3
## The outcrops' glow: its OK-HSL saturation and lightness are held within these; the second shard
## colour is the glow's hue turned GLOW_TURN, the third the second colour lit.
const GLOW_SATURATION := Vector2(0.55, 0.9)
const GLOW_LIGHTNESS := Vector2(0.62, 0.8)
const GLOW_TURN := 0.06
## A water's foam: its shallows this far towards white.
const LIQUID_EDGE := 0.75
## An ice world's deep shade: its ground this much darker (Oklab L), at least this chroma, its hue
## turned ICE_DEEP_TURN of the way to ICE_BLUE's.
const ICE_DEEP := Vector2(0.18, 0.06)
const ICE_BLUE := Color(0.35, 0.55, 0.9)
const ICE_DEEP_TURN := 0.5
## A water's open sea is the colour it takes (the planet's sea), its lightness (Oklab L) held within
## SEA_LIGHTNESS and its chroma at least SEA_CHROMA, so no sea reads as earth, however dark or grey
## the planet's; its mid water SEA_STEP lighter and its shallows SEA_SHALLOWS lighter, their chroma
## held (the shallows' SEA_SHALLOW_CHROMA of it), their hue turned SEA_TURN and twice that (radians)
## towards SEA_TURN_TO (OK hue, green-cyan): depth told by a modest step in lightness and a small
## turn of hue, never by losing chroma.
const SEA_LIGHTNESS := Vector2(0.6, 0.74)
const SEA_CHROMA := 0.11
const SEA_STEP := 0.06
const SEA_SHALLOWS := 0.15
const SEA_SHALLOW_CHROMA := 0.85
const SEA_TURN := 0.12
const SEA_TURN_TO := 3.0
## A cloud sea's deep: its two bands in the giant's ground colour and its second colour at these
## lightnesses (Oklab L), their chroma at least CLOUD_BAND_CHROMA, and CLOUD_HAZE of the way towards
## the clouds' lit tone.
const CLOUD_BANDS := Vector2(0.72, 0.62)
const CLOUD_BAND_CHROMA := 0.08
const CLOUD_HAZE := 0.2
## Lava's shallows and its deep (its brightest, away from the shore): the glow at these OK-HSL
## lightnesses. A cloud sea's clouds' lit tone and body tone: the field's and the terrain's light tones
## this far towards white.
const LAVA_LIGHTNESS := Vector2(0.68, 0.84)
const CLOUD_PALE := Vector2(0.6, 0.1)

var field := MaterialKit.FIELD
var field_light := MaterialKit.FIELD_LIGHT
var field_dark := MaterialKit.FIELD_DARK
var field_plate := MaterialKit.FIELD_PLATE
var terrain := MaterialKit.TERRAIN
var terrain_light := MaterialKit.TERRAIN_LIGHT
var terrain_dark := MaterialKit.TERRAIN_DARK
var rock := MaterialKit.ROCK
var rock_lit := MaterialKit.ROCK_LIT
var shards: Array[Color] = [MaterialKit.CRYSTAL, MaterialKit.METAL, MaterialKit.ANTIMATTER]
## How much stronger the deploy mask is drawn on this ground than on the home's (MASK_CONTRAST).
var mask_boost := 1.0
## A liquid's colours round a planet's land (Biome.liquid; liquid.gdshader): its shallows, its
## deep and its shore line. The home has none.
var liquid_shallow := Color.BLACK
var liquid_mid := Color.BLACK
var liquid_deep := Color.BLACK
var liquid_edge := Color.WHITE
## A cloud sea's deep: its second band's tone (liquid_deep the first).
var liquid_band := Color.BLACK
## Whether these are the home's roles (new()), which the kit's shared terrain material draws.
var home := true


## The palette of a battle on `seed`'s target planet: derive() from its ground colours
## (PlanetModels.ground_colours). The same seed always gives the same palette.
static func of_planet(seed: int) -> GroundPalette:
	var colours := PlanetModels.ground_colours(seed)
	var kind := PlanetModels.body_kind(seed)
	# An ocean world's field stands on its land, its second colour; its sea is the liquid round it.
	# An ice world's steep faces (its crevasses' walls) are its ice's own deep shade, a darker,
	# bluer step of its ground, not its second colour.
	var made: GroundPalette
	match kind:
		"ocean":
			made = derive(colours[1], colours[0], colours[2])
		"ice":
			var ice := _lch(colours[0])
			var deep := Vector3(ice.x - ICE_DEEP.x, maxf(ice.y, ICE_DEEP.y),
				ice.z + angle_difference(ice.z, _lch(ICE_BLUE).z) * ICE_DEEP_TURN)
			made = derive(colours[0], _from_lch(deep), colours[2])
		_:
			made = derive(colours[0], colours[1], colours[2])
	match kind:
		"ocean":
			made._water(_lch(colours[0]))
		"jungle":
			made._water(_lch(colours[1]))
		"fungal":
			made._water(_lch(colours[2]))
		"molten", "crystal":
			var lava := made.shards[0]
			made.liquid_shallow = Color.from_ok_hsl(lava.ok_hsl_h, lava.ok_hsl_s, LAVA_LIGHTNESS.x)
			made.liquid_deep = Color.from_ok_hsl(lava.ok_hsl_h, lava.ok_hsl_s, LAVA_LIGHTNESS.y)
		"giant":
			# The clouds' lit tone near white with the land's tint, their body tone the land's light
			# tone paled, and the deep in the giant's own two colours, saturated, mid-light and hazy
			# (CLOUD_BANDS).
			made.liquid_shallow = made.field_light.lerp(Color.WHITE, CLOUD_PALE.x)
			made.liquid_mid = made.terrain_light.lerp(Color.WHITE, CLOUD_PALE.y)
			for k: int in 2:
				var band := _planet_lch(colours[k], MaterialKit.TERRAIN)
				var tone := _from_lch(Vector3(CLOUD_BANDS[k], maxf(band.y, CLOUD_BAND_CHROMA), band.z))
				tone = tone.lerp(made.liquid_shallow, CLOUD_HAZE)
				if k == 0:
					made.liquid_deep = tone
				else:
					made.liquid_band = tone
	return made


## The palette of a battle on another player's planet of `hue` (RaidTargets.player_hue): derive() from
## its ground's colours, with the outcrops in the resources' three as on the home's, which the planet
## shows from space.
static func of_player(hue: float) -> GroundPalette:
	var colours := PlanetModels.player_colours(hue)
	var made := derive(colours[0], colours[1], MaterialKit.CRYSTAL)
	made.shards = GroundPalette.new().shards
	return made


## A water's colours (a sea, a stream, a spore pool) from the colour `liquid` (OKLCh) it takes, by
## the rule in SEA_LIGHTNESS's comment; its foam the shallows LIQUID_EDGE towards white.
func _water(liquid: Vector3) -> void:
	var sea := Vector3(clampf(liquid.x, SEA_LIGHTNESS.x, SEA_LIGHTNESS.y), maxf(liquid.y, SEA_CHROMA), liquid.z)
	var turn := signf(angle_difference(sea.z, SEA_TURN_TO)) * SEA_TURN
	liquid_deep = _from_lch(sea)
	liquid_mid = _from_lch(Vector3(sea.x + SEA_STEP, sea.y, sea.z + turn))
	liquid_shallow = _from_lch(Vector3(sea.x + SEA_SHALLOWS, sea.y * SEA_SHALLOW_CHROMA, sea.z + 2.0 * turn))
	liquid_edge = liquid_shallow.lerp(Color.WHITE, LIQUID_EDGE)


## The palette of a planet whose ground is `ground`, its second colour `second` and its glow
## `glow`, by the rule in the header.
static func derive(ground: Color, second: Color, glow: Color) -> GroundPalette:
	var made := GroundPalette.new()
	made.home = false
	var dust := MaterialKit.TERRAIN
	var land := _planet_lch(ground, dust)
	var red := _lch(MASK_RED).z
	var off := angle_difference(red, land.z)
	if absf(off) < MASK_TURN * TAU:
		land.z = red + (MASK_TURN * TAU if off >= 0.0 else -MASK_TURN * TAU)
	var from_yellow := absf(rad_to_deg(angle_difference(deg_to_rad(YELLOW.x), land.z)))
	land.z -= deg_to_rad(YELLOW_WARM) * (1.0 - smoothstep(YELLOW.y, YELLOW.z, from_yellow))
	made.field = _moved(MaterialKit.FIELD, dust, land)
	made.field_light = _moved(MaterialKit.FIELD_LIGHT, dust, land)
	made.field_dark = _moved(MaterialKit.FIELD_DARK, dust, land)
	made.field_plate = _moved(MaterialKit.FIELD_PLATE, dust, land)
	made.terrain = _moved(MaterialKit.TERRAIN, dust, land)
	made.terrain_light = _moved(MaterialKit.TERRAIN_LIGHT, dust, land)
	made.terrain_dark = _moved(MaterialKit.TERRAIN_DARK, dust, land)
	var stone := _planet_lch(second, MaterialKit.ROCK)
	made.rock = _moved(MaterialKit.ROCK, MaterialKit.ROCK, stone)
	made.rock_lit = _moved(MaterialKit.ROCK_LIT, MaterialKit.ROCK, stone)
	made.mask_boost = clampf(MASK_CONTRAST * mask_gap(MaterialKit.FIELD) / maxf(mask_gap(made.field), 0.001), 1.0,
		MASK_BOOST_MOST)
	made.field_light = made.field_light.lerp(made.rock_lit, MARK_ACCENT)
	made.terrain_light = made.terrain_light.lerp(made.rock_lit, MARK_ACCENT)
	var lit := Color.from_ok_hsl(glow.ok_hsl_h, clampf(glow.ok_hsl_s, GLOW_SATURATION.x, GLOW_SATURATION.y),
		clampf(glow.ok_hsl_l, GLOW_LIGHTNESS.x, GLOW_LIGHTNESS.y))
	made.shards = [lit, Color.from_ok_hsl(fposmod(lit.ok_hsl_h + GLOW_TURN, 1.0), lit.ok_hsl_s, lit.ok_hsl_l),
		Color.from_ok_hsl(second.ok_hsl_h, GLOW_SATURATION.x, GLOW_LIGHTNESS.y)]
	return made


## A planet's `colour` in OKLCh (_lch()), its hue `reference`'s when it is grey (GREY_CHROMA).
static func _planet_lch(colour: Color, reference: Color) -> Vector3:
	var value := _lch(colour)
	if value.y < GREY_CHROMA:
		value.z = _lch(reference).z
	return value


## How far `dust` lies from the deploy mask's red, in sRGB.
static func mask_gap(dust: Color) -> float:
	return Vector3(MASK_RED.r - dust.r, MASK_RED.g - dust.g, MASK_RED.b - dust.b).length()


## The home role `role`, whose reference is `reference` (the home's ground or rock), moved to the
## planet's colour `target` (OKLCh, _lch()): its hue turned by the target's from the reference's, its
## chroma scaled by theirs (C_SHARE), its lightness moved by L_FOLLOW of theirs (within L_REACH).
static func _moved(role: Color, reference: Color, target: Vector3) -> Color:
	var from := _lch(role)
	var base := _lch(reference)
	var hue := from.z + angle_difference(base.z, target.z)
	var chroma := from.y * clampf(target.y / base.y, C_SHARE.x, C_SHARE.y)
	var lightness := from.x + clampf((target.x - base.x) * L_FOLLOW, -L_REACH.x, L_REACH.y)
	return _from_lch(Vector3(lightness, chroma, hue))


## `colour` in OKLCh: (lightness, chroma, hue in radians), from Oklab (Björn Ottosson's).
static func _lch(colour: Color) -> Vector3:
	var linear := colour.srgb_to_linear()
	var l := pow(0.4122214708 * linear.r + 0.5363325363 * linear.g + 0.0514459929 * linear.b, 1.0 / 3.0)
	var m := pow(0.2119034982 * linear.r + 0.6806995451 * linear.g + 0.1073969566 * linear.b, 1.0 / 3.0)
	var s := pow(0.0883024619 * linear.r + 0.2817188376 * linear.g + 0.6299787005 * linear.b, 1.0 / 3.0)
	var lab := Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
	return Vector3(lab.x, Vector2(lab.y, lab.z).length(), atan2(lab.z, lab.y))


## The colour of OKLCh `value` (_lch()), its chroma lowered until it is in the screen's gamut.
static func _from_lch(value: Vector3) -> Color:
	var chroma := value.y
	for k: int in 24:
		var colour := _from_lab(value.x, chroma * cos(value.z), chroma * sin(value.z))
		if colour.r >= 0.0 and colour.g >= 0.0 and colour.b >= 0.0 and colour.r <= 1.0 and colour.g <= 1.0 \
				and colour.b <= 1.0:
			return colour.linear_to_srgb()
		chroma *= 0.92
	return _from_lab(value.x, 0.0, 0.0).clamp().linear_to_srgb()


## The linear colour of Oklab (`l`, `a`, `b`), unclamped.
static func _from_lab(l: float, a: float, b: float) -> Color:
	var cone := Vector3(l + 0.3963377774 * a + 0.2158037573 * b, l - 0.1055613458 * a - 0.0638541728 * b,
		l - 0.0894841775 * a - 1.2914855480 * b)
	cone = cone * cone * cone
	return Color(4.0767416621 * cone.x - 3.3077115913 * cone.y + 0.2309699292 * cone.z,
		-1.2684380046 * cone.x + 2.6097574011 * cone.y - 0.3413193965 * cone.z,
		-0.0041960863 * cone.x - 0.7034186147 * cone.y + 1.7076147010 * cone.z)
