import math
from PIL import Image, ImageDraw, ImageFilter

COLOR_PALETTE = {
    "red": {
        "main": (230, 48, 58),
        "roof_inset": (205, 38, 48),
        "highlight": (255, 110, 115),
        "shade": (150, 20, 30),
        "shadow": (80, 10, 15),
    },
    "blue": {
        "main": (33, 140, 240),
        "roof_inset": (25, 120, 215),
        "highlight": (100, 185, 255),
        "shade": (18, 90, 170),
        "shadow": (10, 50, 100),
    },
    "yellow": {
        "main": (250, 195, 20),
        "roof_inset": (230, 175, 10),
        "highlight": (255, 225, 90),
        "shade": (180, 130, 8),
        "shadow": (110, 75, 5),
    },
    "green": {
        "main": (40, 185, 80),
        "roof_inset": (30, 160, 68),
        "highlight": (100, 225, 135),
        "shade": (20, 125, 50),
        "shadow": (10, 70, 28),
    },
    "purple": {
        "main": (155, 65, 225),
        "roof_inset": (135, 50, 200),
        "highlight": (195, 120, 250),
        "shade": (105, 35, 160),
        "shadow": (60, 18, 95),
    },
    "orange": {
        "main": (245, 125, 20),
        "roof_inset": (225, 110, 12),
        "highlight": (255, 170, 80),
        "shade": (175, 80, 10),
        "shadow": (105, 45, 5),
    },
    "pink": {
        "main": (240, 75, 145),
        "roof_inset": (215, 60, 125),
        "highlight": (255, 135, 190),
        "shade": (165, 40, 95),
        "shadow": (95, 20, 55),
    },
}

def render_bus_sprite(color_name="orange", direction="right", has_arrow=True, is_long=False):
    col = COLOR_PALETTE[color_name]
    
    # Target canonical sizes
    # Short: (62, 110) vert, (110, 62) horiz
    # Long:  (68, 224) vert, (224, 68) horiz
    if is_long:
        target_w, target_h = (224, 68) if direction in ("left", "right") else (68, 224)
    else:
        target_w, target_h = (110, 62) if direction in ("left", "right") else (62, 110)

    # Render at 4x for extreme smoothness
    SCALE = 4
    cw, ch = target_w * SCALE, target_h * SCALE
    img = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    
    # Contact shadow
    sh_layer = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    sh_draw = ImageDraw.Draw(sh_layer)
    
    # Dimensions of bus body
    if direction in ("left", "right"):
        body_len = (target_w - 14) * SCALE
        body_wid = (target_h - 16) * SCALE
        # Center of bus
        bx0 = (cw - body_len) / 2.0
        by0 = (ch - body_wid) / 2.0 - 2 * SCALE
    else:
        body_len = (target_h - 14) * SCALE
        body_wid = (target_w - 16) * SCALE
        bx0 = (cw - body_wid) / 2.0
        by0 = (ch - body_len) / 2.0 - 2 * SCALE
        
    # Draw soft drop shadow
    sh_rect = [
        bx0 - 2 * SCALE,
        by0 + 8 * SCALE,
        bx0 + (body_len if direction in ("left", "right") else body_wid) + 2 * SCALE,
        by0 + (body_wid if direction in ("left", "right") else body_len) + 10 * SCALE
    ]
    sh_draw.rounded_rectangle(sh_rect, radius=int(10 * SCALE), fill=(10, 15, 28, 140))
    sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(radius=3.5 * SCALE))
    img.alpha_composite(sh_layer)
    
    draw = ImageDraw.Draw(img)
    
    # Cream trim color for window band / pillars
    cream_col = (252, 245, 230)
    cream_shade = (220, 212, 195)
    glass_col = (26, 36, 52)
    glass_hi = (75, 110, 150)
    tire_col = (24, 28, 36)
    rim_col = (210, 218, 228)
    headlight_col = (255, 235, 100)
    taillight_col = (240, 45, 45)
    bumper_col = (235, 238, 245)
    bumper_shade = (180, 185, 195)

    if direction in ("left", "right"):
        # HORIZONTAL BUS
        # Length along X, width along Y
        bw = body_len
        bh = body_wid
        x0, y0 = bx0, by0
        x1, y1 = x0 + bw, y0 + bh
        
        # 1. Wheels (tucked at bottom edge)
        wheel_r = int(5.5 * SCALE)
        wheel_w = int(10 * SCALE)
        wheel_y = int(y1 - 4 * SCALE)
        
        w_x1 = int(x0 + 16 * SCALE)
        w_x2 = int(x1 - 16 * SCALE)
        wheel_xs = [w_x1, w_x2]
        if is_long:
            wheel_xs = [w_x1, int(x0 + bw * 0.5), w_x2]
            
        for wx in wheel_xs:
            # Tire
            draw.ellipse([wx - wheel_w//2, wheel_y - wheel_r, wx + wheel_w//2, wheel_y + wheel_r], fill=tire_col)
            # Hubcap
            draw.ellipse([wx - wheel_w//4, wheel_y - wheel_r//2, wx + wheel_w//4, wheel_y + wheel_r//2], fill=rim_col)

        # 2. Lower body & Chassis
        r_corner = int(11 * SCALE)
        # Base body rounded rect
        draw.rounded_rectangle([x0, y0 + 10 * SCALE, x1, y1], radius=r_corner, fill=col["shade"])
        
        # Front / rear bumpers
        bump_h = int(5 * SCALE)
        bump_y = int(y1 - 6 * SCALE)
        # Left bumper
        draw.rounded_rectangle([x0 - 2 * SCALE, bump_y, x0 + 6 * SCALE, bump_y + bump_h], radius=int(2.5 * SCALE), fill=bumper_col)
        # Right bumper
        draw.rounded_rectangle([x1 - 6 * SCALE, bump_y, x1 + 2 * SCALE, bump_y + bump_h], radius=int(2.5 * SCALE), fill=bumper_col)

        # Headlights / Taillights
        is_front_right = (direction == "right")
        front_x = (x1 - 3 * SCALE) if is_front_right else (x0 + 3 * SCALE)
        rear_x = (x0 + 3 * SCALE) if is_front_right else (x1 - 3 * SCALE)
        
        # Headlight
        draw.ellipse([front_x - 3 * SCALE, bump_y - 4 * SCALE, front_x + 3 * SCALE, bump_y + 2 * SCALE], fill=headlight_col)
        # Taillight
        draw.ellipse([rear_x - 2.5 * SCALE, bump_y - 3 * SCALE, rear_x + 2.5 * SCALE, bump_y + 1 * SCALE], fill=taillight_col)

        # 3. Window band (cream pill mid-section)
        win_band_y0 = y0 + 6 * SCALE
        win_band_y1 = y1 - 4 * SCALE
        draw.rounded_rectangle([x0 + 2 * SCALE, win_band_y0, x1 - 2 * SCALE, win_band_y1], radius=int(8 * SCALE), fill=cream_col)
        
        # Dark tinted windows
        # Windshield
        ws_w = int(12 * SCALE)
        ws_h = int(10 * SCALE)
        ws_y = int(win_band_y0 + 2 * SCALE)
        if is_front_right:
            draw.rounded_rectangle([x1 - 16 * SCALE, ws_y, x1 - 5 * SCALE, ws_y + ws_h], radius=int(3 * SCALE), fill=glass_col)
            # Rear window
            draw.rounded_rectangle([x0 + 5 * SCALE, ws_y, x0 + 13 * SCALE, ws_y + ws_h], radius=int(3 * SCALE), fill=glass_col)
        else:
            draw.rounded_rectangle([x0 + 5 * SCALE, ws_y, x0 + 16 * SCALE, ws_y + ws_h], radius=int(3 * SCALE), fill=glass_col)
            # Rear window
            draw.rounded_rectangle([x1 - 13 * SCALE, ws_y, x1 - 5 * SCALE, ws_y + ws_h], radius=int(3 * SCALE), fill=glass_col)

        # Side windows
        num_side_win = 4 if is_long else 2
        side_span_x0 = x0 + 20 * SCALE
        side_span_x1 = x1 - 20 * SCALE
        step_x = (side_span_x1 - side_span_x0) / num_side_win
        for i in range(num_side_win):
            wx0 = int(side_span_x0 + i * step_x + 2 * SCALE)
            wx1 = int(wx0 + step_x - 4 * SCALE)
            draw.rounded_rectangle([wx0, ws_y, wx1, ws_y + ws_h], radius=int(2.5 * SCALE), fill=glass_col)
            # Subtle glass highlight
            draw.line([wx0 + 2 * SCALE, ws_y + 2 * SCALE, wx1 - 2 * SCALE, ws_y + 2 * SCALE], fill=glass_hi, width=int(1.5 * SCALE))

        # 4. ROOF (Dominant top surface ~75% of vehicle)
        roof_y0 = y0
        roof_y1 = y0 + int(bh * 0.78)
        draw.rounded_rectangle([x0, roof_y0, x1, roof_y1], radius=r_corner, fill=col["main"])
        
        # Roof bevel highlight (top edge)
        draw.line([x0 + r_corner, roof_y0 + 1.5 * SCALE, x1 - r_corner, roof_y0 + 1.5 * SCALE], fill=col["highlight"], width=int(2 * SCALE))
        # Roof shadow (bottom of roof)
        draw.line([x0 + r_corner, roof_y1 - 1.5 * SCALE, x1 - r_corner, roof_y1 - 1.5 * SCALE], fill=col["roof_inset"], width=int(2 * SCALE))

        # Molded roof center tray / indentation
        tray_pad_x = int(14 * SCALE)
        tray_pad_y = int(5 * SCALE)
        tray_rect = [x0 + tray_pad_x, roof_y0 + tray_pad_y, x1 - tray_pad_x, roof_y1 - tray_pad_y]
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), fill=col["roof_inset"])
        
        # Subtle tray inner rim bevel
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), outline=col["shadow"], width=int(1.5 * SCALE))

        # 5. Bold White Arrow with Dark Outline
        if has_arrow:
            acx = (x0 + x1) / 2.0
            acy = (roof_y0 + roof_y1) / 2.0
            arrow_len = int(18 * SCALE) if not is_long else int(24 * SCALE)
            arrow_hw = int(7 * SCALE)
            head_len = int(11 * SCALE)
            head_hw = int(12 * SCALE)
            
            # Points for horizontal arrow
            if direction == "right":
                pts = [
                    (acx - arrow_len // 2, acy - arrow_hw),
                    (acx + arrow_len // 2 - head_len, acy - arrow_hw),
                    (acx + arrow_len // 2 - head_len, acy - head_hw),
                    (acx + arrow_len // 2, acy),
                    (acx + arrow_len // 2 - head_len, acy + head_hw),
                    (acx + arrow_len // 2 - head_len, acy + arrow_hw),
                    (acx - arrow_len // 2, acy + arrow_hw),
                ]
            else: # left
                pts = [
                    (acx + arrow_len // 2, acy - arrow_hw),
                    (acx - arrow_len // 2 + head_len, acy - arrow_hw),
                    (acx - arrow_len // 2 + head_len, acy - head_hw),
                    (acx - arrow_len // 2, acy),
                    (acx - arrow_len // 2 + head_len, acy + head_hw),
                    (acx - arrow_len // 2 + head_len, acy + arrow_hw),
                    (acx + arrow_len // 2, acy + arrow_hw),
                ]
            # Dark bold outline
            draw.polygon(pts, fill=(20, 28, 42))
            # Shifted/dilated outline effect
            for dx in [-2, 0, 2]:
                for dy in [-2, 0, 2]:
                    shifted_pts = [(p[0] + dx * SCALE * 0.5, p[1] + dy * SCALE * 0.5) for p in pts]
                    draw.polygon(shifted_pts, outline=(20, 28, 42), fill=(20, 28, 42))
            # Crisp white core
            draw.polygon(pts, fill=(255, 255, 255))
            
    else:
        # VERTICAL BUS (up/down)
        bw = body_wid
        bh = body_len
        x0, y0 = bx0, by0
        x1, y1 = x0 + bw, y0 + bh
        r_corner = int(11 * SCALE)

        # Wheels (visible along sides at rear & front)
        wheel_r = int(5.5 * SCALE)
        wheel_h = int(10 * SCALE)
        w_y1 = int(y0 + 16 * SCALE)
        w_y2 = int(y1 - 16 * SCALE)
        wheel_ys = [w_y1, w_y2]
        if is_long:
            wheel_ys = [w_y1, int(y0 + bh * 0.5), w_y2]
        for wy in wheel_ys:
            for side_x in [x0 + 2 * SCALE, x1 - 2 * SCALE]:
                draw.ellipse([side_x - wheel_r, wy - wheel_h//2, side_x + wheel_r, wy + wheel_h//2], fill=tire_col)

        # Lower body
        draw.rounded_rectangle([x0, y0 + 6 * SCALE, x1, y1], radius=r_corner, fill=col["shade"])

        # Bumpers and lights
        bump_w = int(bw * 0.85)
        bump_x0 = int((x0 + x1 - bump_w) / 2.0)
        bump_x1 = bump_x0 + bump_w

        if direction == "down":
            # Facing DOWN: Front is at bottom
            draw.rounded_rectangle([bump_x0, y1 - 4 * SCALE, bump_x1, y1 + 2 * SCALE], radius=int(3 * SCALE), fill=bumper_col)
            # Headlights at bottom
            draw.ellipse([bump_x0 + 2 * SCALE, y1 - 5 * SCALE, bump_x0 + 8 * SCALE, y1 + 1 * SCALE], fill=headlight_col)
            draw.ellipse([bump_x1 - 8 * SCALE, y1 - 5 * SCALE, bump_x1 - 2 * SCALE, y1 + 1 * SCALE], fill=headlight_col)
            # Windshield at bottom front
            ws_y0 = y1 - 16 * SCALE
            ws_y1 = y1 - 6 * SCALE
            draw.rounded_rectangle([x0 + 5 * SCALE, ws_y0, x1 - 5 * SCALE, ws_y1], radius=int(3 * SCALE), fill=glass_col)
        else:
            # Facing UP: Rear is at bottom
            draw.rounded_rectangle([bump_x0, y1 - 4 * SCALE, bump_x1, y1 + 2 * SCALE], radius=int(3 * SCALE), fill=bumper_col)
            # Taillights at bottom
            draw.ellipse([bump_x0 + 2 * SCALE, y1 - 4 * SCALE, bump_x0 + 7 * SCALE, y1 + 1 * SCALE], fill=taillight_col)
            draw.ellipse([bump_x1 - 7 * SCALE, y1 - 4 * SCALE, bump_x1 - 2 * SCALE, y1 + 1 * SCALE], fill=taillight_col)
            # Rear window
            ws_y0 = y1 - 15 * SCALE
            ws_y1 = y1 - 6 * SCALE
            draw.rounded_rectangle([x0 + 6 * SCALE, ws_y0, x1 - 6 * SCALE, ws_y1], radius=int(3 * SCALE), fill=glass_col)

        # ROOF (Dominant top surface)
        roof_y0 = y0
        roof_y1 = y1 - (8 * SCALE if direction == "down" else 6 * SCALE)
        draw.rounded_rectangle([x0, roof_y0, x1, roof_y1], radius=r_corner, fill=col["main"])

        # Roof bevel highlight (top edge)
        draw.line([x0 + r_corner, roof_y0 + 1.5 * SCALE, x1 - r_corner, roof_y0 + 1.5 * SCALE], fill=col["highlight"], width=int(2 * SCALE))
        # Left edge highlight
        draw.line([x0 + 1.5 * SCALE, roof_y0 + r_corner, x0 + 1.5 * SCALE, roof_y1 - r_corner], fill=col["highlight"], width=int(1.5 * SCALE))

        # Molded roof center tray
        tray_pad_x = int(5 * SCALE)
        tray_pad_y = int(14 * SCALE)
        tray_rect = [x0 + tray_pad_x, roof_y0 + tray_pad_y, x1 - tray_pad_x, roof_y1 - tray_pad_y]
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), fill=col["roof_inset"])
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), outline=col["shadow"], width=int(1.5 * SCALE))

        # Arrow
        if has_arrow:
            acx = (x0 + x1) / 2.0
            acy = (roof_y0 + roof_y1) / 2.0
            arrow_len = int(18 * SCALE) if not is_long else int(24 * SCALE)
            arrow_hw = int(7 * SCALE)
            head_len = int(11 * SCALE)
            head_hw = int(12 * SCALE)

            if direction == "up":
                pts = [
                    (acx - arrow_hw, acy + arrow_len // 2),
                    (acx - arrow_hw, acy - arrow_len // 2 + head_len),
                    (acx - head_hw, acy - arrow_len // 2 + head_len),
                    (acx, acy - arrow_len // 2),
                    (acx + head_hw, acy - arrow_len // 2 + head_len),
                    (acx + arrow_hw, acy - arrow_len // 2 + head_len),
                    (acx + arrow_hw, acy + arrow_len // 2),
                ]
            else: # down
                pts = [
                    (acx - arrow_hw, acy - arrow_len // 2),
                    (acx - arrow_hw, acy + arrow_len // 2 - head_len),
                    (acx - head_hw, acy + arrow_len // 2 - head_len),
                    (acx, acy + arrow_len // 2),
                    (acx + head_hw, acy + arrow_len // 2 - head_len),
                    (acx + arrow_hw, acy + arrow_len // 2 - head_len),
                    (acx + arrow_hw, acy - arrow_len // 2),
                ]
            for dx in [-2, 0, 2]:
                for dy in [-2, 0, 2]:
                    shifted_pts = [(p[0] + dx * SCALE * 0.5, p[1] + dy * SCALE * 0.5) for p in pts]
                    draw.polygon(shifted_pts, outline=(20, 28, 42), fill=(20, 28, 42))
            draw.polygon(pts, fill=(255, 255, 255))

    # Downscale from 4x to target size with Lanczos resampling for pristine anti-aliasing
    final_img = img.resize((target_w, target_h), Image.Resampling.LANCZOS)
    return final_img

# Test render orange left, orange right, blue up, blue down
im_ol = render_bus_sprite("orange", "left")
im_ol.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_orange_left.png")

im_or = render_bus_sprite("orange", "right")
im_or.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_orange_right.png")

im_bu = render_bus_sprite("blue", "up")
im_bu.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_blue_up.png")

im_bd = render_bus_sprite("blue", "down")
im_bd.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_blue_down.png")

print("Generated test bus sprites")
