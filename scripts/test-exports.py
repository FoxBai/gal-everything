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

from playwright.sync_api import sync_playwright

fixture, engine, sdk = map(Path, sys.argv[1:4])
if sys.argv[4] == "renpy":
    project = fixture / "renpy"
    (project / "game" / "route_test.rpy").write_text("""
testcase exported_route:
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
            output = re.sub(r"\x1b\[[0-9;]*m", "", log.read_text(errors="replace"))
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
    def unlocked_cgs():
        return page.evaluate("""async () => {
            const request = operation => new Promise((resolve,reject) => {
                operation.onsuccess = () => resolve(operation.result);
                operation.onerror = () => reject(operation.error);
            });
            const galleries = [];
            for (const info of await indexedDB.databases()) {
                const database = await request(indexedDB.open(info.name));
                for (const store of database.objectStoreNames) {
                    const rows = await request(database.transaction(store).objectStore(store).getAll());
                    for (const row of rows) {
                        for (const item of row?.appreciationData?.cg || []) galleries.push(item.url);
                    }
                }
                database.close();
            }
            return galleries;
        }""")

    selected = set()
    entered = False
    language_selected = False
    deadline = time.monotonic() + 100
    while time.monotonic() < deadline:
        if not any(url.endswith("/scene/prologue.txt") for url in requests):
            language = page.get_by_text("English", exact=True).first
            if not language_selected and language.is_visible():
                language.dispatch_event("click")
                language_selected = True
                page.wait_for_timeout(300)
                continue
            gate = page.locator(".html-body__title-enter")
            if not entered and gate.count():
                gate.dispatch_event("click")
                entered = True
                page.wait_for_timeout(400)
            start = page.get_by_text(re.compile(r"^(START|Start Game|New Game|开始游戏|开始|スタート)$",re.I)).first
            if start.count():
                start.dispatch_event("click")
            page.wait_for_timeout(350)
            continue
        gallery = unlocked_cgs() if selected == {"Study together","Two"} else []
        if gallery:
            assert any(url.endswith("cg/end_mio.jpg") for url in gallery), gallery
            assert selected == {"Study together","Two"}, selected
            assert any(url.endswith("/cg/end_mio.jpg") for url in requests), requests
            print("WebGAL played the route, answered the quiz and recorded the graduation CG in the player gallery.", gallery)
            break
        for label in ["Study together","Two"]:
            control = page.get_by_text(label, exact=True).first
            if label not in selected and control.is_visible():
                if label == "Study together":
                    family = control.evaluate("(el) => getComputedStyle(el).fontFamily")
                    assert "HarmonyOS Sans SC" in family, family
                    loaded = page.evaluate("""async () => {
                        const faces = await document.fonts.load('16px "HarmonyOS Sans SC"', '放课后');
                        return faces.some(face => face.status === 'loaded');
                    }""")
                    assert loaded, "Exported Chinese font did not load in Chromium"
                control.dispatch_event("click")
                selected.add(label)
                break
        else:
            page.mouse.click(620,490)
        page.wait_for_timeout(280)
    else:
        print(page.locator("body").inner_text()[-3500:], sorted(requests)[-35:], unlocked_cgs(), flush=True)
        raise RuntimeError(f"WebGAL did not finish, selections: {selected}")
    browser.close()
server.shutdown()
