#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Presents a full-screen WKWebView over the app. WebKit ships on watchOS but is not in the SDK,
/// so every class is looked up at runtime. Returns NO if that fails, so the caller can fall back.
/// The web view keeps its own persistent cookies; `onClose` receives them when the user closes it.
BOOL UberWebViewOpen(NSURL *url, void (^onClose)(NSArray<NSHTTPCookie *> *cookies));

NS_ASSUME_NONNULL_END
