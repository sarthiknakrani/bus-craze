import json
import random
import subprocess

def test_config(lvl_id, v_configs, q_colors, b_size=[6,6]):
    script = f"""extends SceneTree
const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")
const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")
func _init():
    var lvl := CarJamLevelData.new()
    lvl.level_id = {lvl_id}
    lvl.board_size = Vector2i({b_size[0]}, {b_size[1]})
    lvl.parking_slots_count = 7
    lvl.unlocked_slot_ids = [1, 2, 3, 4]
    lvl.plus_slot_ids = [5, 6]
    lvl.oval_capacity = 80
    var v_configs = {json.dumps(v_configs)}
    for cfg in v_configs:
        var v := CarJamVehicleData.new()
        v.id = cfg["id"]
        v.code = cfg["code"]
        v.color_id = cfg["color"]
        v.capacity = 40
        v.anchor = Vector2i(cfg["pos"][0], cfg["pos"][1])
        v.initial_anchor = v.anchor
        v.direction = cfg["dir"]
        var fp: Array[Vector2i] = []
        for p in cfg["fp"]: fp.append(Vector2i(p[0], p[1]))
        v.footprint = fp
        lvl.vehicles.append(v)
    var q_colors = {json.dumps(q_colors)}
    for i in q_colors.size():
        lvl.passenger_groups.append(PassengerGroupData.new(i, q_colors[i], 40))
    var val = CarJamLevelValidator.validate(lvl)
    if not val["ok"]:
        quit(1)
    var solve = CarJamPuzzleSolver.solve(lvl, 50000)
    if solve["solvable"]:
        print("PASS:" + str(solve["moves"]))
        quit(0)
    quit(2)
"""
    with open("scratch/temp_solve.gd", "w") as f:
        f.write(script)
    res = subprocess.run(["/Applications/Godot.app/Contents/MacOS/Godot", "--headless", "--script", "res://scratch/temp_solve.gd"], capture_output=True, text=True)
    if "PASS:" in res.stdout:
        return True, res.stdout.split("PASS:")[1].strip()
    return False, ""

def generate_board(W, H, num_buses):
    # Try random tilings with 2x1 (H) and 1x2 (V)
    # We want both H and V buses, and we want dirs in all 4: UP=0, DOWN=1, LEFT=2, RIGHT=3
    grid = [[0]*W for _ in range(H)]
    buses = []
    
    # Try placing buses
    attempts = 0
    while len(buses) < num_buses and attempts < 1000:
        attempts += 1
        x = random.randint(0, W - 1)
        y = random.randint(0, H - 1)
        is_h = random.choice([True, False])
        if is_h:
            if x + 1 < W and grid[y][x] == 0 and grid[y][x+1] == 0:
                grid[y][x] = len(buses) + 1
                grid[y][x+1] = len(buses) + 1
                dir_ = random.choice([2, 3]) # LEFT or RIGHT
                buses.append({
                    "id": len(buses) + 1,
                    "pos": [x, y],
                    "dir": dir_,
                    "fp": [[0,0], [1,0]],
                    "is_h": True
                })
        else:
            if y + 1 < H and grid[y][x] == 0 and grid[y+1][x] == 0:
                grid[y][x] = len(buses) + 1
                grid[y+1][x] = len(buses) + 1
                dir_ = random.choice([0, 1]) # UP or DOWN
                buses.append({
                    "id": len(buses) + 1,
                    "pos": [x, y],
                    "dir": dir_,
                    "fp": [[0,0], [0,1]],
                    "is_h": False
                })
    if len(buses) == num_buses:
        # Check that it is not column-based:
        # Count H vs V buses:
        h_count = sum(1 for b in buses if b["is_h"])
        v_count = len(buses) - h_count
        if abs(h_count - v_count) <= 4:
            # Check all 4 directions present
            dirs = set(b["dir"] for b in buses)
            if len(dirs) == 4:
                return buses
    return None

print("Generator functions compiled")
