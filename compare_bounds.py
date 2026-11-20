import xml.etree.ElementTree as ET

tree_real = ET.parse('replica/screens/real_spotify_dump.xml')
tree_clone = ET.parse('replica/screens/user_current_screen_dump.xml')

def get_elements(tree):
    elems = []
    for node in tree.getroot().iter():
        text = node.attrib.get('text', '')
        desc = node.attrib.get('content-desc', '')
        bounds = node.attrib.get('bounds', '')
        if text or desc:
            elems.append((text if text else desc, bounds))
    return elems

real_elems = get_elements(tree_real)
clone_elems = get_elements(tree_clone)

with open('replica/bounds_comparison.txt', 'w', encoding='utf-8') as f:
    f.write(f"Real elements: {len(real_elems)}, Clone elements: {len(clone_elems)}\n")
    f.write("\n--- REAL TOP 20 BOUNDS ---\n")
    for e in real_elems[:20]:
        f.write(f"  {e[1]} : {e[0]}\n")

    f.write("\n--- CLONE TOP 20 BOUNDS ---\n")
    for e in clone_elems[:20]:
        f.write(f"  {e[1]} : {e[0]}\n")

print("Written to replica/bounds_comparison.txt")
