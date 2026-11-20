import os
import sys
from http.server import HTTPServer, BaseHTTPRequestHandler
import json

PORT = 8888
APK_PATH = os.path.abspath(os.path.join(os.path.dirname(__file__), "build", "app", "outputs", "flutter-apk", "app-release.apk"))

class OtaHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        print(f"[OTA Server] Request: {self.path} from {self.client_address[0]}")
        
        if self.path == "/api/release" or self.path == "/api/release/":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            
            size = os.path.getsize(APK_PATH) if os.path.exists(APK_PATH) else 0
            data = {
                "tag_name": "v1.0.9",
                "name": "Spotify Update v1.0.9",
                "body": "• Real-Time Offline Download Progress & Visibility\n• Live Per-Song Circular Progress Ring\n• Floating Download Manager Pill\n• Airplane Mode True Offline Playback\n• Revocation Instant Cutoff & Unrevoke",
                "assets": [
                    {
                        "name": "app-release.apk",
                        "browser_download_url": "http://192.168.0.105:8888/app-release.apk",
                        "size": size
                    }
                ]
            }
            self.wfile.write(json.dumps(data).encode("utf-8"))
            return

        if self.path.endswith(".apk") or "app-release.apk" in self.path:
            if not os.path.exists(APK_PATH):
                self.send_error(404, "APK file not found")
                return
                
            size = os.path.getsize(APK_PATH)
            self.send_response(200)
            self.send_header("Content-Type", "application/vnd.android.package-archive")
            self.send_header("Content-Length", str(size))
            self.send_header("Content-Disposition", 'attachment; filename="app-release.apk"')
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            
            with open(APK_PATH, "rb") as f:
                while chunk := f.read(64 * 1024):
                    self.wfile.write(chunk)
            print(f"[OTA Server] Successfully served APK ({size} bytes)")
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.end_headers()
        self.wfile.write(b"Spotify OTA Server Active (v1.0.9)")

def run():
    server = HTTPServer(("0.0.0.0", PORT), OtaHandler)
    print(f"[OTA Server] Listening on http://0.0.0.0:{PORT}...")
    server.serve_forever()

if __name__ == "__main__":
    run()
