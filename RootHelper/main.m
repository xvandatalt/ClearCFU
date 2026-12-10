#import <Foundation/Foundation.h>
#import <signal.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <sys/sysctl.h>
#import <unistd.h>

static int killProcessesByName(const char *targetName, int sig) {
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0 || size == 0) {
        return 0;
    }

    struct kinfo_proc *procs = (struct kinfo_proc *)malloc(size);
    if (!procs) return 0;

    int killed = 0;
    if (sysctl(mib, 4, procs, &size, NULL, 0) == 0) {
        size_t count = size / sizeof(struct kinfo_proc);
        pid_t selfPid = getpid();
        for (size_t i = 0; i < count; i++) {
            pid_t pid = procs[i].kp_proc.p_pid;
            if (pid <= 1 || pid == selfPid) continue;
            if (strcmp(procs[i].kp_proc.p_comm, targetName) == 0) {
                if (kill(pid, sig) == 0) {
                    killed++;
                    printf("Signaled %s (pid %d)\n", targetName, pid);
                }
            }
        }
    }

    free(procs);
    return killed;
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        if (argc < 2) {
            fprintf(stderr, "Usage: RootHelper <restart-followup|restart-prefs|respring>\n");
            return 1;
        }

        const char *cmd = argv[1];
        if (strcmp(cmd, "restart-followup") == 0) {
            int k1 = killProcessesByName("followupd", SIGTERM);
            int k2 = killProcessesByName("Preferences", SIGTERM);
            printf("Done (followupd: %d, Preferences: %d)\n", k1, k2);
            return 0;
        } else if (strcmp(cmd, "restart-prefs") == 0) {
            int k1 = killProcessesByName("cfprefsd", SIGTERM);
            int k2 = killProcessesByName("Preferences", SIGTERM);
            printf("Done (cfprefsd: %d, Preferences: %d)\n", k1, k2);
            return 0;
        } else if (strcmp(cmd, "respring") == 0) {
            int k1 = killProcessesByName("SpringBoard", SIGTERM);
            if (k1 == 0) {
                killProcessesByName("backboardd", SIGTERM);
            }
            printf("Respring triggered.\n");
            return 0;
        } else {
            fprintf(stderr, "Unknown action: %s\n", cmd);
            return 2;
        }
    }
}
