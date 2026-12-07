extends RefCounted
class_name PassengerTrackState

## Isolated, reusable state and simulation model for a single passenger track
## Supports single-track (Level 1) or dual side-by-side independent tracks (Level 2).

var track_id: int = 0 # 0 = Left/Primary, 1 = Right
var name: String = "Track0"

# Geometry & Nodes
var passenger_track: Path2D = null
var feeder_track: Path2D = null
var track_len: float = 0.0
var feeder_len: float = 0.0
var total_loop_slots: int = 36
var loop_spacing: float = 0.0
var gate_prog: float = 0.0
var merge_prog: float = 0.0
var feeder_stop_pos: float = 0.0
var gate_local_pos: Vector2 = Vector2.ZERO

# Circulation simulation
var loop_distance_unwrapped: float = 0.0
var prev_loop_distance_unwrapped: float = 0.0
var lead_feeder_committed: bool = false
var feeder_starvation_timer: float = 0.0
var last_starvation_diagnostic: Dictionary = {}

# Feeder capacity replenishment
var freed_capacity: int = 0

# Entrance parade support
var entrance_active: bool = false
var entrance_spawn_quota: int = 0
var entrance_delay_timer: float = 0.0

# Rows and Slots
var circulating_slots: Array = [] # Array of {"index": int, "row": PassengerRow}
var circulating_rows: Array = [] # Array of PassengerRow
var feeder_rows: Array = [] # Array of PassengerRow
var pending_feeder_rows: Array = [] # Array of PassengerRow

# Slot boarding points: slot_idx -> float
var slot_boarding_points: Dictionary = {}

func init_slots(slot_count: int) -> void:
	total_loop_slots = slot_count
	if track_len > 0.0 and total_loop_slots > 0:
		loop_spacing = track_len / float(total_loop_slots)
	circulating_slots.clear()
	for s_i in range(total_loop_slots):
		circulating_slots.append({"index": s_i, "row": null})

func clear() -> void:
	loop_distance_unwrapped = 0.0
	prev_loop_distance_unwrapped = 0.0
	lead_feeder_committed = false
	feeder_starvation_timer = 0.0
	freed_capacity = 0
	entrance_active = false
	entrance_spawn_quota = 0
	entrance_delay_timer = 0.0
	circulating_slots.clear()
	circulating_rows.clear()
	feeder_rows.clear()
	pending_feeder_rows.clear()
	slot_boarding_points.clear()
	last_starvation_diagnostic.clear()
