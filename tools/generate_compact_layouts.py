import sys
from design_compact_levels import Bus, solve_puzzle, UP, DOWN, LEFT, RIGHT

# Level 3: 14 buses, 7 colors x 2 buses each
# Let's create a compact 6x5 block in a 6x6 or 7x7 board
# Colors: red, blue, yellow, green, purple, orange, pink
# Board: 6x6
# Let's pack:
# Left column (x=0,1): 4 horizontal buses pointing LEFT
# Right column (x=4,5): 4 horizontal buses pointing RIGHT
# Middle columns (x=2,3): vertical buses
# Total: 4 + 4 + 6 = 14 buses!
# Middle columns x=2,3:
# y=0: (2,0) UP, (3,0) UP
# y=2: (2,2) UP, (3,2) UP
# y=4: (2,4) UP, (3,4) UP
# Wait! In x=0,1: y=1,2,3,4 -> 4 buses
# In x=4,5: y=1,2,3,4 -> 4 buses
# Total buses = 4 + 6 + 4 = 14 buses!
# All 14 buses packed in a 6x6 grid!
# Let's check this layout:
