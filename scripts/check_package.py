"""Validate a local package archive and consume only its extracted source."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import uuid
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def run(command, cwd=ROOT):
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    if result.returncode:
        raise RuntimeError(f"Command failed: {command[0]}\n{result.stderr[-3000:]}")
    return result.stdout


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", type=Path, default=Path("docs/validation/package-consumer.json"))
    args = parser.parse_args()
    version = re.search(r'^version\s*=\s*"([^"]+)"', (ROOT/"moon.mod").read_text(encoding="utf-8"), re.M).group(1)
    run(["moon", "package"])
    archive = ROOT/"_build/publish"/f"LilaLola67-moonnav-{version}.zip"
    folder = ROOT/"_build"/("consumer-"+uuid.uuid4().hex[:12])
    module, consumer = folder/"module", folder/"consumer"
    module.mkdir(parents=True)
    with zipfile.ZipFile(archive) as package:
        files = [entry for entry in package.infolist() if not entry.is_dir()]
        for entry in files:
            name = entry.filename.replace("\\", "/")
            assert not Path(name).is_absolute() and ":" not in name, name
            target = (module/name).resolve()
            assert target.is_relative_to(module.resolve()), "Archive path traversal"
            parts = Path(name).parts
            assert not any(p.startswith(".") or p.lower() in {"agents.md", "private", "_private", "_build", "__pycache__"} for p in parts), name
            assert not name.lower().endswith((".pdf", ".docx", ".zip", ".log")), name
            data = package.read(entry)
            assert not re.search(rb"(?i)(@qq\.com|C:[/\\]Users[/\\])", data), name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
    for required in ("moon.mod", "moon.pkg", "LICENSE", "NOTICE", "licenses/recast-source.txt"):
        assert (module/required).exists(), required
    shutil.copytree(ROOT/"integration/consumer", consumer)
    consumer_manifest = consumer/"moon.mod"
    consumer_manifest.write_text(consumer_manifest.read_text(encoding="utf-8").replace("LilaLola67/moonnav@0.1.9", "LilaLola67/moonnav@"+version), encoding="utf-8", newline="\n")
    (folder/"moon.work").write_text('members = ["module", "consumer"]\n', encoding="utf-8", newline="\n")
    targets = []
    for target in ("wasm-gc", "js", "native"):
        for action in ("check", "build"):
            run(["moon", action, "--target", target, "--deny-warn"], consumer)
        output = run(["moon", "run", ".", "--target", target, "--deny-warn"], consumer)
        assert "Consumer passed" in output
        targets.append({"target": target, "check": True, "build": True, "run": True})
        print(f"Archive consumer passed on {target}", flush=True)
    report = {"schema_version": 1, "module": "LilaLola67/moonnav", "version": version, "archive_sha256": hashlib.sha256(archive.read_bytes()).hexdigest(), "archive_files": len(files), "excluded_private_and_instruction_files": True, "source": "local moon package archive extracted into a fresh workspace", "targets": targets, "registry_publication": "deferred", "registry_installation_test": "pending publication"}
    destination = ROOT/args.report
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2)+"\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
