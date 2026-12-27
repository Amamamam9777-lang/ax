//
//  UE4Ext.mm — external UE4 reader (PUBG Mobile iOS 4.7).
//

#import "UE4Ext.h"
#import "KExt.h"

#import <mach/mach.h>
#import <mach/task_info.h>
#import <sys/sysctl.h>
#include <string.h>
#include <math.h>

// ---------------------------------------------------------------------------
// Game build offsets (4.7 / script47 + FullDump47.hpp)

#define O_PROC_PID          0x60
#define O_UOBJECT_CLASS     0x10
#define O_UOBJECT_NAME      0x18

#define O_WORLD_NETDRIVER   0x38
#define O_WORLD_GAMESTATE   0x428
#define O_WORLD_OWNING_GI   0x470

#define O_NETDRIVER_SERVER  0x78
#define O_NETCONN_PC        0x30

#define O_GI_LOCALPLAYERS   0x48
#define O_LP_PLAYERCTRL     0x30

#define O_PC_PAWN           0x4b8
#define O_PC_ACKPAWN        0x528
#define O_PC_STATE          0x4d0
#define O_PC_CAMERAMGR      0x548

#define O_CAMMGR_CACHE      0x520
#define O_CCE_POV           0x10
#define O_POV_LOC           0x00
#define O_POV_ROT           0x18
#define O_POV_FOV           0x24

#define O_GS_PLAYERARRAY    0x4c8
#define O_PS_NAME           0x4b8
#define O_PS_PAWNPRIVATE    0x528

#define O_ACTOR_ROOT        0x208
#define O_SCENE_RELLOC      0x1e4

#define O_CHAR_MESH         0x510
#define O_CHAR_HEALTH       0xe70
#define O_CHAR_HEALTHMAX    0xe74
#define O_CHAR_PLAYERNAME   0x960
#define O_CHAR_TEAMID       0x9a8

#define O_MESH_SKELMESH     0xa20
#define O_MESH_BONETRANS    0xce0
#define O_MESH_COMP2WORLD   0x208

#define O_SKEL_BONETREE     0x30
#define O_ENGINE_GAMEVP     0x810

static const char *kSkeletonBones[] = {
    "Head", "neck_01", "spine_03", "spine_01", "pelvis",
    "upperarm_l", "lowerarm_l", "hand_l",
    "upperarm_r", "lowerarm_r", "hand_r",
    "thigh_l", "calf_l", "foot_l",
    "thigh_r", "calf_r", "foot_r",
};
#define kSkeletonBoneCount 17

static inline BOOL okptr(uint64_t p) {
    return p >= 0x100000000ULL && p < 0x10000000000ULL && (p & 7ULL) == 0;
}

typedef struct {
    uint64_t skel;
    int idx[kSkeletonBoneCount];
    int valid;
} HBoneCacheEntry;

@interface UE4Ext () {
    uint64_t _gnamesAddress;
    uint64_t _objects;
    int32_t _maxElements;
    int32_t _numElements;
    int _engineIndex;
    HBoneCacheEntry _boneCache[16];
    int _boneCacheCount;
}
@property (nonatomic, readwrite) BOOL attached;
@property (nonatomic, assign) pid_t gamePid;
@property (nonatomic, copy) NSString *gameName;
@property (nonatomic, assign) uint64_t baseAddress;
@property (nonatomic, assign) uint64_t world;
@property (nonatomic, assign) uint64_t localController;
@property (nonatomic, assign) uint64_t localPawn;
@property (nonatomic, assign) int localTeam;
@property (nonatomic, assign) uint64_t guobjectArray;
@property (nonatomic, assign) uint64_t objectCount;
@property (nonatomic, assign) uint64_t gobjectsAddr;
@end

@implementation UE4Ext

+ (instancetype)shared {
    static UE4Ext *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [UE4Ext new];
        s.offGUObjectArray = 0x10AEEA7E8ULL;   // com.tencent.ig 4.7
        s.offGNamesGetter = 0x105487F70ULL;
    });
    return s;
}

// MARK: - process list

+ (NSArray<NSDictionary *> *)processList {
    NSMutableArray *out = [NSMutableArray array];
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0 || !size) return out;
    struct kinfo_proc *procs = (struct kinfo_proc *)malloc(size);
    if (!procs) return out;
    if (sysctl(mib, 4, procs, &size, NULL, 0) != 0) { free(procs); return out; }
    size_t count = size / sizeof(struct kinfo_proc);
    for (size_t i = 0; i < count; i++) {
        pid_t pid = procs[i].kp_proc.p_pid;
        if (pid <= 1) continue;
        char name[32] = {0};
        strncpy(name, procs[i].kp_proc.p_comm, sizeof name - 1);
        if (!name[0]) continue;
        [out addObject:@{@"pid": @(pid),
                         @"name": [NSString stringWithUTF8String:name] ?: @""}];
    }
    free(procs);
    return out;
}

// MARK: - read helpers (game memory)

- (BOOL)r:(uint64_t)addr into:(void *)buf len:(size_t)len {
    return [[KExt shared] read:addr into:buf length:len];
}

- (uint64_t)r64:(uint64_t)a {
    uint64_t v = 0;
    if (![self r:a into:&v len:8]) return 0;
    return v;
}

- (uint32_t)r32:(uint64_t)a {
    uint32_t v = 0;
    [self r:a into:&v len:4];
    return v;
}

- (float)rf:(uint64_t)a {
    float v = 0;
    [self r:a into:&v len:4];
    return v;
}

- (HVec3)rv3:(uint64_t)a {
    HVec3 v = {0, 0, 0};
    [self r:a into:&v len:12];
    return v;
}

// UE4 FString (UTF-16) -> UTF-8 C buffer.
- (void)readFString:(uint64_t)addr out:(char *)dst max:(int)max {
    if (!dst || max < 2) return;
    dst[0] = 0;
    uint64_t dataPtr = [self r64:addr];
    int32_t count = (int32_t)[self r32:addr + 8];
    if (!okptr(dataPtr) || count <= 0 || count > 128) return;
    uint16_t wbuf[128] = {0};
    size_t bytes = (size_t)count * 2;
    if (bytes > sizeof wbuf) bytes = sizeof wbuf;
    if (![self r:dataPtr into:wbuf len:bytes]) return;
    int n = (int)(bytes / 2);
    if (n > 0 && wbuf[n - 1] == 0) n--;
    int j = 0;
    for (int i = 0; i < n && j < max - 1; i++) {
        uint16_t c = wbuf[i];
        if (c < 0x80) dst[j++] = (char)c;
        else if (c < 0x800) {
            if (j + 2 >= max) break;
            dst[j++] = (char)(0xC0 | (c >> 6));
            dst[j++] = (char)(0x80 | (c & 0x3F));
        } else {
            if (j + 3 >= max) break;
            dst[j++] = (char)(0xE0 | (c >> 12));
            dst[j++] = (char)(0x80 | ((c >> 6) & 0x3F));
            dst[j++] = (char)(0x80 | (c & 0x3F));
        }
    }
    dst[j] = 0;
}

// MARK: - dyld / module base

- (uint64_t)mainImageBaseWithError:(NSString **)err {
    struct task_dyld_info di;
    mach_msg_type_number_t cnt = TASK_DYLD_INFO_COUNT;
    kern_return_t kr = task_info([KExt shared].fakePortName, TASK_DYLD_INFO,
                                 (task_info_t)&di, &cnt);
    if (kr != KERN_SUCCESS) {
        if (err) *err = [NSString stringWithFormat:@"task_info(DYLD) failed 0x%x", kr];
        return 0;
    }
    uint64_t aii = di.all_image_info_addr;
    if (!okptr(aii)) { if (err) *err = @"bad dyld all_image_info"; return 0; }
    // dyld_all_image_infos: uint32 version; uint32 infoArrayCount; infoArray @ +8
    uint32_t count = [self r32:aii + 4];
    uint64_t infoArray = [self r64:aii + 8];
    if (!okptr(infoArray) || count == 0 || count > 2048) {
        if (err) *err = @"bad dyld image array";
        return 0;
    }
    uint64_t best = 0;
    for (uint32_t i = 0; i < count; i++) {
        // dyld_image_info { imageLoadAddress; imageFilePath; imageFileModDate; }
        uint64_t base = [self r64:infoArray + i * 24];
        uint64_t pathPtr = [self r64:infoArray + i * 24 + 8];
        if (!okptr(base) || !okptr(pathPtr)) continue;
        char path[256] = {0};
        if (![self r:pathPtr into:path len:255]) continue;
        NSString *p = @(path);
        if ([p containsString:@"/.app/"] && !best) best = base;
    }
    if (!best && err) *err = @"main image not found in dyld images";
    return best;
}

// Decode `adrp xN, page; ldr x0, [xN, #imm]` at `fn` -> address of a global.
- (uint64_t)globalFromGetter:(uint64_t)fn {
    uint32_t insn[4] = {0};
    if (![self r:fn into:insn len:16]) return 0;
    for (int i = 0; i < 3; i++) {
        uint32_t w = insn[i];
        if ((w & 0x9F000000U) == 0x90000000U) {      // ADRP
            uint64_t immlo = (w >> 29) & 3;
            uint64_t immhi = (w >> 5) & 0x7FFFF;
            int64_t imm = (int64_t)((immhi << 2) | immlo);
            if (imm & (1 << 20)) imm |= ~((1 << 21) - 1);
            uint64_t page = (fn + (uint64_t)i * 4) & ~0xFFFULL;
            uint64_t target = page + (uint64_t)(imm << 12);
            uint32_t nx = insn[i + 1];
            uint32_t rn = (nx >> 5) & 31;
            if ((nx & 0xBFC00000U) == 0xB9400000U || (nx & 0xFFC00000U) == 0xF9400000U) {
                uint64_t scale = ((nx >> 30) & 1) ? 8 : 4;
                uint64_t off = ((nx >> 10) & 0xFFF) * scale;
                if (rn == (w & 31)) return target + off;
            }
        }
        if ((w & 0xFFFFFC1FU) == 0xD65F0000U) break; // RET (any Xn)
    }
    return 0;
}

// MARK: - attach

- (BOOL)attachToPid:(pid_t)pid error:(NSString **)err {
    KExt *kext = [KExt shared];
    if (!kext.taskPortReady) {
        if (err) *err = @"kernel port not prepared";
        return NO;
    }
    if (![kext armForPid:pid]) {
        if (err) *err = [NSString stringWithFormat:@"port not armed for pid %d (%@)",
                         pid, kext.status];
        return NO;
    }
    self.gamePid = pid;
    self.gameName = [kext nameForProc:[kext procForPid:pid]];

    uint64_t base = [self mainImageBaseWithError:err];
    if (!base) return NO;
    self.baseAddress = base;

    uint64_t gobjRef = base + self.offGUObjectArray;
    uint64_t fuobj = [self r64:gobjRef];
    if (!okptr(fuobj)) {
        if (err) *err = [NSString stringWithFormat:@"GUObjectArray invalid (0x%llx)", fuobj];
        return NO;
    }
    self.guobjectArray = fuobj;
    self.gobjectsAddr = gobjRef;
    uint64_t objs = [self r64:fuobj + 0x10];
    int32_t maxE = (int32_t)[self r32:fuobj + 0x18];
    int32_t numE = (int32_t)[self r32:fuobj + 0x1c];
    if (!okptr(objs) || numE <= 0 || numE > 4000000) {
        if (err) *err = [NSString stringWithFormat:@"obj array invalid (num=%d)", numE];
        return NO;
    }
    _objects = objs;
    _maxElements = maxE;
    _numElements = numE;
    self.objectCount = (uint64_t)numE;

    uint64_t gnGlobal = [self globalFromGetter:base + self.offGNamesGetter];
    if (gnGlobal) _gnamesAddress = gnGlobal;

    self.attached = YES;
    _engineIndex = -1;
    _boneCacheCount = 0;
    return YES;
}

// MARK: - GNames

- (const char *)nameForFNameIndex:(int32_t)index {
    if (!_gnamesAddress || index <= 0) return NULL;
    // TStaticIndirectArrayThreadSafeRead<FNameEntry, 2M, 16384>:
    //   +0x000 FNameEntry *Chunks[128]
    //   +0x400 int32 NumElements
    uint64_t base = 0;
    if (![self r:_gnamesAddress into:&base len:8]) return NULL;
    if (!okptr(base)) return NULL;
    int32_t numElements = (int32_t)[self r32:base + 0x400];
    if (index >= numElements) return NULL;
    int32_t chunkIdx = index / 16384;
    int32_t within = index % 16384;
    if (chunkIdx < 0 || chunkIdx >= 128) return NULL;
    uint64_t chunk = [self r64:base + (uint64_t)chunkIdx * 8];
    if (!okptr(chunk)) return NULL;
    uint64_t entry = [self r64:chunk + (uint64_t)within * 8];
    if (!okptr(entry)) return NULL;
    static char buf[256];
    memset(buf, 0, sizeof buf);
    [self r:entry + 0x0c into:buf len:200];
    return buf;
}

// MARK: - world / engine

- (BOOL)refreshWorld {
    if (!self.attached) return NO;
    if (_engineIndex >= 0) {
        uint64_t obj = [self r64:_objects + (uint64_t)_engineIndex * 0x18];
        if (okptr(obj)) {
            uint64_t gv = [self r64:obj + O_ENGINE_GAMEVP];
            if (okptr(gv)) {
                uint64_t w = [self r64:gv + 0x78];
                if (okptr(w)) { self.world = w; return [self resolveLocal]; }
            }
        }
    }
    // Walk the object array looking for the object whose class is "Engine".
    // FUObjectItem is 0x18 bytes: { UObject *; int Flags; int ClusterIndex;
    // int SerialNumber; }; UObject.ClassPrivate @0x10, FName index @0x18.
    // Class pointers are cached so each class is resolved through GNames once.
    static uint64_t classCache[512];
    static BOOL classIsEngine[512];
    static int classCacheN = 0;

    for (int i = 0; i < _numElements; i++) {
        uint64_t obj = [self r64:_objects + (uint64_t)i * 0x18];
        if (!okptr(obj)) continue;
        uint64_t cls = [self r64:obj + O_UOBJECT_CLASS];
        if (!okptr(cls)) continue;

        BOOL isEngine = NO;
        int found = -1;
        for (int c = 0; c < classCacheN; c++) {
            if (classCache[c] == cls) { found = c; break; }
        }
        if (found >= 0) {
            isEngine = classIsEngine[found];
        } else {
            int32_t ni = (int32_t)[self r32:cls + O_UOBJECT_NAME];
            const char *nm = [self nameForFNameIndex:ni];
            isEngine = (nm && strcmp(nm, "Engine") == 0);
            if (classCacheN < 512) {
                classCache[classCacheN] = cls;
                classIsEngine[classCacheN] = isEngine;
                classCacheN++;
            }
        }
        if (!isEngine) continue;

        _engineIndex = i;
        uint64_t gv = [self r64:obj + O_ENGINE_GAMEVP];
        if (okptr(gv)) {
            uint64_t w = [self r64:gv + 0x78];
            if (okptr(w)) { self.world = w; return [self resolveLocal]; }
        }
    }
    return NO;
}

- (BOOL)resolveLocal {
    if (!okptr(self.world)) return NO;
    uint64_t gi = [self r64:self.world + O_WORLD_OWNING_GI];
    if (okptr(gi)) {
        uint64_t lpArr = [self r64:gi + O_GI_LOCALPLAYERS];
        int32_t n = (int32_t)[self r32:gi + O_GI_LOCALPLAYERS + 8];
        if (okptr(lpArr) && n > 0) {
            uint64_t lp = [self r64:lpArr];
            if (okptr(lp)) {
                uint64_t pc = [self r64:lp + O_LP_PLAYERCTRL];
                if (okptr(pc)) self.localController = pc;
            }
        }
    }
    if (!okptr(self.localController)) {
        uint64_t nd = [self r64:self.world + O_WORLD_NETDRIVER];
        if (okptr(nd)) {
            uint64_t sc = [self r64:nd + O_NETDRIVER_SERVER];
            if (okptr(sc)) {
                uint64_t pc = [self r64:sc + O_NETCONN_PC];
                if (okptr(pc)) self.localController = pc;
            }
        }
    }
    if (okptr(self.localController)) {
        uint64_t pawn = [self r64:self.localController + O_PC_PAWN];
        if (!okptr(pawn)) pawn = [self r64:self.localController + O_PC_ACKPAWN];
        if (okptr(pawn)) {
            self.localPawn = pawn;
            self.localTeam = (int)[self r32:pawn + O_CHAR_TEAMID];
        }
    }
    return YES;
}

// MARK: - camera

- (BOOL)readCamera:(HCamera *)outCam {
    if (!outCam || !okptr(self.localController)) return NO;
    uint64_t mgr = [self r64:self.localController + O_PC_CAMERAMGR];
    if (!okptr(mgr)) return NO;
    uint64_t pov = mgr + O_CAMMGR_CACHE + O_CCE_POV;
    HVec3 loc = [self rv3:pov + O_POV_LOC];
    HRot rot = {0, 0, 0};
    [self r:pov + O_POV_ROT into:&rot len:12];
    float fov = [self rf:pov + O_POV_FOV];
    if (fov < 10.f || fov > 170.f) fov = 90.f;
    outCam->loc = loc;
    outCam->rot = rot;
    outCam->fov = fov;
    return YES;
}

// MARK: - projection

- (int)project:(HVec3)w out:(float *)sx sy:(float *)sy
          size:(CGSize)size camera:(HCamera)cam {
    double P = cam.rot.pitch * M_PI / 180.0;
    double Y = cam.rot.yaw * M_PI / 180.0;

    double cp = cos(P), sp = sin(P), cy = cos(Y), sy_ = sin(Y);
    // UE4: X forward, Y right, Z up
    double fx = cp * cy, fy = cp * sy_, fz = sp;
    double rx = -sy_, ry = cy, rz = 0.0;
    double ux = -sp * cy, uy = -sp * sy_, uz = cp;

    double dx = (double)w.x - cam.loc.x;
    double dy = (double)w.y - cam.loc.y;
    double dz = (double)w.z - cam.loc.z;

    double x = dx * fx + dy * fy + dz * fz;   // depth
    double y = dx * rx + dy * ry + dz * rz;   // right
    double z = dx * ux + dy * uy + dz * uz;   // up

    if (x <= 1.0) return 0;

    double tanH = tan(cam.fov * M_PI / 360.0);
    double tanV = tanH * (size.height / size.width);

    double ndcX = (y / x) / tanH;
    double ndcY = (z / x) / tanV;

    *sx = (float)((1.0 + ndcX) * 0.5 * size.width);
    *sy = (float)((1.0 - ndcY) * 0.5 * size.height);
    return 1;
}

// MARK: - skeleton

- (void)resolveBoneIndicesForSkeleton:(uint64_t)skel out:(int *)indices valid:(BOOL *)valid {
    for (int i = 0; i < _boneCacheCount; i++) {
        if (_boneCache[i].skel == skel) {
            memcpy(indices, _boneCache[i].idx, sizeof(int) * kSkeletonBoneCount);
            *valid = _boneCache[i].valid != 0;
            return;
        }
    }
    for (int i = 0; i < kSkeletonBoneCount; i++) indices[i] = -1;
    *valid = NO;

    uint64_t boneTree = [self r64:skel + O_SKEL_BONETREE];
    int32_t bn = (int32_t)[self r32:skel + O_SKEL_BONETREE + 8];
    if (okptr(boneTree) && bn > 0 && bn < 1024) {
        // FBoneNode { FName Name (8); int ParentIndex; ... } -> 0x10 stride
        for (int b = 0; b < bn; b++) {
            int32_t ni = (int32_t)[self r32:boneTree + (uint64_t)b * 0x10];
            const char *nm = [self nameForFNameIndex:ni];
            if (!nm || !nm[0]) continue;
            for (int k = 0; k < kSkeletonBoneCount; k++) {
                if (indices[k] < 0 && strcmp(nm, kSkeletonBones[k]) == 0) indices[k] = b;
            }
        }
        *valid = YES;
    }
    if (_boneCacheCount < 16) {
        _boneCache[_boneCacheCount].skel = skel;
        memcpy(_boneCache[_boneCacheCount].idx, indices, sizeof(int) * kSkeletonBoneCount);
        _boneCache[_boneCacheCount].valid = *valid;
        _boneCacheCount++;
    }
}

- (void)readSkeletonForPlayer:(HPlayer *)p worldCam:(HCamera)cam size:(CGSize)size {
    p->boneTotal = kSkeletonBoneCount;
    for (int k = 0; k < kSkeletonBoneCount; k++) p->boneOk[k] = 0;

    uint64_t mesh = [self r64:p->actor + O_CHAR_MESH];
    if (!okptr(mesh)) return;

    // ComponentToWorld: FQuat Rotation @0x00, FVector Translation @0x10
    struct { float qx, qy, qz, qw; float tx, ty, tz, tw; float sx_, sy_, sz_, sw; } c2w;
    memset(&c2w, 0, sizeof c2w);
    if (![self r:mesh + O_MESH_COMP2WORLD into:&c2w len:0x2c]) return;

    uint64_t arr = [self r64:mesh + O_MESH_BONETRANS];
    int32_t cnt = (int32_t)[self r32:mesh + O_MESH_BONETRANS + 8];
    if (!okptr(arr) || cnt <= 0 || cnt > 400) return;

    int indices[kSkeletonBoneCount];
    BOOL valid = NO;
    for (int i = 0; i < kSkeletonBoneCount; i++) indices[i] = -1;
    uint64_t skelMesh = [self r64:mesh + O_MESH_SKELMESH];
    if (okptr(skelMesh)) {
        uint64_t skel = [self r64:skelMesh + 0x48];   // USkeletalMesh->Skeleton
        if (okptr(skel)) [self resolveBoneIndicesForSkeleton:skel out:indices valid:&valid];
    }

    for (int k = 0; k < kSkeletonBoneCount; k++) {
        int idx = indices[k];
        if (idx < 0 || idx >= cnt) continue;
        float t[3] = {0, 0, 0};
        if (![self r:arr + (uint64_t)idx * 0x30 + 0x10 into:t len:12]) continue;

        // rotate component-space translation by ComponentToWorld quaternion
        float qx = c2w.qx, qy = c2w.qy, qz = c2w.qz, qw = c2w.qw;
        float vx = t[0], vy = t[1], vz = t[2];
        float ix =  qw * vx + qy * vz - qz * vy;
        float iy =  qw * vy + qz * vx - qx * vz;
        float iz =  qw * vz + qx * vy - qy * vx;
        float iw = -qx * vx - qy * vy - qz * vz;
        float rx = ix * qw + iw * -qx + iy * -qz - iz * -qy;
        float ry = iy * qw + iw * -qy + iz * -qx - ix * -qz;
        float rz = iz * qw + iw * -qz + ix * -qy - iy * -qx;
        HVec3 wpos = {rx + c2w.tx, ry + c2w.ty, rz + c2w.tz};

        if (k == 0) p->head = wpos;   // "Head"

        if (size.width > 0 && size.height > 0) {
            float sx = 0, sy = 0;
            if ([self project:wpos out:&sx sy:&sy size:size camera:cam]) {
                p->boneX[k] = sx;
                p->boneY[k] = sy;
                p->boneOk[k] = 1;
            }
        }
    }
}

// MARK: - players

- (int)readPlayers:(HPlayer *)out max:(int)max size:(CGSize)size {
    if (!okptr(self.world) || max <= 0) return 0;
    uint64_t gs = [self r64:self.world + O_WORLD_GAMESTATE];
    if (!okptr(gs)) return 0;
    uint64_t arr = [self r64:gs + O_GS_PLAYERARRAY];
    int32_t n = (int32_t)[self r32:gs + O_GS_PLAYERARRAY + 8];
    if (!okptr(arr) || n <= 0 || n > 200) return 0;

    HCamera cam;
    memset(&cam, 0, sizeof cam);
    [self readCamera:&cam];
    HVec3 camLoc = cam.loc;
    int count = 0;

    for (int i = 0; i < n && count < max; i++) {
        uint64_t ps = [self r64:arr + (uint64_t)i * 8];
        if (!okptr(ps)) continue;
        uint64_t pawn = [self r64:ps + O_PS_PAWNPRIVATE];
        if (!okptr(pawn)) continue;

        HPlayer *p = &out[count];
        memset(p, 0, sizeof *p);
        p->actor = pawn;
        p->playerState = ps;

        uint64_t root = [self r64:pawn + O_ACTOR_ROOT];
        if (okptr(root)) p->position = [self rv3:root + O_SCENE_RELLOC];
        else p->position = [self rv3:pawn + O_SCENE_RELLOC];

        p->health = [self rf:pawn + O_CHAR_HEALTH];
        p->healthMax = [self rf:pawn + O_CHAR_HEALTHMAX];
        if (p->healthMax <= 0) p->healthMax = 100.f;
        p->teamId = (int)[self r32:pawn + O_CHAR_TEAMID];
        [self readFString:pawn + O_CHAR_PLAYERNAME out:p->name max:sizeof p->name];
        if (!p->name[0]) [self readFString:ps + O_PS_NAME out:p->name max:sizeof p->name];

        p->isLocal = (pawn == self.localPawn) ? 1 : 0;

        double dx = p->position.x - camLoc.x;
        double dy = p->position.y - camLoc.y;
        double dz = p->position.z - camLoc.z;
        p->distance = (float)(sqrt(dx*dx + dy*dy + dz*dz) / 100.0);

        p->head = (HVec3){p->position.x, p->position.y, p->position.z + 175.f};
        [self readSkeletonForPlayer:p worldCam:cam size:size];
        count++;
    }
    return count;
}

@end
