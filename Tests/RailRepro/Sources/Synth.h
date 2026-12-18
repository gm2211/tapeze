#import <UIKit/UIKit.h>
/// Sends finger paths to the simulator with exact points and times, through
/// the event synthesizer XCUITest itself uses. `fingers` is a list of paths,
/// each a list of [x, y, seconds]; the last point is where the finger lifts.
@interface Synth : NSObject
+ (NSString *)play:(NSArray<NSArray<NSArray<NSNumber *> *> *> *)fingers orientation:(NSInteger)orientation display:(id)screen;
/// Every lit or unlit screen, with its display id. A folding phone has two.
+ (NSArray<NSDictionary *> *)screens;
/// Opens or folds the phone: 0 is closed, 180 flat. Empty on success.
+ (NSString *)setHingeDegrees:(double)degrees;
+ (UIImage *)imageOfScreen:(NSInteger)index;
@end
