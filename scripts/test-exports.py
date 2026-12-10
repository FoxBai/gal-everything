"""Play the exported fixture through its choice, quiz and ending in both engines."""
import os
import signal
import functools
import http.server
from pathlib import Path
import re
import shutil
import subprocess
import sys
import threading
import time

from playwright.sync_api import TimeoutError as PlaywrightTimeout, sync_playwright

fixture, engine, sdk = map(Path, sys.argv[1:4])
if sys.argv[4] == "renpy":
    project = fixture / "renpy"
    (project / "game" / "route_test.rpy").write_text("""
testcase exported_route:
    click "Start"
    advance until "Study together"
    click "Study together"
    advance until "Two"
    click "Two"
    advance until "Good End · 毕业典礼后的学生会室"
""")
    log = fixture / "renpy-test.log"
    with log.open("w") as stream:
        process = subprocess.Popen(["xvfb-run", "-a", sdk / "renpy.sh", project, "test"],
            stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        deadline = time.monotonic() + 120
        while time.monotonic() < deadline:
            output = log.read_text(errors="replace")
            if "[rpytest] Status:" in output or process.poll() is not None:
                print(output[-6000:], flush=True)
                if "[rpytest] Status: PASSED" not in output:
                    raise RuntimeError("Ren'Py route did not pass")
                break
            time.sleep(0.5)
        else:
            raise RuntimeError("Ren'Py timed out: " + log.read_text(errors="replace")[-2500:])
    finally:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGTERM)
    sys.exit(0)

root = next(path.parent for path in engine.rglob("index.html") if (path.parent / "game").is_dir())
shutil.copytree(fixture / "webgal", root / "game", dirs_exist_ok=True)
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
threading.Thread(target=server.serve_forever, daemon=True).start()

with sync_playwright() as p:
    browser = p.chromium.launch(executable_path=shutil.which("google-chrome") or shutil.which("chromium"),
        args=["--no-sandbox","--use-angle=swiftshader","--enable-unsafe-swiftshader","--autoplay-policy=no-user-gesture-required"])
    page = browser.new_page(viewport={"width":1280,"height":720}, locale="en-US")
    requests = set()
    page.on("response", lambda response: requests.add(response.url.split("?")[0]) if response.ok else None)
    page.goto(f"http://127.0.0.1:{server.server_port}", wait_until="domcontentloaded")
    selected = set()
    started = False
    deadline = time.monotonic() + 130
    while time.monotonic() < deadline:
        gate = page.locator(".html-body__title-enter")
        if not started and gate.count() and page.evaluate("!!document.elementFromPoint(innerWidth/2, innerHeight/2)?.closest('.html-body__title-enter')"):
            try:
                gate.click(timeout=800)
            except PlaywrightTimeout:
                page.mouse.click(640, 360)
            page.wait_for_timeout(450)
            continue
        if page.get_by_text("Good End · 毕业典礼后的学生会室", exact=False).first.is_visible():
            assert selected == {"Study together","Two"}, selected
            assert any(url.endswith("/cg/end_mio.jpg") for url in requests), requests
            print("WebGAL played the route, answered the quiz and showed the graduation CG.")
            break
        for label in ["Study together","Two"]:
            control = page.get_by_text(label, exact=True).first
            if label not in selected and control.is_visible():
                control.click(timeout=2000)
                selected.add(label)
                break
        else:
            start = page.get_by_text(re.compile(r"^(START|Start Game|New Game|开始游戏|开始|スタート)$",re.I)).first
            if not started and start.is_visible():
                try:
                    start.click(timeout=1500)
                    started = True
                except PlaywrightTimeout:
                    page.mouse.click(640,360)
            else:
                page.mouse.click(620,490)
        page.wait_for_timeout(280)
    else:
        print(page.locator("body").inner_text()[-3500:], sorted(requests)[-35:], flush=True)
        raise RuntimeError(f"WebGAL did not finish, selections: {selected}")
    browser.close()
server.shutdown()
