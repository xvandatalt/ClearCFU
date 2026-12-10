#import "CFUManager.h"
#import <dlfcn.h>

@protocol FLFollowUpControllerPrivate <NSObject>
- (instancetype)initWithClientIdentifier:(nullable NSString *)clientIdentifier;
- (nullable NSArray *)pendingFollowUpItems:(NSError * _Nullable * _Nullable)error;
- (BOOL)clearPendingFollowUpItems:(NSError * _Nullable * _Nullable)error;
- (BOOL)clearPendingFollowUpItemsWithUniqueIdentifiers:(NSArray<NSString *> *)identifiers
                                                 error:(NSError * _Nullable * _Nullable)error;
@end

@protocol FLTopLevelViewModelPrivate <NSObject>
- (instancetype)initWithIdentifier:(NSString *)identifier;
- (nullable NSArray *)allPendingItems;
@end

@interface CFUManager ()
@property (nonatomic, assign) BOOL frameworkLoaded;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableLogs;
@end

@implementation CFUManager

+ (instancetype)sharedManager {
    static CFUManager *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[self alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _mutableLogs = [NSMutableArray array];
        [self loadCoreFollowUpFramework];
    }
    return self;
}

- (void)appendLog:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"[%@] %@", [df stringFromDate:[NSDate date]], msg];
    @synchronized (self.mutableLogs) {
        [self.mutableLogs addObject:line];
        if (self.mutableLogs.count > 200) {
            [self.mutableLogs removeObjectAtIndex:0];
        }
    }
}

- (NSArray<NSString *> *)logs {
    @synchronized (self.mutableLogs) {
        return [self.mutableLogs copy];
    }
}

- (void)clearLogs {
    @synchronized (self.mutableLogs) {
        [self.mutableLogs removeAllObjects];
    }
}

- (void)loadCoreFollowUpFramework {
    const char *path = "/System/Library/PrivateFrameworks/CoreFollowUp.framework/CoreFollowUp";
    void *handle = dlopen(path, RTLD_NOW);
    if (handle != NULL) {
        self.frameworkLoaded = YES;
        [self appendLog:@"Loaded CoreFollowUp.framework successfully."];
    } else {
        const char *err = dlerror();
        self.frameworkLoaded = NO;
        [self appendLog:@"Failed to dlopen CoreFollowUp.framework: %s", err ? err : "unknown error"];
    }
}

- (nullable NSString *)safeStringValue:(id)obj forKey:(NSString *)key {
    @try {
        id val = [obj valueForKey:key];
        if ([val isKindOfClass:[NSString class]]) {
            return (NSString *)val;
        }
    } @catch (NSException *exception) {
        return nil;
    }
    return nil;
}

- (nullable CFUItemModel *)modelFromRawItem:(id)rawItem {
    if (!rawItem) return nil;

    NSString *uniqueID = [self safeStringValue:rawItem forKey:@"uniqueIdentifier"] ?: @"";
    NSString *clientID = [self safeStringValue:rawItem forKey:@"clientIdentifier"] ?: @"";
    NSString *groupID = [self safeStringValue:rawItem forKey:@"groupIdentifier"];
    NSString *title = [self safeStringValue:rawItem forKey:@"title"] ?: @"";
    NSString *info = [self safeStringValue:rawItem forKey:@"informativeText"] ?: @"";

    if (title.length == 0) {
        @try {
            id notif = [rawItem valueForKey:@"notification"];
            if (notif) {
                NSString *notifTitle = [self safeStringValue:notif forKey:@"title"];
                if (notifTitle.length > 0) title = notifTitle;
                if (info.length == 0) {
                    NSString *notifInfo = [self safeStringValue:notif forKey:@"informativeText"];
                    if (notifInfo.length > 0) info = notifInfo;
                }
            }
        } @catch (NSException *exception) {
            // ignore
        }
    }

    if (uniqueID.length == 0 && title.length == 0) {
        return nil;
    }

    return [[CFUItemModel alloc] initWithUniqueIdentifier:uniqueID
                                         clientIdentifier:clientID
                                          groupIdentifier:groupID
                                                    title:title
                                          informativeText:info
                                                   source:@"XPC"];
}

- (NSArray<CFUItemModel *> *)fetchPendingItems {
    if (!self.frameworkLoaded) {
        [self loadCoreFollowUpFramework];
        if (!self.frameworkLoaded) {
            return @[];
        }
    }

    NSMutableDictionary<NSString *, CFUItemModel *> *dedup = [NSMutableDictionary dictionary];
    NSMutableArray<CFUItemModel *> *ordered = [NSMutableArray array];

    void (^collectRawItems)(NSArray *, NSString *) = ^(NSArray *rawItems, NSString *label) {
        [self appendLog:@"%@ returned %lu item(s).", label, (unsigned long)rawItems.count];
        for (id raw in rawItems) {
            CFUItemModel *model = [self modelFromRawItem:raw];
            if (!model) continue;
            NSString *dedupKey = model.uniqueIdentifier.length > 0
                ? [NSString stringWithFormat:@"%@::%@", model.clientIdentifier, model.uniqueIdentifier]
                : [NSString stringWithFormat:@"%@::%@", model.clientIdentifier, model.title];
            if (!dedup[dedupKey]) {
                dedup[dedupKey] = model;
                [ordered addObject:model];
            }
        }
    };

    // 1. Try FLTopLevelViewModel (used directly by iOS Settings)
    Class vmClass = NSClassFromString(@"FLTopLevelViewModel");
    if (vmClass) {
        @try {
            id vm = [vmClass alloc];
            if ([vm respondsToSelector:@selector(initWithIdentifier:)]) {
                vm = [(id<FLTopLevelViewModelPrivate>)vm initWithIdentifier:@"com.apple.Preferences"];
            } else {
                vm = [vm init];
            }
            if ([vm respondsToSelector:@selector(allPendingItems)]) {
                NSArray *items = [(id<FLTopLevelViewModelPrivate>)vm allPendingItems];
                if ([items isKindOfClass:[NSArray class]]) {
                    collectRawItems(items, @"FLTopLevelViewModel.allPendingItems");
                }
            }
        } @catch (NSException *exception) {
            [self appendLog:@"FLTopLevelViewModel exception: %@", exception.reason];
        }
    } else {
        [self appendLog:@"Class FLTopLevelViewModel not found."];
    }

    // 2. Also query FLFollowUpController with nil clientIdentifier
    Class ctrlClass = NSClassFromString(@"FLFollowUpController");
    if (ctrlClass) {
        @try {
            id ctrl = [(id<FLFollowUpControllerPrivate>)[ctrlClass alloc] initWithClientIdentifier:nil];
            if ([ctrl respondsToSelector:@selector(pendingFollowUpItems:)]) {
                NSError *err = nil;
                NSArray *items = [(id<FLFollowUpControllerPrivate>)ctrl pendingFollowUpItems:&err];
                if (err) {
                    [self appendLog:@"FLFollowUpController(nil) error: %@ (code %ld)", err.localizedDescription, (long)err.code];
                } else if ([items isKindOfClass:[NSArray class]]) {
                    collectRawItems(items, @"FLFollowUpController(nil).pendingFollowUpItems");
                }
            }
        } @catch (NSException *exception) {
            [self appendLog:@"FLFollowUpController exception: %@", exception.reason];
        }
    } else {
        [self appendLog:@"Class FLFollowUpController not found."];
    }

    return [ordered copy];
}

- (BOOL)clearItem:(CFUItemModel *)item error:(NSError * _Nullable * _Nullable)error {
    if (!self.frameworkLoaded) {
        [self loadCoreFollowUpFramework];
    }

    Class ctrlClass = NSClassFromString(@"FLFollowUpController");
    if (!ctrlClass) {
        if (error) {
            *error = [NSError errorWithDomain:@"ClearCFU"
                                         code:1001
                                     userInfo:@{NSLocalizedDescriptionKey: @"FLFollowUpController unavailable"}];
        }
        return NO;
    }

    NSString *clientID = item.clientIdentifier.length > 0 ? item.clientIdentifier : nil;
    id ctrl = [(id<FLFollowUpControllerPrivate>)[ctrlClass alloc] initWithClientIdentifier:clientID];
    NSError *xpcErr = nil;
    BOOL ok = NO;

    if (item.uniqueIdentifier.length > 0 &&
        [ctrl respondsToSelector:@selector(clearPendingFollowUpItemsWithUniqueIdentifiers:error:)]) {
        ok = [(id<FLFollowUpControllerPrivate>)ctrl clearPendingFollowUpItemsWithUniqueIdentifiers:@[item.uniqueIdentifier]
                                                                                           error:&xpcErr];
    } else if ([ctrl respondsToSelector:@selector(clearPendingFollowUpItems:)]) {
        ok = [(id<FLFollowUpControllerPrivate>)ctrl clearPendingFollowUpItems:&xpcErr];
    }

    if (ok) {
        [self appendLog:@"Cleared item '%@' (client: %@).", item.uniqueIdentifier, clientID ?: @"<nil>"];
    } else {
        [self appendLog:@"Failed to clear '%@' (client: %@): %@",
         item.uniqueIdentifier, clientID ?: @"<nil>", xpcErr.localizedDescription ?: @"unknown error"];
        if (error) *error = xpcErr;
    }

    return ok;
}

- (NSInteger)clearAllItems:(NSArray<CFUItemModel *> *)items failedCount:(NSInteger * _Nullable)failedCount {
    NSInteger cleared = 0;
    NSInteger failed = 0;

    // Group by clientIdentifier to minimize XPC calls
    NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *byClient = [NSMutableDictionary dictionary];
    for (CFUItemModel *item in items) {
        NSString *key = item.clientIdentifier ?: @"";
        if (!byClient[key]) {
            byClient[key] = [NSMutableArray array];
        }
        if (item.uniqueIdentifier.length > 0) {
            [byClient[key] addObject:item.uniqueIdentifier];
        }
    }

    Class ctrlClass = NSClassFromString(@"FLFollowUpController");
    if (!ctrlClass) {
        if (failedCount) *failedCount = items.count;
        return 0;
    }

    for (NSString *clientKey in byClient) {
        NSArray<NSString *> *uids = byClient[clientKey];
        NSString *clientID = clientKey.length > 0 ? clientKey : nil;
        id ctrl = [(id<FLFollowUpControllerPrivate>)[ctrlClass alloc] initWithClientIdentifier:clientID];
        NSError *err = nil;
        BOOL ok = NO;

        if (uids.count > 0 && [ctrl respondsToSelector:@selector(clearPendingFollowUpItemsWithUniqueIdentifiers:error:)]) {
            ok = [(id<FLFollowUpControllerPrivate>)ctrl clearPendingFollowUpItemsWithUniqueIdentifiers:uids error:&err];
        } else if ([ctrl respondsToSelector:@selector(clearPendingFollowUpItems:)]) {
            ok = [(id<FLFollowUpControllerPrivate>)ctrl clearPendingFollowUpItems:&err];
        }

        if (ok) {
            cleared += MAX((NSInteger)uids.count, 1);
            [self appendLog:@"Cleared %lu item(s) for client '%@'.", (unsigned long)uids.count, clientID ?: @"<nil>"];
        } else {
            failed += MAX((NSInteger)uids.count, 1);
            [self appendLog:@"Failed batch clear for client '%@': %@", clientID ?: @"<nil>", err.localizedDescription ?: @"unknown"];
        }
    }

    if (failedCount) *failedCount = failed;
    return cleared;
}

@end
