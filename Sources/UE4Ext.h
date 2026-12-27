//
//  UE4Ext.h — external UE4 reader for PUBG Mobile iOS (4.7).
//
//  All game state is read through the fake task port (KExt) — the game's
//  memory is only ever read, never written.
//
//  Field offsets come from the 4.7 dump (FullDump47.hpp / script47.json).
//  Binary offsets (GUObjectArray, GNames getter) are per-build and exposed
//  in the menu; defaults are the 4.7 com.tencent.ig values.
//

#import <Foundation/Foundation.h>
#include <stdint.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct { float x, y, z; } HVec3;
typedef struct { float pitch, yaw, roll; } HRot;

typedef struct {
    uint64_t actor;
    uint64_t playerState;
    HVec3 position;        // feet / root
    HVec3 head;            // head bone if available, else position + 175
    float health;
    float healthMax;
    float distance;        // meters
    int teamId;
    int isLocal;
    char name[64];
    float boneX[20];
    float boneY[20];
    uint8_t boneOk[20];
    int boneTotal;
} HPlayer;

typedef struct {
    HVec3 loc;
    HRot rot;
    float fov;
} HCamera;

@interface UE4Ext : NSObject

@property (nonatomic, readonly) BOOL attached;
@property (nonatomic, readonly) pid_t gamePid;
@property (nonatomic, copy, readonly) NSString *gameName;
@property (nonatomic, readonly) uint64_t baseAddress;
@property (nonatomic, readonly) uint64_t world;
@property (nonatomic, readonly) uint64_t localController;
@property (nonatomic, readonly) uint64_t localPawn;
@property (nonatomic, readonly) int localTeam;
@property (nonatomic, readonly) uint64_t gobjectsAddr;
@property (nonatomic, readonly) uint64_t objectCount;
@property (nonatomic, readonly) uint64_t guobjectArray;

// Binary offsets (editable in the menu).
@property (nonatomic, assign) uint64_t offGUObjectArray;
@property (nonatomic, assign) uint64_t offGNamesGetter;

+ (instancetype)shared;

// Running processes (pid + name) via KERN_PROC_ALL sysctl.
+ (NSArray<NSDictionary *> *)processList;

// Attach the fake task port to `pid` and resolve module base + GObjects/GNames.
- (BOOL)attachToPid:(pid_t)pid error:(NSString * _Nullable * _Nullable)err;

// Refresh UWorld / local controller from the cached UEngine index.
- (BOOL)refreshWorld;

// Camera from PlayerCameraManager->CameraCache.POV.
- (BOOL)readCamera:(HCamera *)outCam;

// Player list (GameState->PlayerArray -> PawnPrivate).
- (int)readPlayers:(HPlayer *)out max:(int)max size:(CGSize)size;

// World -> screen. Returns 1 when the point is in front of the camera.
- (int)project:(HVec3)world out:(float *)sx sy:(float *)sy
          size:(CGSize)size camera:(HCamera)cam;

@end

NS_ASSUME_NONNULL_END
