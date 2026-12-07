import time
import subprocess
from PIL import Image, ImageDraw
import numpy as np

def main():
    print("Capturing live emulator screen...")
    res = subprocess.run(['/Users/nakranisarthikashokbhai/Library/Android/sdk/platform-tools/adb', 'exec-out', 'screencap', '-p'], stdout=subprocess.PIPE)
    live_path = '/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/live_perfect_home_pixel6.png'
    with open(live_path, 'wb') as f:
        f.write(res.stdout)
    print(f"Screenshot saved to {live_path}, size: {len(res.stdout)} bytes")

    live = Image.open(live_path).convert('RGB')
    user_ref = Image.open('/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/.user_uploaded/media_1793191199223_b2fb55ef.png').convert('RGB')

    # Side by side comparison
    ref_scaled = user_ref.resize((480, 1024), Image.Resampling.LANCZOS)
    live_scaled = live.resize((480, 1024), Image.Resampling.LANCZOS)

    w = 480 * 2 + 30
    h = 1024 + 60
    sbs = Image.new('RGB', (w, h), (25, 25, 25))

    draw = ImageDraw.Draw(sbs)
    draw.text((20, 15), "USER'S REFERENCE IMAGE", fill=(255, 200, 100))
    draw.text((480 + 40, 15), "LIVE RUNNING HOME SCREEN (Pixel 6 Verified)", fill=(100, 255, 100))

    sbs.paste(ref_scaled, (10, 45))
    sbs.paste(live_scaled, (480 + 20, 45))

    sbs_path = '/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/perfect_home_sbs_verification.png'
    sbs.save(sbs_path)
    print(f"Side-by-side comparison saved to {sbs_path}")

if __name__ == '__main__':
    main()
