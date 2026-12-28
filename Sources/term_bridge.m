//
//  term_bridge.m — entry point that terminus_bridge calls while the krw
//  session is alive (krw_init == KRWStatusOK, before krw_deinit).
//
//  We resolve our own proc/task, build the fake task port and point it at
//  the game's task. After krw_deinit the port keeps working, so all later
//  game reads go through plain vm_read_overwrite().
//

#import <Foundation/Foundation.h>
#include <stdint.h>

#import "KExt.h"

volatile pid_t gPendingTargetPid = 0;
volatile int gHookResult = 0;

void terminus_session_hook(void) {
    @autoreleasepool {
        KExt *k = [KExt shared];
        if (![k prepare]) {
            NSLog(@"[HMOOD] KExt prepare failed: %@", k.status);
            gHookResult = -1;
            return;
        }
        NSArray *procs = [k enumerateAllProcs];
        NSLog(@"[HMOOD] kernel procs: %lu", (unsigned long)procs.count);

        pid_t pid = gPendingTargetPid;
        if (pid > 1) {
            BOOL ok = [k armForPid:pid];
            NSLog(@"[HMOOD] arm game pid %d -> %d (%@)", pid, ok, k.status);
            gHookResult = ok ? 1 : -2;
        } else {
            gHookResult = 0;
        }
    }
}