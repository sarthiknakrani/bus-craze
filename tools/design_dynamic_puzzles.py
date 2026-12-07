import subprocess
import json
import random

# Directions: UP=0, DOWN=1, LEFT=2, RIGHT=3

def run_godot_test(lvl_id, v_configs, q_colors, b_size=[6, 6]):
    script = f"""
extends SceneTree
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
        print("FAIL:VAL:" + str(val))
        quit(1)

    var solve = CarJamPuzzleSolver.solve(lvl, 50000)
    if solve["solvable"]:
        print("PASS:SOLVABLE:" + str(solve["moves"]))
        quit(0)
    else:
        print("FAIL:SOLVE:" + solve.get("reason", "deadlock"))
        quit(2)
"""
    with open("scratch/temp_solve.gd", "w") as f:
        f.write(script)
    res = subprocess.run(["/Applications/Godot.app/Contents/MacOS/Godot", "--headless", "--script", "res://scratch/temp_solve.gd"], capture_output=True, text=True)
    out = res.stdout
    if "PASS:SOLVABLE:" in out:
        moves_str = out.split("PASS:SOLVABLE:")[1].split("\n")[0]
        return True, moves_str
    return False, out

print("Runner helper ready")
