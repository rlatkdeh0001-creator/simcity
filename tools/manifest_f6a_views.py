"""Write artifacts/f6a-views-20261219/manifest.json: every evidence file with size and sha256,
plus the test result lines from tests_summary.txt and the capture log."""
import hashlib
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "artifacts" / "f6a-views-20261219"


def main():
    files = []
    for path in sorted(OUT.iterdir()):
        if path.name == "manifest.json" or not path.is_file():
            continue
        files.append({"file": path.name, "bytes": path.stat().st_size,
                      "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    summary = (OUT / "tests_summary.txt").read_text(encoding="utf-8").splitlines()
    capture = (OUT / "f6a_views_capture.log").read_text(encoding="utf-8", errors="replace")
    result = {
        "stage": "F6a information views (B2 bar + B3-2 paint)",
        "branch": "feature/f6-views",
        "spec": "docs/concepts/info-views-20261209/DECISION_KO.md",
        "tests": [line for line in summary if "exit=" in line],
        "capture": re.findall(r"F6A_CAPTURE checks=\d+ failed=\d+", capture),
        "baseline_failures_unchanged": {"test_bottom_ui": "43/48", "test_main_bottom_ui": "144/149",
                                         "test_review_fix_underground_view": "68/73"},
        "files": files,
    }
    (OUT / "manifest.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"manifest files={len(files)} tests={len(result['tests'])}")


if __name__ == "__main__":
    main()
