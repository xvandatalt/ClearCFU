#import <Foundation/Foundation.h>
#import "CFUItemModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface CFUManager : NSObject

@property (nonatomic, readonly) BOOL frameworkLoaded;
@property (nonatomic, readonly, copy) NSArray<NSString *> *logs;

+ (instancetype)sharedManager;

- (void)clearLogs;
- (NSArray<CFUItemModel *> *)fetchPendingItems;
- (BOOL)clearItem:(CFUItemModel *)item error:(NSError * _Nullable * _Nullable)error;
- (NSInteger)clearAllItems:(NSArray<CFUItemModel *> *)items failedCount:(NSInteger * _Nullable)failedCount;

@end

NS_ASSUME_NONNULL_END
