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
- After 3 failed API calls in a row it offers to open Uber's web app with the trip prefilled. A long press on the
  Ride screen opens it at any time.
- The browser is a full-screen `WKWebView`. WebKit ships on watchOS but is not in the SDK, so `WebView.m` looks the
  classes up at runtime (private API: fine for a personal build, not for the App Store). If that fails it falls back to
  `ASWebAuthenticationSession`, which blocks cross-origin iframes, so Uber's checkout cannot complete there.

## Sign in

Open "Sign in to Uber" > "Sign in on Uber's site" and log in. The in-app browser keeps its own cookies, and when it is
closed the app copies `sid` and `csid` from it into the watch Keychain for the native client. The browser needs this
full login: `sid` and `csid` alone are not enough for the payments.uber.com frame that web checkout uses.

Alternatively paste the two cookies: sign in at `m.uber.com` in a desktop browser, copy the values of `sid` and `csid`
from DevTools > Application > Cookies, and enter `sid=<value>; csid=<value>` on the same screen. This signs in the
native client only. Treat the cookies like a password.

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
