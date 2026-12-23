#!/usr/bin/env python3
"""
Kairo Release Deployment & Auto-Pruning Script
- Uploads latest ARM64 & ARMv7 release APKs to Supabase Storage ('app-updates' bucket)
- Automatically deletes obsolete prior APKs to keep storage usage under ~90 MB (1GB free limit safety)
- Updates app_config table with new version and release notes
"""

import os
import sys
import json
import urllib.request
import ssl

SUPABASE_URL = "https://jqzrcymlpakwncrsnuxp.supabase.co"
API_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpxenJjeW1scGFrd25jcnNudXhwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQzMjI1OTIsImV4cCI6MjA5OTg5ODU5Mn0.v8hHYgbNtvJVHzuJcAJX3Xlebcpw9Vz3CvFBShxB-Ak"
BUCKET = "app-updates"

ctx = ssl.create_default_context()

def list_bucket_files():
    url = f"{SUPABASE_URL}/storage/v1/object/list/{BUCKET}"
    req = urllib.request.Request(
        url,
        data=json.dumps({"prefix": "", "limit": 100}).encode('utf-8'),
        method="POST",
        headers={
            "Authorization": f"Bearer {API_KEY}",
            "apikey": API_KEY,
            "Content-Type": "application/json",
        }
    )
    try:
        with urllib.request.urlopen(req, context=ctx) as response:
            return json.loads(response.read().decode('utf-8'))
    except Exception as e:
        print(f"Error listing files: {e}")
        return []

def delete_files(file_names):
    if not file_names:
        return
    print(f"Pruning {len(file_names)} obsolete file(s) from '{BUCKET}': {file_names}")
    url = f"{SUPABASE_URL}/storage/v1/object/{BUCKET}"
    payload = json.dumps({"prefixes": file_names}).encode('utf-8')
    req = urllib.request.Request(
        url,
        data=payload,
        method="DELETE",
        headers={
            "Authorization": f"Bearer {API_KEY}",
            "apikey": API_KEY,
            "Content-Type": "application/json",
        }
    )
    try:
        with urllib.request.urlopen(req, context=ctx) as response:
            res = json.loads(response.read().decode('utf-8'))
            print(f"Successfully pruned {len(res)} file(s).")
    except Exception as e:
        print(f"Error pruning files: {e}")

def upload_file(local_path, remote_name, content_type=None):
    if not os.path.exists(local_path):
        print(f"Local file not found: {local_path}")
        return False
    size_mb = os.path.getsize(local_path) / (1024 * 1024)
    print(f"Uploading {remote_name} ({size_mb:.1f} MB)...")
    with open(local_path, "rb") as f:
        data = f.read()

    if content_type is None:
        if remote_name.endswith('.html'):
            content_type = "text/html; charset=utf-8"
        else:
            content_type = "application/vnd.android.package-archive"

    url = f"{SUPABASE_URL}/storage/v1/object/{BUCKET}/{remote_name}"
    req = urllib.request.Request(
        url,
        data=data,
        method="POST",
        headers={
            "Authorization": f"Bearer {API_KEY}",
            "apikey": API_KEY,
            "Content-Type": content_type,
            "x-upsert": "true",
        }
    )
    try:
        with urllib.request.urlopen(req, context=ctx, timeout=300) as response:
            print(f"Upload complete for {remote_name}: HTTP {response.status}")
            return True
    except Exception as e:
        print(f"Upload failed: {e}")
        return False

def prune_older_than(target_version):
    files = list_bucket_files()
    to_delete = []
    for f in files:
        name = f.get('name', '')
        if name.endswith('.apk') and target_version not in name:
            to_delete.append(name)
        elif name == 'test.txt' or 'part' in name:
            to_delete.append(name)
    if to_delete:
        delete_files(to_delete)
    else:
        print("Storage is already clean. No obsolete files to delete.")

def deploy_release(version, release_notes=None):
    print(f"\n==========================================")
    print(f"Deploying Kairo Release v{version}")
    print(f"==========================================\n")

    arm64_local = os.path.join("build", "app", "outputs", "flutter-apk", "app-arm64-v8a-release.apk")
    armv7_local = os.path.join("build", "app", "outputs", "flutter-apk", "app-armeabi-v7a-release.apk")

    if not os.path.exists(arm64_local) or not os.path.exists(armv7_local):
        print("ERROR: Release APKs not found in build/app/outputs/flutter-apk/.")
        print("Please run `flutter build apk --release --split-per-abi` first.")
        return False

    arm64_remote = f"kairo-arm64-v{version}.apk"
    armv7_remote = f"kairo-armv7-v{version}.apk"

    # 1. Upload new APKs
    up1 = upload_file(arm64_local, arm64_remote)
    up2 = upload_file(armv7_local, armv7_remote)

    if not up1 or not up2:
        print("ERROR: Failed to upload both APKs.")
        return False

    # 2. Prune older versions
    prune_older_than(version)

    # 3. Upload updated landing page
    if os.path.exists("download.html"):
        upload_file("download.html", "download.html")

    # 4. Update app_config table in Supabase via secure RPC
    notes = release_notes or f"v{version}: Fixed offline membership check, full security & QA bug fixes, bundled Montserrat UI Kit polish, smoother animations & haptics, and reliable offline playback."
    rpc_url = f"{SUPABASE_URL}/rest/v1/rpc/admin_update_app_config"
    rpc_payload = {
        "p_admin_pin": "8149",
        "p_config_update": {
            "latest_version": version,
            "apk_download_url": f"{SUPABASE_URL}/storage/v1/object/public/{BUCKET}/{arm64_remote}",
            "force_update": True,
            "release_notes": notes,
        }
    }

    req = urllib.request.Request(
        rpc_url,
        data=json.dumps(rpc_payload).encode('utf-8'),
        method="POST",
        headers={
            "Authorization": f"Bearer {API_KEY}",
            "apikey": API_KEY,
            "Content-Type": "application/json",
        }
    )

    try:
        with urllib.request.urlopen(req, context=ctx) as response:
            print(f"\napp_config updated successfully via RPC: HTTP {response.status}")
    except Exception as e:
        print(f"Error updating app_config via RPC: {e}")

    print(f"\n Release v{version} deployed successfully!")
    return True

if __name__ == "__main__":
    version = sys.argv[1] if len(sys.argv) > 1 else "1.1.19"
    deploy_release(version)
