class_name SimCollision
extends RefCounted
## Solid scenery, the castle box and the corner waypoints, as pure geometry.
##
## Ported from the prototype's sim.ts (placeProps, propSolids, solidCore, solidGap,
## avoidSolids, pushOutOfCastle, crossesCastle, waypoint) with the same arithmetic in the
## same order, because the prop placement and the path around the castle are what the
## recorded prototype run is compared against.
##
## Positions are pairs of doubles, never Vector2: Godot's Vector2 is single precision and a
## 60 Hz run is 3600 steps long, so the port keeps 64-bit floats and does its own arithmetic.

## The four corners of the castle, in the order the prototype tries them.
const CASTLE_CORNERS := [[-1, -1], [1, -1], [1, 1], [-1, 1]]


static func hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


static func dist(ax: float, ay: float, bx: float, by: float) -> float:
	return hypot(ax - bx, ay - by)


## The solid circles of one scenery item, already rotated and scaled. A capsule (a fallen
## log) keeps its axis: the model is rotated `rot` around the vertical, so its local z axis
## points at (sin rot, cos rot) on the plane.
static func prop_solids(bal: Balance, prop: SimState.PropState) -> Array:
	var out: Array = []
	var sx: float = sin(prop.rot)
	var sy: float = cos(prop.rot)
	for part in BalanceMath.prop_parts(bal, prop.model):
		var s := SimState.SolidState.new()
		s.x = prop.x
		s.y = prop.y
		s.r = part.r * prop.scale
		var half: float = part.half
		if half != 0.0:
			s.hx = sx * half * prop.scale
			s.hy = sy * half * prop.scale
		out.append(s)
	return out


## The point on a solid's axis closest to (px, py): the centre for a circle, a point on the
## segment for a capsule. Left in _core_x / _core_y, because this runs for every body against
## every solid on every step and returning an array would allocate there.
static func solid_core(s: SimState.SolidState, px: float, py: float) -> void:
	if not s.has_axis():
		_core_x = s.x
		_core_y = s.y
		return
	var t: float = ((px - s.x) * s.hx + (py - s.y) * s.hy) / (s.hx * s.hx + s.hy * s.hy)
	t = clampf(t, -1.0, 1.0)
	_core_x = s.x + s.hx * t
	_core_y = s.y + s.hy * t


## Result of the last solid_core call.
static var _core_x: float = 0.0
static var _core_y: float = 0.0


## Distance between two solids, edge to edge (approximate for capsules).
static func solid_gap(a: SimState.SolidState, b: SimState.SolidState) -> float:
	solid_core(a, b.x, b.y)
	var ax: float = _core_x
	var ay: float = _core_y
	solid_core(b, ax, ay)
	return hypot(ax - _core_x, ay - _core_y) - a.r - b.r


## Pushes a body out of every solid it is inside. If it was heading into one, it also slides
## sideways so it goes around instead of sticking; `side` (+1 / -1) picks the side when it
## is heading straight in. `body` is any record with x and y (player, enemy, drop, helper).
static func avoid_solids(solids: Array, body, radius: float, dir_x: float = 0.0, dir_y: float = 0.0, step: float = 0.0, side: int = 1) -> void:
	_pack(solids)
	var n: int = _pk_n
	var bx: float = body.x
	var by: float = body.y
	var px: PackedFloat64Array = _pk_x
	var py: PackedFloat64Array = _pk_y
	var pe: PackedFloat64Array = _pk_ext
	for i in range(n):
		# quick rejection with the solid's bounding box, read from the packed copy
		var ext: float = pe[i] + radius
		if absf(bx - px[i]) >= ext or absf(by - py[i]) >= ext:
			continue
		var s: SimState.SolidState = solids[i]
		# on a capsule, push from the nearest point on its axis: that way you slide along the log
		solid_core(s, body.x, body.y)
		var qx: float = _core_x
		var qy: float = _core_y
		var dx: float = body.x - qx
		var dy: float = body.y - qy
		var min_d: float = s.r + radius
		var d: float = hypot(dx, dy)
		if d >= min_d:
			continue
		var nx: float = dx / d if d > 1e-4 else 1.0
		var ny: float = dy / d if d > 1e-4 else 0.0
		body.x = qx + nx * min_d
		body.y = qy + ny * min_d
		# if the obstacle blocks the way, go around: sidestep perpendicular to the normal
		var into: float = -(dir_x * nx + dir_y * ny)
		if into > 0.2:
			var tx: float = -ny
			var ty: float = nx
			var along: float = dir_x * tx + dir_y * ty
			if absf(along) > 0.05:
				if along < 0.0:
					tx = -tx
					ty = -ty
			else:
				tx *= float(side)
				ty *= float(side)
			body.x += tx * into * step
			body.y += ty * into * step
		# a push moves the body, so the next rejection test starts from where it is now
		bx = body.x
		by = body.y


## A packed copy of every solid's centre and reach, so the rejection test in avoid_solids
## reads three flat arrays instead of five properties off an object per solid. Solids are
## placed once, at run start, and never move, so the copy is rebuilt only when the array
## handed in is a different one (or has changed length or ends).
static var _pk_src: Array = []
static var _pk_n: int = -1
static var _pk_first: Object = null
static var _pk_last: Object = null
static var _pk_x := PackedFloat64Array()
static var _pk_y := PackedFloat64Array()
static var _pk_ext := PackedFloat64Array()


static func _pack(solids: Array) -> void:
	var n: int = solids.size()
	var first: Object = solids[0] if n > 0 else null
	var last: Object = solids[n - 1] if n > 0 else null
	if is_same(solids, _pk_src) and n == _pk_n and first == _pk_first and last == _pk_last:
		return
	_pk_src = solids
	_pk_n = n
	_pk_first = first
	_pk_last = last
	_pk_x.resize(n)
	_pk_y.resize(n)
	_pk_ext.resize(n)
	for i in range(n):
		var s: SimState.SolidState = solids[i]
		_pk_x[i] = s.x
		_pk_y[i] = s.y
		_pk_ext[i] = s.r + absf(s.hx) + absf(s.hy)


## Pushes a body out of the castle square, through the nearest side.
static func push_out_of_castle(bal: Balance, body, lim: float) -> void:
	var ex: float = body.x - bal.base_x
	var ey: float = body.y - bal.base_y
	if absf(ex) < lim and absf(ey) < lim:
		if absf(ex) > absf(ey):
			body.x = bal.base_x + (signf(ex) if ex != 0.0 else 1.0) * lim
		else:
			body.y = bal.base_y + (signf(ey) if ey != 0.0 else 1.0) * lim


## Does the segment a to b cross the castle square? Liang-Barsky, unrolled: the four clips
## tighten one interval and each can end the test early, and GDScript has no out-parameters
## to hand them a pair of floats. `_clip` is the same arithmetic for one side.
static func crosses_castle(bal: Balance, ax: float, ay: float, bx: float, by: float) -> bool:
	var block: float = bal.castle_half + bal.castle_block_pad
	var min_x: float = bal.base_x - block
	var max_x: float = bal.base_x + block
	var min_y: float = bal.base_y - block
	var max_y: float = bal.base_y + block
	var dx: float = bx - ax
	var dy: float = by - ay
	var t0: float = 0.0
	var t1: float = 1.0
	if not _clip(-dx, ax - min_x, t0, t1):
		return false
	t0 = _clip_t0
	t1 = _clip_t1
	if not _clip(dx, max_x - ax, t0, t1):
		return false
	t0 = _clip_t0
	t1 = _clip_t1
	if not _clip(-dy, ay - min_y, t0, t1):
		return false
	t0 = _clip_t0
	t1 = _clip_t1
	if not _clip(dy, max_y - ay, t0, t1):
		return false
	return _clip_t0 < _clip_t1


# The interval crosses_castle is narrowing. Two static registers rather than an allocation:
# this runs for every helper waypoint on every step.
static var _clip_t0: float = 0.0
static var _clip_t1: float = 1.0


## One Liang-Barsky clip. Leaves the narrowed interval in _clip_t0 / _clip_t1 and answers
## false when the segment misses the box on this side.
static func _clip(p: float, q: float, t0: float, t1: float) -> bool:
	_clip_t0 = t0
	_clip_t1 = t1
	if p == 0.0:
		return q > 0.0
	var r: float = q / p
	if p < 0.0:
		if r > _clip_t1:
			return false
		if r > _clip_t0:
			_clip_t0 = r
	else:
		if r < _clip_t0:
			return false
		if r < _clip_t1:
			_clip_t1 = r
	return true


## If the straight path from a point to its goal crosses the castle, the corner to walk via
## instead: the visible one with the shortest total path. Left in _way_x / _way_y.
static func waypoint(bal: Balance, fx: float, fy: float, gx: float, gy: float) -> void:
	if not crosses_castle(bal, fx, fy, gx, gy):
		_way_x = gx
		_way_y = gy
		return
	var corner: float = bal.castle_half + bal.castle_corner_pad
	var best_x: float = gx
	var best_y: float = gy
	var best_d: float = INF
	for c in CASTLE_CORNERS:
		var cx: float = bal.base_x + float(c[0]) * corner
		var cy: float = bal.base_y + float(c[1]) * corner
		if dist(fx, fy, cx, cy) < 0.15 or crosses_castle(bal, fx, fy, cx, cy):
			continue
		var d: float = dist(fx, fy, cx, cy) + dist(cx, cy, gx, gy)
		if crosses_castle(bal, cx, cy, gx, gy):
			d += 2.0 * corner
		if d < best_d:
			best_d = d
			best_x = cx
			best_y = cy
	_way_x = best_x
	_way_y = best_y


## Result of the last waypoint call.
static var _way_x: float = 0.0
static var _way_y: float = 0.0


static func way_x() -> float:
	return _way_x


static func way_y() -> float:
	return _way_y
