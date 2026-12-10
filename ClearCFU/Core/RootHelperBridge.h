#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface RootHelperBridge : NSObject

+ (int)runAction:(NSString *)action output:(NSString * _Nullable * _Nullable)output;

@end

NS_ASSUME_NONNULL_END
