#import "CFUItemModel.h"

@implementation CFUItemModel

- (instancetype)initWithUniqueIdentifier:(NSString *)uniqueIdentifier
                        clientIdentifier:(NSString *)clientIdentifier
                         groupIdentifier:(nullable NSString *)groupIdentifier
                                   title:(NSString *)title
                         informativeText:(NSString *)informativeText
                                  source:(NSString *)source {
    self = [super init];
    if (self) {
        _uniqueIdentifier = [uniqueIdentifier copy] ?: @"";
        _clientIdentifier = [clientIdentifier copy] ?: @"";
        _groupIdentifier = [groupIdentifier copy];
        _title = [title copy] ?: @"";
        _informativeText = [informativeText copy] ?: @"";
        _source = [source copy] ?: @"XPC";
    }
    return self;
}

@end
