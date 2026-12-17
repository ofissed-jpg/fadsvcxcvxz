#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <substrate.h>

static NSString *const kAmount = @"ozonprank_amount";
static NSString *const kOn = @"ozonprank_on";
static const char kOrigKey = 0;
static const char kCoverKey = 0;

static BOOL gOn = YES;
static NSString *gFake = nil;

static NSUserDefaults *PZ(void) {
    return [NSUserDefaults standardUserDefaults];
}

static void PZLoad(void) {
    id on = [PZ() objectForKey:kOn];
    gOn = on ? [on boolValue] : YES;
    gFake = [PZ() stringForKey:kAmount];
}

static NSString *PZFormat(NSString *raw) {
    NSMutableString *digits = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if (c >= '0' && c <= '9') [digits appendFormat:@"%C", c];
    }
    if (digits.length == 0) return nil;
    while (digits.length > 1 && [digits characterAtIndex:0] == '0') {
        [digits deleteCharactersInRange:NSMakeRange(0, 1)];
    }
    NSMutableString *out = [NSMutableString string];
    NSUInteger n = digits.length;
    for (NSUInteger i = 0; i < n; i++) {
        if (i > 0 && (n - i) % 3 == 0) [out appendString:@"\u00A0"];
        [out appendFormat:@"%C", [digits characterAtIndex:i]];
    }
    [out appendString:@"\u00A0\u20BD"];
    return out;
}

static BOOL PZIsMoney(NSString *s) {
    if (s.length < 2 || s.length > 26) return NO;
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
              @"^[\\s\\u00A0\\u202F\\d]{1,20}([.,]\\d{1,2})?\\s*(\u20BD|руб\\.?|RUB)$"
                                                     options:0
                                                       error:nil];
    });
    return [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)] != nil;
}

static void (*PZOrigSetText)(id, SEL, NSString *);

static void PZSetText(id self, SEL _cmd, NSString *text) {
    if (text.length == 0) {
        PZOrigSetText(self, _cmd, text);
        return;
    }
    if (gFake != nil && [text isEqualToString:gFake]) {
        NSString *orig = objc_getAssociatedObject(self, &kOrigKey);
        PZOrigSetText(self, _cmd, (gOn && orig.length) ? orig : text);
        return;
    }
    if (PZIsMoney(text)) {
        objc_setAssociatedObject(self, &kOrigKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
        PZOrigSetText(self, _cmd, (gOn && gFake) ? gFake : text);
        return;
    }
    PZOrigSetText(self, _cmd, text);
}

static UIWindow *PZKeyWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            if (w.isKeyWindow) return w;
        }
    }
    return nil;
}

static UIViewController *PZTopVC(void) {
    UIViewController *vc = PZKeyWindow().rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

static void PZReload(UIView *root) {
    if ([root isKindOfClass:[UILabel class]]) {
        UILabel *l = (UILabel *)root;
        NSString *orig = objc_getAssociatedObject(l, &kOrigKey);
        if (orig.length) {
            PZOrigSetText(l, @selector(setText:), (gOn && gFake) ? gFake : orig);
        }
        UILabel *cover = objc_getAssociatedObject(l, &kCoverKey);
        if (cover) cover.hidden = !(gOn && gFake);
    }
    for (UIView *v in root.subviews) PZReload(v);
}

static void PZReloadAll(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) PZReload(w);
    }
}

static void PZCover(UIView *root) {
    for (UIView *v in root.subviews) {
        NSString *s = v.accessibilityLabel;
        if (s.length == 0 && [v isKindOfClass:[UILabel class]]) s = ((UILabel *)v).text;
        if (s.length && PZIsMoney(s) && v.bounds.size.height > 10 && gOn && gFake) {
            UILabel *cover = objc_getAssociatedObject(v, &kCoverKey);
            if (!cover) {
                cover = [[UILabel alloc] initWithFrame:v.bounds];
                cover.textAlignment = NSTextAlignmentCenter;
                cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                cover.backgroundColor = v.backgroundColor ?: [UIColor systemBackgroundColor];
                cover.font = [v isKindOfClass:[UILabel class]]
                             ? ((UILabel *)v).font
                             : [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
                objc_setAssociatedObject(v, &kCoverKey, cover, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [v addSubview:cover];
            }
            cover.frame = v.bounds;
            cover.text = gFake;
            cover.hidden = NO;
        }
        PZCover(v);
    }
}

static void PZTick(void) {
    if (!gOn || !gFake) return;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) PZCover(w);
    }
}

@interface PZUI : NSObject
@end

@implementation PZUI

+ (void)handleTap:(UITapGestureRecognizer *)g {
    UIViewController *top = PZTopVC();
    if (!top) return;

    NSString *state = (gOn && gFake)
        ? [NSString stringWithFormat:@"включено, %@", gFake]
        : @"выключено";

    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"OzonPrank"
                                                              message:state
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypeNumberPad;
        tf.placeholder = @"Сумма";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена"
                                          style:UIAlertActionStyleCancel
                                        handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Включить"
                                          style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *act) {
        NSString *raw = a.textFields.firstObject.text;
        NSString *f = PZFormat(raw ?: @"");
        if (!f) return;
        gFake = f;
        gOn = YES;
        [PZ() setObject:raw forKey:kAmount];
        [PZ() setBool:YES forKey:kOn];
        [PZ() synchronize];
        PZReloadAll();
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Выключить"
                                          style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *act) {
        gOn = NO;
        [PZ() setBool:NO forKey:kOn];
        [PZ() synchronize];
        PZReloadAll();
    }]];

    [top presentViewController:a animated:YES completion:nil];
}

@end

static void PZInstallGesture(void) {
    UIWindow *w = PZKeyWindow();
    if (!w) return;
    UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc] initWithTarget:[PZUI class]
                                                                      action:@selector(handleTap:)];
    g.numberOfTapsRequired = 2;
    g.numberOfTouchesRequired = 2;
    g.cancelsTouchesInView = NO;
    [w addGestureRecognizer:g];
}

%ctor {
    PZLoad();

    Method m = class_getInstanceMethod([UILabel class], @selector(setText:));
    PZOrigSetText = (void (*)(id, SEL, NSString *))method_getImplementation(m);
    method_setImplementation(m, (IMP)PZSetText);

    [[NSNotificationCenter defaultCenter] addObserverForName:NSUserDefaultsDidChangeNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *n) {
        PZLoad();
    }];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        PZInstallGesture();
        [NSTimer scheduledTimerWithTimeInterval:0.7 repeats:YES block:^(NSTimer *t) {
            PZTick();
        }];
    });
}
