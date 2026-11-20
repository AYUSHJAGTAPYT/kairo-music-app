import xml.etree.ElementTree as ET
import glob

dumps = sorted(glob.glob('replica/screens/*dump.xml'))

with open('replica/real_app_recon.txt', 'w', encoding='utf-8') as out:
    for d in dumps:
        out.write(f"\n========================================\n")
        out.write(f"FILE: {d}\n")
        out.write(f"========================================\n")
        try:
            tree = ET.parse(d)
            seen = set()
            for node in tree.getroot().iter():
                text = node.attrib.get('text', '').strip()
                desc = node.attrib.get('content-desc', '').strip()
                res_id = node.attrib.get('resource-id', '').strip()
                bounds = node.attrib.get('bounds', '').strip()
                item = f"{bounds} | TEXT: '{text}' | DESC: '{desc}' | ID: '{res_id}'"
                if (text or desc) and item not in seen:
                    seen.add(item)
                    out.write(item + "\n")
        except Exception as e:
            out.write(f"Error parsing {d}: {e}\n")

print("Dump parsed to replica/real_app_recon.txt")
