extends RefCounted
class_name VehicleRouteReservation

## Central movement-reservation registry for vehicle dispatch.
##
## Every vehicle that is allowed to leave the board owns one reservation here. A
## reservation carries that vehicle's COMPLETE escape-and-park trajectory as oriented
## hulls sampled along the whole route, so a later dispatch can be validated against
## it before anything starts moving.
##
## The point of this is that a vehicle whose route is not clear must stay exactly
## where it is and report the blocker, instead of driving off the board and jamming
## half way down the roadway.

## One reserved movement.
class Reservation extends RefCounted:
	var vehicle_id: int = -1
	var slot_id: int = -1
	## Conservative swept polygons spanning every interval of the complete route.
	var hulls: Array = []
	## Total arc length of the reserved route.
	var route_length: float = 0.0
	## Ground speed along the route, in world units per second.
	var speed: float = 1.0
	## Current arc-length offset of the vehicle along its reserved route.
	var offset: float = 0.0
	## Set once the vehicle reached its destination.
	var finished: bool = false
	var priority: int = 0
	var ordered_arrival: bool = false
	var spatial: Dictionary = {}

var _reservations: Dictionary = {}
var _next_priority: int = 0


func has(vehicle_id: int) -> bool:
	return _reservations.has(vehicle_id)


func get_reservation(vehicle_id: int) -> Reservation:
	return _reservations.get(vehicle_id, null)


func get_vehicle_ids() -> Array:
	return _reservations.keys()


func size() -> int:
	return _reservations.size()


## Registers a route for a vehicle. Fails when the vehicle already owns one, which
## keeps a duplicated tap from claiming a second route.
func reserve(vehicle_id: int, slot_id: int, hulls: Array, route_length: float, duration: float, ordered_arrival: bool = false) -> bool:
	if vehicle_id < 0 or hulls.is_empty() or _reservations.has(vehicle_id):
		return false
	if not ordered_arrival and find_conflict(hulls, route_length, duration, vehicle_id)["conflict"]:
		return false
	for existing in _reservations.values():
		if existing.slot_id == slot_id and not existing.finished:
			return false
	var r := Reservation.new()
	r.vehicle_id = vehicle_id
	r.priority = _next_priority
	_next_priority += 1
	r.ordered_arrival = ordered_arrival
	r.slot_id = slot_id
	r.hulls = hulls
	r.route_length = maxf(route_length, 0.0)
	r.speed = r.route_length / maxf(duration, 0.05)
	r.spatial = _index_hulls(hulls)
	_reservations[vehicle_id] = r
	return true


## Releases a reservation. Safe to call for a vehicle that never reserved one.
func release(vehicle_id: int) -> void:
	_reservations.erase(vehicle_id)


## Drops every reservation. Used when a level restarts or the session token changes.
func clear() -> void:
	_reservations.clear()
	_next_priority=0


## Keeps the reservation's arc offset in sync with the vehicle's real progress.
func set_offset(vehicle_id: int, offset: float) -> void:
	var r: Reservation = _reservations.get(vehicle_id, null)
	if r != null:
		r.offset = clampf(offset, 0.0, r.route_length)


## Marks a reservation as complete. The vehicle is now a static obstacle, so its
## route no longer takes part in conflict checks.
func mark_finished(vehicle_id: int) -> void:
	release(vehicle_id)


## A ground-plane footprint of the actual rendered body (including wheels
## and mirrors), or a convex envelope of its motion between two samples.
class SweptHull extends RefCounted:
	var polygon: PackedVector2Array
	var bounds: Rect2
	var arc_start := 0.0
	var arc_end := 0.0

	func _init(points: PackedVector2Array, margin: float = 0.0) -> void:
		polygon = points
		if margin > 0.0:
			var inflated := Geometry2D.offset_polygon(points, margin, Geometry2D.JOIN_MITER)
			if not inflated.is_empty():
				polygon = inflated[0]
		if polygon.is_empty():
			return
		bounds = Rect2(polygon[0], Vector2.ZERO)
		for point in polygon:
			bounds = bounds.expand(point)

	func intersects(other: SweptHull) -> bool:
		return bounds.intersects(other.bounds, true) and not Geometry2D.intersect_polygons(polygon, other.polygon).is_empty()


# Broad-phase world grid. All precise swept polygons remain unchanged.
const GRID_SIZE: float = 0.80

static func _index_hulls(hulls:Array)->Dictionary:
	var grid:Dictionary={}
	for i in hulls.size():
		var r:Rect2=hulls[i].bounds
		var lo:=Vector2i(floori(r.position.x/GRID_SIZE),floori(r.position.y/GRID_SIZE))
		var hi:=Vector2i(floori(r.end.x/GRID_SIZE),floori(r.end.y/GRID_SIZE))
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var key:=Vector2i(x,y)
				if not grid.has(key):grid[key]=[]
				grid[key].append(i)
	return grid

func replace_hulls(vehicle_id:int,hulls:Array)->void:
	var r:=get_reservation(vehicle_id)
	if r==null:return
	r.hulls=hulls
	r.spatial=_index_hulls(hulls)

static func _indexed_conflict(a:SweptHull,other:Reservation,min_offset:float)->bool:
	var r:=a.bounds
	var lo:=Vector2i(floori(r.position.x/GRID_SIZE),floori(r.position.y/GRID_SIZE))
	var hi:=Vector2i(floori(r.end.x/GRID_SIZE),floori(r.end.y/GRID_SIZE))
	var visited:Dictionary={}
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			for i in other.spatial.get(Vector2i(x,y),[]):
				if visited.has(i):continue
				visited[i]=true
				var b:SweptHull=other.hulls[i]
				if b.arc_end>=min_offset-0.0001 and a.intersects(b):return true
	return false

## Spatial (not time-predicted) exclusion. Reserve the complete path until
## docking, including the original exit so that a cancelled trip can reverse.
## No speed assumptions or right-of-way exceptions can permit a collision.
func find_conflict(candidate_hulls: Array, _candidate_length: float, _candidate_duration: float, ignore_vehicle_id: int = -1) -> Dictionary:
	for vid in _reservations:
		if vid == ignore_vehicle_id:
			continue
		var other: Reservation = _reservations[vid]
		if other.finished:
			continue
		for a in candidate_hulls:
			if _indexed_conflict(a,other,-INF):
				return {"conflict":true,"blocker_id":other.vehicle_id}
	return {"conflict": false, "blocker_id": -1}


## Older trips own the untraversed part of their trajectories. A later
## arrival can proceed up to (but never into) that swept body envelope.
## The ordering is acyclic; older trips do not yield to newer reservations.
func priority_blocker(vehicle_id:int, hulls:Array, start:float, end:float)->int:
	var own:Reservation=get_reservation(vehicle_id)
	if own==null or not own.ordered_arrival:return -1
	for other in _reservations.values():
		if other.priority>=own.priority:continue
		for a in hulls:
			if a.arc_end<start-0.0001:continue
			if a.arc_start>end+0.0001:break
			if _indexed_conflict(a,other,other.offset):return other.vehicle_id
	return -1

## A new arrival must not start inside an older trip's remaining envelope.
func start_blocker(hull:SweptHull, vehicle_id:int)->int:
	if hull==null:return -1
	for other in _reservations.values():
		if other.vehicle_id==vehicle_id:continue
		if _indexed_conflict(hull,other,other.offset):return other.vehicle_id
	return -1
