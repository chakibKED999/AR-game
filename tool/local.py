"""Local launcher for USB & Wi-Fi Co-op without cloud credentials. Python 3.12 or 3.13."""

import argparse
import hashlib
from http.client import HTTPConnection, HTTPException
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
PY = Path("backend/.venv") / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
CLI = Path(".local/firebase/node_modules/firebase-tools/lib/bin/firebase.js")
VERSION = "15.39.0"
PORTS = (18000, 18080, 19099)
DISCOVERY_PORT = 18001
APK = Path("build/app/outputs/flutter-apk/app-debug.apk")
ACTIVITY = "dz.usthb.luma/.MainActivity"


def local_ips():
    ips = []
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("192.0.2.1", 80))
            ip = s.getsockname()[0]
            if ip and not ip.startswith("127."):
                ips.append(ip)
    except OSError:
        pass
    return ips


def discovery_beacon():
    """Reply to UDP broadcasts from friends' phones on the same Wi-Fi network."""
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        sock.bind(("0.0.0.0", DISCOVERY_PORT))
    except OSError:
        return
    with sock:
        while True:
            try:
                data, addr = sock.recvfrom(512)
                if data.strip() == b"ELDEN_RING_MOBILE_DISCOVER":
                    payload = json.dumps({
                        "app": "Elden Ring Mobile",
                        "port": PORTS[0],
                        "dbPort": PORTS[1],
                        "authPort": PORTS[2],
                    }).encode("utf-8")
                    sock.sendto(payload, addr)
            except OSError:
                break


def prepare():
    if not shutil.which("node") or not shutil.which("java"):
        sys.exit("Install Node.js 22+ and add JDK 21+ to PATH. See README.md.")
    if not PY.is_file():
        subprocess.run([sys.executable, "-m", "venv", "backend/.venv"], check=True)
    lock = Path("backend/requirements.lock.txt")
    digest = hashlib.sha256(lock.read_bytes()).hexdigest()
    stamp = PY.parents[1] / "luma-version"
    if not stamp.exists() or stamp.read_text() != digest:
        subprocess.run([PY, "-m", "pip", "install", "--disable-pip-version-check", "-r", lock], check=True)
        stamp.write_text(digest)
    if not CLI.is_file():
        npm = shutil.which("npm.cmd" if os.name == "nt" else "npm")
        if not npm:
            sys.exit("npm missing. Install Node.js with npm.")
        subprocess.run([npm, "install", "--prefix", ".local/firebase", "--no-audit",
                        "--no-fund", "firebase-tools@" + VERSION], check=True)


def choose_device(devices, serial):
    ready = [line.split()[0] for line in devices.splitlines() if line.endswith("\tdevice")]
    if serial is None and len(ready) == 1:
        return ready[0]
    if serial is not None and serial in ready:
        return serial
    if not ready:
        if "\tunauthorized" in devices:
            sys.exit("Unlock your phone and accept the USB debugging prompt.")
        sys.exit("No Android device ready. Connect your phone via USB with USB debugging enabled.")
    sys.exit("Specify --serial ID from: " + ", ".join(ready) + ".")


def connect(serial):
    sdk = Path(os.getenv("ANDROID_HOME", str(Path.home() / "AppData/Local/Android/Sdk")))
    adb = shutil.which("adb") or str(sdk / "platform-tools/adb.exe")
    if not Path(adb).exists():
        sys.exit("ADB missing. Set ANDROID_HOME or add platform-tools to PATH.")
    devices = subprocess.check_output([adb, "devices"], text=True)
    serial = choose_device(devices, serial)
    device = [adb, "-s", serial]
    for port in PORTS:
        endpoint = "tcp:" + str(port)
        subprocess.run([*device, "reverse", endpoint, endpoint], check=True)
    print("Android USB forwarding ready for API, Firestore, and Auth ports.", flush=True)
    return device


def install_android(device):
    flutter = shutil.which("flutter.bat" if os.name == "nt" else "flutter")
    if not flutter:
        sys.exit("Flutter missing from PATH. To reuse prebuilt APK, run Lancer.cmd.")
    print("Building Elden Ring Mobile APK for Android...", flush=True)
    subprocess.run([flutter, "build", "apk", "--debug"], check=True)
    if not APK.is_file():
        sys.exit("Debug APK missing after build.")
    print("Accept installation on Android if prompted.", flush=True)
    result = subprocess.run([*device, "install", "-r", str(APK)])
    if result.returncode:
        sys.exit(f"Install aborted. Manual APK: {APK.resolve()}")


def services_ready():
    api = HTTPConnection("127.0.0.1", PORTS[0], timeout=1)
    try:
        api.request("GET", "/health")
        with api.getresponse() as response:
            if response.status != 200:
                return False
            status = json.loads(response.read(2048))
        if not isinstance(status, dict) or status.get("game") not in ("eclipse_boss", "constellation"):
            return False
        if status.get("status") != "ok":
            return False
        for port in PORTS[1:]:
            with socket.create_connection(("127.0.0.1", port), timeout=1):
                pass
        return True
    except (OSError, ValueError, HTTPException):
        return False
    finally:
        api.close()


def open_android(device):
    subprocess.run([*device, "shell", "am", "start", "-W", "-n", ACTIVITY], check=True)


def open_when_ready(device):
    for _ in range(180):
        if services_ready():
            try:
                open_android(device)
            except subprocess.CalledProcessError:
                print("Open Elden Ring Mobile on your phone.")
            return
        time.sleep(1)
    print("Slow startup. Open the app after 'Application startup complete'.")


def main():
    parser = argparse.ArgumentParser(description="Elden Ring Mobile • Python AI Server & Local Firebase")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--test", action="store_true", help="Run isolated tests then exit")
    mode.add_argument("--connect", action="store_true", help="Configure Android USB ports only")
    mode.add_argument("--usb", action="store_true", help="Configure USB ports and start servers")
    mode.add_argument("--wifi", action="store_true", help="Start LAN-accessible servers for Wi-Fi co-op")
    mode.add_argument("--android", action="store_true", help="Build, install, and launch on Android")
    parser.add_argument("--serial", help="Device serial shown by adb devices")
    args = parser.parse_args()
    os.chdir(ROOT)
    if args.connect or args.usb or args.android:
        device = connect(args.serial)
        if args.connect:
            return
        if args.android:
            install_android(device)
        if services_ready():
            print("Servers already running. Keep their terminal open.")
            if args.android:
                open_android(device)
            return
    prepare()
    env = {**os.environ, "LUMA_LOCAL": "1"}
    command = ["node", CLI, "emulators:exec", "--project", "demo-luma-sem",
               "--only", "auth,firestore"]
    if args.test:
        child = f"{PY} -m pytest -q backend/tests --tb=short"
    else:
        data = Path(".local/data")
        if (data / "firebase-export-metadata.json").is_file():
            command += ["--import", str(data)]
        command += ["--export-on-exit", str(data)]
        host_bind = "0.0.0.0"
        child = f"{PY} -m uvicorn backend.main:app --host {host_bind} --port 18000"
        threading.Thread(target=discovery_beacon, daemon=True).start()
        ips = local_ips()
        print("Elden Ring Mobile • Waiting for API & Firebase Emulators...", flush=True)
        if ips:
            print(f"Wi-Fi Co-op Host IP: {ips[0]} (port 18000)", flush=True)
        print("Keep this terminal open. Press Ctrl+C to save and stop.", flush=True)
        if args.android:
            threading.Thread(target=open_when_ready, args=(device,), daemon=True).start()
    subprocess.run([*command, child], env=env, check=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
    except subprocess.CalledProcessError as err:
        sys.exit(f"Command interrupted ({err.returncode}). See message above.")
