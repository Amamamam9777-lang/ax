//
//  KExt.h — kernel side of the external reader.
//
//  After Terminus gives us kernel read/write we use it once to:
//    1. find our own proc/task in the kernel (allproc walk)
//    2. find our own task port's `ipc_port` through the ipc space table
//    3. build a *fake task port*: an ordinary mach port whose kobject is
//       swapped to the game's task
//
//  From that moment plain `vm_read_overwrite()` on that port name reads the
//  game's memory from user space at native speed — no kernel r/w needed per
//  read, and the game's data is never touched (read only).
//

#import <Foundation/Foundation.h>
#include <stdint.h>
#include <stdbool.h>
#include <sys/types.h>

NS_ASSUME_NONNULL_BEGIN

@interface KExt : NSObject

@property (nonatomic, readonly) BOOL kernelReady;     // krw session alive
@property (nonatomic, readonly) BOOL taskPortReady;   // fake port armed
@property (nonatomic, readonly) uint64_t selfProc;
@property (nonatomic, readonly) uint64_t selfTask;
@property (nonatomic, readonly) uint64_t targetTask;
@property (nonatomic, readonly) pid_t targetPid;
@property (nonatomic, readonly) uint32_t fakePortName;
@property (nonatomic, copy, readonly) NSString *status;
@property (nonatomic, copy, readonly) NSArray<NSDictionary *> *cachedProcs;

// Walk allproc via kernel r/w, return [{pid, name}, ...]. Caches the result
// so it survives after krw_deinit.
- (NSArray<NSDictionary *> *)enumerateAllProcs;

+ (instancetype)shared;

// Call while a Terminus krw session is active (krw_init == KRWStatusOK).
// Finds our proc/task and prepares the fake task port object.
- (BOOL)prepare;

// Copy the fake port's kobject to `task` (the game's task). Needs a live krw.
- (BOOL)armForTask:(uint64_t)task;

// Arm the fake task port for a pid. Works without a live krw session when
// this is the pid that was already armed during the exploit run.
- (BOOL)armForPid:(pid_t)pid;

// Restores the fake port's kobject to our own task.
- (void)disarm;

// Walk allproc and return the kernel proc address for `pid` (0 if not found).
- (uint64_t)procForPid:(pid_t)pid;

// Kernel task pointer for a proc (proc -> proc_ro -> pr_task, with fallback probe).
- (uint64_t)taskForProc:(uint64_t)proc;

// Kernel memory read (needs an active krw session).
- (BOOL)kernelRead:(uint64_t)kaddr into:(void *)buf length:(size_t)len;

// User memory read of the attached process through the fake task port.
- (BOOL)read:(uint64_t)addr into:(void *)buf length:(size_t)len;

// Read a NUL-terminated process name (from proc->p_name).
- (NSString *)nameForProc:(uint64_t)proc;

@end

NS_ASSUME_NONNULL_END
