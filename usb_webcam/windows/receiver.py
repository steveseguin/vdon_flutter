"""Receive a VDO.Ninja camera from an authorized USB-connected Android phone."""
import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import sys
import threading
import time

MEDIA = "tcp:19350"
READY = "tcp:19351"
SIGNATURE = b"VDO.Ninja Webcam 1\n"
HIDDEN = getattr(subprocess, "CREATE_NO_WINDOW", 0)
DEFAULT_MODE = (720, 30)
MODES = {(height, fps) for height in (720, 1080, 2160) for fps in (30, 60)}


def measure_upload(peer, lock, stopped):
    # Acknowledge only data read on the PC. Bound the transfer and allow just one test.
    with peer:
        try:
            peer.settimeout(3)
            peer.sendall(b"GO\n")
            with peer.makefile("rb", buffering=65536) as stream:
                start = time.monotonic()
                total = 0
                while time.monotonic() - start < 12 and not stopped.is_set():
                    header = stream.read(4)
                    if len(header) != 4:
                        return
                    length, = struct.unpack(">I", header)
                    if length == 0:
                        elapsed = time.monotonic() - start
                        peer.sendall(f"{total} {elapsed:.6f}\n".encode())
                        return
                    if length > 4 * 1024**2 or total + length > 256 * 1024**2:
                        return
                    left = length
                    while left:
                        data = stream.read(min(left, 65536))
                        if not data or time.monotonic() - start > 12:
                            return
                        left -= len(data)
                    total += length
                    peer.sendall(b"+")
        except OSError:
            pass
        finally:
            lock.release()


def frame_pipe():
    if os.name != "nt":
        return os.pipe()
    import _winapi
    import msvcrt
    read, write = _winapi.CreatePipe(None, 1024 * 1024)
    return (msvcrt.open_osfhandle(read, os.O_RDONLY | os.O_BINARY),
            msvcrt.open_osfhandle(write, os.O_WRONLY | os.O_BINARY))


def adb_command(adb, *args):
    result = subprocess.run(
        [*adb, *args], stdin=subprocess.DEVNULL, capture_output=True,
        text=True, errors="replace", timeout=5, creationflags=HIDDEN,
    )
    return result.returncode, (result.stdout + result.stderr).strip()


def wired_phone(adb):
    code, state = adb_command([adb, "-d"], "get-state")
    if code or state.splitlines()[-1:] != ["device"]:
        if "unauthorized" in state:
            return None, "Allow USB debugging", "Unlock your phone and approve this computer."
        if "more than one" in state:
            return None, "Choose one phone", "Connect one Android phone at a time."
        return None, "Connect your phone", "Use a USB data cable and enable USB debugging on the phone."
    code, serial = adb_command([adb, "-d"], "get-serialno")
    if code or not serial:
        return None, "Waiting for your phone", "Keep the phone unlocked for setup."
    return serial.splitlines()[-1], "", ""


def stop_process(process):
    if process.poll() is None:
        process.terminate()
    try:
        process.wait(timeout=2)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()


@contextmanager
def decoder_process(command, frames, height, fps, direct):
    if direct:
        output = ["-pix_fmt", "yuv420p", "-c:v", "wrapped_avframe",
                  "-f", "vdon_camera", "-camera_fps", str(fps), "-"]
        with subprocess.Popen(command + output, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                              stderr=subprocess.PIPE, creationflags=HIDDEN) as decoder:
            try:
                yield decoder, decoder
            finally:
                stop_process(decoder)
        return

    # Developer-supplied stock FFmpeg builds can still use the frame writer.
    output = ["-pix_fmt", "nv12", "-f", "rawvideo", "pipe:1"]
    reader, pipe = frame_pipe()
    with os.fdopen(reader, "rb", buffering=0) as source, os.fdopen(pipe, "wb", buffering=0) as sink, \
         subprocess.Popen([str(frames), str(height), str(fps)], stdin=source, stderr=subprocess.PIPE,
                          stdout=subprocess.DEVNULL, creationflags=HIDDEN) as writer:
        source.close()
        try:
            with subprocess.Popen(command + output, stdin=subprocess.DEVNULL, stdout=sink,
                                  stderr=subprocess.DEVNULL, creationflags=HIDDEN) as decoder:
                sink.close()
                try:
                    yield decoder, writer
                finally:
                    stop_process(decoder)
        finally:
            sink.close()
            try:
                writer.wait(timeout=2)
            except subprocess.TimeoutExpired:
                stop_process(writer)


def decode_video(ffmpeg, frames, port, ready, stopped, report, present, mode, link, test_lock, direct=False):
    height, fps = mode
    width = height * 16 // 9
    filters = (f"scale={width}:{height}:force_original_aspect_ratio=decrease:force_divisible_by=2,"
               f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2,setsar=1,settb=1/{fps},setpts=N")
    command = [str(ffmpeg), "-hide_banner", "-loglevel", "warning", "-nostdin",
               "-cpucount", "4", "-threads", "4", "-thread_type", "frame+slice" if height == 2160 else "slice",
               "-flags", "low_delay", "-filter_threads", "2",
               "-listen", "1", "-f", "flv", "-analyzeduration", "100000", "-probesize", "32768",
               "-i", f"rtmp://127.0.0.1:{port}/live/usb", "-an", "-vf", filters,
               "-enc_time_base", f"1:{fps}", "-fps_mode", "passthrough", "-threads", "1"]
    first_frame = threading.Event()
    last_frame = 0.0
    received_fps = 0
    next_mode = DEFAULT_MODE
    with decoder_process(command, frames, height, fps, direct) as (decoder, writer):
        def read_writer():
            nonlocal last_frame, received_fps
            samples = []
            for line in writer.stderr:
                if line.strip() in (b"frame", b"vdon-frame") or b"first frame" in line:
                    last_frame = time.monotonic()
                    if first_frame.is_set():
                        samples.append(last_frame)
                        samples = samples[-5:]
                        if len(samples) > 1:
                            received_fps = round(15 * (len(samples) - 1) / max(.001, samples[-1] - samples[0]))
                    first_frame.set()
        monitor = threading.Thread(target=read_writer, daemon=True)
        monitor.start()
        detached = False
        report("waiting", "Waiting for the camera", "On the phone, choose a camera, then Send camera to PC over USB.")
        next_check = time.monotonic() + 1
        live = False
        while not stopped.is_set() and decoder.poll() is None and writer.poll() is None:
            # A hub can stop carrying media while ADB still answers.
            # Closing a stalled media socket makes the phone start a fresh feed.
            if last_frame and time.monotonic() - last_frame > 5:
                report("waiting", "Reconnecting", "Keep the phone connected.")
                break
            if first_frame.is_set() and not live:
                report("live", "Camera connected", f"Select VDO.Ninja Camera in your video app.\nOutput target: {height}p at {fps} fps.")
                live = True
            if time.monotonic() >= next_check:
                if not present():
                    detached = True
                    break
                next_check = time.monotonic() + 1
            try:
                peer, _ = ready.accept()
            except socket.timeout:
                continue
            try:
                peer.settimeout(.15)
                request = bytearray()
                try:
                    while len(request) < 32:
                        char = peer.recv(1)
                        if not char or char == b"\n":
                            break
                        request.extend(char)
                except socket.timeout:
                    pass  # Earlier phone versions only read the greeting.
                if request == b"TEST" and test_lock.acquire(blocking=False):
                    threading.Thread(target=measure_upload, args=(peer, test_lock, stopped), daemon=True).start()
                    peer = None
                    continue
                state = "live" if last_frame and time.monotonic() - last_frame < 2 else "waiting"
                parts = request.split()
                if len(parts) == 3 and parts[0] == b"MODE" and all(p.isdigit() for p in parts[1:]):
                    proposed = tuple(map(int, parts[1:]))
                    if proposed in MODES and proposed != mode:
                        state = "changing"
                        next_mode = proposed
                peer.sendall(SIGNATURE + f"{state}\nquality={height}@{fps}\nlink={link}\nreceived={received_fps}\n".encode())
                if state == "changing":
                    break
            except OSError:
                pass
            finally:
                if peer is not None:
                    peer.close()
    monitor.join(timeout=1)
    return first_frame.is_set(), detached, next_mode


def phone_session(adb, serial, ffmpeg, frames, stopped, report, once, owned, direct=False):
    selected = [adb, "-s", serial]
    with socket.socket() as ready, socket.socket() as reservation:
        ready.bind(("127.0.0.1", 0))
        ready.listen(4)
        ready.settimeout(0.15)
        reservation.bind(("127.0.0.1", 0))
        media_port = reservation.getsockname()[1]
        targets = {MEDIA: f"tcp:{media_port}", READY: f"tcp:{ready.getsockname()[1]}"}
        reservation.close()
        def routes():
            code, output = adb_command(selected, "reverse", "--list")
            if code:
                return None
            return {cols[-2]: cols[-1] for line in output.splitlines()
                    if len(cols := line.split()) >= 3}
        def release_owned():
            current = routes()
            if current is None:
                return
            for source, target in list(owned.items()):
                if current.get(source) == target:
                    code, _ = adb_command(selected, "reverse", "--remove", source)
                    if code:
                        continue
                del owned[source]
        try:
            if owned:
                release_owned()
            for source, target in targets.items():
                code, _ = adb_command(selected, "reverse", "--no-rebind", source, target)
                if code:
                    report("busy", "USB connection is in use",
                           "Close the other receiver or reconnect the USB cable.")
                    stopped.wait(2)
                    return False
                owned[source] = target
            misses = 0
            mode = DEFAULT_MODE
            test_lock = threading.Lock()
            probe = subprocess.run([str(frames), "--link", serial], capture_output=True, timeout=4,
                                   creationflags=HIDDEN)
            link = probe.stdout.decode("ascii", errors="ignore").strip() or "unknown"
            def present():
                nonlocal misses
                current = routes()
                if current is not None and all(current.get(key) == value for key, value in targets.items()):
                    misses = 0
                else:
                    misses += 1
                return misses < 2
            while not stopped.is_set():
                live, detached, mode = decode_video(ffmpeg, frames, media_port, ready, stopped, report, present,
                                                    mode, link, test_lock, direct)
                if (once and (live or mode == DEFAULT_MODE)) or detached or stopped.is_set():
                    return live
                if not live:
                    report("waiting", "Waiting for the camera", "On the phone, choose a camera, then Send camera to PC over USB.")
                stopped.wait(0.6)
        finally:
            if owned:
                try:
                    release_owned()
                except (OSError, subprocess.TimeoutExpired):
                    pass
    return False


def receive(adb, ffmpeg, frames, stopped, report, once=False, serial=None):
    direct = None
    owned_routes = {}
    while not stopped.is_set():
        try:
            device, title, detail = (serial, "", "") if serial else wired_phone(adb)
            if device:
                if direct is None:
                    muxers = subprocess.run(
                        [str(ffmpeg), "-hide_banner", "-muxers"], stdin=subprocess.DEVNULL,
                        capture_output=True, timeout=10, creationflags=HIDDEN)
                    direct = b"vdon_camera" in muxers.stdout
                owned = owned_routes.setdefault(device, {})
                ok = phone_session(adb, device, ffmpeg, frames, stopped, report, once, owned, direct)
                if not owned:
                    del owned_routes[device]
                if once:
                    return ok
            else:
                report("setup", title, detail)
        except (OSError, subprocess.TimeoutExpired) as error:
            report("error", "Receiver unavailable", str(error))
            if once:
                return False
        stopped.wait(0.8)
    return False


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--adb", default=shutil.which("adb"))
    cli.add_argument("--ffmpeg", default=shutil.which("ffmpeg"))
    cli.add_argument("--frames", type=Path, default=Path(__file__).parent / "build/Release/vdo-ninja-frames.exe")
    cli.add_argument("--serial", help="device serial for a development session")
    cli.add_argument("--once", action="store_true")
    args = cli.parse_args()
    if not args.adb or not args.ffmpeg or not args.frames.is_file():
        cli.error("Supply the paths to adb, FFmpeg, and the frame writer.")
    last = None
    def print_status(state, title, detail):
        global last
        if last != (title, detail):
            print(f"{title}. {detail}", flush=True)
            last = (title, detail)
    try:
        success = receive(args.adb, args.ffmpeg, args.frames, threading.Event(), print_status,
                          args.once, args.serial)
        sys.exit(0 if success or not args.once else 1)
    except KeyboardInterrupt:
        pass
