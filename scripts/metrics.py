# SPDX-License-Identifier: MPL-2.0
"""Report budget overruns and regressions against a previous run."""
import json
import sys
from pathlib import Path

def report(current, baseline=None):
    findings = []
    for metric, budget in (("open_ms", 2000), ("fts_p95_ms", 200), ("week_p95_ms", 200)):
        if current[metric] >= budget:
            findings.append(f"{metric} fuera del objetivo de {budget} ms")
    if baseline:
        for metric, value in current.items():
            previous = baseline[metric]
            if value > previous * 1.15 and value - previous > (0.1 if metric == "idle_cpu_pct" else 1):
                findings.append(f"{metric} sube de {previous:.3f} a {value:.3f}")
    return findings

if __name__ == "__main__":
    findings = report(*(json.loads(Path(path).read_text()) for path in sys.argv[1:]))
    for finding in findings:
        print(finding)
    sys.exit(bool(findings))
