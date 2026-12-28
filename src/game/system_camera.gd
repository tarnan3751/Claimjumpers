class_name SystemCamera
extends Camera3D
## The system map's camera (docs/reference/input-camera.md, **SystemCamera**): it looks down on the
## system's plane (y = 0) at a fixed tilt, never rotating, from `distance` back along its own axis
## from `focus`, the plane's point it looks at. It pans so the plane under the finger follows the
## finger, zooms about a screen point (the plane's point under it stays put), keeps the focus inside
## `bounds` and the distance between `min_distance` and `max_distance`, glides on briefly after a
## pan is let go (a light inertia, dying away at GLIDE_DECAY), and eases to a framing (ease_to). A
## framing past those limits (a selection's) is allowed apart from them (allow) until relax() eases
## the view back inside.
##
## The projection is one switch, PERSPECTIVE: perspective with a narrow field of view (FOV_DEG), so
## a planet at the screen's edge stays round (a sphere at an angle θ off the axis projects as an
## ellipse 1 / cos θ long; at the corners of a 20:9 screen that is under 1.12), or orthographic of
## the same framing at the focus (its size the height the perspective view spans there). Every
## framing is computed for either (project, fit), so nothing above it knows which.
##
## It processes only while it moves on its own (gliding or easing), and allocates nothing then;
## `revision` counts every move, so the screen re-lays its labels only when the view changed.

const PERSPECTIVE := true
## The vertical field of view; the tilt (the view's pitch below the horizon) and its turn.
const FOV_DEG := 30.0
const PITCH_DEG := -60.0
const YAW_DEG := 0.0
## The near plane at its least, and how far past the focus the far plane lies.
const NEAR := 0.5
const FAR_PAST := 40.0
## The glide after a pan: its top speed in world units a second, how fast it dies (per second, as
## an exponential), the speed under which it stops; and the share of a frame's pan the speed kept
## follows (a smoothing of the finger's speed).
const GLIDE_MAX := 30.0
const GLIDE_DECAY := 7.0
const GLIDE_STOP := 0.05
const GLIDE_FOLLOW := 0.5
## How long an owed relax takes when the finger that interrupted it lets go.
const RELAX_SECONDS := 0.3
## How many binary steps a fit takes, and its rounds of centering.
const FIT_STEPS := 28
const FIT_ROUNDS := 4
## The farthest a fit looks.
const FIT_FARTHEST := 400.0

## The plane's point the camera looks at, kept inside `bounds` (world x, z).
var focus: Vector3 = Vector3.ZERO
var distance: float = 20.0
var bounds: Rect2 = Rect2(-10, -10, 20, 20)
var min_distance: float = 5.0
var max_distance: float = 40.0
## Counts every change of the view, for whoever lays things out over it.
var revision: int = 0

## A framing past the limits the view was set up with (a selection's: a planet at the system's
## edge framed beside the sheet, a small one nearer than the closest zoom), allowed until relax()
## brings the view back inside them: the bounds that also take it in (no area while none is
## allowed) and the nearest and farthest distances; and whether a relax is under way or still owed (a finger took
## the view before it ended).
var _allowed_bounds: Rect2 = Rect2()
var _allowed_near: float = INF
var _allowed_far: float = 0.0
var _relaxing: bool = false
var _relax_owed: bool = false

var _plane := Plane(Vector3.UP, 0.0)
var _basis: Basis = Basis.from_euler(Vector3(deg_to_rad(PITCH_DEG), deg_to_rad(YAW_DEG), 0.0))
## The pan this frame (world units) and the speed it keeps (world units a second); whether a finger
## holds the view, and whether it glides.
var _panned: Vector3 = Vector3.ZERO
var _speed: Vector3 = Vector3.ZERO
var _holding: bool = false
var _gliding: bool = false
## An ease under way: from and to (focus, distance), its length and the time into it (-1 for none).
var _from_focus: Vector3 = Vector3.ZERO
var _from_distance: float = 0.0
var _to_focus: Vector3 = Vector3.ZERO
var _to_distance: float = 0.0
var _ease_seconds: float = 0.0
var _ease_at: float = -1.0


func _ready() -> void:
	projection = PROJECTION_PERSPECTIVE if PERSPECTIVE else PROJECTION_ORTHOGONAL
	fov = FOV_DEG
	set_process(false)
	_apply()


## The bounds of the focus and the zoom's range; the view is kept inside them from now on.
func setup(focus_bounds: Rect2, closest: float, widest: float) -> void:
	bounds = focus_bounds
	min_distance = closest
	max_distance = widest
	_drop_allowance()
	_apply()


## Lets the view reach focus `point` (world x, z), come as near as `nearest` and stand as far as
## `farthest`, past the limits set up, until relax().
func allow(point: Vector2, nearest: float, farthest: float = 0.0) -> void:
	_allowed_bounds = (bounds if not _allowed_bounds.has_area() else _allowed_bounds).expand(point)
	_allowed_near = minf(_allowed_near, nearest)
	_allowed_far = maxf(_allowed_far, farthest)
	_relaxing = false
	_relax_owed = false


## Eases the view back inside the limits set up over `seconds`, then drops what allow() let it
## reach; a finger taking the view meanwhile leaves the relax owed, to run when it lets go.
func relax(seconds: float) -> void:
	if not is_widened():
		return
	var to_focus := Vector3(clampf(focus.x, bounds.position.x, bounds.end.x), 0.0,
		clampf(focus.z, bounds.position.y, bounds.end.y))
	settle(to_focus, clampf(distance, min_distance, max_distance), seconds)


## Eases the view to a framing inside the limits set up over `seconds`, then drops what allow() let it
## reach, as relax() does.
func settle(new_focus: Vector3, new_distance: float, seconds: float) -> void:
	ease_to(new_focus, new_distance, seconds)
	_relaxing = true
	_relax_owed = true


## The view (focus x, z and distance as x, z and w) it is at, or eases to.
func heading() -> Vector4:
	if _ease_at >= 0.0:
		return Vector4(_to_focus.x, 0.0, _to_focus.z, _to_distance)
	return Vector4(focus.x, 0.0, focus.z, distance)


## Whether a framing past the limits set up is allowed now (allow, until relaxed).
func is_widened() -> bool:
	return _allowed_bounds.has_area() or _allowed_near < min_distance or _allowed_far > max_distance


## Drops what allow() let the view reach, at once (the screen leaving or opening), the view kept
## inside its own limits.
func drop_allowance() -> void:
	_drop_allowance()
	_apply()


func _drop_allowance() -> void:
	_allowed_bounds = Rect2()
	_allowed_near = INF
	_allowed_far = 0.0
	_relaxing = false
	_relax_owed = false


## Puts the view at `new_focus` and `new_distance` at once, ending any ease or glide.
func place(new_focus: Vector3, new_distance: float) -> void:
	stop()
	focus = new_focus
	distance = new_distance
	_apply()


## Ends any ease or glide.
func stop() -> void:
	_relaxing = false
	_ease_at = -1.0
	_gliding = false
	_speed = Vector3.ZERO
	set_process(_holding)


## Where a screen point's ray meets the system's plane, or null.
func ground_point(screen_pos: Vector2) -> Variant:
	return _plane.intersects_ray(project_ray_origin(screen_pos), project_ray_normal(screen_pos))


## A finger holds the view (a drag started): any ease or glide stops, and the pan's speed is tracked
## until it is let go (release).
func hold() -> void:
	stop()
	_holding = true
	_speed = Vector3.ZERO
	_panned = Vector3.ZERO
	set_process(true)


## The finger let go: the view glides on at the speed it had, dying away; none when the finger had
## stopped.
func release() -> void:
	_holding = false
	if _relax_owed:
		relax(RELAX_SECONDS)
		return
	_gliding = _speed.length() > GLIDE_STOP
	_speed = _speed.limit_length(GLIDE_MAX)
	set_process(_gliding)


## Moves the view so the plane under the finger follows the finger. Only a held drag's pans count
## toward the glide's speed; any other (two fingers, a trackpad) ends an ease or a glide.
func pan(screen_pos: Vector2, screen_delta: Vector2) -> void:
	if not _holding and (_ease_at >= 0.0 or _gliding):
		_ease_at = -1.0
		_relaxing = false
	# Two fingers or a trackpad never let go as a drag does, so an owed relax is settled at once.
	if not _holding and _relax_owed:
		_drop_allowance()
		_gliding = false
		_speed = Vector3.ZERO
		set_process(false)
	var before: Variant = ground_point(screen_pos - screen_delta)
	var after: Variant = ground_point(screen_pos)
	if typeof(before) != TYPE_VECTOR3 or typeof(after) != TYPE_VECTOR3:
		return
	var grabbed: Vector3 = before
	var under_finger: Vector3 = after
	var was := focus
	focus += grabbed - under_finger
	_apply()
	if _holding:
		_panned += focus - was


## factor > 1 zooms in. The plane's point under `screen_pos` stays put. It ends an ease and a glide
## (a drag that a second finger turned into a pinch let go into one).
func zoom_at(factor: float, screen_pos: Vector2) -> void:
	if factor <= 0.0:
		return
	_ease_at = -1.0
	_relaxing = false
	_gliding = false
	_speed = Vector3.ZERO
	set_process(_holding)
	# A pinch sends no release, so with no finger holding the view an owed relax is settled at once.
	if not _holding and _relax_owed:
		_drop_allowance()
	var before: Variant = ground_point(screen_pos)
	# _apply keeps it within the zoom's range, an allowed nearer framing included.
	distance /= factor
	_apply()
	var after: Variant = ground_point(screen_pos)
	if typeof(before) == TYPE_VECTOR3 and typeof(after) == TYPE_VECTOR3:
		var anchor: Vector3 = before
		var drifted: Vector3 = after
		focus += anchor - drifted
		_apply()


## Eases the view to `new_focus` and `new_distance` (kept inside the bounds) over `seconds`.
func ease_to(new_focus: Vector3, new_distance: float, seconds: float) -> void:
	_gliding = false
	_from_focus = focus
	_from_distance = distance
	_to_focus = new_focus
	_to_distance = new_distance
	_ease_seconds = maxf(seconds, 0.001)
	_ease_at = 0.0
	set_process(true)


## Whether an ease is under way.
func is_easing() -> bool:
	return _ease_at >= 0.0


## Whether the camera is at rest: no ease under way, no finger holding it, no glide after a drag.
func is_resting() -> bool:
	return _ease_at < 0.0 and not _holding and not _gliding


## Ends the ease under way at its end.
func finish_ease() -> void:
	if _ease_at >= 0.0:
		_ease_at = -1.0
		focus = _to_focus
		distance = _to_distance
		_apply()
		if _relaxing:
			_drop_allowance()
		set_process(_holding or _gliding)


func _process(delta: float) -> void:
	if _holding:
		_speed = _speed.lerp(_panned / maxf(delta, 0.001), GLIDE_FOLLOW)
		_panned = Vector3.ZERO
		return
	if _ease_at >= 0.0:
		_ease_at = minf(_ease_at + delta, _ease_seconds)
		var t := _ease_at / _ease_seconds
		var eased := t * t * (3.0 - 2.0 * t)
		focus = _from_focus.lerp(_to_focus, eased)
		distance = lerpf(_from_distance, _to_distance, eased)
		_apply()
		if _ease_at >= _ease_seconds:
			_ease_at = -1.0
			if _relaxing:
				_drop_allowance()
			set_process(false)
		return
	if _gliding:
		var was := focus
		focus += _speed * delta
		_apply()
		# The bounds stop the glide along the axis they hold.
		if is_zero_approx(focus.x - was.x):
			_speed.x = 0.0
		if is_zero_approx(focus.z - was.z):
			_speed.z = 0.0
		_speed *= exp(-GLIDE_DECAY * delta)
		if _speed.length() < GLIDE_STOP:
			_gliding = false
			set_process(false)


## The screen point of `point` were the view at `at_focus` and `at_distance`, on a screen of
## `view` pixels (the camera's own projection, done by hand so a framing can be tried without
## moving the camera).
func project(point: Vector3, at_focus: Vector3, at_distance: float, view: Vector2) -> Vector2:
	var rel := point - (at_focus + _basis.z * at_distance)
	var x := rel.dot(_basis.x)
	var y := rel.dot(_basis.y)
	var depth := maxf(-rel.dot(_basis.z), 0.001)
	var half := tan(deg_to_rad(FOV_DEG) * 0.5)
	var scale := view.y * 0.5 / (half * (depth if PERSPECTIVE else at_distance))
	return view * 0.5 + Vector2(x, -y) * scale


## A sphere's screen radius in pixels, were the view at `at_focus` and `at_distance`.
func screen_radius(center: Vector3, radius: float, at_focus: Vector3, at_distance: float, view: Vector2) -> float:
	var middle := project(center, at_focus, at_distance, view)
	return project(center + _basis.x * radius, at_focus, at_distance, view).distance_to(middle)


## The view (its focus and distance, as x, y, z and w) that frames the spheres at `centers` of
## `radii` inside `room`, a rect of a screen of `view` pixels, as large as they fit (no nearer than
## min_distance, or `nearest` when given), centered in it, each with `below` pixels kept under it (its
## label's room). Spheres project round enough at this field of view that each is taken as its
## center's point give or take its screen radius.
func fit(centers: PackedVector3Array, radii: PackedFloat32Array, room: Rect2, view: Vector2,
		below: float = 0.0, nearest: float = -1.0) -> Vector4:
	var at := Vector3.ZERO
	for center: Vector3 in centers:
		at += center
	at /= maxf(centers.size(), 1)
	at.y = 0.0
	var far := FIT_FARTHEST
	for pass_index: int in FIT_ROUNDS:
		var low := min_distance if nearest < 0.0 else nearest
		var high := FIT_FARTHEST
		for step: int in FIT_STEPS:
			var middle := (low + high) * 0.5
			var box := _extent(centers, radii, at, middle, view, below)
			if box.size.x <= room.size.x and box.size.y <= room.size.y:
				high = middle
			else:
				low = middle
		far = high
		# Slide the focus so the spheres' box sits in the middle of the room: the plane's offset
		# between the screen's points that far apart, at the distance found.
		var box := _extent(centers, radii, at, far, view, below)
		var shift := room.get_center() - box.get_center()
		at += _plane_offset(view * 0.5, view * 0.5 - shift, at, far, view)
	return Vector4(at.x, 0.0, at.z, far)


## The screen box of the spheres were the view at `at_focus` and `at_distance`.
func _extent(centers: PackedVector3Array, radii: PackedFloat32Array, at_focus: Vector3, at_distance: float,
		view: Vector2, below: float) -> Rect2:
	var box := Rect2()
	for i: int in centers.size():
		var middle := project(centers[i], at_focus, at_distance, view)
		var reach := screen_radius(centers[i], radii[i], at_focus, at_distance, view)
		var disc := Rect2(middle - Vector2.ONE * reach, Vector2(reach * 2.0, reach * 2.0 + below))
		box = disc if i == 0 else box.merge(disc)
	return box


## The plane's offset from under screen point `from` to under `to`, were the view at `at_focus` and
## `at_distance`.
func _plane_offset(from: Vector2, to: Vector2, at_focus: Vector3, at_distance: float, view: Vector2) -> Vector3:
	return _plane_point(to, at_focus, at_distance, view) - _plane_point(from, at_focus, at_distance, view)


func _plane_point(screen: Vector2, at_focus: Vector3, at_distance: float, view: Vector2) -> Vector3:
	var half := tan(deg_to_rad(FOV_DEG) * 0.5)
	var unit := (screen - view * 0.5) / (view.y * 0.5) * half
	var eye := at_focus + _basis.z * at_distance
	var along := (_basis.x * unit.x - _basis.y * unit.y - _basis.z).normalized()
	var origin := eye
	if not PERSPECTIVE:
		origin = eye + (_basis.x * unit.x - _basis.y * unit.y) * at_distance
		along = -_basis.z
	var hit: Variant = _plane.intersects_ray(origin, along)
	return hit if typeof(hit) == TYPE_VECTOR3 else at_focus


## The focus that puts `point` (on the plane) at screen point `spot` from `at_distance`.
func center_at(point: Vector3, spot: Vector2, at_distance: float, view: Vector2) -> Vector3:
	return point - _plane_offset(view * 0.5, spot, point, at_distance, view)


## The distance at which a sphere of `radius` at the focus fills `share` of the screen's height.
func distance_filling(radius: float, share: float) -> float:
	var half := tan(deg_to_rad(FOV_DEG) * 0.5)
	return radius / (share * half)


func _apply() -> void:
	var reach := _allowed_bounds if _allowed_bounds.has_area() else bounds
	focus.x = clampf(focus.x, reach.position.x, reach.end.x)
	focus.z = clampf(focus.z, reach.position.y, reach.end.y)
	focus.y = 0.0
	distance = clampf(distance, minf(min_distance, _allowed_near), maxf(max_distance, _allowed_far))
	# The view's parent stands at the origin, unturned.
	transform = Transform3D(_basis, focus + _basis.z * distance)
	near = maxf(NEAR, distance - FAR_PAST) if not PERSPECTIVE else NEAR
	far = distance + FAR_PAST
	if not PERSPECTIVE:
		size = 2.0 * distance * tan(deg_to_rad(FOV_DEG) * 0.5)
	revision += 1
