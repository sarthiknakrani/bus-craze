from test_enhanced_bus import render_toy_bus, COLOR_PALETTE

# Generate clean versions and check
im_clean = render_toy_bus("orange", "right", has_arrow=False)
im_clean.save("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_clean_orange.png")
print("Saved clean orange bus")
