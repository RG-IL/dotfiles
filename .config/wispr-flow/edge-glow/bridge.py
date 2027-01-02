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


def renderer_ready(pid):
    # dbus-run-session also starts a bus daemon. Require our own Wayland layer.
    layers = json.loads(subprocess.check_output(["hyprctl", "-j", "layers"], timeout=1))
    children = Path(f"/proc/{pid}/task/{pid}/children").read_text().split()
    return any(layer.get("namespace") == "superwhisper-edge-glow" and str(layer.get("pid")) in children
               for monitor in layers.values() for group in monitor["levels"].values() for layer in group)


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
    active = False
    deadline = None
    next_probe = 0
    try:
        while electron.poll() is None and renderer.poll() is None:
            for line in log:
                match = STATE.match(line)
                if not match:
                    continue
                state = match[1]
                new_phase = ("recording" if state == "listening" else
                             "processing" if state in {"stopping", "processing"} else "idle")
                if phase == "idle" and new_phase == "processing":
                    continue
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
                if phase == "recording" and not active:
                    deadline = time.monotonic() + 5
                elif phase != "recording":
                    deadline = None

            # Map lazily on real speech. Keep consuming state changes while
            # waiting so a short or cancelled recording never gets stuck.
            if deadline is not None and time.monotonic() >= next_probe:
                if renderer_ready(renderer.pid):
                    electron.stdin.write(b"1")
                    electron.stdin.flush()
                    active = True
                    deadline = None
                elif time.monotonic() >= deadline:
                    raise TimeoutError("Glow did not map its Wayland layer")
                next_probe = time.monotonic() + 0.1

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
        with suppress(BrokenPipeError):
            electron.stdin.close()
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
        enabled = all(shutil.which(tool) for tool in ("dbus-run-session", "parec", "pactl", "hyprctl"))
        electron = subprocess.Popen(electron_args, stdin=subprocess.PIPE if enabled else None, env={
            **os.environ, "WISPR_GLOW_PIPE": "1" if enabled else "0",
        })

        def forward(signum, _frame):
            if electron.poll() is None:
                electron.send_signal(signum)

        signal.signal(signal.SIGTERM, forward)
        signal.signal(signal.SIGINT, forward)
        if enabled:
            try:
                run_indicator(electron, log)
            except (OSError, subprocess.SubprocessError, ValueError, KeyError) as error:
                with suppress(BrokenPipeError):
                    electron.stdin.close()
                print(f"Wispr Flow edge glow: {error}", file=sys.stderr)
        return electron.wait()


if __name__ == "__main__":
    raise SystemExit(main())
