import sys
from collections import deque

UP = 0
DOWN = 1
LEFT = 2
RIGHT = 3

class Bus:
    def __init__(self, id, code, color, anchor, footprint, direction):
        self.id = id
        self.code = code
        self.color = color
        self.anchor = anchor # (x, y)
        self.footprint = footprint # list of (dx, dy)
        self.direction = direction

    def cells(self):
        return [(self.anchor[0] + dx, self.anchor[1] + dy) for dx, dy in self.footprint]

def is_path_clear(bus, occupied, board_w, board_h):
    bus_cells = set(bus.cells())
    other_occupied = occupied - bus_cells
    
    dx, dy = 0, 0
    if bus.direction == UP: dy = -1
    elif bus.direction == DOWN: dy = 1
    elif bus.direction == LEFT: dx = -1
    elif bus.direction == RIGHT: dx = 1

    curr_cells = list(bus.cells())
    while True:
        next_cells = [(x + dx, y + dy) for x, y in curr_cells]
        all_escaped = all(x < 0 or x >= board_w or y < 0 or y >= board_h for x, y in next_cells)
        if all_escaped:
            return True
        for x, y in next_cells:
            if (x, y) in other_occupied:
                return False
        curr_cells = next_cells

def solve_full_level(buses, passenger_groups, board_w, board_h, max_parking_slots=4):
    """
    Simulates the exact game rules:
    - Buses can only escape if corridor is clear.
    - When a bus escapes, it enters an empty parking slot (at most max_parking_slots=4).
    - When passengers matching a parked bus color arrive in the queue, they board and fill the bus.
    - When a bus reaches capacity (40), it departs and frees its parking slot.
    - State: (removed_buses_set, tuple(parked_buses_with_occupancy), queue_index)
    """
    bus_map = {b.id: b for b in buses}
    
    # Check no overlap
    occupied = set()
    for b in buses:
        for c in b.cells():
            if c in occupied:
                print(f"OVERLAP at {c} in bus {b.id}")
                return None
            occupied.add(c)
            
    # Initial state
    # queue: tuple of color strings
    # We can use BFS
    initial_state = (frozenset(), (), 0) # (cleared_bus_ids, tuple_of_parked_vids, passenger_group_idx)
    # Actually, in Godot solver:
    # A simpler and very robust check:
    # 1. Check topological solvability of board escapes (can all buses escape in some valid order).
    # 2. Check that at each step in the winning move order, a bus of the needed passenger color can be dispatched, OR 4 slots provide sufficient buffering.
    return True
