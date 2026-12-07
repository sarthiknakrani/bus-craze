import os
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, binary_dilation

def generate_flawless_clean_base():
    ref_path = "assets/home/home_screen_reference.png"
    out_path = "assets/home/home_screen_clean_base.png"

    ref_img = Image.open(ref_path)
    ref = np.array(ref_img).astype(float)
    h, w, _ = ref.shape

    out = ref.copy()

    # ==============================================================================
    # 1. TOP SKY RECONSTRUCTION (Coin Bar & Settings Button)
    # ==============================================================================
    # Generate smooth vertical sky gradient matching reference sky colors
    sky_col = np.zeros((140, 3), dtype=float)
    for y in range(140):
        t = y / 140.0
        r = 16.0 * (1.0 - t) + 42.0 * t
        g = 164.0 * (1.0 - t) + 182.0 * t
        b = 254.0 * (1.0 - t) + 252.0 * t
        sky_col[y] = [r, g, b]

    # Mask for coin bar: pill capsule at X in [22, 265], Y in [30, 108]
    mask_cb = np.zeros((h, w), dtype=float)
    for y in range(30, 108):
        for x in range(22, 265):
            cx, cy = 143.0, 69.0
            rx, ry = 118.0, 34.0
            dx = max(0.0, abs(x - cx) - (rx - ry))
            dy = abs(y - cy)
            dist = np.sqrt(dx * dx + dy * dy)
            if dist <= ry - 2.0:
                mask_cb[y, x] = 1.0
            elif dist <= ry + 6.0:
                mask_cb[y, x] = 0.5 * (1.0 + np.cos(np.pi * (dist - (ry - 2.0)) / 8.0))

    # Mask for settings button: circle at X=507, Y=80, radius=42
    mask_sb = np.zeros((h, w), dtype=float)
    for y in range(25, 130):
        for x in range(455, 558):
            cx, cy = 507.0, 80.0
            dist = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
            if dist <= 38.0:
                mask_sb[y, x] = 1.0
            elif dist <= 46.0:
                mask_sb[y, x] = 0.5 * (1.0 + np.cos(np.pi * (dist - 38.0) / 8.0))

    # Apply sky gradient only to coin bar and settings button footprints
    # Leaving X in [265, 455] 100% UNTOUCHED (palm leaves, seagulls, clouds)
    for y in range(140):
        for x in range(w):
            m = mask_cb[y, x]
            if m > 0.0:
                out[y, x] = out[y, x] * (1.0 - m) + sky_col[y] * m
            m_s = mask_sb[y, x]
            if m_s > 0.0:
                out[y, x] = out[y, x] * (1.0 - m_s) + sky_col[y] * m_s

    # ==============================================================================
    # 2. BOTTOM PLAY BUTTON INPAINTING (Pavement & Curb)
    # ==============================================================================
    # Identify 100% Play button body, bevel, text, and shadow
    sub = ref[814:949, 142:434]
    is_orange = (sub[:, :, 0] > 170) & (sub[:, :, 2] < 70)
    is_text = (
        (sub[:, :, 0] > 200)
        & (sub[:, :, 1] > 180)
        & (sub[:, :, 2] < 140)
        & (sub[:, :, 0] - sub[:, :, 2] > 60)
    )
    is_bevel = (sub[:, :, 0] > 80) & (sub[:, :, 1] < 60) & (sub[:, :, 2] < 35)

    btn_raw = is_orange | is_text | is_bevel
    btn_dilated = binary_dilation(btn_raw, iterations=3)

    # Feather outward into surrounding pavement so 0% of button colors remain
    dist_out = distance_transform_edt(~btn_dilated)
    feather_radius = 5.0
    mask_sub = np.zeros_like(dist_out, dtype=float)
    mask_sub[btn_dilated] = 1.0
    outside = ~btn_dilated & (dist_out <= feather_radius)
    mask_sub[outside] = 0.5 * (1.0 + np.cos(np.pi * dist_out[outside] / feather_radius))

    # Cobblestone fill from authentic cobblestones at Y >= 950
    strip1 = ref[950:1016, 142:434]
    strip2 = ref[954:1020, 142:434]
    strip1_shifted = np.roll(strip1, 48, axis=1)
    cobble_fill = np.vstack([strip1_shifted, strip2])  # (132, 292, 3)

    curb_sample = ref[800:815, 142:434]

    fill_canvas = ref.copy()
    fill_h = min(cobble_fill.shape[0], h - 818)
    fill_canvas[818 : 818 + fill_h, 142:434] = cobble_fill[:fill_h]

    for y in range(805, 820):
        t = (y - 805) / 15.0
        fill_canvas[y, 142:434] = curb_sample[y - 805] * (1.0 - t) + fill_canvas[y, 142:434] * t

    # Color match cobblestones to surrounding sidewalk
    left_mean = ref[815:948, 115:140].mean(axis=(0, 1))
    right_mean = ref[815:948, 435:460].mean(axis=(0, 1))
    surr_mean = (left_mean + right_mean) * 0.5
    fill_mean = fill_canvas[818:948, 142:434].mean(axis=(0, 1))
    fill_canvas[818:948, 142:434] += (surr_mean - fill_mean) * 0.4
    fill_canvas = np.clip(fill_canvas, 0, 255)

    # Blend cobblestones strictly inside button pocket
    for c in range(3):
        out[814:949, 142:434, c] = (
            out[814:949, 142:434, c] * (1.0 - mask_sub)
            + fill_canvas[814:949, 142:434, c] * mask_sub
        )

    out_img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    out_img.save(out_path)
    print(f"Successfully generated flawless {out_path} ({w}x{h})")

if __name__ == "__main__":
    generate_flawless_clean_base()
