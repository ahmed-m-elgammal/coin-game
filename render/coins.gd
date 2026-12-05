class_name Coins
extends Node3D
## Every coin in the world, in one `MultiMeshInstance3D` (T5.2).
##
## The prototype draws coins as one `InstancedMesh` of 4,000 with per frame matrix writes: the
## ground coins hover and spin, the loot tables carry a stack, and the player carries a stack
## on their back. `visible_instance_count` is set to what is actually drawn, so a quiet frame
## does not pay for 4,000 instances (docs/ARCHITECTURE 11).
##
## A coin is a mesh and a matrix, so the whole economy is one draw call.

## How many coins a table's stack may show, and how many the player carries on their back.
const TABLE_STACK_MAX := 12
const BACK_STACK_MAX := 10
## The arc a coin flies when value changes hands: a kill's loot to the table, a collection to
## the player, a payment to a plot. The simulation publishes the hand-off as a `coin_fly`
## event; this is the drawing of it. 0.38 s is short enough that a busy wave never shows a
## queue, long enough that the eye can follow one coin. The cap drops the drawing, never the
## coins: the simulation counted them before the event existed.
const FLY_SECONDS := 0.38
const FLY_ARC := 0.9
const MAX_FLYERS := 24
## A ground coin hovers and sways; its shadow stays on the ground, which is what places the
## coin on the board instead of over it.
const COIN_HOVER := 0.10
const COIN_HOVER_SWAY := 0.04
const SHADOW_Y := 0.012
const SHADOW_DIAMETER := 0.26
## How long a coin tumbles after it lands before it lies flat. Long enough that a kill's loot
## reads as coins falling, short enough that a settled field is still.
const SETTLE_SECONDS := 0.55

var _mm: MultiMesh = null
var _mmi: MultiMeshInstance3D = null
var _shadow_mm: MultiMesh = null
var _shadow_mmi: MultiMeshInstance3D = null
var _shadow: StandardMaterial3D = null
var _cap := 4000
var _visible_cap := 400
var _gold: StandardMaterial3D = null
## How many instances were written last frame, for the debug draw and the test.
var drawn := 0
## Coins in flight: {"from": Vector3, "to": Vector3, "age": float}.
var _flyers: Array = []
var _last_t := 0.0


func setup(perf: Perf) -> void:
	_cap = maxi(1, perf.max_pooled_coins if perf != null else 4000)
	_visible_cap = maxi(1, perf.coin_visible_cap if perf != null else 400)
	_gold = StandardMaterial3D.new()
	_gold.albedo_color = StandIns.GOLD
	# a coin is the one thing in the run worth a specular: as it turns, the highlight is what
	# says metal instead of yellow. There is no reflection probe in this scene, so metallic
	# stays low and the glint comes off the sun.
	_gold.metallic = 0.25
	_gold.roughness = 0.28
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = StandIns.coin_mesh()
	_mm.instance_count = _cap
	_mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "CoinField"
	_mmi.multimesh = _mm
	_mmi.material_override = _gold
	# coins are small and flat on the ground: a shadow pass for each would cost more than it
	# tells the player
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mmi)
	# one shadow disc per ground coin, in its own MultiMesh: the coins hover and turn, the
	# shadows do not, and one more draw call for the whole field is what that costs
	_shadow = StandardMaterial3D.new()
	_shadow.albedo_color = Color(0.043137, 0.062745, 0.113725, 0.22)
	_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_shadow.cull_mode = BaseMaterial3D.CULL_DISABLED
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.002
	disc.radial_segments = 16
	disc.rings = 1
	_shadow_mm = MultiMesh.new()
	_shadow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_shadow_mm.mesh = disc
	_shadow_mm.instance_count = _cap
	_shadow_mm.visible_instance_count = 0
	_shadow_mmi = MultiMeshInstance3D.new()
	_shadow_mmi.name = "CoinShadows"
	_shadow_mmi.multimesh = _shadow_mm
	_shadow_mmi.material_override = _shadow
	_shadow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow_mmi)


## A coin hand-off: it arcs from `from` to `to` and is gone, all inside the one MultiMesh.
## Over the cap the drawing is dropped, not the coin: the simulation already counted it.
func fly(from: Vector3, to: Vector3) -> void:
	if _flyers.size() >= MAX_FLYERS:
		return
	_flyers.append({"from": from, "to": to, "age": 0.0})


## Coins in flight right now, for the test.
func flying_count() -> int:
	return _flyers.size()


## Writes every coin's matrix for this frame. Ground coins first, then the tables, then the
## player's back, then whatever is in flight, and the visible count is the number written.
func sync(drops: Array, buildings: Array, player, t: float) -> void:
	if _mm == null:
		return
	var delta: float = clampf(t - _last_t, 0.0, 0.1)
	_last_t = t
	var n := 0
	var shadows := 0
	# the ground: a hovering, spinning coin with a shadow that stays put
	for c in drops:
		if n >= _cap or n >= _visible_cap:
			break
		var age: float = float(c.get("age"))
		var settle: float = clampf(age / SETTLE_SECONDS, 0.0, 1.0)
		var spin: float = t * 2.4 + float(c.id)
		var hover: float = COIN_HOVER + sin(t * 3.0 + float(c.id)) * COIN_HOVER_SWAY
		# a coin that has just landed is still tumbling; it lies flat once it settles, which is
		# what makes a kill's loot read as coins falling rather than coins appearing
		var tilt: float = (1.0 - settle) * 1.15
		_mm.set_instance_transform(n, Transform3D(Basis.from_euler(Vector3(tilt, spin, 0.0)), Vector3(c.x, c.z + hover, c.y)))
		if _shadow_mm != null and shadows < _cap:
			# the disc shrinks as the coin rises, so the gap between them reads as height
			var d: float = SHADOW_DIAMETER * clampf(1.0 - hover * 1.1, 0.5, 1.0)
			_shadow_mm.set_instance_transform(shadows, Transform3D(Basis.from_scale(Vector3(d, 1.0, d)), Vector3(c.x, SHADOW_Y, c.y)))
			shadows += 1
		n += 1
	# the tables: a stack that grows with what is waiting to be collected
	for b in buildings:
		if b.table <= 0.0:
			continue
		var count: int = mini(TABLE_STACK_MAX, 1 + int(b.table / 6.0))
		for i in range(count):
			if n >= _cap or n >= _visible_cap:
				break
			var spin: float = t * 1.2 + float(i)
			_mm.set_instance_transform(n, Transform3D(Basis.from_euler(Vector3(0.0, spin, 0.0)), Vector3(b.tx, 0.55 + 0.028 * float(i), b.ty)))
			n += 1
	# the player's back: a stack that sways with how much is carried
	if player != null:
		var carried: int = mini(BACK_STACK_MAX, int(player.coins / 40.0))
		for i in range(carried):
			if n >= _cap or n >= _visible_cap:
				break
			var sway: float = sin(t * 4.0 + float(i) * 0.6) * 0.02 * float(i)
			var pos := Vector3(
				player.x - player.face_x * (0.24 + 0.02 * float(i)) + sway,
				0.42 + 0.05 * float(i),
				player.y - player.face_y * (0.24 + 0.02 * float(i))
			)
			_mm.set_instance_transform(n, Transform3D(Basis.from_euler(Vector3(0.0, t * 2.0, 0.0)), pos))
			n += 1
	# the flights: ease out of the source, arc over the gap, and a small grow on the way out
	# so the launch reads as a pop
	var write := 0
	for read in range(_flyers.size()):
		var f: Dictionary = _flyers[read]
		f["age"] = float(f["age"]) + delta
		var k: float = clampf(float(f["age"]) / FLY_SECONDS, 0.0, 1.0)
		if k >= 1.0:
			continue
		_flyers[write] = f
		write += 1
		if n >= _cap or n >= _visible_cap:
			continue
		var from: Vector3 = f["from"]
		var to: Vector3 = f["to"]
		var ease: float = 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k)
		var fpos: Vector3 = from.lerp(to, ease)
		fpos.y = lerpf(from.y, to.y, k) + FLY_ARC * 4.0 * k * (1.0 - k)
		var grow: float = lerpf(0.4, 1.0, clampf(k * 4.0, 0.0, 1.0))
		var spin: float = t * 6.0 + float(read)
		_mm.set_instance_transform(n, Transform3D(Basis.from_euler(Vector3(0.0, spin, 0.0)) * Basis.from_scale(Vector3.ONE * grow), fpos))
		n += 1
	_flyers.resize(write)
	_mm.visible_instance_count = n
	if _shadow_mm != null:
		_shadow_mm.visible_instance_count = shadows
	drawn = n
