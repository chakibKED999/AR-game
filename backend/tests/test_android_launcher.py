"""Choix Android et redirections ADB. Aucun appareil réel n'est modifié."""

from pathlib import Path
import subprocess
import sys
from unittest.mock import call, patch

import pytest

from tool import local


DEVICES = "List of devices attached\nphone123\tdevice\n"


def test_only_connected_android_is_selected():
    assert local.choose_device(DEVICES + "other\toffline\n", None) == "phone123"
    with pytest.raises(SystemExit, match="Aucun appareil Android"):
        local.choose_device("List of devices attached\n", None)
    with pytest.raises(SystemExit, match="Déverrouillez"):
        local.choose_device("phone123\tunauthorized\n", None)
    with pytest.raises(SystemExit, match="--serial"):
        local.choose_device(DEVICES, "windows")
    multiple = DEVICES + "emulator-5554\tdevice\n"
    with pytest.raises(SystemExit, match="--serial"):
        local.choose_device(multiple, None)
    assert local.choose_device(multiple, "emulator-5554") == "emulator-5554"


def test_android_launcher_reuses_servers():
    # Réutilise un serveur déjà lancé depuis Lancer.cmd, comme en TP.
    with (
        patch.object(sys, "argv", ["local.py", "--android"]),
        patch.object(local.shutil, "which", side_effect=["adb", "flutter"]),
        patch.object(local.subprocess, "check_output", return_value=DEVICES),
        patch.object(local.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as run,
        patch.object(Path, "exists", return_value=True),
        patch.object(Path, "is_file", return_value=True),
        patch.object(local, "prepare") as prepare,
        patch.object(local, "services_ready", return_value=True),
    ):
        local.main()
        prepare.assert_not_called()
        target = ["adb", "-s", "phone123"]
        expected = [
            call([*target, "reverse", f"tcp:{p}", f"tcp:{p}"], check=True)
            for p in (18000, 18080, 19099)
        ]
        assert run.call_args_list == expected + [
            call(["flutter", "build", "apk", "--debug"], check=True),
            call([*target, "install", "-r", str(local.APK)]),
            call([*target, "shell", "am", "start", "-W", "-n", local.ACTIVITY], check=True),
        ]


def test_never_uninstall_if_android_refuses_update():
    with (
        patch.object(local.shutil, "which", return_value="flutter"),
        patch.object(Path, "is_file", return_value=True),
        patch.object(local.subprocess, "run", side_effect=[
            subprocess.CompletedProcess([], 0), subprocess.CompletedProcess([], 1),
        ]) as run,
        pytest.raises(SystemExit, match="Installation interrompue"),
    ):
        local.install_android(["adb", "-s", "phone123"])
    assert run.call_count == 2
    assert all("uninstall" not in c.args[0] for c in run.call_args_list)


def test_open_waits_for_api_and_firebase():
    target = ["adb", "-s", "phone123"]
    with (
        patch.object(local, "services_ready", side_effect=[False, False, True]),
        patch.object(local, "open_android") as open_app,
        patch.object(local.time, "sleep") as wait,
    ):
        local.open_when_ready(target)
        assert wait.call_count == 2
        open_app.assert_called_once_with(target)
