# Use your Android phone as a Windows webcam

**[Download for Windows x64 (.exe)](https://github.com/steveseguin/vdon_flutter/releases/download/usb-webcam-v0.1.0-beta.2/VDO.Ninja-Webcam-Windows-x64-Setup.exe)** · [Download as ZIP](https://github.com/steveseguin/vdon_flutter/releases/download/usb-webcam-v0.1.0-beta.2/VDO.Ninja-Webcam-Windows-x64.zip) · [Release notes, source and SHA-256 checksums](https://github.com/steveseguin/vdon_flutter/releases/tag/usb-webcam-v0.1.0-beta.2)

1. On the PC, run the installer and open **VDO.Ninja Webcam**. If you downloaded the ZIP, extract it and run the installer inside.
2. On Android, open a VDO.Ninja build with **Use phone as USB webcam** on the home screen. Tap it, then **Windows setup**.
3. Connect a USB data cable. Follow the phone's steps to turn on **USB debugging**, then unlock it and approve your computer. On Samsung, **Build number** is under **About phone > Software information**. On Xiaomi, look for **OS version** or **MIUI version**.
4. When the companion says **Camera connected**, select **VDO.Ninja Camera** in your video app. In OBS, add a **Video Capture Device**. Choose your usual microphone.

For a PC without internet access, tap **Save Windows installer** if available on the phone. Save it to Downloads, choose **File transfer** in the USB notification, and open the saved installer in Windows File Explorer.

The Windows beta uses Steve Seguin's self-signed **Social Stream Ninja** certificate, also used for Game Capture. Windows may show **Unknown publisher**. To verify a download, compare its SHA-256 with the release checksums. You can inspect the signer under **Properties > Digital Signatures**. [Project signing certificate](https://github.com/steveseguin/ssn_app/blob/main/code-signing-cert.pem)

After setup, open **VDO.Ninja Webcam** from the Windows Start menu, connect the cable and tap **USE PHONE AS USB WEBCAM** on the phone. Use **Switch camera** to change lenses. Tap **Dark screen** to dim the display while streaming. Tap anywhere or use Android Back to restore the preview. Locking the phone pauses the camera. Press **Stop** to release it. Leave the companion open to reconnect after a cable change.

**Balanced** uses 1080p at 30 fps and targets 16 Mbps when the phone and companion support it. In **Webcam settings**, choose **High detail** for less compression or **Lower bandwidth** for a busy hub. The phone reconnects automatically when the USB connection returns.

For recording, open **Webcam settings > Advanced video**. Choose a resolution and frame rate or tap **Try maximum**, then **Apply**. The app checks the current lens and available H.264 encoders for modes up to 4K at 60 fps. Turn the phone sideways to fill a widescreen frame. Choose the same resolution in your video app. In OBS, open the Video Capture Device properties and choose **Custom** if you need a specific mode.

**Test USB connection** briefly pauses video and measures how fast the phone can send data through the current cable and hub. Advanced video also shows the link speed reported by Windows and the frame rate Windows received. You can choose higher quality on USB 2.0 if the measured transfer rate allows it. If video stutters, compare the camera and Windows frame rates, try a lower frame rate or bitrate, or connect directly to the PC.

Select **VDO.Ninja Camera** in a 64-bit DirectShow app. If Windows cannot see an unlocked phone after USB debugging is enabled, use **USB setup** in the companion to find the phone maker's Windows USB driver. To remove the companion and camera, close apps using them and uninstall **VDO.Ninja Webcam** in Windows Settings.

## Build the Windows installer

Use 64-bit Windows, Visual Studio C++ build tools, the Windows SDK, CMake 3.28 or later, Python 3.13 with Tk 8.6 and PyInstaller 6.16, and Inno Setup 6. The Windows source ZIP includes the matching OBS camera code under `obs`. Use Android SDK Platform Tools and a static FFmpeg with RTMP, FLV and H.264 decoding. The FFmpeg source archive is on the release page. Run `build-ffmpeg.sh` from the extracted FFmpeg source directory on Linux with a MinGW-w64 cross compiler and NASM. On Windows, place the resulting `ffmpeg.exe`, its LGPL license as `LICENSE.txt`, and its revision in `BUILDINFO.txt` in the same folder.

```powershell
$build = "$env:LOCALAPPDATA\vdon-webcam-build"
.\usb_webcam\windows\build-installer.ps1 -Output $build -ObsSource C:\src\obs-studio -PlatformTools "$env:LOCALAPPDATA\Android\Sdk\platform-tools" -FfmpegDirectory C:\src\ffmpeg
```

Pass `-Python` or `-Inno` to select the Python or ISCC executable. For a signed build, pass `-SigningScript C:\path\sign.ps1`. The script receives one file path, signs it in place with a timestamp and exits with a nonzero status on failure. The build signs the companion, camera DLL and frame writer before packaging. Inno signs the installer and uninstaller. Run `package-release.py` with `--installer`, `--obs`, `--ffmpeg-source` and `--output` to create the ZIP, source downloads and checksums.

The camera uses the DirectShow filter, frame queue and scaler from [OBS Studio](https://github.com/obsproject/obs-studio) with a separate VDO.Ninja device ID and frame queue. The build uses the [OBS source layout at df43ae2](https://github.com/steveseguin/obs-studio/tree/df43ae24daf2a301335f2570bddab202b6b8db0c).
