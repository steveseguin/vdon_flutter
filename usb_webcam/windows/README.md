# Use your Android phone as a Windows webcam

**[Download for Windows x64 (.exe)](https://github.com/steveseguin/vdon_flutter/releases/download/usb-webcam-v0.1.0-beta.3/VDO.Ninja-Webcam-Windows-x64-Setup.exe)** · [Download as ZIP](https://github.com/steveseguin/vdon_flutter/releases/download/usb-webcam-v0.1.0-beta.3/VDO.Ninja-Webcam-Windows-x64.zip) · [Release notes, source and SHA-256 checksums](https://github.com/steveseguin/vdon_flutter/releases/tag/usb-webcam-v0.1.0-beta.3)

1. On the PC, run the installer and open **VDO.Ninja Webcam**. If you downloaded the ZIP, extract it and run the installer inside.
2. On Android, choose the camera you want. On **Ready to stream**, tap **Send camera to PC over USB**, then **Windows setup**.
3. Connect a USB data cable. Follow the phone's steps to turn on **USB debugging**, then unlock it and approve your computer. On Samsung, **Build number** is under **About phone > Software information**. On Xiaomi, look for **OS version** or **MIUI version**.
4. When the companion says **Camera connected**, select **VDO.Ninja Camera** in your video app. In OBS, add a **Video Capture Device**. Choose your usual microphone.

For a PC without internet access, tap **Save Windows installer** if available on the phone. Save it to Downloads, choose **File transfer** in the USB notification, and open the saved installer in Windows File Explorer.

The Windows beta uses Steve Seguin's self-signed **Social Stream Ninja** certificate, also used for Game Capture. Windows may show **Unknown publisher**. To verify a download, compare its SHA-256 with the release checksums. You can inspect the signer under **Properties > Digital Signatures**. [Project signing certificate](https://github.com/steveseguin/ssn_app/blob/main/code-signing-cert.pem)

After setup, connect the cable, open the companion and choose your camera and USB output on the phone. If your companion has **Preview camera**, click it to check the picture while your video app is open. Use **Switch camera** on the phone to change between front and rear. Tap **Dark screen** to dim the display while streaming. Tap anywhere or use Android Back to restore the phone preview. Locking the phone pauses the camera. Press **Stop** to release it. Leave the companion open to reconnect after a cable change.

**Balanced** uses 1080p at 30 fps and targets 16 Mbps when the phone and companion support it. In **Webcam settings**, choose **High detail** for less compression or **Lower bandwidth** for a busy hub. The phone reconnects automatically when the USB connection returns.

For a specific resolution or frame rate, open **Webcam settings > Advanced video**. Choose a mode or tap **Try maximum**, then **Apply**. The app checks the current lens and available H.264 encoders for modes up to 4K at 60 fps. Turn the phone sideways to fill a widescreen frame. Choose the same resolution in your video app. In OBS, open the Video Capture Device properties and choose **Custom** if you need a specific mode.

**Test USB connection** briefly pauses video and measures how fast the phone can send data through the current cable and hub. Advanced video also shows the link speed reported by Windows and the frame rate Windows received. You can choose higher quality on USB 2.0 if the measured transfer rate allows it. If video stutters, compare the camera and Windows frame rates, try a lower frame rate or bitrate, or connect directly to the PC.

Select **VDO.Ninja Camera** in a 64-bit DirectShow app. If Windows cannot see an unlocked phone after USB debugging is enabled, use **USB setup** in the companion to find the phone maker's Windows USB driver. To remove the companion and camera, close apps using them and uninstall **VDO.Ninja Webcam** in Windows Settings.

## For maintainers

[Build, sign, verify and publish the Windows installer](RELEASING.md).
