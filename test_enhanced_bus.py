import math
from PIL import Image, ImageDraw, ImageFilter

COLOR_PALETTE = {
    "red": {
        "main": (232, 50, 60),
        "tray": (205, 38, 48),
        "hi": (255, 120, 125),
        "side": (210, 40, 50),
        "shade": (155, 25, 35),
        "border": (110, 15, 25),
    },
    "blue": {
        "main": (35, 142, 242),
        "tray": (25, 120, 215),
        "hi": (110, 190, 255),
        "side": (28, 125, 220),
        "shade": (18, 90, 175),
        "border": (10, 55, 110),
    },
    "yellow": {
        "main": (252, 198, 22),
        "tray": (230, 175, 12),
        "hi": (255, 230, 105),
        "side": (235, 180, 15),
        "shade": (185, 135, 10),
        "border": (120, 85, 5),
    },
    "green": {
        "main": (42, 188, 82),
        "tray": (32, 162, 70),
        "hi": (115, 230, 145),
        "side": (36, 168, 72),
        "shade": (22, 125, 52),
        "border": (12, 75, 30),
    },
    "purple": {
        "main": (158, 68, 228),
        "tray": (138, 52, 202),
        "hi": (200, 125, 255),
        "side": (142, 58, 208),
        "shade": (105, 35, 160),
        "border": (65, 18, 100),
    },
    "orange": {
        "main": (248, 128, 22),
        "tray": (225, 112, 14),
        "hi": (255, 175, 88),
        "side": (228, 115, 16),
        "shade": (180, 82, 10),
        "border": (110, 48, 5),
    },
    "pink": {
        "main": (242, 78, 148),
        "tray": (218, 62, 128),
        "hi": (255, 140, 195),
        "side": (222, 68, 132),
        "shade": (168, 42, 98),
        "border": (100, 22, 58),
    },
}

def render_toy_bus(color_name="orange", direction="right", has_arrow=True, is_long=False):
    col = COLOR_PALETTE[color_name]
    
    if is_long:
        target_w, target_h = (224, 68) if direction in ("left", "right") else (68, 224)
    else:
        target_w, target_h = (110, 62) if direction in ("left", "right") else (62, 110)

    SCALE = 4
    cw, ch = target_w * SCALE, target_h * SCALE
    img = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))

    # Shared palette elements
    cream_band = (250, 244, 232)
    cream_shade = (218, 210, 198)
    glass_col = (24, 34, 48)
    glass_hi = (75, 115, 155)
    tire_col = (20, 24, 32)
    rim_col = (215, 222, 232)
    headlight_col = (255, 235, 95)
    taillight_col = (245, 42, 42)
    bumper_col = (240, 242, 248)
    arrow_outline = (22, 30, 42)

    # 1. Soft contact shadow layer
    sh_layer = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    sh_draw = ImageDraw.Draw(sh_layer)

    if direction in ("left", "right"):
        # HORIZONTAL (110x62)
        bw = (target_w - 12) * SCALE
        bh = (target_h - 14) * SCALE
        x0 = (cw - bw) / 2.0
        y0 = (ch - bh) / 2.0 - 2 * SCALE
        x1 = x0 + bw
        y1 = y0 + bh
        r_corner = int(12 * SCALE)

        # Contact shadow (offset down)
        sh_draw.rounded_rectangle([x0 + 1 * SCALE, y0 + 10 * SCALE, x1 - 1 * SCALE, y1 + 6 * SCALE], radius=r_corner, fill=(12, 18, 30, 130))
        sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(radius=3.5 * SCALE))
        img.alpha_composite(sh_layer)
        draw = ImageDraw.Draw(img)

        # Wheels peeking out at bottom edge
        wheel_r = int(5.5 * SCALE)
        wheel_w = int(10 * SCALE)
        wheel_y = int(y1 - 3 * SCALE)
        wheel_xs = [int(x0 + 18 * SCALE), int(x1 - 18 * SCALE)]
        if is_long:
            wheel_xs = [int(x0 + 20 * SCALE), int(x0 + bw * 0.5), int(x1 - 20 * SCALE)]

        for wx in wheel_xs:
            draw.ellipse([wx - wheel_w//2, wheel_y - wheel_r, wx + wheel_w//2, wheel_y + wheel_r], fill=tire_col)
            draw.ellipse([wx - wheel_w//4, wheel_y - wheel_r//2, wx + wheel_w//4, wheel_y + wheel_r//2], fill=rim_col)

        # Lower chassis & skirt
        chassis_y0 = y0 + int(bh * 0.70)
        draw.rounded_rectangle([x0, chassis_y0, x1, y1], radius=r_corner, fill=col["shade"])
        # Bottom dark shadow line
        draw.line([x0 + r_corner, y1 - 1.5 * SCALE, x1 - r_corner, y1 - 1.5 * SCALE], fill=col["border"], width=int(2 * SCALE))

        # Bumpers
        is_front_right = (direction == "right")
        bump_h = int(5 * SCALE)
        bump_y = int(y1 - 6 * SCALE)
        draw.rounded_rectangle([x0 - 1.5 * SCALE, bump_y, x0 + 5 * SCALE, bump_y + bump_h], radius=int(2.5 * SCALE), fill=bumper_col)
        draw.rounded_rectangle([x1 - 5 * SCALE, bump_y, x1 + 1.5 * SCALE, bump_y + bump_h], radius=int(2.5 * SCALE), fill=bumper_col)

        # Lights on bumpers
        front_x = (x1 - 2 * SCALE) if is_front_right else (x0 + 2 * SCALE)
        rear_x = (x0 + 2 * SCALE) if is_front_right else (x1 - 2 * SCALE)
        draw.ellipse([front_x - 3 * SCALE, bump_y - 4 * SCALE, front_x + 3 * SCALE, bump_y + 2 * SCALE], fill=headlight_col)
        draw.ellipse([rear_x - 2.5 * SCALE, bump_y - 3 * SCALE, rear_x + 2.5 * SCALE, bump_y + 1 * SCALE], fill=taillight_col)

        # Window band (cream mid section with dark windows)
        win_band_y0 = y0 + int(bh * 0.50)
        win_band_y1 = chassis_y0 + 2 * SCALE
        draw.rectangle([x0 + 3 * SCALE, win_band_y0, x1 - 3 * SCALE, win_band_y1], fill=cream_band)

        # Dark windows
        win_h = int(win_band_y1 - win_band_y0 - 2 * SCALE)
        win_y = int(win_band_y0 + 1 * SCALE)

        # Windshield
        ws_w = int(12 * SCALE)
        if is_front_right:
            draw.rounded_rectangle([x1 - 16 * SCALE, win_y, x1 - 5 * SCALE, win_y + win_h], radius=int(3 * SCALE), fill=glass_col)
            draw.rounded_rectangle([x0 + 5 * SCALE, win_y, x0 + 13 * SCALE, win_y + win_h], radius=int(3 * SCALE), fill=glass_col)
        else:
            draw.rounded_rectangle([x0 + 5 * SCALE, win_y, x0 + 16 * SCALE, win_y + win_h], radius=int(3 * SCALE), fill=glass_col)
            draw.rounded_rectangle([x1 - 13 * SCALE, win_y, x1 - 5 * SCALE, win_y + win_h], radius=int(3 * SCALE), fill=glass_col)

        # Side windows
        num_side_win = 4 if is_long else 2
        side_span_x0 = x0 + 20 * SCALE
        side_span_x1 = x1 - 20 * SCALE
        step_x = (side_span_x1 - side_span_x0) / num_side_win
        for i in range(num_side_win):
            wx0 = int(side_span_x0 + i * step_x + 2 * SCALE)
            wx1 = int(wx0 + step_x - 4 * SCALE)
            draw.rounded_rectangle([wx0, win_y, wx1, win_y + win_h], radius=int(2.5 * SCALE), fill=glass_col)
            draw.line([wx0 + 2 * SCALE, win_y + 1.5 * SCALE, wx1 - 2 * SCALE, win_y + 1.5 * SCALE], fill=glass_hi, width=int(1.5 * SCALE))

        # ROOF (Dominant top surface covering top ~62% of body)
        roof_y0 = y0
        roof_y1 = y0 + int(bh * 0.62)
        draw.rounded_rectangle([x0, roof_y0, x1, roof_y1], radius=r_corner, fill=col["main"])

        # Specular bevel highlights along roof top & front edges
        draw.line([x0 + r_corner, roof_y0 + 1.5 * SCALE, x1 - r_corner, roof_y0 + 1.5 * SCALE], fill=col["hi"], width=int(2 * SCALE))
        # Front corner highlight
        if is_front_right:
            draw.arc([x1 - 2*r_corner, roof_y0, x1, roof_y0 + 2*r_corner], start=270, end=360, fill=col["hi"], width=int(2 * SCALE))
        else:
            draw.arc([x0, roof_y0, x0 + 2*r_corner, roof_y0 + 2*r_corner], start=180, end=270, fill=col["hi"], width=int(2 * SCALE))

        # Roof Molded Recessed Tray
        tray_pad_x = int(14 * SCALE)
        tray_pad_y = int(4 * SCALE)
        tray_rect = [x0 + tray_pad_x, roof_y0 + tray_pad_y, x1 - tray_pad_x, roof_y1 - tray_pad_y]
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), fill=col["tray"])
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), outline=col["border"], width=int(1.5 * SCALE))

        # Arrow
        if has_arrow:
            acx = (x0 + x1) / 2.0
            acy = (roof_y0 + roof_y1) / 2.0
            arrow_len = int(20 * SCALE) if not is_long else int(28 * SCALE)
            arrow_hw = int(6.5 * SCALE)
            head_len = int(12 * SCALE)
            head_hw = int(11.5 * SCALE)

            if is_front_right:
                pts = [
                    (acx - arrow_len // 2, acy - arrow_hw),
                    (acx + arrow_len // 2 - head_len, acy - arrow_hw),
                    (acx + arrow_len // 2 - head_len, acy - head_hw),
                    (acx + arrow_len // 2, acy),
                    (acx + arrow_len // 2 - head_len, acy + head_hw),
                    (acx + arrow_len // 2 - head_len, acy + arrow_hw),
                    (acx - arrow_len // 2, acy + arrow_hw),
                ]
            else:
                pts = [
                    (acx + arrow_len // 2, acy - arrow_hw),
                    (acx - arrow_len // 2 + head_len, acy - arrow_hw),
                    (acx - arrow_len // 2 + head_len, acy - head_hw),
                    (acx - arrow_len // 2, acy),
                    (acx - arrow_len // 2 + head_len, acy + head_hw),
                    (acx - arrow_len // 2 + head_len, acy + arrow_hw),
                    (acx + arrow_len // 2, acy + arrow_hw),
                ]

            for dx in [-1.5, 0, 1.5]:
                for dy in [-1.5, 0, 1.5]:
                    s_pts = [(p[0] + dx * SCALE, p[1] + dy * SCALE) for p in pts]
                    draw.polygon(s_pts, fill=arrow_outline)
            draw.polygon(pts, fill=(255, 255, 255))

    else:
        # VERTICAL (62x110)
        bw = (target_w - 14) * SCALE
        bh = (target_h - 12) * SCALE
        x0 = (cw - bw) / 2.0
        y0 = (ch - bh) / 2.0 - 2 * SCALE
        x1 = x0 + bw
        y1 = y0 + bh
        r_corner = int(12 * SCALE)

        # Contact shadow
        sh_draw.rounded_rectangle([x0 + 1 * SCALE, y0 + 10 * SCALE, x1 - 1 * SCALE, y1 + 6 * SCALE], radius=r_corner, fill=(12, 18, 30, 130))
        sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(radius=3.5 * SCALE))
        img.alpha_composite(sh_layer)
        draw = ImageDraw.Draw(img)

        # Wheels along sides
        wheel_r = int(5.5 * SCALE)
        wheel_h = int(10 * SCALE)
        wheel_ys = [int(y0 + 18 * SCALE), int(y1 - 18 * SCALE)]
        if is_long:
            wheel_ys = [int(y0 + 20 * SCALE), int(y0 + bh * 0.5), int(y1 - 20 * SCALE)]

        for wy in wheel_ys:
            for side_x in [x0 + 2 * SCALE, x1 - 2 * SCALE]:
                draw.ellipse([side_x - wheel_r, wy - wheel_h//2, side_x + wheel_r, wy + wheel_h//2], fill=tire_col)

        # Lower body
        draw.rounded_rectangle([x0, y0 + 6 * SCALE, x1, y1], radius=r_corner, fill=col["shade"])

        # Bumpers and lights
        bump_w = int(bw * 0.85)
        bump_x0 = int((x0 + x1 - bump_w) / 2.0)
        bump_x1 = bump_x0 + bump_w
        is_front_down = (direction == "down")

        if is_front_down:
            # Front bumper at bottom
            draw.rounded_rectangle([bump_x0, y1 - 4 * SCALE, bump_x1, y1 + 2 * SCALE], radius=int(3 * SCALE), fill=bumper_col)
            # Yellow headlights
            draw.ellipse([bump_x0 + 2 * SCALE, y1 - 5 * SCALE, bump_x0 + 8 * SCALE, y1 + 1 * SCALE], fill=headlight_col)
            draw.ellipse([bump_x1 - 8 * SCALE, y1 - 5 * SCALE, bump_x1 - 2 * SCALE, y1 + 1 * SCALE], fill=headlight_col)
            # Front windshield
            draw.rounded_rectangle([x0 + 4 * SCALE, y1 - 18 * SCALE, x1 - 4 * SCALE, y1 - 6 * SCALE], radius=int(3 * SCALE), fill=glass_col)
            draw.line([x0 + 6 * SCALE, y1 - 16 * SCALE, x1 - 6 * SCALE, y1 - 16 * SCALE], fill=glass_hi, width=int(1.5 * SCALE))
        else:
            # Rear bumper at bottom
            draw.rounded_rectangle([bump_x0, y1 - 4 * SCALE, bump_x1, y1 + 2 * SCALE], radius=int(3 * SCALE), fill=bumper_col)
            # Red taillights
            draw.ellipse([bump_x0 + 2 * SCALE, y1 - 4 * SCALE, bump_x0 + 7 * SCALE, y1 + 1 * SCALE], fill=taillight_col)
            draw.ellipse([bump_x1 - 7 * SCALE, y1 - 4 * SCALE, bump_x1 - 2 * SCALE, y1 + 1 * SCALE], fill=taillight_col)
            # Rear window
            draw.rounded_rectangle([x0 + 5 * SCALE, y1 - 16 * SCALE, x1 - 5 * SCALE, y1 - 6 * SCALE], radius=int(3 * SCALE), fill=glass_col)
            draw.line([x0 + 7 * SCALE, y1 - 14 * SCALE, x1 - 7 * SCALE, y1 - 14 * SCALE], fill=glass_hi, width=int(1.5 * SCALE))

        # Side pill windows along left & right edges
        num_vert_win = 4 if is_long else 2
        v_span_y0 = y0 + 18 * SCALE
        v_span_y1 = y1 - 24 * SCALE
        v_step_y = (v_span_y1 - v_span_y0) / num_vert_win
        for i in range(num_vert_win):
            wy0 = int(v_span_y0 + i * v_step_y + 2 * SCALE)
            wy1 = int(wy0 + v_step_y - 4 * SCALE)
            # Left side window
            draw.rounded_rectangle([x0 + 1 * SCALE, wy0, x0 + 5 * SCALE, wy1], radius=int(1.5 * SCALE), fill=glass_col)
            # Right side window
            draw.rounded_rectangle([x1 - 5 * SCALE, wy0, x1 - 1 * SCALE, wy1], radius=int(1.5 * SCALE), fill=glass_col)

        # ROOF (Dominant top surface)
        roof_y0 = y0
        roof_y1 = y1 - (12 * SCALE if is_front_down else 10 * SCALE)
        draw.rounded_rectangle([x0, roof_y0, x1, roof_y1], radius=r_corner, fill=col["main"])

        # Specular bevel highlights along roof top & left edges
        draw.line([x0 + r_corner, roof_y0 + 1.5 * SCALE, x1 - r_corner, roof_y0 + 1.5 * SCALE], fill=col["hi"], width=int(2 * SCALE))
        draw.line([x0 + 1.5 * SCALE, roof_y0 + r_corner, x0 + 1.5 * SCALE, roof_y1 - r_corner], fill=col["hi"], width=int(1.5 * SCALE))

        # Molded roof center tray
        tray_pad_x = int(5 * SCALE)
        tray_pad_y = int(14 * SCALE)
        tray_rect = [x0 + tray_pad_x, roof_y0 + tray_pad_y, x1 - tray_pad_x, roof_y1 - tray_pad_y]
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), fill=col["tray"])
        draw.rounded_rectangle(tray_rect, radius=int(6 * SCALE), outline=col["border"], width=int(1.5 * SCALE))

        # Arrow
        if has_arrow:
            acx = (x0 + x1) / 2.0
            acy = (roof_y0 + roof_y1) / 2.0
            arrow_len = int(20 * SCALE) if not is_long else int(28 * SCALE)
            arrow_hw = int(6.5 * SCALE)
            head_len = int(12 * SCALE)
            head_hw = int(11.5 * SCALE)

            if is_front_down:
                pts = [
                    (acx - arrow_hw, acy - arrow_len // 2),
                    (acx - arrow_hw, acy + arrow_len // 2 - head_len),
                    (acx - head_hw, acy + arrow_len // 2 - head_len),
                    (acx, acy + arrow_len // 2),
                    (acx + head_hw, acy + arrow_len // 2 - head_len),
                    (acx + arrow_hw, acy + arrow_len // 2 - head_len),
                    (acx + arrow_hw, acy - arrow_len // 2),
                ]
            else:
                pts = [
                    (acx - arrow_hw, acy + arrow_len // 2),
                    (acx - arrow_hw, acy - arrow_len // 2 + head_len),
                    (acx - head_hw, acy - arrow_len // 2 + head_len),
                    (acx, acy - arrow_len // 2),
                    (acx + head_hw, acy - arrow_len // 2 + head_len),
                    (acx + arrow_hw, acy - arrow_len // 2 + head_len),
                    (acx + arrow_hw, acy + arrow_len // 2),
                ]

            for dx in [-1.5, 0, 1.5]:
                for dy in [-1.5, 0, 1.5]:
                    s_pts = [(p[0] + dx * SCALE, p[1] + dy * SCALE) for p in pts]
                    draw.polygon(s_pts, fill=arrow_outline)
            draw.polygon(pts, fill=(255, 255, 255))

    # Downsample with Lanczos
    return img.resize((target_w, target_h), Image.Resampling.LANCZOS)

# Generate test images
im1 = render_toy_bus("orange", "right")
im1.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_v2_orange_right.png")

im2 = render_toy_bus("blue", "up")
im2.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_v2_blue_up.png")

im3 = render_toy_bus("red", "left")
im3.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_v2_red_left.png")

im4 = render_toy_bus("yellow", "down")
im4.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_v2_yellow_down.png")

print("Generated v2 test buses")
