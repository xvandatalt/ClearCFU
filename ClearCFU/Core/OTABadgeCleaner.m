#import "OTABadgeCleaner.h"
#import <CoreFoundation/CoreFoundation.h>

static NSString * const kPreferencesPlistPath = @"/var/mobile/Library/Preferences/com.apple.Preferences.plist";
static NSString * const kKeyBadged = @"kBadgedForSoftwareUpdateKey";
static NSString * const kKeyJumpOnce = @"kBadgedForSoftwareUpdateJumpOnceKey";

@implementation OTABadgeCleaner

+ (BOOL)isSoftwareUpdateBadged {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kPreferencesPlistPath];
    if (!dict) return NO;
    return [dict[kKeyBadged] boolValue] || [dict[kKeyJumpOnce] boolValue];
}

+ (BOOL)clearSoftwareUpdateBadgeWithLog:(NSString * _Nullable * _Nullable)logOutput {
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:kPreferencesPlistPath];
    if (!dict) {
        dict = [NSMutableDictionary dictionary];
    }

    dict[kKeyBadged] = @NO;
    dict[kKeyJumpOnce] = @NO;

    NSError *serErr = nil;
    NSData *plistData = [NSPropertyListSerialization dataWithPropertyList:dict
                                                                   format:NSPropertyListBinaryFormat_v1_0
                                                                  options:0
                                                                    error:&serErr];
    if (!plistData) {
        if (logOutput) *logOutput = [NSString stringWithFormat:@"Plist serialize failed: %@", serErr.localizedDescription];
        return NO;
    }

    NSError *writeErr = nil;
    BOOL wrote = [plistData writeToFile:kPreferencesPlistPath options:NSDataWritingAtomic error:&writeErr];

    // Also update via CFPreferences so cfprefsd cache stays consistent
    CFPreferencesSetValue((__bridge CFStringRef)kKeyBadged, kCFBooleanFalse, CFSTR("com.apple.Preferences"), kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPreferencesSetValue((__bridge CFStringRef)kKeyJumpOnce, kCFBooleanFalse, CFSTR("com.apple.Preferences"), kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPreferencesSynchronize(CFSTR("com.apple.Preferences"), kCFPreferencesCurrentUser, kCFPreferencesAnyHost);

    if (!wrote) {
        if (logOutput) *logOutput = [NSString stringWithFormat:@"Write plist failed: %@ (CFPreferences updated)", writeErr.localizedDescription];
        return NO;
    }

    if (logOutput) {
        *logOutput = @"Cleared kBadgedForSoftwareUpdateKey & kBadgedForSoftwareUpdateJumpOnceKey.";
    }
    return YES;
}

@end
