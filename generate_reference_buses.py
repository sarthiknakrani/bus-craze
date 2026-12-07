import os
import math
from PIL import Image, ImageDraw, ImageFilter

PALETTE = {
    'red':    {'main': (235, 41, 65),   'hi': (255, 140, 155), 'shade': (170, 18, 38),  'tray': (212, 28, 50),  'border': (110, 10, 22)},
    'blue':   {'main': (44, 133, 235),  'hi': (135, 198, 255), 'shade': (22, 85, 175),  'tray': (32, 112, 210), 'border': (12, 50, 115)},
    'yellow': {'main': (251, 206, 65),  'hi': (255, 245, 150), 'shade': (195, 145, 18), 'tray': (235, 185, 38), 'border': (130, 95, 10)},
    'green':  {'main': (52, 167, 90),   'hi': (140, 235, 165), 'shade': (26, 115, 56),  'tray': (40, 145, 72),  'border': (14, 75, 32)},
    'purple': {'main': (154, 57, 212),  'hi': (218, 140, 255), 'shade': (102, 28, 155), 'tray': (132, 42, 190), 'border': (65, 14, 105)},
    'orange': {'main': (241, 112, 29),  'hi': (255, 180, 105), 'shade': (180, 68, 10),  'tray': (220, 92, 18),  'border': (115, 40, 5)},
    'pink':   {'main': (245, 98, 178),  'hi': (255, 170, 220), 'shade': (185, 52, 122), 'tray': (220, 72, 152), 'border': (120, 22, 72)},
}

def render_reference_bus(color_name='green', direction='up', has_arrow=True, is_long=False):
    col = PALETTE[color_name]
    is_vert = direction in ('up', 'down')
    
    # Body dimensions matching canonical grid fit:
    # Short bus: 48 wide x 102 long
    # Long bus: 48 wide x 156 long
    body_w = 48
    body_l = 156 if is_long else 102
    
    # Canvas with padding for shadow
    target_w = (body_w + 14) if is_vert else (body_l + 8)
    target_h = (body_l + 8) if is_vert else (body_w + 14)
    
    bw = body_w if is_vert else body_l
    bh = body_l if is_vert else body_w
    
    SCALE = 4
    cw, ch = int(target_w * SCALE), int(target_h * SCALE)
    
    x0 = int((cw - bw * SCALE) / 2.0)
    y0 = int((ch - bh * SCALE) / 2.0)
    x1 = x0 + int(bw * SCALE)
    y1 = y0 + int(bh * SCALE)
    
    r_corner = int(14 * SCALE)
    
    # 1. Contact shadow (offset down)
    sh_layer = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
    sh_draw = ImageDraw.Draw(sh_layer)
    sh_ox = int(2.5 * SCALE)
    sh_oy = int(4.5 * SCALE)
    sh_draw.rounded_rectangle([x0 + sh_ox, y0 + sh_oy, x1 + sh_ox, y1 + sh_oy], radius=r_corner, fill=(12, 18, 30, 130))
    sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(radius=3.2 * SCALE))
    
    img = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
    img.alpha_composite(sh_layer)
    draw = ImageDraw.Draw(img)
    
    # 2. Dark outer bumper / frame rim
    draw.rounded_rectangle([x0, y0, x1, y1], radius=r_corner, fill=(24, 28, 38))
    
    # 3. Main Body surface
    inset = int(1.8 * SCALE)
    body_rect = [x0 + inset, y0 + inset, x1 - inset, y1 - inset]
    r_inner = r_corner - inset
    draw.rounded_rectangle(body_rect, radius=r_inner, fill=col['main'], outline=col['border'], width=int(1.2 * SCALE))
    
    # 4. Windshield & Rear Visor
    glass_col = (20, 28, 42)
    glass_rim = (12, 16, 26)
    glass_spec = (95, 135, 180)
    
    win_f_len = int(13.5 * SCALE)
    win_r_len = int(8.5 * SCALE)
    
    if direction == 'up':
        draw.rounded_rectangle([x0 + inset, y0 + inset, x1 - inset, y0 + inset + win_f_len], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        draw.line([x0 + int(9*SCALE), y0 + int(6*SCALE), x0 + int(24*SCALE), y0 + int(6*SCALE)], fill=glass_spec, width=int(1.8*SCALE))
        draw.rounded_rectangle([x0 + inset, y1 - inset - win_r_len, x1 - inset, y1 - inset], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        roof_rect = [x0 + inset, y0 + inset + win_f_len - int(3*SCALE), x1 - inset, y1 - inset - win_r_len + int(3*SCALE)]
    elif direction == 'down':
        draw.rounded_rectangle([x0 + inset, y1 - inset - win_f_len, x1 - inset, y1 - inset], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        draw.line([x0 + int(9*SCALE), y1 - int(6*SCALE), x0 + int(24*SCALE), y1 - int(6*SCALE)], fill=glass_spec, width=int(1.8*SCALE))
        draw.rounded_rectangle([x0 + inset, y0 + inset, x1 - inset, y0 + inset + win_r_len], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        roof_rect = [x0 + inset, y0 + inset + win_r_len - int(3*SCALE), x1 - inset, y1 - inset - win_f_len + int(3*SCALE)]
    elif direction == 'left':
        draw.rounded_rectangle([x0 + inset, y0 + inset, x0 + inset + win_f_len, y1 - inset], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        draw.line([x0 + int(6*SCALE), y0 + int(9*SCALE), x0 + int(6*SCALE), y0 + int(24*SCALE)], fill=glass_spec, width=int(1.8*SCALE))
        draw.rounded_rectangle([x1 - inset - win_r_len, y0 + inset, x1 - inset, y1 - inset], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        roof_rect = [x0 + inset + win_f_len - int(3*SCALE), y0 + inset, x1 - inset - win_r_len + int(3*SCALE), y1 - inset]
    else: # right
        draw.rounded_rectangle([x1 - inset - win_f_len, y0 + inset, x1 - inset, y1 - inset], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        draw.line([x1 - int(6*SCALE), y0 + int(9*SCALE), x1 - int(6*SCALE), y0 + int(24*SCALE)], fill=glass_spec, width=int(1.8*SCALE))
        draw.rounded_rectangle([x0 + inset, y0 + inset, x0 + inset + win_r_len, y1 - inset], radius=r_inner, fill=glass_col, outline=glass_rim, width=int(1*SCALE))
        roof_rect = [x0 + inset + win_r_len - int(3*SCALE), y0 + inset, x1 - inset - win_f_len + int(3*SCALE), y1 - inset]

    # Redraw central roof over the visor overlaps
    draw.rounded_rectangle(roof_rect, radius=int(6*SCALE), fill=col['main'])
    
    # 5. Specular highlight line along top-left edge
    if is_vert:
        draw.line([x0 + int(3.5*SCALE), roof_rect[1] + int(2*SCALE), x0 + int(3.5*SCALE), roof_rect[3] - int(2*SCALE)], fill=col['hi'], width=int(2.2*SCALE))
    else:
        draw.line([roof_rect[0] + int(2*SCALE), y0 + int(3.5*SCALE), roof_rect[2] - int(2*SCALE), y0 + int(3.5*SCALE)], fill=col['hi'], width=int(2.2*SCALE))
        
    # 6. Golden Corner Lights (4 rounded headlights/taillights)
    dot_r = int(2.5 * SCALE)
    dot_col = (255, 225, 95)
    dot_rim = (55, 42, 12)
    pts_corners = [
        (x0 + int(4.5*SCALE), y0 + int(4.5*SCALE)),
        (x1 - int(4.5*SCALE), y0 + int(4.5*SCALE)),
        (x0 + int(4.5*SCALE), y1 - int(4.5*SCALE)),
        (x1 - int(4.5*SCALE), y1 - int(4.5*SCALE))
    ]
    for cx_dot, cy_dot in pts_corners:
        draw.ellipse([cx_dot - dot_r - int(0.8*SCALE), cy_dot - dot_r - int(0.8*SCALE), cx_dot + dot_r + int(0.8*SCALE), cy_dot + dot_r + int(0.8*SCALE)], fill=dot_rim)
        draw.ellipse([cx_dot - dot_r, cy_dot - dot_r, cx_dot + dot_r, cy_dot + dot_r], fill=dot_col)

    # 7. Recessed Inner Roof Tray
    tray_pad_w = int(4.0 * SCALE)
    tray_pad_l = int(5.5 * SCALE)
    if is_vert:
        tray_rect = [roof_rect[0] + tray_pad_w, roof_rect[1] + tray_pad_l, roof_rect[2] - tray_pad_w, roof_rect[3] - tray_pad_l]
    else:
        tray_rect = [roof_rect[0] + tray_pad_l, roof_rect[1] + tray_pad_w, roof_rect[2] - tray_pad_l, roof_rect[3] - tray_pad_w]
    draw.rounded_rectangle(tray_rect, radius=int(6*SCALE), fill=col['tray'], outline=col['border'], width=int(1.5*SCALE))
    
    # 8. Directional Arrow
    if has_arrow:
        acx = (tray_rect[0] + tray_rect[2]) / 2.0
        acy = (tray_rect[1] + tray_rect[3]) / 2.0
        
        arrow_w = int(12.0 * SCALE) # arrow head half-width
        head_len = int(11.0 * SCALE)
        stem_w = int(6.2 * SCALE)  # stem half-width
        stem_len = int(17.0 * SCALE) if not is_long else int(27.0 * SCALE)
        
        arrow_col = (255, 255, 255)
        stroke_col = (16, 20, 28)
        sw = int(2.5 * SCALE)
        
        if direction == 'up':
            poly = [
                (acx, acy - stem_len//2 - head_len//2),
                (acx + arrow_w, acy - stem_len//2 + head_len//2),
                (acx + stem_w, acy - stem_len//2 + head_len//2),
                (acx + stem_w, acy + stem_len//2 + head_len//2),
                (acx - stem_w, acy + stem_len//2 + head_len//2),
                (acx - stem_w, acy - stem_len//2 + head_len//2),
                (acx - arrow_w, acy - stem_len//2 + head_len//2),
            ]
        elif direction == 'down':
            poly = [
                (acx, acy + stem_len//2 + head_len//2),
                (acx + arrow_w, acy + stem_len//2 - head_len//2),
                (acx + stem_w, acy + stem_len//2 - head_len//2),
                (acx + stem_w, acy - stem_len//2 - head_len//2),
                (acx - stem_w, acy - stem_len//2 - head_len//2),
                (acx - stem_w, acy + stem_len//2 - head_len//2),
                (acx - arrow_w, acy + stem_len//2 - head_len//2),
            ]
        elif direction == 'left':
            poly = [
                (acx - stem_len//2 - head_len//2, acy),
                (acx - stem_len//2 + head_len//2, acy + arrow_w),
                (acx - stem_len//2 + head_len//2, acy + stem_w),
                (acx + stem_len//2 + head_len//2, acy + stem_w),
                (acx + stem_len//2 + head_len//2, acy - stem_w),
                (acx - stem_len//2 + head_len//2, acy - stem_w),
                (acx - stem_len//2 + head_len//2, acy - arrow_w),
            ]
        else: # right
            poly = [
                (acx + stem_len//2 + head_len//2, acy),
                (acx + stem_len//2 - head_len//2, acy + arrow_w),
                (acx + stem_len//2 - head_len//2, acy + stem_w),
                (acx - stem_len//2 - head_len//2, acy + stem_w),
                (acx - stem_len//2 - head_len//2, acy - stem_w),
                (acx + stem_len//2 - head_len//2, acy - stem_w),
                (acx + stem_len//2 - head_len//2, acy - arrow_w),
            ]
            
        draw.polygon(poly, fill=arrow_col, outline=stroke_col, width=sw)
        
    final_img = img.resize((int(target_w), int(target_h)), Image.LANCZOS)
    return final_img

def generate_all_reference_buses():
    out_dir = "assets/sprites/premium_buses"
    fallback_dir = "assets/buses"
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(fallback_dir, exist_ok=True)
    
    colors = ["red", "blue", "yellow", "green", "purple", "orange", "pink"]
    directions = ["up", "down", "left", "right"]
    lengths = ["short", "long"]
    
    total = 0
    for col in colors:
        for length in lengths:
            is_long = (length == "long")
            for d in directions:
                # 1. Normal version (with arrow)
                im_normal = render_reference_bus(col, d, has_arrow=True, is_long=is_long)
                im_normal.save(f"{out_dir}/bus_{length}_{col}_{d}.png")
                
                # Fallback paths
                p_fb = f"{fallback_dir}/{length}_{col}_{d}.png" if is_long else f"{fallback_dir}/short_{col}_{d}.png"
                im_normal.save(p_fb)
                if not is_long:
                    im_normal.save(f"{fallback_dir}/{col}_{d}.png")
                total += 1
                
                # 2. Clean version (no arrow for parking slots)
                im_clean = render_reference_bus(col, d, has_arrow=False, is_long=is_long)
                im_clean.save(f"{out_dir}/bus_{length}_{col}_{d}_clean.png")
                
                p_clean_fb = f"{fallback_dir}/{length}_{col}_{d}_clean.png" if is_long else f"{fallback_dir}/short_{col}_{d}_clean.png"
                im_clean.save(p_clean_fb)
                if not is_long:
                    im_clean.save(f"{fallback_dir}/{col}_{d}_clean.png")
                total += 1
                
    print(f"Successfully generated all {total} reference-quality top-down buses!")

if __name__ == "__main__":
    generate_all_reference_buses()
