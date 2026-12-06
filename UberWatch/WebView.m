#import "WebView.h"
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

static const CGFloat kLayoutWidth = 320;
static NSString *const kUserAgent =
    @"Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1";

#define SEL_(name) NSSelectorFromString(@name)

@interface UberWebCloser : NSObject
@property (nonatomic, weak) id controller;
@property (nonatomic, strong) id cookieStore;
@property (nonatomic, copy) void (^onClose)(NSArray<NSHTTPCookie *> *);
@end

@implementation UberWebCloser
- (void)close {
    void (^onClose)(NSArray<NSHTTPCookie *> *) = self.onClose;
    ((void (*)(id, SEL, id))objc_msgSend)(self.cookieStore, SEL_("getAllCookies:"), ^(NSArray<NSHTTPCookie *> *cookies) {
        onClose(cookies);
    });
    ((void (*)(id, SEL, BOOL, id))objc_msgSend)(self.controller, SEL_("dismissViewControllerAnimated:completion:"), YES, nil);
}
@end

static id TopController(void) {
    id app = ((id (*)(id, SEL))objc_msgSend)(NSClassFromString(@"UIApplication"), SEL_("sharedApplication"));
    id window = nil;
    for (id scene in [app valueForKey:@"connectedScenes"]) {
        if (![scene respondsToSelector:SEL_("windows")]) continue;
        for (id candidate in [scene valueForKey:@"windows"]) {
            window = candidate;
            if ([[candidate valueForKey:@"isKeyWindow"] boolValue]) break;
        }
    }
    id controller = [window valueForKey:@"rootViewController"];
    for (id next; (next = [controller valueForKey:@"presentedViewController"]);) controller = next;
    return controller;
}

/// An alert that was just answered is still on screen for a moment and cannot present anything, so wait for it to go.
static void Present(id controller, int attempt) {
    id presenter = TopController();
    if ([[presenter valueForKey:@"isBeingDismissed"] boolValue] && attempt < 20) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{
            Present(controller, attempt + 1);
        });
        return;
    }
    ((void (*)(id, SEL, id, BOOL, id))objc_msgSend)(presenter, SEL_("presentViewController:animated:completion:"), controller, YES, nil);
}

BOOL UberWebViewOpen(NSURL *url, void (^onClose)(NSArray<NSHTTPCookie *> *cookies)) {
    dlopen("/System/Library/Frameworks/WebKit.framework/WebKit", RTLD_NOW);
    Class WebView = NSClassFromString(@"WKWebView"), Config = NSClassFromString(@"WKWebViewConfiguration");
    Class Controller = NSClassFromString(@"UIViewController");
    Class Button = NSClassFromString(@"UIButton");
    id presenter = (WebView && Config && Controller && Button) ? TopController() : nil;
    if (!presenter) return NO;

    id config = [Config new];
    id controller = [Controller new];
    id view = [controller valueForKey:@"view"];
    CGRect bounds = ((CGRect (*)(id, SEL))objc_msgSend)(view, SEL_("bounds"));
    // Uber's site needs a phone-width layout, so the web view is laid out 320 points wide and scaled to fit.
    CGFloat scale = bounds.size.width / kLayoutWidth;
    CGRect frame = CGRectMake(0, 0, kLayoutWidth, bounds.size.height / scale);
    id web = ((id (*)(id, SEL, CGRect, id))objc_msgSend)([WebView alloc], SEL_("initWithFrame:configuration:"), frame, config);
    if (!web) return NO;
    ((void (*)(id, SEL, CGPoint))objc_msgSend)(web, SEL_("setCenter:"), CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds)));
    ((void (*)(id, SEL, CGAffineTransform))objc_msgSend)(web, SEL_("setTransform:"), CGAffineTransformMakeScale(scale, scale));
    ((void (*)(id, SEL, NSInteger))objc_msgSend)([web valueForKey:@"scrollView"], SEL_("setContentInsetAdjustmentBehavior:"), 2);
    [web setValue:kUserAgent forKey:@"customUserAgent"];
#if DEBUG
    if ([web respondsToSelector:SEL_("setInspectable:")]) [web setValue:@YES forKey:@"inspectable"];
#endif
    ((void (*)(id, SEL, id))objc_msgSend)(view, SEL_("addSubview:"), web);

    static char closerKey;
    UberWebCloser *closer = [UberWebCloser new];
    closer.controller = controller;
    objc_setAssociatedObject(controller, &closerKey, closer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    id button = ((id (*)(id, SEL, NSInteger))objc_msgSend)(Button, SEL_("buttonWithType:"), 1);
    ((void (*)(id, SEL, id, NSUInteger))objc_msgSend)(button, SEL_("setTitle:forState:"), @"✕", 0);
    ((void (*)(id, SEL, CGRect))objc_msgSend)(button, SEL_("setFrame:"), CGRectMake(CGRectGetMidX(bounds) - 14, 2, 28, 28));
    id white = ((id (*)(id, SEL, CGFloat, CGFloat))objc_msgSend)(NSClassFromString(@"UIColor"), SEL_("colorWithWhite:alpha:"), 0, 0.6);
    [button setValue:white forKey:@"backgroundColor"];
    [[button valueForKey:@"layer"] setValue:@14 forKey:@"cornerRadius"];
    ((void (*)(id, SEL, id, SEL, NSUInteger))objc_msgSend)(button, SEL_("addTarget:action:forControlEvents:"), closer, @selector(close), 1 << 6);
    ((void (*)(id, SEL, id))objc_msgSend)(view, SEL_("addSubview:"), button);

    closer.cookieStore = [[config valueForKey:@"websiteDataStore"] valueForKey:@"httpCookieStore"];
    closer.onClose = onClose;
    ((id (*)(id, SEL, id))objc_msgSend)(web, SEL_("loadRequest:"), [NSURLRequest requestWithURL:url]);

    ((void (*)(id, SEL, NSInteger))objc_msgSend)(controller, SEL_("setModalPresentationStyle:"), 0);
    Present(controller, 0);
    return YES;
}
