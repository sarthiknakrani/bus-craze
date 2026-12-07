import os
import numpy as np
from PIL import Image
import cv2

def generate_screens():
    os.makedirs("assets/home", exist_ok=True)
    os.makedirs("assets/loading", exist_ok=True)

    im1_path = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/scratch/new_loading_ref_im1.png"
    im2_path = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/scratch/new_home_ref_im2.png"

    # ==============================================================================
    # 1. NEW HOME SCREEN BACKGROUND (Generated from image reference)
    # The whole background is freshly generated from reference (Mediterranean coast,
    # seaside villas, ocean bay, 3 cartoon minibuses, sunny sky).
    # The 3 authentic buttons (Coin counter, Settings, Play) are 100% preserved.
    # ==============================================================================
    ref_home_path = "assets/home/clean_home_screen_reference.png"
    if os.path.exists(ref_home_path):
        home_clean_img = Image.open(ref_home_path).convert("RGB")
    else:
        home_clean_img = Image.open("assets/home/new_home_screen_bg_backup.png").convert("RGB")

    home_clean_img.save("assets/home/new_home_screen_bg.png", optimize=True)
    home_clean_img.save("assets/home/home_screen_clean_base.png", optimize=True)

    home_1080 = home_clean_img.resize((1080, 2400), Image.Resampling.LANCZOS)
    home_1080.save("assets/home/home_screen_1080x2400.png", optimize=True)
    print("Saved clean Home Screen backgrounds: new_home_screen_bg.png (460x1024) and home_screen_1080x2400.png")

    # ==============================================================================
    # 2. NEW LOADING SCREEN BACKGROUND (from Image 1)
    # ==============================================================================
    im1 = Image.open(im1_path).convert("RGB")
    arr1 = np.array(im1).astype(float)
    out1 = arr1.copy()

    # A. Road texture inpaint for "Loading..." text: y in [860, 890], x in [165, 300]
    road_sample = arr1[840:858, 165:300]
    for y in range(860, 890):
        src_y = (y - 860) % road_sample.shape[0]
        out1[y, 165:300] = road_sample[src_y]

    # B. Road/foliage inpaint for Loading Bar: y in [888, 942], x in [55, 410]
    road_above = out1[855:880, 55:410]
    below_bar = arr1[940:965, 55:410]

    cx_l, cy_l = 231.0, 913.0
    rx_l, ry_l = 176.0, 24.0
    straight_l = rx_l - ry_l

    for y in range(888, 942):
        t = (y - 888) / 54.0
        above_idx = min(int((1.0 - t) * 24), 24)
        below_idx = min(int(t * 24), 24)
        fill_row = road_above[24 - above_idx] * (1.0 - t) + below_bar[below_idx] * t
        for x in range(55, 410):
            dx = max(0.0, abs(x - cx_l) - straight_l)
            dy = abs(y - cy_l)
            d = np.sqrt(dx*dx + dy*dy)
            if d <= ry_l:
                weight = 1.0
            elif d <= ry_l + 6.0:
                weight = 0.5 * (1.0 + np.cos(np.pi * (d - ry_l) / 6.0))
            else:
                weight = 0.0

            if weight > 0.0:
                out1[y, x] = out1[y, x] * (1.0 - weight) + fill_row[x - 55] * weight

    loading_clean_img = Image.fromarray(np.clip(out1, 0, 255).astype(np.uint8))
    loading_clean_img.save("assets/loading/loading_screen_bg.png")

    loading_1080 = loading_clean_img.resize((1080, 2400), Image.Resampling.LANCZOS)
    loading_1080.save("assets/loading/loading_screen_1080x2400.png", optimize=True)
    print("Saved clean Loading Screen backgrounds: loading_screen_bg.png (460x1024) and loading_screen_1080x2400.png")

    # ==============================================================================
    # 3. MODULAR LOADING BAR ASSETS (Frame + Fill)
    # ==============================================================================
    # Crop exact loading bar from Image 1: X in [63, 399], Y in [895, 931] (size: 336x36)
    bar_crop = arr1[895:931, 63:399]
    bw, bh = 336, 36

    # A. Frame (loading_bar_bg.png) - Royal blue capsule with specular rim and navy cavity
    frame_rgba = np.zeros((bh, bw, 4), dtype=np.uint8)
    cx_b, cy_b = bw / 2.0, bh / 2.0
    ry_b = bh / 2.0 - 1.0  # 17.0
    rx_b = bw / 2.0 - 1.0  # 167.0
    straight_b = rx_b - ry_b

    # Mirror right half (authentic empty cavity) to left half
    frame_full = bar_crop.copy()
    for x in range(168):
        sym_x = (bw - 1) - x
        frame_full[:, x] = bar_crop[:, sym_x]

    for y in range(bh):
        for x in range(bw):
            dx = max(0.0, abs(x - cx_b) - straight_b)
            dy = abs(y - cy_b)
            d = np.sqrt(dx * dx + dy * dy)
            if d <= ry_b - 1.0:
                a = 255
            elif d <= ry_b + 1.0:
                a = int(round(255.0 * 0.5 * (1.0 + np.cos(np.pi * (d - (ry_b - 1.0)) / 2.0))))
            else:
                a = 0
            frame_rgba[y, x] = [int(frame_full[y, x, 0]), int(frame_full[y, x, 1]), int(frame_full[y, x, 2]), a]

    Image.fromarray(frame_rgba).save("assets/loading/loading_bar_bg.png")

    # B. Fill (loading_bar_fill.png) - Candy-striped orange/yellow fill
    fill_rgba = np.zeros((bh, bw, 4), dtype=np.uint8)
    tile = bar_crop[5:31, 40:160]
    th, tw, _ = tile.shape

    pattern = np.zeros((th, bw, 3), dtype=np.uint8)
    for x in range(bw):
        pattern[:, x] = tile[:, x % tw]

    ry_f = 13.0
    rx_f = 163.0
    straight_f = rx_f - ry_f

    for y in range(bh):
        py = y - 5
        if py < 0 or py >= th:
            continue
        for x in range(bw):
            dx = max(0.0, abs(x - cx_b) - straight_f)
            dy = abs(y - cy_b)
            d = np.sqrt(dx * dx + dy * dy)
            if d <= ry_f - 1.0:
                a = 255
            elif d <= ry_f + 1.0:
                a = int(round(255.0 * 0.5 * (1.0 + np.cos(np.pi * (d - (ry_f - 1.0)) / 2.0))))
            else:
                a = 0
            fill_rgba[y, x] = [pattern[py, x, 0], pattern[py, x, 1], pattern[py, x, 2], a]

    Image.fromarray(fill_rgba).save("assets/loading/loading_bar_fill.png")
    print("Saved Loading Bar components: loading_bar_bg.png and loading_bar_fill.png")

if __name__ == "__main__":
    generate_screens()
