import os

for root, dirs, files in os.walk('../spotube/lib'):
    for f in files:
        if f.endswith('.dart'):
            p = os.path.join(root, f)
            with open(p, 'r', encoding='utf-8', errors='ignore') as fl:
                c = fl.read()
                if 'asMediaList' in c:
                    print("asMediaList in:", p)
                if 'Media(' in c:
                    print("Media( in:", p)
