import xml.etree.ElementTree as ET
import glob

dumps = sorted(glob.glob('replica/screens/*dump.xml'))

total_buttons = 0
total_elements = 0

with open('replica/deep_elements_audit.txt', 'w', encoding='utf-8') as out:
    for d in dumps:
        tree = ET.parse(d)
        root = tree.getroot()
        screen_name = d.replace('\\', '/').split('/')[-1].replace('_dump.xml', '')
        out.write(f"\n=======================================================\n")
        out.write(f"SCREEN: {screen_name}\n")
        out.write(f"=======================================================\n")
        buttons = []
        texts = []
        for node in root.iter():
            total_elements += 1
            clickable = node.attrib.get('clickable') == 'true'
            cls = node.attrib.get('class', '')
            desc = node.attrib.get('content-desc', '')
            txt = node.attrib.get('text', '')
            res_id = node.attrib.get('resource-id', '')
            bounds = node.attrib.get('bounds', '')
            label = txt if txt else desc
            if label:
                short_cls = cls.split('.')[-1]
                short_id = res_id.split('/')[-1] if res_id else ''
                entry = f"{label} | class: {short_cls} | id: {short_id} | bounds: {bounds}"
                if clickable or 'Button' in cls:
                    total_buttons += 1
                    buttons.append(f"  [ACTION/BUTTON] {entry}")
                else:
                    texts.append(f"  [LABEL/CONTAINER] {entry}")
        
        out.write(f"--- ACTIONABLE BUTTONS & CONTROLS ({len(buttons)}) ---\n")
        for b in buttons:
            out.write(b + "\n")
        out.write(f"\n--- SECTIONS, TITLES & DESCRIPTORS ({len(texts)}) ---\n")
        for t in texts:
            out.write(t + "\n")

print(f"Deep audit written to replica/deep_elements_audit.txt! Total elements: {total_elements}, Total buttons: {total_buttons}")
