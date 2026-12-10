#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OTABadgeCleaner : NSObject

+ (BOOL)isSoftwareUpdateBadged;
+ (BOOL)clearSoftwareUpdateBadgeWithLog:(NSString * _Nullable * _Nullable)logOutput;

@end

NS_ASSUME_NONNULL_END
