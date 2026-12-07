import os
from PIL import Image
import numpy as np

def clean_roof_short(arr, d):
    res = arr.copy()
    if d in ['up', 'down']:
        y_start, y_end = (35, 72) if d == 'up' else (34, 71)
        for y in range(y_start, y_end):
            col_l = res[y, 16].astype(float)
            col_r = res[y, 45].astype(float)
            for x in range(17, 45):
                t = (x - 16.0) / (45.0 - 16.0)
                res[y, x] = (1.0 - t) * col_l + t * col_r
    else: # left, right
        x_start, x_end = (35, 74)
        for x in range(x_start, x_end):
            col_t = res[16, x].astype(float)
            col_b = res[45, x].astype(float)
            for y in range(17, 45):
                t = (y - 16.0) / (45.0 - 16.0)
                res[y, x] = (1.0 - t) * col_t + t * col_b
    return res

def clean_roof_long(arr, d):
    res = arr.copy()
    if d in ['up', 'down']:
        y_start, y_end = (80, 142)
        for y in range(y_start, y_end):
            col_l = res[y, 16].astype(float)
            col_r = res[y, 51].astype(float)
            for x in range(17, 51):
                t = (x - 16.0) / (51.0 - 16.0)
                res[y, x] = (1.0 - t) * col_l + t * col_r
    else: # left, right
        x_start, x_end = (70, 155)
        for x in range(x_start, x_end):
            col_t = res[10, x].astype(float)
            col_b = res[45, x].astype(float)
            for y in range(11, 45):
                t = (y - 10.0) / (45.0 - 10.0)
                res[y, x] = (1.0 - t) * col_t + t * col_b
    return res

def main():
    colors = ['blue', 'red', 'yellow', 'green', 'orange', 'purple', 'pink', 'brown']
    dirs = ['up', 'down', 'left', 'right']
    folders = ['assets/sprites/premium_buses', 'assets/buses']

    count = 0
    for folder in folders:
        for col in colors:
            for d in dirs:
                for prefix in ['bus_short_', 'short_', '']:
                    orig_file = os.path.join(folder, f'{prefix}{col}_{d}.png')
                    if os.path.exists(orig_file):
                        clean_file = os.path.join(folder, f'{prefix}{col}_{d}_clean.png')
                        im = Image.open(orig_file).convert('RGBA')
                        arr = np.array(im)
                        is_long = ('long' in prefix or arr.shape[0] > 150 or arr.shape[1] > 150)
                        cleaned = clean_roof_long(arr, d) if is_long else clean_roof_short(arr, d)
                        Image.fromarray(cleaned).save(clean_file)
                        count += 1
                for prefix in ['bus_long_', 'long_']:
                    orig_file = os.path.join(folder, f'{prefix}{col}_{d}.png')
                    if os.path.exists(orig_file):
                        clean_file = os.path.join(folder, f'{prefix}{col}_{d}_clean.png')
                        im = Image.open(orig_file).convert('RGBA')
                        arr = np.array(im)
                        cleaned = clean_roof_long(arr, d)
                        Image.fromarray(cleaned).save(clean_file)
                        count += 1

    print(f'Successfully generated {count} clean bus texture variants!')

if __name__ == '__main__':
    main()
