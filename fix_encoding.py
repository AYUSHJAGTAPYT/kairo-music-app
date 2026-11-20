import sys

content = open("replica/parity.md", "rb").read()
# Try decoding utf-16
try:
    text = content.decode("utf-16")
except Exception:
    text = content.decode("utf-8", errors="ignore")

with open("replica/parity.md", "w", encoding="utf-8") as f:
    f.write(text)
print("Converted parity.md to utf-8 successfully")
