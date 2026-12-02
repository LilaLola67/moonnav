"""Generate navigation data on each backend, then load on all three backends."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
TARGETS = ("wasm-gc", "js", "native")


def run(target, payload=None):
    env = dict(os.environ)
    env.pop("MOONNAV_DATA", None)
    if payload is not None:
        # This small fixture stays below the Windows environment-variable limit.
        if len(payload) >= 30000:
            raise RuntimeError("Codec exchange fixture exceeded the transport limit")
        env["MOONNAV_DATA"] = payload
    result = subprocess.run(
        ["moon", "run", "cmd/codec", "--target", target], cwd=ROOT, env=env,
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180,
    )
    if result.returncode:
        raise RuntimeError(f"Backend {target} failed: {result.stderr[-4000:]}")
    text = result.stdout.strip()
    value = json.loads(text)
    return text, value


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", type=Path)
    parser.add_argument("--update-fixture", action="store_true")
    args = parser.parse_args()
    folder = ROOT / "_build" / "codec-exchange"
    folder.mkdir(parents=True, exist_ok=True)
    generated = {}
    for target in TARGETS:
        text, value = run(target)
        generated[target] = (text, value)
        (folder / f"{target}.nav.json").write_text(text, encoding="utf-8", newline="\n")
    first = generated[TARGETS[0]][1]
    if any(value != first for _, value in generated.values()):
        raise AssertionError("Backend generators produced different navigation data")
    fixture = ROOT / "examples" / "data" / "codec.nav.json"
    if args.update_fixture:
        fixture.parent.mkdir(parents=True, exist_ok=True)
        fixture.write_text(generated[TARGETS[0]][0] + "\n", encoding="utf-8", newline="\n")
    if not fixture.exists() or json.loads(fixture.read_text(encoding="utf-8")) != first:
        raise AssertionError("Committed codec fixture differs; review and regenerate with --update-fixture")
    exchanges = []
    for producer, (text, expected) in generated.items():
        for consumer in TARGETS:
            _, actual = run(consumer, text)
            if actual != expected:
                raise AssertionError(f"Navigation data changed: {producer} -> {consumer}")
            exchanges.append({"producer": producer, "consumer": consumer, "passed": True})
    canonical = json.dumps(first, sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    report = {
        "schema_version": 1, "targets": list(TARGETS), "exchanges": exchanges,
        "semantic_sha256": hashlib.sha256(canonical.encode("utf-8")).hexdigest(),
        "checks": ["full data equality", "directed transfer", "reverse rejection", "area filtering"],
    }
    if args.report:
        destination = args.report if args.report.is_absolute() else ROOT / args.report
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"Passed {len(exchanges)} producer/consumer exchanges; SHA256={report['semantic_sha256']}")


if __name__ == "__main__":
    main()
