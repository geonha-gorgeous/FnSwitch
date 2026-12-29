#!/usr/bin/env python3
"""Test actual selection using the installed browser's own background-only test mode."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import mmap
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time

PROJECT = Path(__file__).resolve().parent.parent
APP = Path("/Applications/Meridian.app/Contents")
BINARY = APP / "MacOS/Meridian"
FRAMEWORK = APP / "Frameworks/Meridian Framework.framework/Versions/Current/Meridian Framework"


class SamplePage(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        title = "One" if self.path == "/one" else "Two"
        self.wfile.write(f"<title>FnSwitch {title}</title><p>{title}</p>".encode())

    def log_message(self, *_args):
        pass


def test(root, address):
    profile = root / "profile"
    empty = root / "empty"
    empty.mkdir()
    (profile / "Default").mkdir(parents=True)
    (profile / "Default/Preferences").write_text(json.dumps({
        "meridian": {"agent_access": "full", "agent_access_decided": True}
    }))
    pins = [{"id": f"00000000-0000-4000-8000-{i:012d}", "title": f"Saved page {i}",
             "url": f"{address}/saved-{i}"} for i in range(900)]
    (profile / "Default/Meridian Sidebar.json").write_text(json.dumps({
        "version": 1, "activeSpace": "a", "mainProfileName": "", "profiles": [],
        "favorites": [{"id": "aaaaaaaa-aaaa-4000-8000-aaaaaaaaaaaa", "title": "Favorite", "url": f"{address}/star"}],
        "spaces": [
            {"id": "a", "name": "First", "color": "#888888", "pinned": []},
            {"id": "b", "name": "Second", "color": "#999999", "pinned": pins}
        ]
    }))
    cookie_list = root / "empty.txt"
    cookie_list.touch()
    args = [
        str(BINARY), f"--user-data-dir={profile}", "--meridian-test-background",
        "--use-mock-keychain", "--meridian-keep-keyboard-layout", "--no-first-run",
        "--no-default-browser-check", "--meridian-test-no-who", "--disable-background-networking",
        "--disable-sync", "--disable-features=OptimizationGuideModelDownloading,OptimizationGuideOnDeviceModel",
        f"--meridian-cookie-list={cookie_list}",
        *[f"--meridian-{name}-dir={empty}" for name in "arc chrome brave edge vivaldi opera yandex firefox safari".split()],
        f"{address}/one", f"{address}/two",
    ]
    env = {k: os.environ[k] for k in ("TMPDIR", "LANG", "USER", "LOGNAME") if k in os.environ}
    env.update(HOME=str(root), PATH="/usr/bin:/bin:/usr/sbin:/sbin")
    previous = subprocess.check_output([
        "swift", "-e", "import AppKit; print(NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1)"
    ], text=True).strip()
    process = subprocess.Popen(args, env=env, stdin=subprocess.DEVNULL,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        endpoint = profile / "Meridian Agent.json"
        for _ in range(120):
            if process.poll() is not None:
                raise RuntimeError("Background test instance failed to launch")
            if endpoint.is_file() and endpoint.stat().st_size:
                break
            time.sleep(0.1)
        else:
            raise RuntimeError("Test instance did not create its endpoint")
        cmd = ["bash", "Tools/test.sh"] if "--suite" in sys.argv else [
            "swift", "test", "-j", "2", "--disable-index-store", "--filter", "MeridianIntegrationTests"]
        subprocess.run(cmd, check=True, cwd=PROJECT, timeout=120, env={
            **os.environ, "FNSWITCH_TEST_PROFILE": str(profile), "FNSWITCH_TEST_PID": str(process.pid),
            "FNSWITCH_TEST_ADDRESS": address, "FNSWITCH_PREVIOUS_FRONT": previous
        })
    finally:
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=15)


if __name__ == "__main__":
    with FRAMEWORK.open("rb") as binary, mmap.mmap(binary.fileno(), 0, access=mmap.ACCESS_READ) as contents:
        if contents.find(b"meridian-test-background") == -1:
            raise RuntimeError("No supported hidden test mode")
    with tempfile.TemporaryDirectory(prefix="FnSwitchBrowser-") as folder:
        with ThreadingHTTPServer(("127.0.0.1", 0), SamplePage) as server:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                test(Path(folder), f"http://127.0.0.1:{server.server_port}")
            finally:
                server.shutdown()
