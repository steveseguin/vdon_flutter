"""Assemble the Windows release assets after building and optionally signing setup."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import zipfile

windows = Path(__file__).resolve().parent
project = windows.parent.parent


def add_tracked(archive, checkout, prefix, paths):
    names = subprocess.check_output(
        ["git", "-C", str(checkout), "ls-files", "-z", "--", *paths]
    ).decode("utf-8").split("\0")
    for name in sorted(filter(None, names)):
        path = checkout / name
        if path.is_file():
            archive.write(path, f"{prefix}/{name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--installer", type=Path, required=True)
    parser.add_argument("--obs", type=Path, required=True)
    parser.add_argument("--ffmpeg-source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    out = args.output
    out.mkdir(parents=True, exist_ok=True)
    exe = out / "VDO.Ninja-Webcam-Windows-x64-Setup.exe"
    zipped = out / "VDO.Ninja-Webcam-Windows-x64.zip"
    sources = out / "VDO.Ninja-Webcam-Windows-source.zip"
    ffmpeg = out / args.ffmpeg_source.name
    shutil.copyfile(args.installer, exe)
    if args.ffmpeg_source.resolve() != ffmpeg.resolve():
        shutil.copyfile(args.ffmpeg_source, ffmpeg)
    with zipfile.ZipFile(zipped, "w") as archive:
        archive.write(exe, exe.name)
        archive.write(windows / "START-HERE.txt", "START-HERE.txt")

    with zipfile.ZipFile(sources, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.write(project / "LICENSE", "LICENSE")
        for name in (
            "README.md", "RELEASING.md", "START-HERE.txt", "CMakeLists.txt", "camera.def",
            "frames.cpp", "preview.cpp", "placeholder.cpp", "usb-link.cpp", "virtualcam-guid.h",
            "companion.py", "receiver.py", "register-camera.ps1", "setup.iss",
            "build-installer.ps1", "build-ffmpeg.sh", "ffmpeg-camera.c", "package-release.py",
        ):
            archive.write(windows / name, f"usb_webcam/windows/{name}")
        dshow = args.obs / "deps/libdshowcapture/src"
        capture = dshow / "external/capture-device-support"
        for checkout in (args.obs, dshow, capture):
            if not (checkout / ("COPYING" if checkout != capture else "LICENSE")).is_file():
                raise ValueError(f"Incomplete source tree: {checkout}")
        add_tracked(archive, args.obs, "obs", [
            "COPYING", "libobs", "shared/obs-shared-memory-queue",
            "shared/obs-tiny-nv12-scale", "plugins/win-dshow/virtualcam-module",
            "deps/libdshowcapture/CMakeLists.txt",
        ])
        add_tracked(archive, dshow, "obs/deps/libdshowcapture/src", ["."])
        add_tracked(archive, capture,
                    "obs/deps/libdshowcapture/src/external/capture-device-support", ["."])

    with (out / "SHA256SUMS.txt").open("w", encoding="ascii", newline="\n") as sums:
        for file in (exe, zipped, sources, ffmpeg):
            with file.open("rb") as stream:
                digest = hashlib.file_digest(stream, "sha256").hexdigest()
            sums.write(f"{digest}  {file.name}\n")


if __name__ == "__main__":
    main()
