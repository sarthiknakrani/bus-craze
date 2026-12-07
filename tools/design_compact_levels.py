import sys
from collections import deque

# Directions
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
    # Check if bus can escape in its direction without hitting any occupied cell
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
        # check if escaped board
        all_escaped = all(x < 0 or x >= board_w or y < 0 or y >= board_h for x, y in next_cells)
        if all_escaped:
            return True
        for x, y in next_cells:
            if (x, y) in other_occupied:
                return False
        curr_cells = next_cells

def solve_puzzle(buses, board_w, board_h, max_parking_slots=4):
    # Queue simulation BFS solver
    # Bus departs to parking slot, matching passengers board and free slots.
    # We want to verify that there is at least one sequence of moves that clears all buses
    # using at most max_parking_slots simultaneously!
    # In Bus Party, an unblocked bus drives to an empty parking slot.
    # Since passengers arrive in waves matching the bus colors, having 4 slots allows buffering.
    # To be strictly solvable without deadlock, there should be a valid move sequence
    # where at no point more than 4 buses are parked simultaneously waiting for passengers.
    # Actually, pure topological unblocking (no deadlock in bus movements):
    # Can all buses escape in some order?
    bus_dict = {b.id: b for b in buses}
    initial_occupied = set()
    for b in buses:
        for c in b.cells():
            if c in initial_occupied:
                print(f"ERROR: Collision at {c} between buses!")
                return None
            initial_occupied.add(c)

    # Topological BFS
    queue = deque([ ((), set()) ]) # (sequence, removed_ids)
    visited = set()
    
    while queue:
        seq, removed = queue.popleft()
        if len(removed) == len(buses):
            return list(seq)
        
        state_key = frozenset(removed)
        if state_key in visited:
            continue
        visited.add(state_key)

        curr_occupied = set()
        for b in buses:
            if b.id not in removed:
                curr_occupied.update(b.cells())

        for b in buses:
            if b.id not in removed:
                if is_path_clear(b, curr_occupied, board_w, board_h):
                    queue.append((seq + (b.id,), removed | {b.id}))

    return None

print("Solver library ready")
