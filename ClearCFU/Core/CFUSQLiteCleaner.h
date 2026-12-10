#import <Foundation/Foundation.h>
#import "CFUItemModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface CFUSQLiteCleaner : NSObject

+ (NSString *)databasePath;
+ (BOOL)databaseExists;
+ (NSArray<CFUItemModel *> *)readItemsWithLog:(NSString * _Nullable * _Nullable)logOutput;
+ (BOOL)clearAllItemsWithBackup:(BOOL)createBackup log:(NSString * _Nullable * _Nullable)logOutput;
+ (BOOL)deleteItemWithUniqueIdentifier:(NSString *)uniqueIdentifier log:(NSString * _Nullable * _Nullable)logOutput;

@end

NS_ASSUME_NONNULL_END
