class_name TransitionRoadPath
extends Node3D

## Deterministic, frame-rate independent driver that walks a vehicle along a fixed
## world-space polyline - the painted loading-screen road.
##
## Every derived value (position, heading, body roll, body pitch) comes
## from the distance travelled, so the same path always produces the same motion no
## matter how the frame rate varies. The node's own transform is the vehicle pose:
## `position` is the wheel contact point and `rotation.y` is the heading.

## Base speed along the path, in world units per second.
@export var drive_speed: float = 6.2
## How far ahead the heading tangent is sampled, in world units.
@export var look_ahead: float = 0.95
## Steering response. Higher turns in faster.
@export var heading_response: float = 13.0
## Length of the window used to measure how tight the current bend is.
@export var corner_window: float = 1.6
## How much the vehicle slows down inside a bend (0 = constant speed).
@export var corner_slowdown: float = 0.85
## Acceleration / braking rate, in world units per second squared.
@export var accel_rate: float = 10.0
## Body lean into a corner, in radians per unit of curvature.
@export var roll_gain: float = 0.024
## Body pitch under acceleration, in radians per unit of acceleration.
@export var pitch_gain: float = 0.030

## The road, as world-space points ordered along the direction of travel.
var points: PackedVector3Array = PackedVector3Array()
## Cumulative arc length at every point, so sampling is distance based.
var cumulative: PackedFloat32Array = PackedFloat32Array()
## Total length of the road.
var total_length: float = 0.0

## Distance travelled since the last reset.
var distance: float = 0.0
## Current ground speed.
var speed: float = 0.0
## Current heading in radians.
var heading: float = 0.0
## Signed curvature at the current position (1/radius).
var curvature: float = 0.0
## Body roll in radians (positive leans into the turn).
var body_roll: float = 0.0
## Body pitch in radians (positive pitches down under braking).
var body_pitch: float = 0.0
## Whether the vehicle is currently being driven.
var running: bool = false

var _heading_target: float = 0.0
var _prev_speed: float = 0.0


func _ready() -> void:
	if points.size() >= 2 and total_length <= 0.0:
		set_points(points)


## Replaces the road and rebuilds the arc-length table.
func set_points(new_points: PackedVector3Array) -> void:
	points = new_points
	cumulative = PackedFloat32Array()
	total_length = 0.0
	if points.size() >= 2:
		cumulative.append(0.0)
		for i in range(1, points.size()):
			total_length += points[i].distance_to(points[i - 1])
			cumulative.append(total_length)
	_reset_pose()


## Sends the vehicle back to the start of the road.
func reset() -> void:
	_reset_pose()


func _reset_pose() -> void:
	distance = 0.0
	speed = 0.0
	_prev_speed = 0.0
	body_roll = 0.0
	body_pitch = 0.0
	curvature = 0.0
	if points.size() >= 2:
		position = points[0]
		var dir := points[1] - points[0]
		dir.y = 0.0
		if dir.length_squared() > 0.000001:
			heading = _yaw_for(dir.normalized())
			_heading_target = heading
			rotation.y = heading


## Advances the vehicle by `delta` seconds.
func advance(delta: float) -> void:
	if not running or points.size() < 2 or total_length <= 0.0:
		return
	var dt := minf(delta, 0.05)

	# How tight is the bend right here? Measured from the heading change over a window.
	var d0 := distance
	var d1 := clampf(distance + corner_window, 0.0, total_length)
	var t0 := _tangent_at(d0)
	var t1 := _tangent_at(d1)
	var cross := t0.x * t1.z - t0.z * t1.x
	var dot := t0.dot(t1)
	var bend := atan2(cross, dot)
	curvature = bend / maxf(corner_window, 0.001)

	# Ease the speed down through a bend and back up on a straight.
	var target_speed := drive_speed * clampf(1.0 - absf(curvature) * corner_slowdown, 0.4, 1.0)
	var accel := target_speed - speed
	speed += clampf(accel, -accel_rate * dt, accel_rate * dt)

	distance += speed * dt
	# The road runs off both screen edges, so wrapping here is never visible.
	if distance > total_length:
		distance -= total_length

	position = _sample_at(distance)

	# Heading from a look-ahead tangent, smoothed so the vehicle never snaps.
	var ahead := _sample_at(minf(distance + look_ahead, total_length))
	var behind := _sample_at(maxf(distance - look_ahead, 0.0))
	var dir := ahead - behind
	dir.y = 0.0
	if dir.length_squared() > 0.000001:
		_heading_target = _yaw_for(dir.normalized())
	var blend := 1.0 - exp(-heading_response * dt)
	heading = lerp_angle(heading, _heading_target, blend)
	rotation.y = heading

	# The body leans out of the corner and pitches under braking.
	var accel_now := (speed - _prev_speed) / maxf(dt, 0.001)
	_prev_speed = speed
	body_roll = lerpf(body_roll, curvature * roll_gain * 12.0, blend)
	body_pitch = lerpf(body_pitch, clampf(-accel_now * pitch_gain, -0.05, 0.05), blend)


## Position at a given distance along the road.
func _sample_at(dist: float) -> Vector3:
	if points.size() < 2:
		return position
	var d := clampf(dist, 0.0, total_length)
	var lo := 0
	var hi := cumulative.size() - 1
	while lo < hi - 1:
		var mid := (lo + hi) / 2
		if cumulative[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg := maxf(cumulative[lo + 1] - cumulative[lo], 0.000001)
	var t := (d - cumulative[lo]) / seg
	return points[lo].lerp(points[lo + 1], t)


## Flat (XZ) tangent at a given distance along the road.
func _tangent_at(dist: float) -> Vector3:
	var a := _sample_at(maxf(dist - 0.05, 0.0))
	var b := _sample_at(minf(dist + 0.05, total_length))
	var dir := b - a
	dir.y = 0.0
	if dir.length_squared() < 0.000001:
		return Vector3.FORWARD
	return dir.normalized()


## Yaw that points Godot's forward axis (-Z) along `dir`.
static func _yaw_for(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)
