from PIL import Image
import os

folder = r"C:\Users\rutuj\Downloads\Spotify - Mobile UI Kit (Community)"
for name in ['Search.png', 'Search-1.png', 'Scanning for Spotify codes.png', 'Home.png', 'Library.png']:
    p = os.path.join(folder, name)
    if os.path.exists(p):
        im = Image.open(p)
        print(f"{name}: size={im.size}, mode={im.mode}")
    else:
        print(f"{name}: not found")
