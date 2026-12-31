"""Run Wispr Flow and drive a bundled native Wayland recording indicator."""
from contextlib import suppress
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

STATE = re.compile(r"^\d{2}:\d{2}:\d{2}\.\d+\s+› updateDictationStatus: (\w+)")
PILL_TITLES = {"Flow Status Indicator", "Status"}


def close_pill(electron_pid):
    try:
        clients = json.loads(subprocess.check_output(
            ["hyprctl", "-j", "clients"], timeout=0.5,
        ))
        for client in clients:
            if client["pid"] != electron_pid or client["initialTitle"] not in PILL_TITLES:
                continue
            address = client["address"]
            if re.fullmatch(r"0x[0-9a-fA-F]+", address):
                subprocess.run(
                    ["hyprctl", "dispatch",
                     "hl.dsp.window.close({ window = " + json.dumps("address:" + address) + " })"],
                    capture_output=True, timeout=0.5,
                )
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        pass


def emit(renderer, phase, level=0.0, bass=0.0, waveform=None):
    renderer.stdin.write(json.dumps({
        "style": "edgeGlow", "visible": phase != "idle", "phase": phase,
        "title": "Recording" if phase == "recording" else "Transcribing",
        "level": level, "bass": bass, "waveform": waveform or [2] * 6,
    }) + "\n")
    renderer.stdin.flush()


def stop(process):
    if process is None:
        return
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
    if process.stdout:
        process.stdout.close()


def run_indicator(electron, log):
    directory = Path(__file__).resolve().parent
    env = dict(os.environ, GTK_A11Y="none")
    env["LD_LIBRARY_PATH"] = str(directory / "lib") + (
        ":" + env["LD_LIBRARY_PATH"] if env.get("LD_LIBRARY_PATH") else ""
    )
    renderer = subprocess.Popen(
        ["dbus-run-session", "--config-file=" + str(directory / "indicator-bus.conf"),
         "--", str(directory / "superwhisper-indicator")],
        stdin=subprocess.PIPE, text=True, env=env,
    )
    meter = None
    phase = "idle"
    waveform = [2] * 6
    buffer = b""
    next_scan = 0.0
    state = "idle"
    try:
        emit(renderer, phase)
        while electron.poll() is None and renderer.poll() is None:
            for line in log:
                match = STATE.match(line)
                if not match:
                    continue
                state = match[1]
                new_phase = ("recording" if state == "listening" else
                             "processing" if state in {"stopping", "processing"} else "idle")
                if new_phase == phase:
                    continue
                phase = new_phase
                if phase == "recording":
                    waveform = [2] * 6
                    buffer = b""
                    meter = subprocess.Popen(
                        [sys.executable, str(directory / "meter.py")],
                        stdout=subprocess.PIPE,
                    )
                    os.set_blocking(meter.stdout.fileno(), False)
                else:
                    stop(meter)
                    meter = None
                emit(renderer, phase)

            if state in {"idle", "dismissed"} and time.monotonic() >= next_scan:
                close_pill(electron.pid)
                next_scan = time.monotonic() + 0.5

            if meter:
                buffer += meter.stdout.read1(4096) or b""
                lines = buffer.split(b"\n")
                buffer = lines.pop()
                for line in lines:
                    try:
                        level, bass = map(float, line.split())
                    except ValueError:
                        continue
                    waveform = waveform[1:] + [2 + 12 * level]
                    emit(renderer, phase, level, bass, waveform)
            time.sleep(0.02)
    finally:
        stop(meter)
        with suppress(BrokenPipeError):
            renderer.stdin.close()
        try:
            renderer.wait(timeout=2)
        except subprocess.TimeoutExpired:
            stop(renderer)


def main():
    logfile, *electron_args = sys.argv[1:]
    with open(logfile, encoding="utf-8", errors="replace") as log:
        log.seek(0, os.SEEK_END)
        electron = subprocess.Popen(electron_args)

        def forward(signum, _frame):
            if electron.poll() is None:
                electron.send_signal(signum)

        signal.signal(signal.SIGTERM, forward)
        signal.signal(signal.SIGINT, forward)
        if all(shutil.which(tool) for tool in ("dbus-run-session", "hyprctl", "parec", "pactl")):
            try:
                run_indicator(electron, log)
            except (OSError, subprocess.SubprocessError) as error:
                print(f"Wispr Flow edge glow: {error}", file=sys.stderr)
        return electron.wait()


if __name__ == "__main__":
    raise SystemExit(main())
