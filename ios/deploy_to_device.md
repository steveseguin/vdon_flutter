# Run the sample on iPhone

Use a Mac with Xcode, CocoaPods, and Flutter 3.41.2. From the repository root, run:

```sh
flutter pub get
flutter build ios --release --no-codesign
open ios/Runner.xcworkspace
```

In Xcode, select **Runner > Signing & Capabilities**, enable automatic signing, and choose your development team. Choose a unique bundle identifier if your team needs one. Connect an unlocked iPhone, find its ID with `flutter devices`, and run:

```sh
flutter run --release -d DEVICE_ID
```

Choose a camera, allow access to the camera and microphone, and open the viewer link on another device.
