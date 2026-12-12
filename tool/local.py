"""Point d’entrée pour une démo locale sans identifiants cloud. Python 3.12 ou 3.13."""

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
APK = Path("build/app/outputs/flutter-apk/app-debug.apk")
ACTIVITY = "dz.usthb.luma/.MainActivity"


def prepare():
    if not shutil.which("node") or not shutil.which("java"):
        sys.exit("Installez Node.js 22+ et ajoutez le JDK 21+ au PATH. Voir README.md.")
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
            sys.exit("npm absent. Installez Node.js avec npm.")
        subprocess.run([npm, "install", "--prefix", ".local/firebase", "--no-audit",
                        "--no-fund", "firebase-tools@" + VERSION], check=True)


def choose_device(devices, serial):
    # Ne jamais sélectionner une cible de bureau, même si Flutter la propose.
    ready = [line.split()[0] for line in devices.splitlines() if line.endswith("\tdevice")]
    if serial is None and len(ready) == 1:
        return ready[0]
    if serial is not None and serial in ready:
        return serial
    if not ready:
        if "\tunauthorized" in devices:
            sys.exit("Déverrouillez le téléphone et acceptez la demande de débogage USB.")
        sys.exit("Aucun appareil Android prêt. Branchez le téléphone avec un câble de données "
                 "et activez le débogage USB. Windows est le PC de développement.")
    sys.exit("Précisez --serial IDENTIFIANT parmi " + ", ".join(ready) + ".")


def connect(serial):
    sdk = Path(os.getenv("ANDROID_HOME", str(Path.home() / "AppData/Local/Android/Sdk")))
    adb = shutil.which("adb") or str(sdk / "platform-tools/adb.exe")
    if not Path(adb).exists():
        sys.exit("ADB absent. Renseignez ANDROID_HOME ou ajoutez platform-tools au PATH.")
    devices = subprocess.check_output([adb, "devices"], text=True)
    serial = choose_device(devices, serial)
    device = [adb, "-s", serial]
    for port in PORTS:
        endpoint = "tcp:" + str(port)
        subprocess.run([*device, "reverse", endpoint, endpoint], check=True)
    print("Liaison Android prête pour les trois ports locaux.", flush=True)
    return device


def install_android(device):
    flutter = shutil.which("flutter.bat" if os.name == "nt" else "flutter")
    if not flutter:
        sys.exit("Flutter absent du PATH. Pour utiliser l’APK déjà compilé, ouvrez Lancer.cmd.")
    print("Compilation de Luma pour Android...", flush=True)
    subprocess.run([flutter, "build", "apk", "--debug"], check=True)
    if not APK.is_file():
        sys.exit("APK de débogage introuvable après compilation.")
    print("Acceptez la mise à jour de Luma si Android le demande.", flush=True)
    # -r remplace uniquement une version compatible et conserve les données.
    result = subprocess.run([*device, "install", "-r", str(APK)])
    if result.returncode:
        sys.exit(f"Installation interrompue. Aucune désinstallation automatique. "
                 f"Vous pouvez installer manuellement {APK.resolve()} puis lancer Lancer.cmd.")


def services_ready():
    api = HTTPConnection("127.0.0.1", PORTS[0], timeout=1)
    try:
        api.request("GET", "/health")
        with api.getresponse() as response:
            if response.status != 200:
                return False
            status = json.loads(response.read(2048))
        if not isinstance(status, dict) or status.get("game") != "constellation":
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
                print("Ouvrez Luma sur le téléphone. En cas de déconnexion, relancez la liaison USB.")
            return
        time.sleep(1)
    print("Démarrage lent. Ouvrez Luma après le message « Application startup complete ».")


def main():
    parser = argparse.ArgumentParser(description="Luma • Serveur Python et Firebase local")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--test", action="store_true", help="Tests isolés puis arrêt")
    mode.add_argument("--connect", action="store_true", help="Configurer seulement les ports Android")
    mode.add_argument("--usb", action="store_true", help="Configurer les ports et lancer les serveurs")
    mode.add_argument("--android", action="store_true", help="Compiler, installer et ouvrir Luma sur Android")
    parser.add_argument("--serial", help="Identifiant affiché par adb devices")
    args = parser.parse_args()
    os.chdir(ROOT)
    if args.connect or args.usb or args.android:
        device = connect(args.serial)
        if args.connect:
            return
        if args.android:
            install_android(device)
        if services_ready():
            print("Les serveurs Luma sont déjà prêts. Gardez leur terminal ouvert.")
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
        child = f"{PY} -m uvicorn backend.main:app --host 127.0.0.1 --port 18000"
        print("Luma • Attendez le démarrage de l’API, puis ouvrez l’application.", flush=True)
        print("Gardez ce terminal ouvert. Ctrl+C pour sauvegarder et arrêter.", flush=True)
        if args.android:
            threading.Thread(target=open_when_ready, args=(device,), daemon=True).start()
    # firebase-tools exécute son argument dans le shell depuis la racine du projet.
    subprocess.run([*command, child], env=env, check=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
    except subprocess.CalledProcessError as err:
        sys.exit(f"Commande interrompue ({err.returncode}). Consultez le message ci-dessus.")
