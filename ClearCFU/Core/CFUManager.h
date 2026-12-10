#import <Foundation/Foundation.h>
#import "CFUItemModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface CFUManager : NSObject

@property (nonatomic, readonly) BOOL frameworkLoaded;
@property (nonatomic, readonly, copy) NSArray<NSString *> *logs;

+ (instancetype)sharedManager NS_SWIFT_NAME(shared());

- (void)clearLogs;
- (NSArray<CFUItemModel *> *)fetchPendingItems;
- (BOOL)clearItem:(CFUItemModel *)item error:(NSError * _Nullable * _Nullable)error NS_SWIFT_NAME(clearItem(_:));
- (NSInteger)clearAllItems:(NSArray<CFUItemModel *> *)items failedCount:(NSInteger * _Nullable)failedCount;

@end

NS_ASSUME_NONNULL_END
