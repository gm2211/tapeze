#import "Synth.h"
#import <XCTest/XCTest.h>

@interface NSObject (XCPrivateSynth)
- (id)initForTouchAtPoint:(CGPoint)point offset:(double)offset;
- (void)moveToPoint:(CGPoint)point atOffset:(double)offset;
- (void)liftUpAtOffset:(double)offset;
- (id)initWithName:(NSString *)name interfaceOrientation:(NSInteger)orientation;
- (void)addPointerEventPath:(id)path;
- (BOOL)synthesizeWithError:(NSError **)error;
@end

@implementation Synth
+ (NSString *)play:(NSArray *)fingers orientation:(NSInteger)orientation display:(id)screen {
    @try {
        id record = [[NSClassFromString(@"XCSynthesizedEventRecord") alloc] initWithName:@"stroke" interfaceOrientation:orientation];
        // Without this a stroke goes to the main display, which on a folding
        // phone is the outer one even while it is closed off.
        if (screen) [record setValue:screen forKey:@"displayID"];
        for (NSArray *points in fingers) {
            id path = nil;
            double last = 0;
            for (NSArray<NSNumber *> *p in points) {
                CGPoint at = CGPointMake(p[0].doubleValue, p[1].doubleValue);
                last = p[2].doubleValue;
                if (!path) path = [[NSClassFromString(@"XCPointerEventPath") alloc] initForTouchAtPoint:at offset:last];
                else [path moveToPoint:at atOffset:last];
            }
            [path liftUpAtOffset:last + 0.008];
            [record addPointerEventPath:path];
        }
        NSError *error = nil;
        if (![record synthesizeWithError:&error]) return error.localizedDescription ?: @"failed";
        return @"ok";
    } @catch (NSException *e) {
        return e.reason ?: e.name;
    }
}

+ (NSArray<NSDictionary *> *)screens {
    NSMutableArray *out = [NSMutableArray array];
    for (XCUIScreen *screen in XCUIScreen.screens) {
        id display = @"?";
        @try { display = [screen valueForKey:@"displayID"] ?: @"?"; } @catch (NSException *e) {}
        [out addObject:@{@"display": display, @"about": screen.description}];
    }
    return out;
}

+ (NSString *)setHingeDegrees:(double)degrees {
#if defined(__IPHONE_27_0)
    XCUIHinge *hinge = XCUIDevice.sharedDevice.hinge;
    if (!hinge) return @"no hinge";
    hinge.angle = degrees * M_PI / 180;
    return @"";
#else
    // XCUIHinge arrived with the iOS 27 SDK; older SDKs (such as CI's) have no hinge.
    return @"no hinge";
#endif
}

+ (UIImage *)imageOfScreen:(NSInteger)index {
    NSArray<XCUIScreen *> *screens = XCUIScreen.screens;
    return index < (NSInteger)screens.count ? screens[index].screenshot.image : nil;
}
@end
