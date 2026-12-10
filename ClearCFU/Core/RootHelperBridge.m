#import "RootHelperBridge.h"
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>

#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1
extern int posix_spawnattr_set_persona_np(const posix_spawnattr_t * __restrict, uid_t, uint32_t);
extern int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t * __restrict, uid_t);
extern int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t * __restrict, gid_t);

@implementation RootHelperBridge

+ (int)runAction:(NSString *)action output:(NSString * _Nullable * _Nullable)output {
    NSString *helperPath = [[NSBundle mainBundle].bundlePath stringByAppendingPathComponent:@"RootHelper"];
    if (![[NSFileManager defaultManager] isExecutableFileAtPath:helperPath]) {
        if (output) *output = [NSString stringWithFormat:@"RootHelper not found or not executable at %@", helperPath];
        return -1;
    }

    int outPipe[2];
    if (pipe(outPipe) != 0) {
        if (output) *output = @"Failed to create pipe.";
        return -1;
    }

    posix_spawn_file_actions_t fileActions;
    posix_spawn_file_actions_init(&fileActions);
    posix_spawn_file_actions_addclose(&fileActions, outPipe[0]);
    posix_spawn_file_actions_adddup2(&fileActions, outPipe[1], STDOUT_FILENO);
    posix_spawn_file_actions_adddup2(&fileActions, outPipe[1], STDERR_FILENO);
    posix_spawn_file_actions_addclose(&fileActions, outPipe[1]);

    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);

    const char *argv[] = { helperPath.UTF8String, action.UTF8String, NULL };
    pid_t pid = 0;
    int spawnRC = posix_spawn(&pid, helperPath.UTF8String, &fileActions, &attr, (char *const *)argv, NULL);

    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&fileActions);
    close(outPipe[1]);

    if (spawnRC != 0) {
        close(outPipe[0]);
        if (output) *output = [NSString stringWithFormat:@"posix_spawn failed with code %d (%s)", spawnRC, strerror(spawnRC)];
        return spawnRC;
    }

    NSMutableData *data = [NSMutableData data];
    char buf[512];
    ssize_t n = 0;
    while ((n = read(outPipe[0], buf, sizeof(buf))) > 0) {
        [data appendBytes:buf length:(NSUInteger)n];
    }
    close(outPipe[0]);

    int status = 0;
    waitpid(pid, &status, 0);

    NSString *outStr = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    if (output) {
        *output = [outStr stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }

    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    return -1;
}

@end
