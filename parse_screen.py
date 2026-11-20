import xml.etree.ElementTree as ET
import sys
import io

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

def parse_dump(file_path):
    tree = ET.parse(file_path)
    for node in tree.iter():
        text = node.attrib.get('text', '').strip()
        desc = node.attrib.get('content-desc', '').strip()
        bounds = node.attrib.get('bounds', '')
        if text or desc:
            print(f"[{bounds}] Text: '{text}' | Desc: '{desc}'")

if __name__ == '__main__':
    path = sys.argv[1] if len(sys.argv) > 1 else 'replica/screens/app_screen_dump.xml'
    parse_dump(path)
