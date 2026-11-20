import os
from PIL import Image

os.makedirs('assets/covers', exist_ok=True)

# 1. Load screenshots
home_im = Image.open('replica/screens/real_spotify_current.png')
lib_im = Image.open('replica/screens/real_spotify_library.png')
np_im = Image.open('replica/screens/real_spotify_nowplaying.png')

# Crops: name -> (im, (left, top, right, bottom))
crops = {
    # Home quick picks thumbnails (approx 136x136)
    'quick_liked.png': (home_im, (45, 250, 181, 386)),
    'quick_gym_hindi.png': (home_im, (558, 250, 694, 386)),
    'quick_illuminati.png': (home_im, (45, 408, 181, 544)),
    'quick_gym_playlist.png': (home_im, (558, 408, 694, 544)),
    'quick_baddie.png': (home_im, (45, 566, 181, 702)),
    'quick_kalyani.png': (home_im, (558, 566, 694, 702)),
    'quick_ipop.png': (home_im, (45, 724, 181, 860)),
    'quick_phonk.png': (home_im, (558, 724, 694, 860)),

    # Jump Back In covers (432x432)
    'card_gym_power.png': (home_im, (45, 1050, 477, 1482)),
    'card_bollywood_dance.png': (home_im, (522, 1050, 954, 1482)),

    # Albums featuring songs you like
    'album_baila_lento.png': (home_im, (45, 1848, 477, 2280)),
    'album_kohram.png': (home_im, (522, 1848, 954, 2280)),

    # Artists from Library
    'artist_bpraak.png': (lib_im, (45, 745, 215, 915)),
    'artist_nehakakkar.png': (lib_im, (45, 1197, 215, 1367)),
    'artist_badshah.png': (lib_im, (45, 1423, 215, 1593)),
    'artist_arijitsingh.png': (lib_im, (45, 1649, 215, 1819)),

    # Now playing artwork
    'np_majboor.png': (np_im, (68, 281, 1012, 1225)),
}

for filename, (src_im, box) in crops.items():
    try:
        cropped = src_im.crop(box)
        target_path = os.path.join('assets/covers', filename)
        cropped.save(target_path, 'PNG')
        print(f"Saved: {target_path} ({cropped.size})")
    except Exception as e:
        print(f"Error cropping {filename}: {e}")

print("All real Spotify covers extracted!")
