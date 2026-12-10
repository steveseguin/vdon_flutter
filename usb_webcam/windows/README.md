# Use your Android phone as a Windows webcam

**[Download for Windows x64 (.exe)](https://github.com/steveseguin/vdon_flutter/releases/download/usb-webcam-v0.1.0-beta.5/VDO.Ninja-Webcam-Windows-x64-Setup.exe)** | [Download as ZIP](https://github.com/steveseguin/vdon_flutter/releases/download/usb-webcam-v0.1.0-beta.5/VDO.Ninja-Webcam-Windows-x64.zip) | [Release notes, source and SHA-256 checksums](https://github.com/steveseguin/vdon_flutter/releases/tag/usb-webcam-v0.1.0-beta.5)

1. On the PC, run the installer and open **VDO.Ninja Webcam**. If you downloaded the ZIP, extract it and run the installer inside.
2. On Android, choose the camera you want. On **Ready to stream**, tap **Send camera to PC over USB**, then **Windows setup**.
3. Connect a USB data cable. Follow the phone's steps to turn on **USB debugging**, then unlock it and approve your computer. On Samsung, **Build number** is under **About phone > Software information**. On Xiaomi, look for **OS version** or **MIUI version**.
4. When the companion says **Camera connected**, select **VDO.Ninja Camera** in your video app. In OBS, add a **Video Capture Device**. Choose your usual microphone.

For a PC without internet access, tap **Save Windows installer** if available on the phone. Save it to Downloads, choose **File transfer** in the USB notification, and open the saved installer in Windows File Explorer.

The Windows beta uses Steve Seguin's self-signed **Social Stream Ninja** certificate, also used for Game Capture. Windows may show **Unknown publisher**. To verify a download, compare its SHA-256 with the release checksums. You can inspect the signer under **Properties > Digital Signatures**. [Project signing certificate](https://github.com/steveseguin/ssn_app/blob/main/code-signing-cert.pem)

After setup, connect the cable, open the companion and choose your camera and USB output on the phone. Click **Preview camera** on Windows to frame your shot while your video app is open. **Show preview** brings the same window back. On the phone, use **Switch camera** to change lenses.

For a long stream, tap the eye icon to hide the phone preview and keep the controls available. Tap **Show phone preview** to see the picture again. **Dark screen** dims the display and hides the controls until you tap the screen or use Android Back. Both options keep sending video. Locking the phone pauses the camera. Press **Stop** to release it.

**Auto** starts with 4K at 60 fps when the lens, encoder and USB connection allow it. For live video it prefers 1080p60 over 4K30. With the **Balanced** preset, the app targets 80 Mbps at 4K60 and 25 Mbps at 1080p60. If the computer consistently receives too few frames, Auto tries another supported format. **High detail** and **Lower bandwidth** adjust compression.

Tap the resolution on the live preview or open **Webcam settings > Advanced video** to choose a fixed resolution and frame rate. **Try maximum** selects the largest mode and highest available bitrate for the selected encoder. Tap **Apply and restart video** to confirm. The picture pauses briefly. A fixed format stays selected under load. If 4K60 is marked **trial**, check the frame rate Windows receives. Try **Lower bandwidth** if it falls short. Choose **Auto** to resume automatic selection. Turn the phone sideways to fill a widescreen frame. Choose the same resolution in your video app. In OBS, open the Video Capture Device properties and choose **Custom** if you need a specific mode.

**Test USB connection** briefly pauses video and measures how fast the phone can send data through the current cable and hub. Advanced video also shows the link speed reported by Windows and the frame rate Windows received. You can choose higher quality on USB 2.0 if the measured transfer rate allows it. If video stutters, compare the camera and Windows frame rates, try a lower frame rate or bitrate, or connect directly to the PC.

Select **VDO.Ninja Camera** in a 64-bit DirectShow app. If Windows cannot see an unlocked phone after USB debugging is enabled, use **USB setup** in the companion to find the phone maker's Windows USB driver. To remove the companion and camera, close apps using them and uninstall **VDO.Ninja Webcam** in Windows Settings.

## For maintainers

[Build, sign, verify and publish the Windows installer](RELEASING.md).
