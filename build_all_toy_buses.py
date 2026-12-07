import os
import shutil
from test_enhanced_bus import render_toy_bus, COLOR_PALETTE

out_dir = "assets/sprites/premium_buses"
fallback_dir = "assets/buses"
os.makedirs(out_dir, exist_ok=True)
os.makedirs(fallback_dir, exist_ok=True)

colors = ["red", "blue", "yellow", "green", "purple", "orange", "pink"]
directions = ["up", "down", "left", "right"]
lengths = ["short", "long"]

count = 0
for col in colors:
    for length in lengths:
        is_long = (length == "long")
        for d in directions:
            # Normal (with arrow)
            im_normal = render_toy_bus(color_name=col, direction=d, has_arrow=True, is_long=is_long)
            p1 = f"{out_dir}/bus_{length}_{col}_{d}.png"
            im_normal.save(p1)
            # Fallback path
            p1_fb = f"{fallback_dir}/{length}_{col}_{d}.png" if is_long else f"{fallback_dir}/short_{col}_{d}.png"
            im_normal.save(p1_fb)
            if not is_long:
                # Also save standard color_dir.png for backward compat
                im_normal.save(f"{fallback_dir}/{col}_{d}.png")
            count += 1

            # Clean (no arrow for parking)
            im_clean = render_toy_bus(color_name=col, direction=d, has_arrow=False, is_long=is_long)
            p2 = f"{out_dir}/bus_{length}_{col}_{d}_clean.png"
            im_clean.save(p2)
            p2_fb = f"{fallback_dir}/{length}_{col}_{d}_clean.png" if is_long else f"{fallback_dir}/short_{col}_{d}_clean.png"
            im_clean.save(p2_fb)
            count += 1

print(f"Generated {count} high-fidelity 2.5D toy bus sprites successfully!")
