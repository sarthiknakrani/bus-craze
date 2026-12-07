import os
import colorsys
from PIL import Image
import numpy as np

def convert_to_brown(src_path, dst_path):
    im = Image.open(src_path).convert("RGBA")
    arr = np.array(im, dtype=np.float32)

    # Orange bus colors: R > 150, G in [50, 200], B < 120
    # Black wheels/tires: R, G, B < 60
    # Headlights: R > 230, G > 220, B > 100 (bright yellow/white)
    # White arrow: R > 230, G > 230, B > 230
    # Bumpers: grey/white
    # Shadow under bus: low alpha or neutral grey

    r = arr[:, :, 0]
    g = arr[:, :, 1]
    b = arr[:, :, 2]
    a = arr[:, :, 3]

    # Mask for colored bus body/roof:
    # High saturation orange/red/yellow
    is_colored = (a > 30) & (r > b + 30) & (r > 80) & ~((r > 220) & (g > 220) & (b > 220)) # not white arrow
    # Not headlights (yellow/white headlights)
    is_headlight = (r > 240) & (g > 220) & (b > 100)
    is_colored = is_colored & ~is_headlight

    # For colored pixels, transform RGB in HSL/HSV space
    hsv = np.zeros_like(arr[:, :, :3])
    out = arr.copy()

    for y in range(arr.shape[0]):
        for x in range(arr.shape[1]):
            if is_colored[y, x]:
                r_val = arr[y, x, 0] / 255.0
                g_val = arr[y, x, 1] / 255.0
                b_val = arr[y, x, 2] / 255.0
                h, s, v = colorsys.rgb_to_hsv(r_val, g_val, b_val)
                
                # Orange hue is ~0.08 (30 deg). Target brown hue is ~0.065 - 0.075 (24-27 deg)
                # Brown has slightly lower value (richer chocolate/caramel) and moderate saturation
                target_h = 0.070 # 25 degrees
                target_s = s * 0.85
                target_v = v * 0.72 # darker, rich caramel/brown
                
                nr, ng, nb = colorsys.hsv_to_rgb(target_h, target_s, target_v)
                out[y, x, 0] = nr * 255.0
                out[y, x, 1] = ng * 255.0
                out[y, x, 2] = nb * 255.0

    result_img = Image.fromarray(out.astype(np.uint8), "RGBA")
    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    result_img.save(dst_path)
    print(f"Generated {dst_path}")

if __name__ == "__main__":
    directions = ["up", "down", "left", "right"]
    for d in directions:
        src = f"assets/sprites/premium_buses/bus_short_orange_{d}.png"
        dst = f"assets/sprites/premium_buses/bus_short_brown_{d}.png"
        convert_to_brown(src, dst)
        src_long = f"assets/sprites/premium_buses/bus_long_orange_{d}.png"
        dst_long = f"assets/sprites/premium_buses/bus_long_brown_{d}.png"
        if os.path.exists(src_long):
            convert_to_brown(src_long, dst_long)
