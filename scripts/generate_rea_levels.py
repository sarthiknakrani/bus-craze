"""Reconstruct shipped campaign from extracted configuration, NOT original layouts."""
from pathlib import Path
import collections, json, math, shutil, sys, tempfile
ROOT = Path(__file__).resolve().parents[1]
SOURCE = json.loads((ROOT / "data/rea_level_reference.json").read_text())
COLORS = {1:"blue",2:"green",3:"pink",4:"purple",5:"red",6:"yellow",7:"orange",8:"cyan",9:"brown"}
def partition(n, level):
    # Use a varied 4/6/10 mix, minimizing the number of vehicles where possible.
    if level == 1 and n % 10 == 0: return [10]*(n//10)
    dp={0:[]}
    for k in range(2,n+1,2):
        opts=[dp[k-c]+[c] for c in (10,6,4) if k-c in dp]
        if opts: dp[k]=min(opts,key=lambda x:(len(x),-len(set(x)),-x.count(6)))
    return dp[n]
def reconcile(record):
    q=[c for c,n in record["source_runs"] for _ in range(n)]
    original=q[:]; target=record["target"]
    # First repair odd totals; do not alter the relative order of retained IDs.
    co=collections.Counter(q)
    if len(q)<=target:
        for c in co:
            if co[c]%2: q.append(c)
    else:
        for c in co:
            if co[c]%2: q.pop(len(q)-1-q[::-1].index(c))
    while len(q)>target:
        co=collections.Counter(q)
        c=next(c for c in reversed(q) if co[c]>=6)
        for _ in range(2): q.pop(len(q)-1-q[::-1].index(c))
    co=collections.Counter(q)
    palette=list(co)
    # Ensure all colors have representable seat demand (no two-seat vehicle).
    for c in palette:
        if co[c]==2:
            if len(q)+2<=target: q.extend([c,c])
            else:
                for _ in range(2): q.remove(c)
    idx=0
    while len(q)<target:
        c=palette[idx%len(palette)];idx+=1
        q.extend([c,c])
    assert len(q)==target
    counts=collections.Counter(q)
    assert all(n>=4 and n%2==0 for n in counts.values())
    return original,q

def resource(r):
    level=r["level"]; original,q=reconcile(r)
    counts=collections.Counter(q)
    vehicles=[]
    for c,n in counts.items():
        caps=partition(n,level)
        # Match bus release order to the earliest still-unserved passenger.
        occurrences=[i for i,x in enumerate(q) if x==c]; k=0
        for cap in caps:
            vehicles.append((occurrences[k],c,cap));k+=cap
    vehicles.sort()
    n=len(vehicles); w=max(3,math.ceil(math.sqrt(2*n))); h=2*math.ceil(n/w)
    lines=['[gd_resource type="Resource" script_class="CarJamLevelData" format=3]',
           '[ext_resource type="Script" path="res://data/passenger_group_data.gd" id="1"]',
           '[ext_resource type="Script" path="res://data/level_data.gd" id="2"]',
           '[ext_resource type="Script" path="res://data/vehicle_data.gd" id="3"]']
    groups=[]
    for c in q:
        if groups and groups[-1][0]==c: groups[-1][1]+=1
        else:groups.append([c,1])
    for i,(c,k) in enumerate(groups):
        lines += ['',f'[sub_resource type="Resource" id="g{i}"]','script = ExtResource("1")',f'group_id = {i}',f'color_id = "{COLORS[c]}"',f'initial_count = {k}',f'remaining_count = {k}']
    for i,(_,c,cap) in enumerate(vehicles):
        x=i%w;y=2*(i//w)
        lines += ['',f'[sub_resource type="Resource" id="v{i}"]','script = ExtResource("3")',f'id = {i+1}',f'code = "rea_{level}_{i+1}"',f'anchor = Vector2i({x}, {y})',f'initial_anchor = Vector2i({x}, {y})','footprint = Array[Vector2i]([Vector2i(0, 0), Vector2i(0, 1)])','direction = 0',f'color_id = "{COLORS[c]}"',f'capacity = {cap}',f'vehicle_type = "{"car" if cap==4 else "bus"}"']
    lines+=['','[resource]','script = ExtResource("2")',f'level_id = {level}',f'title = "Level {level}"',f'board_size = Vector2i({w}, {h})','parking_slots_count = 8','unlocked_slot_ids = Array[int]([1, 2, 3, 4])','plus_slot_ids = Array[int]([5, 6, 7])',f'ideal_moves = {n}',f'oval_capacity = {r["loop_capacity"]}','rea_reconstructed = true','vehicles = Array[ExtResource("3")](['+', '.join(f'SubResource("v{i}")' for i in range(n))+'])','passenger_groups = Array[ExtResource("1")](['+', '.join(f'SubResource("g{i}")' for i in range(len(groups)))+'])','']
    summary=dict(level=level,target=len(q),source_count=len(original),delta=len(q)-len(original),source_table=r["table"],proxy_prefab=r["proxy_prefab"],loop_slots=r["loop_capacity"],board=[w,h],vehicle_counts=dict(collections.Counter(cap for _,_,cap in vehicles)),vehicle_total=n,colors={COLORS[c]:v for c,v in counts.items()},source_order_policy="left then right; even seat-balance tail reconciliation; runtime feeder split is reconstructed")
    return "\n".join(lines),summary
def main():
    out=ROOT/"levels"; backup=Path(tempfile.mkdtemp(prefix="rea_levels_before_"))
    results=[]
    for r in SOURCE:
        s,m=resource(r);p=out/f"level_{r['level']:03d}.tres"
        if p.exists(): shutil.copy2(p,backup/p.name)
        p.write_text(s);results.append(m)
        print(m["level"],m["target"],m["vehicle_total"],m["vehicle_counts"],m["board"],"loop",m["loop_slots"])
    (ROOT/"docs/rea_level_reconstruction.json").write_text(json.dumps(results,indent=2))
    print("BACKUP",backup)
if __name__=="__main__":main()
