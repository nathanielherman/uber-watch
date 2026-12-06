# UberWatch

Personal Apple Watch app for requesting Uber rides without the phone.

Uber's ride-request API is closed to new apps, so the app calls the private GraphQL API behind `m.uber.com` with your
own browser session. The calls and booking safeguards are ported from
[uber-mcp-server](https://github.com/benjamin-di/uber-mcp-server). This is unofficial and can break when Uber changes
its site.

- Native pickup/destination entry (keyboard, dictation or scribble) with Apple Maps autocomplete. Pickup defaults to
  the current location.
- Ride options with prices, a confirmation before booking, live trip status and cancel.
- Before booking it checks for an active trip and re-quotes; a higher price is shown for a new confirmation. A booking
  or cancellation whose outcome is unknown is never retried.
- After 3 failed API calls in a row it offers to open Uber's web app with the trip prefilled, in
  `ASWebAuthenticationSession` (the only web surface watchOS gives third-party apps). "Open in browser" is always there.

## Sign in

The app cannot read cookies from Uber's sign-in page, so paste them once: sign in at `m.uber.com` in a desktop browser,
open DevTools > Application > Cookies, and copy the values of `sid` and `csid`. In the watch app open "Sign in to
Uber" and enter `sid=<value>; csid=<value>` (use the iPhone keyboard prompt to paste). They are kept in the watch
Keychain. Treat them like a password.

## Tests

`python3 Tests/fake_uber.py [ok|down|pricier|unknown|refuse]` serves synthetic Uber responses on port 8777. Launch a
debug build against it with `SIMCTL_CHILD_UBER_FAKE_API=http://127.0.0.1:8777 xcrun simctl launch booted com.nathanielherman.uberwatch`.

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
