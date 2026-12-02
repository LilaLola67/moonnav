"""Run four isolated native release benchmark processes and record peak RSS."""
import argparse
import ctypes
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import re
import statistics
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
CASES = ("build-10000", "build-100000", "query-1000", "query-10000")


def source_hashes():
    files = [p for p in ROOT.glob("*.mbt") if not p.name.endswith(("_test.mbt", "_wbtest.mbt"))]
    files += [ROOT/"cmd/benchmark/main.mbt", ROOT/"validation/fixtures/fixtures.mbt"]
    return {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes().replace(b"\r\n", b"\n")).hexdigest() for p in sorted(files)}


def windows_monitor(pid):
    from ctypes import wintypes
    class Counters(ctypes.Structure):
        _fields_ = [("cb", wintypes.DWORD), ("faults", wintypes.DWORD)] + [(name, ctypes.c_size_t) for name in ("peak", "working", "peak_paged", "paged", "peak_nonpaged", "nonpaged", "pagefile", "peak_pagefile")]
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.K32GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(Counters), wintypes.DWORD]
    kernel.K32GetProcessMemoryInfo.restype = wintypes.BOOL
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    handle = kernel.OpenProcess(0x0410, False, pid)
    if not handle:
        raise ctypes.WinError(ctypes.get_last_error())
    def sample():
        counters = Counters()
        counters.cb = ctypes.sizeof(counters)
        return counters.peak if kernel.K32GetProcessMemoryInfo(handle, ctypes.byref(counters), counters.cb) else 0
    return sample, lambda: kernel.CloseHandle(handle)


def cpu_name():
    if sys.platform == "win32":
        import winreg
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\CentralProcessor\0") as key:
            return winreg.QueryValueEx(key, "ProcessorNameString")[0].strip()
    if Path("/proc/cpuinfo").exists():
        for line in Path("/proc/cpuinfo").read_text().splitlines():
            if line.startswith("model name"):
                return line.split(":", 1)[1].strip()
    return platform.processor()


def memory_bytes():
    if sys.platform == "win32":
        class Memory(ctypes.Structure):
            _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [(name, ctypes.c_ulonglong) for name in ("total", "available", "pagefile", "available_pagefile", "virtual", "available_virtual", "extended")]
        status = Memory()
        status.length = ctypes.sizeof(status)
        if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status)):
            raise ctypes.WinError()
        return status.total
    return os.sysconf("SC_PHYS_PAGES")*os.sysconf("SC_PAGE_SIZE")


def run_case(executable, name, folder):
    env = dict(os.environ, MOONNAV_BENCH_CASE=name)
    stdout, stderr = folder/(name+".json"), folder/(name+".stderr")
    command = [str(executable)]
    if sys.platform != "win32":
        command = ["/usr/bin/time", "-v", *command]
    with stdout.open("w", encoding="utf-8", newline="\n") as out, stderr.open("w", encoding="utf-8", newline="\n") as err:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=out, stderr=err)
        sample, close = windows_monitor(process.pid) if sys.platform == "win32" else (lambda: 0, lambda: None)
        peak = 0
        started = time.monotonic()
        try:
            while process.poll() is None:
                peak = max(peak, sample())
                if time.monotonic()-started > 1200:
                    process.kill()
                    raise TimeoutError(f"Benchmark case {name} exceeded 20 minutes")
                time.sleep(0.025)
            peak = max(peak, sample())
        finally:
            close()
        if process.returncode:
            raise RuntimeError(f"Benchmark {name} failed; inspect its local stderr artifact")
    if sys.platform != "win32":
        match = re.search(r"Maximum resident set size \(kbytes\):\s*(\d+)", stderr.read_text(encoding="utf-8"))
        if not match:
            raise RuntimeError("Peak memory was not reported by /usr/bin/time")
        peak = int(match[1])*1024
    assert peak > 0
    result = json.loads(stdout.read_text(encoding="utf-8"))
    values = sorted(result["elapsed_microseconds"])
    assert len(values) == (5 if result["kind"] == "build" else 1000)
    assert all(v > 0 for v in values)
    result.update({"case": name, "median_microseconds": statistics.median(values), "p95_microseconds": values[math.ceil(len(values)*0.95)-1], "peak_process_memory_bytes": peak})
    if result["kind"] == "build":
        assert result["input_triangles"] == int(name.split("-")[1])
    else:
        assert result["polygons"] >= int(name.split("-")[1])
    print(f"{name}: median={result['median_microseconds']:.1f} us, p95={result['p95_microseconds']:.1f} us, peak={peak/1048576:.1f} MiB", flush=True)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", type=Path, default=Path("docs/validation/native-benchmarks.json"))
    args = parser.parse_args()
    subprocess.run(["moon", "build", "cmd/benchmark", "--release", "--target", "native", "--deny-warn"], cwd=ROOT, check=True)
    executable = ROOT/"_build/native/release/build/cmd/benchmark/benchmark.exe"
    if not executable.exists():
        executable = executable.with_suffix("")
    folder = ROOT/"_build/benchmarks"
    folder.mkdir(parents=True, exist_ok=True)
    cases = [run_case(executable, name, folder) for name in CASES]
    compiler = subprocess.check_output(["moonc", "-v"], cwd=ROOT, text=True, encoding="utf-8").strip()
    report = {"schema_version": 1, "source_sha256": source_hashes(), "environment": {"cpu": cpu_name(), "logical_cpus": os.cpu_count(), "physical_memory_bytes": memory_bytes(), "os": platform.system(), "os_version": platform.version(), "architecture": platform.machine(), "compiler": compiler, "build": "moon build cmd/benchmark --release --target native --deny-warn", "clock": "core/bench monotonic clock, microseconds", "memory": "Windows PeakWorkingSetSize" if sys.platform == "win32" else "GNU time maximum resident set size"}, "cases": cases}
    destination = ROOT/args.report
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2)+"\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
