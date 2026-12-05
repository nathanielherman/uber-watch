# UberWatch

Personal Apple Watch app for requesting Uber rides without the phone.

Uber's ride-request API is closed to new apps and watchOS has no web view, so the app does two things:

1. Native pickup/destination entry (keyboard, dictation or scribble) with Apple Maps autocomplete. Pickup defaults to the current location.
2. Opens Uber's rider web app (`m.uber.com/go/product-selection`) with the trip prefilled, inside `ASWebAuthenticationSession`, the only web surface watchOS gives third-party apps. Ride choice, payment and confirmation happen on Uber's page. The login persists between launches.

## Install on your watch

Requires Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and watchOS 10.4+.

```sh
brew install xcodegen
xcodegen generate
open UberWatch.xcodeproj
```

In Xcode: select the UberWatch target, set your Team under Signing & Capabilities, choose your watch as the run destination, and run. With a free Apple ID the build expires after 7 days.

## Simulator

```sh
xcodebuild -project UberWatch.xcodeproj -scheme UberWatch -sdk watchsimulator -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
xcrun simctl install booted build/Build/Products/Debug-watchsimulator/UberWatch.app
xcrun simctl launch booted com.nathanielherman.uberwatch
```
