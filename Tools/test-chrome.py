#!/usr/bin/env python3
"""Run Chrome tab selection on an isolated headless profile. Never request TCC approval from a test."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time

PROJECT = Path(__file__).resolve().parent.parent
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
FRONT = ["swift", "-e", "import AppKit; print(NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1)"]


class Pages(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        if self.path == "/first":
            self.wfile.write(b'<title>First</title><script>window.open("/second","_blank")</script>')
        else:
            self.wfile.write(b'<title>Second</title>')

    def log_message(self, *_args):
        pass


def test(root, base):
    flags = ["--headless", "--no-first-run", "--no-default-browser-check", "--use-mock-keychain",
             "--disable-background-networking", "--disable-sync", "--disable-component-update",
             "--disable-extensions", "--disable-popup-blocking", "--disable-gpu",
             "--disable-features=OptimizationGuideModelDownloading,OptimizationGuideOnDeviceModel",
             f"--user-data-dir={root}/Profile"]
    front = subprocess.check_output(FRONT, text=True).strip()
    env = {k: os.environ[k] for k in ("LANG", "USER", "LOGNAME", "TMPDIR") if k in os.environ}
    env.update(HOME=root, PATH="/usr/bin:/bin:/usr/sbin:/sbin")
    proc = subprocess.Popen([CHROME, *flags, base + "first"], env=env, stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(60):
            if proc.poll() is not None:
                raise RuntimeError("Test Chrome exited before startup")
            if (Path(root) / "Profile/Default").is_dir():
                break
            time.sleep(0.1)
        if proc.poll() is not None or subprocess.check_output(FRONT, text=True).strip() != front:
            raise RuntimeError("Headless Chrome did not preserve the foreground")
        command = [sys.executable, "Tools/test-meridian.py", "--suite"] if "--suite" in sys.argv else [
            "swift", "test", "-j", "2", "--disable-index-store", "--filter", "ChromeIntegrationTests"]
        subprocess.run(command, cwd=PROJECT, check=True, timeout=150, env={
            **os.environ, "FNSWITCH_CHROME_TEST_PID": str(proc.pid), "FNSWITCH_CHROME_TEST_BASE": base,
            "FNSWITCH_CHROME_TEST_FRONT": front,
        })
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=15)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="FnSwitchHeadlessChrome-") as folder:
        with ThreadingHTTPServer(("127.0.0.1", 0), Pages) as server:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                test(folder, f"http://127.0.0.1:{server.server_port}/")
            finally:
                server.shutdown()
