# Capture loop run through browser_exec (helpers cdp/new_tab/wait_for_load/js/capture_screenshot come from the harness).
# Usage inside browser_exec: exec(open(<this file>).read()); run(cdp, new_tab, wait_for_load, js, capture_screenshot, shots=True)
# shots=False only collects the in-page self-check. Viewport override is re-sent before every page (it can silently reset).
import time, json, shutil, os, struct
D = r"D:/project/simcity-f7/docs/concepts/f9-tutorial-20261219"
def ihdr(p):
    with open(p, "rb") as f: head = f.read(24)
    return struct.unpack(">II", head[16:24])
def run(cdp, new_tab, wait_for_load, js, capture_screenshot, shots=True, only=None):
    res = {}
    p = os.path.join(D, "mock/selfcheck.json")
    if os.path.exists(p): res = json.load(open(p, encoding="utf-8"))
    os.makedirs(D + "/mock/w1280", exist_ok=True)
    for W, H in ((1920, 1080), (1280, 820)):
        for v in "ABC":
            k = "%d-s1-%s" % (W, v)
            if only and k not in only: continue
            out = os.path.join(D if W == 1920 else D + "/mock/w1280", "s1-%s.png" % v)
            for attempt in range(3):
                shot = None
                try:
                    cdp('Emulation.setDeviceMetricsOverride', width=W, height=H, deviceScaleFactor=1, mobile=False)
                    new_tab('file:///%s/mockups.html?s=1&v=%s' % (D, v)); wait_for_load()
                    cdp('Emulation.setDeviceMetricsOverride', width=W, height=H, deviceScaleFactor=1, mobile=False)
                    js('location.reload()'); time.sleep(1.0)
                    t = ''
                    for i in range(30):
                        t = js("document.getElementById('selfcheck').textContent") or ''
                        if t: break
                        time.sleep(0.3)
                    assert js('innerWidth+"x"+innerHeight') == "%dx%d" % (W, H)
                    assert t.startswith('SELFCHECK {'), t[:300]
                    res[k] = json.loads(t[len('SELFCHECK '):-len(' ENDCHECK')])
                    if shots:
                        shot = capture_screenshot()
                        assert ihdr(shot) == (W, H), (shot, ihdr(shot))
                        shutil.copyfile(shot, out)
                    break
                except Exception as e:
                    print("retry", k, e)
    json.dump(res, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return res
