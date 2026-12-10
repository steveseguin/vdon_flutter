"""Windows companion for VDO.Ninja USB webcam."""
import ctypes
from pathlib import Path
from queue import Empty, SimpleQueue
import subprocess
import sys
import threading
import tkinter as tk
from tkinter import messagebox, ttk
import webbrowser

from receiver import receive


def main():
    # Only one process should own the two phone ports and virtual camera.
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateMutexW.restype = ctypes.c_void_p
    lock = kernel.CreateMutexW(None, False, "Local\\VDONinjaWebcamCompanion")
    if ctypes.get_last_error() == 183:
        window = ctypes.windll.user32.FindWindowW(None, "VDO.Ninja Webcam")
        if window:
            ctypes.windll.user32.ShowWindow(window, 9)
            ctypes.windll.user32.SetForegroundWindow(window)
        return
    try:
        ctypes.windll.shcore.SetProcessDpiAwareness(1)
    except (AttributeError, OSError):
        pass
    root = tk.Tk()
    root.title("VDO.Ninja Webcam")
    root.resizable(True, False)
    root.minsize(420, 160)
    base = Path(sys.executable if getattr(sys, "frozen", False) else __file__).resolve().parent
    layout = ttk.Frame(root, padding=22)
    layout.pack(fill="both", expand=True)
    status = tk.StringVar(value="Looking for your phone")
    detail = tk.StringVar(value="Connect your Android phone with a USB data cable.")
    heading = ttk.Frame(layout)
    heading.pack(anchor="w")
    indicator = tk.Canvas(heading, width=14, height=14, highlightthickness=0,
                          background=ttk.Style(root).lookup("TFrame", "background"))
    indicator.pack(side="left", padx=(0, 8))
    dot = indicator.create_oval(2, 2, 12, 12, fill="#6a7077", outline="")
    ttk.Label(heading, textvariable=status, font=("Segoe UI", 16, "bold")).pack(side="left")
    ttk.Label(layout, textvariable=detail, font=("Segoe UI", 10), wraplength=400).pack(anchor="w", pady=(6, 14))
    actions = ttk.Frame(layout)
    actions.pack(anchor="w")
    preview = None
    def open_preview():
        nonlocal preview
        if preview is not None and preview.poll() is None:
            window = ctypes.windll.user32.FindWindowW("VDONinjaCameraPreview", None)
            if window:
                ctypes.windll.user32.ShowWindow(window, 9)
                ctypes.windll.user32.SetForegroundWindow(window)
            return
        try:
            preview = subprocess.Popen([str(base / "vdo-ninja-frames.exe"), "--preview"],
                                       creationflags=subprocess.CREATE_NO_WINDOW)
            preview_button.configure(text="Show preview")
        except OSError:
            messagebox.showerror("Camera preview", "Run the Windows webcam installer again to restore the preview.", parent=root)
    preview_button = ttk.Button(actions, text="Preview camera", command=open_preview)
    preview_button.pack(side="left", padx=(0, 8))
    guide = ttk.Frame(layout)
    def toggle_help():
        if guide.winfo_manager():
            guide.pack_forget()
            help_button.configure(text="USB setup")
        else:
            guide.pack(fill="x", pady=(12, 0))
            help_button.configure(text="Hide setup")
    help_button = ttk.Button(actions, text="USB setup", command=toggle_help)
    help_button.pack(side="left")
    ttk.Separator(guide).pack(fill="x", pady=(0, 8))
    ttk.Label(guide, text="1. On the phone, choose a camera, then Send camera to PC over USB.\n"
              "2. Open Windows setup on the phone to enable USB debugging.\n"
              "3. Unlock the phone and allow this computer.\n"
              "4. Choose VDO.Ninja Camera in your video app.",
              wraplength=415, justify="left").pack(anchor="w")
    ttk.Button(guide, text="Phone maker's Windows USB drivers",
               command=lambda: webbrowser.open("https://developer.android.com/studio/run/oem-usb")).pack(anchor="w", pady=(8, 0))
    events = SimpleQueue()
    stop = threading.Event()
    worker = threading.Thread(target=receive, args=(str(base/"adb.exe"), base/"ffmpeg.exe",
                              base/"vdo-ninja-frames.exe", stop, lambda *args: events.put(args)),
                              daemon=False)
    worker.start()
    def update():
        nonlocal preview
        if stop.is_set():
            if worker.is_alive():
                root.after(100, update)
            else:
                root.destroy()
            return
        if preview is not None and preview.poll() is not None:
            failed = preview.returncode != 0
            preview = None
            preview_button.configure(text="Preview camera")
            if failed:
                messagebox.showerror("Camera preview", "Windows could not open VDO.Ninja Camera. Run the webcam installer again.", parent=root)
        try:
            while True:
                state, title, instruction = events.get_nowait()
                if title != status.get() or instruction != detail.get():
                    status.set(title)
                    detail.set(instruction)
                    color = {"live": "#18734d", "error": "#ac3029", "busy": "#985c09"}.get(state, "#6a7077")
                    indicator.itemconfigure(dot, fill=color)
        except Empty:
            pass
        root.after(150, update)
    def close():
        if preview is not None and preview.poll() is None:
            preview.terminate()
            preview.wait()
        stop.set()
        root.withdraw()
    root.protocol("WM_DELETE_WINDOW", close)
    root.after(50, update)
    root.mainloop()
    kernel.CloseHandle(ctypes.c_void_p(lock))


if __name__ == "__main__":
    main()
