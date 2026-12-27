//
//  MenuController.mm — ImGui (Metal) menu + ESP overlay drawing.
//

#import "MenuController.h"
#import "UE4Ext.h"
#import "KExt.h"

#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "imgui.h"
#include "imgui_impl_metal.h"

@interface HMMetalView : MTKView
@end

@interface MenuController () <MTKViewDelegate>
@property (nonatomic, strong) MTKView *mtk;
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> queue;
@property (nonatomic, assign) bool espOn, box, health, name, dist, team, bones, line, enemyOnly;
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic, assign) int playerCount;
@property (nonatomic, assign) CFTimeInterval lastFrame;
@property (nonatomic, assign) float fps;
@property (nonatomic, assign) bool offsetsLoaded;
@end

@implementation MenuController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.02 green:0.02 blue:0.03 alpha:1.0];
    _espOn = true;
    _box = true; _health = true; _name = true; _dist = true;
    _team = false; _bones = true; _line = false; _enemyOnly = false;

    _device = MTLCreateSystemDefaultDevice();
    _queue = [_device newCommandQueue];

    HMMetalView *mv = [[HMMetalView alloc] initWithFrame:self.view.bounds device:_device];
    mv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    mv.delegate = self;
    mv.clearColor = MTLClearColorMake(0.02, 0.02, 0.03, 1.0);
    mv.colorPixelFormat = MTLPixelFormatBGRA8Unorm;
    mv.framebufferOnly = YES;
    mv.preferredFramesPerSecond = 60;
    mv.multipleTouchEnabled = NO;
    mv.userInteractionEnabled = YES;
    [self.view addSubview:mv];
    _mtk = mv;

    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGui::StyleColorsDark();
    ImGuiIO &io = ImGui::GetIO();
    io.IniFilename = NULL;
    ImGui_ImplMetal_Init(_device);

    ImGuiStyle &st = ImGui::GetStyle();
    st.WindowRounding = 8.0f;
    st.FrameRounding = 4.0f;
    st.Colors[ImGuiCol_WindowBg] = ImVec4(0.07f, 0.08f, 0.11f, 0.94f);
    st.Colors[ImGuiCol_Button] = ImVec4(0.16f, 0.30f, 0.45f, 1.0f);
    st.Colors[ImGuiCol_Header] = ImVec4(0.16f, 0.35f, 0.55f, 1.0f);

    _tick = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) {
        UE4Ext *u = [UE4Ext shared];
        if (u.attached) [u refreshWorld];
    }];
    _lastFrame = CACurrentMediaTime();
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_tick invalidate];
    _tick = nil;
}

#pragma mark - MTKViewDelegate

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size {}

- (void)drawInMTKView:(MTKView *)view {
    @autoreleasepool {
        CFTimeInterval now = CACurrentMediaTime();
        float dt = (float)(now - _lastFrame);
        _lastFrame = now;
        if (dt > 0) _fps = _fps * 0.9f + (1.0f / dt) * 0.1f;

        ImGuiIO &io = ImGui::GetIO();
        io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
        CGFloat scale = view.window.screen.nativeScale ?: 1.0;
        io.DisplayFramebufferScale = ImVec2(scale, scale);
        io.DeltaTime = dt > 0 ? dt : 1.0f / 60.0f;

        MTLRenderPassDescriptor *rpd = view.currentRenderPassDescriptor;
        if (!rpd) return;
        id<MTLCommandBuffer> cb = [_queue commandBuffer];
        id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rpd];

        ImGui_ImplMetal_NewFrame(rpd);
        ImGui::NewFrame();

        [self drawESP:io.DisplaySize];
        [self drawMenu:io.DisplaySize];

        ImGui::Render();
        ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), cb, enc);
        [enc endEncoding];
        [cb presentDrawable:view.currentDrawable];
        [cb commit];
    }
}

#pragma mark - ESP

static ImU32 TeamColor(int team, int localTeam, float a) {
    if (team == localTeam) return IM_COL32(120, 220, 255, (int)(a * 255));
    static const ImU32 pal[] = {
        IM_COL32(255, 80, 80, 255), IM_COL32(255, 190, 60, 255),
        IM_COL32(120, 255, 120, 255), IM_COL32(200, 120, 255, 255),
        IM_COL32(255, 120, 220, 255), IM_COL32(90, 220, 255, 255),
    };
    ImU32 c = pal[(team < 0 ? 0 : team) % 6];
    if (a < 1.0f) c = (c & 0x00FFFFFF) | (((ImU32)(a * 255.0f) & 0xFF) << 24);
    return c;
}

// skeleton pairs into the bone table (see kSkeletonBones in UE4Ext.mm)
static const int kPairs[][2] = {
    {0,1},{1,2},{2,3},{3,4},
    {1,5},{5,6},{6,7},
    {1,8},{8,9},{9,10},
    {4,11},{11,12},{12,13},
    {4,14},{14,15},{15,16},
};

- (void)drawESP:(ImVec2)sz {
    if (!_espOn) return;
    UE4Ext *u = [UE4Ext shared];
    if (!u.attached || !u.world) return;

    HCamera cam;
    if (![u readCamera:&cam]) return;

    static HPlayer players[96];
    int n = [u readPlayers:players max:96 size:CGSizeMake(sz.x, sz.y)];
    self.playerCount = n;

    ImDrawList *dl = ImGui::GetBackgroundDrawList();
    for (int i = 0; i < n; i++) {
        HPlayer *p = &players[i];
        if (_enemyOnly && p->teamId == u.localTeam) continue;

        float fx, fy, hx, hy;
        CGSize vsz = CGSizeMake(sz.x, sz.y);
        int okF = [u project:p->position out:&fx sy:&fy size:vsz camera:cam];
        int okH = [u project:p->head out:&hx sy:&hy size:vsz camera:cam];
        if (!okF || !okH) continue;
        if (fx < -400 || fx > sz.x + 400 || fy < -400 || fy > sz.y + 400) continue;

        float top = fminf(hy, fy), bot = fmaxf(hy, fy);
        float h = fmaxf(bot - top, 10.0f);
        float w = h * 0.42f;
        float cx = (hx + fx) * 0.5f;
        float left = cx - w * 0.5f, right = cx + w * 0.5f;

        float alpha = fmaxf(0.25f, fminf(1.0f, 1.0f - (p->distance / 600.0f)));
        ImU32 col = TeamColor(p->teamId, u.localTeam, 1.0f);
        ImU32 boxCol = TeamColor(p->teamId, u.localTeam, alpha);

        if (_line && !p->isLocal) {
            dl->AddLine(ImVec2(sz.x * 0.5f, 0), ImVec2(cx, top), boxCol, 1.0f);
        }
        if (_box) {
            dl->AddRect(ImVec2(left, top), ImVec2(right, bot), boxCol, 0.0f, 0, 1.6f);
            float t = w * 0.25f;
            dl->AddLine(ImVec2(left, top), ImVec2(left + t, top), col, 2.4f);
            dl->AddLine(ImVec2(left, top), ImVec2(left, top + t), col, 2.4f);
            dl->AddLine(ImVec2(right, top), ImVec2(right - t, top), col, 2.4f);
            dl->AddLine(ImVec2(right, top), ImVec2(right, top + t), col, 2.4f);
            dl->AddLine(ImVec2(left, bot), ImVec2(left + t, bot), col, 2.4f);
            dl->AddLine(ImVec2(left, bot), ImVec2(left, bot - t), col, 2.4f);
            dl->AddLine(ImVec2(right, bot), ImVec2(right - t, bot), col, 2.4f);
            dl->AddLine(ImVec2(right, bot), ImVec2(right, bot - t), col, 2.4f);
        }
        if (_health) {
            float ratio = p->healthMax > 0 ? p->health / p->healthMax : 0;
            ratio = fmaxf(0.0f, fminf(1.0f, ratio));
            float bx = left - 6.0f;
            dl->AddRectFilled(ImVec2(bx, top), ImVec2(bx + 3.0f, bot), IM_COL32(0, 0, 0, 170));
            dl->AddRectFilled(ImVec2(bx, bot - h * ratio), ImVec2(bx + 3.0f, bot),
                              IM_COL32(80, 255, 110, 235));
        }
        if (_bones) {
            int total = p->boneTotal;
            int pairs = (int)(sizeof kPairs / sizeof kPairs[0]);
            for (int k = 0; k < pairs; k++) {
                int a = kPairs[k][0], b = kPairs[k][1];
                if (a >= total || b >= total) break;
                if (!p->boneOk[a] || !p->boneOk[b]) continue;
                dl->AddLine(ImVec2(p->boneX[a], p->boneY[a]),
                            ImVec2(p->boneX[b], p->boneY[b]), boxCol, 1.2f);
            }
        }
        char buf[160];
        if (_name && p->name[0]) {
            snprintf(buf, sizeof buf, "%s", p->name);
            ImVec2 ts = ImGui::CalcTextSize(buf);
            dl->AddText(ImVec2(cx - ts.x * 0.5f, top - ts.y - 2), IM_COL32(0, 0, 0, 255), buf);
            dl->AddText(ImVec2(cx - ts.x * 0.5f - 1, top - ts.y - 3), col, buf);
        }
        if (_dist) {
            snprintf(buf, sizeof buf, "%.0fm", p->distance);
            ImVec2 ts = ImGui::CalcTextSize(buf);
            dl->AddText(ImVec2(cx - ts.x * 0.5f, bot + 2), IM_COL32(0, 0, 0, 255), buf);
            dl->AddText(ImVec2(cx - ts.x * 0.5f - 1, bot + 1), IM_COL32(255, 255, 255, 230), buf);
        }
        if (_team) {
            snprintf(buf, sizeof buf, "T%d", p->teamId);
            dl->AddText(ImVec2(right + 4, top), col, buf);
        }
    }
}

#pragma mark - menu

- (void)drawMenu:(ImVec2)sz {
    UE4Ext *u = [UE4Ext shared];
    KExt *k = [KExt shared];

    ImGui::SetNextWindowPos(ImVec2(14, 60), ImGuiCond_FirstUseEver);
    ImGui::SetNextWindowSize(ImVec2(320, 440), ImGuiCond_FirstUseEver);
    if (!ImGui::Begin("HMOOD EXTERNAL")) { ImGui::End(); return; }

    ImGui::TextColored(ImVec4(0.4f, 0.95f, 0.6f, 1), "external / kernel r/w");
    ImGui::Text("pid %d  players %d  fps %.0f", u.gamePid, self.playerCount, self.fps);
    ImGui::Text("world 0x%llx  local 0x%llx", u.world, u.localPawn);
    ImGui::Text("port: %s  %s", k.taskPortReady ? "armed" : "-",
                k.status.UTF8String ?: "");
    ImGui::Separator();

    ImGui::Checkbox("ESP", &_espOn);
    ImGui::Checkbox("Box", &_box);
    ImGui::SameLine();
    ImGui::Checkbox("Health", &_health);
    ImGui::Checkbox("Name", &_name);
    ImGui::SameLine();
    ImGui::Checkbox("Distance", &_dist);
    ImGui::Checkbox("Skeleton", &_bones);
    ImGui::SameLine();
    ImGui::Checkbox("Snapline", &_line);
    ImGui::Checkbox("Team", &_team);
    ImGui::SameLine();
    ImGui::Checkbox("Enemies only", &_enemyOnly);

    ImGui::Separator();
    if (ImGui::CollapsingHeader("Offsets (game 4.7)")) {
        static char bufGO[32], bufGN[32];
        if (!self.offsetsLoaded) {
            snprintf(bufGO, sizeof bufGO, "%llx", u.offGUObjectArray);
            snprintf(bufGN, sizeof bufGN, "%llx", u.offGNamesGetter);
            self.offsetsLoaded = true;
        }
        ImGui::InputText("GUObjectArray", bufGO, sizeof bufGO);
        ImGui::InputText("GNames getter", bufGN, sizeof bufGN);
        if (ImGui::Button("Apply (re-attach)")) {
            u.offGUObjectArray = strtoull(bufGO, NULL, 16);
            u.offGNamesGetter = strtoull(bufGN, NULL, 16);
        }
    }
    if (ImGui::CollapsingHeader("Debug")) {
        static HPlayer dbg[64];
        static int nd = 0;
        if (ImGui::Button("Scan players")) {
            nd = [u readPlayers:dbg max:64 size:CGSizeMake(sz.x, sz.y)];
        }
        for (int i = 0; i < nd; i++) {
            ImGui::Text("%s  hp %.0f/%.0f  T%d  %.0fm",
                        dbg[i].name, dbg[i].health, dbg[i].healthMax,
                        dbg[i].teamId, dbg[i].distance);
        }
    }
    ImGui::Separator();
    if (ImGui::Button("CLOSE MENU", ImVec2(-1, 34))) {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
    ImGui::End();
}

@end

// ---------------------------------------------------------------------------

@implementation HMMetalView

- (void)updateIO:(UIEvent *)event {
    UITouch *t = event.allTouches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInView:self];
    ImGuiIO &io = ImGui::GetIO();
    io.MousePos = ImVec2(p.x, p.y);
    BOOL active = NO;
    for (UITouch *tt in event.allTouches) {
        if (tt.phase != UITouchPhaseEnded && tt.phase != UITouchPhaseCancelled) {
            active = YES;
            break;
        }
    }
    io.MouseDown[0] = active;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self updateIO:event]; }
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self updateIO:event]; }
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self updateIO:event];
    ImGui::GetIO().MouseDown[0] = false;
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self updateIO:event];
    ImGui::GetIO().MouseDown[0] = false;
}

@end
