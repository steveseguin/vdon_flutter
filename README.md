# VDO.Ninja Flutter publisher sample

Publish a phone camera and microphone to a VDO.Ninja browser viewer. The app also supports microphone-only publishing. It uses the public [flutter_webrtc package](https://pub.dev/packages/flutter_webrtc).

## Run the sample

1. Install Flutter, clone this repository, and run `flutter pub get`.
2. Connect a phone and run `flutter run`. On a physical iPhone, use `flutter run --release`. [iOS setup](ios/deploy_to_device.md)
3. Choose a camera or **Microphone**, tap **Connect**, and allow media access.
4. Open the viewer link in a browser or paste it into an OBS **Browser Source**. If you set a custom password, give it to the viewer separately.

Android targets API 36. Use JDK 17, Android SDK 36, and Flutter 3.32.8 to build the sample with its API 21 minimum. On that Android toolchain, use `flutter pub get --enforce-lockfile` to reproduce the checked-in dependency versions. Use Flutter 3.41.2 on macOS for the iOS scene lifecycle.

## How publishing works

- The publisher opens the camera and microphone, connects to the signaling WebSocket, and registers its stream ID with a single `seed` message. If a room is set, it also sends `joinroom`.
- When a viewer requests the stream, the publisher creates a peer connection for that viewer, adds the selected tracks and a data channel, then sends an SDP offer. The viewer returns an answer. Both sides exchange ICE candidates to establish the media path.
- The viewer UUID routes messages to a peer. The session ID distinguishes successive connections from the same viewer. ICE received before an answer waits until the remote description is set. A viewer leaving closes only their connection. Stopping the publisher releases the camera and microphone.

The [signaling code](lib/src/call_sample/signaling.dart) shows the full exchange. [Protocol helpers](lib/src/call_sample/protocol.dart) handle IDs, viewer links, and password-protected messages. Run `flutter test` to check the protocol examples.

[Install the VDO.Ninja mobile app](https://nativehelp.vdo.ninja/)
