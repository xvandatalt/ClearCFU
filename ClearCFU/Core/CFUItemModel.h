#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CFUItemModel : NSObject

@property (nonatomic, copy) NSString *uniqueIdentifier;
@property (nonatomic, copy) NSString *clientIdentifier;
@property (nonatomic, copy, nullable) NSString *groupIdentifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *informativeText;
@property (nonatomic, copy) NSString *source; // @"XPC" or @"SQLite"

- (instancetype)initWithUniqueIdentifier:(NSString *)uniqueIdentifier
                        clientIdentifier:(NSString *)clientIdentifier
                         groupIdentifier:(nullable NSString *)groupIdentifier
                                   title:(NSString *)title
                         informativeText:(NSString *)informativeText
                                  source:(NSString *)source;

@end

NS_ASSUME_NONNULL_END
