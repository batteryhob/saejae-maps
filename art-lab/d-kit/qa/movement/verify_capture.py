"""Optional comparison with the four 'VIEW' logs from the camera shoot."""
from pathlib import Path
import json
import sys
here=Path(__file__).parent
capture_logs=Path(sys.argv[1])
expected=json.loads((here / "expected_views.json").read_text())
for season in expected["identical_capture_logs"]:
    lines=(capture_logs / f"{season}.log").read_text().splitlines()
    views=[json.loads(line[5:]) for line in lines if line.startswith("VIEW ")]
    if views!=expected["views"]:
        raise SystemExit(f"{season} VIEW records differ")
    print(f"{season} {len(views)} MATCH")
