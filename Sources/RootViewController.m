//
//  RootViewController.m
//

#import "RootViewController.h"
#import "KExt.h"
#import "UE4Ext.h"
#import "MenuController.h"
#include "terminus_bridge.h"
#include <string.h>

extern volatile pid_t gPendingTargetPid;
extern volatile int gHookResult;

@interface RootViewController () <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSArray<NSDictionary *> *procs;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) UIButton *runBtn;
@property (nonatomic, strong) UIButton *menuBtn;
@property (nonatomic, strong) NSMutableString *log;
@property (nonatomic, assign) pid_t selectedPid;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL exploited;
@property (nonatomic, assign) BOOL attached;
@end

@implementation RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.10 alpha:1.0];
    _log = [NSMutableString string];

    UILabel *title = [[UILabel alloc] init];
    title.text = @"HMOOD EXTERNAL — Terminus";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightHeavy];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:title];

    _status = [[UILabel alloc] init];
    _status.numberOfLines = 0;
    _status.textColor = [UIColor colorWithRed:0.6 green:0.9 blue:0.7 alpha:1.0];
    _status.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    _status.text = @"idle";
    _status.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_status];

    _runBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_runBtn setTitle:@"RUN EXPLOIT / CHEAT" forState:UIControlStateNormal];
    [_runBtn setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    _runBtn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    _runBtn.backgroundColor = [UIColor colorWithRed:0.35 green:0.95 blue:0.55 alpha:1.0];
    _runBtn.layer.cornerRadius = 12;
    _runBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_runBtn addTarget:self action:@selector(runTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_runBtn];

    _menuBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_menuBtn setTitle:@"OPEN MENU" forState:UIControlStateNormal];
    [_menuBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _menuBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _menuBtn.backgroundColor = [UIColor colorWithRed:0.20 green:0.28 blue:0.45 alpha:1.0];
    _menuBtn.layer.cornerRadius = 10;
    _menuBtn.enabled = NO;
    _menuBtn.alpha = 0.5;
    _menuBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_menuBtn addTarget:self action:@selector(menuTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_menuBtn];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.delegate = self;
    _table.dataSource = self;
    _table.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1.0];
    _table.layer.cornerRadius = 10;
    _table.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_table];

    _logView = [[UITextView alloc] init];
    _logView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    _logView.textColor = [UIColor colorWithWhite:0.8 alpha:1.0];
    _logView.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightRegular];
    _logView.editable = NO;
    _logView.layer.cornerRadius = 10;
    _logView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_logView];

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:8],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [_status.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:4],
        [_status.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [_status.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [_runBtn.topAnchor constraintEqualToAnchor:_status.bottomAnchor constant:10],
        [_runBtn.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [_runBtn.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [_runBtn.heightAnchor constraintEqualToConstant:56],
        [_menuBtn.topAnchor constraintEqualToAnchor:_runBtn.bottomAnchor constant:8],
        [_menuBtn.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [_menuBtn.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [_menuBtn.heightAnchor constraintEqualToConstant:44],
        [_table.topAnchor constraintEqualToAnchor:_menuBtn.bottomAnchor constant:10],
        [_table.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [_table.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [_table.heightAnchor constraintEqualToConstant:150],
        [_logView.topAnchor constraintEqualToAnchor:_table.bottomAnchor constant:10],
        [_logView.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [_logView.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [_logView.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
    ]];

    [self reloadProcs];
    [self autoDetect];
    [self appendLog:[NSString stringWithFormat:@"ios %@ — terminus build %@",
        [UIDevice currentDevice].systemVersion,
        terminus_os_supported() ? @"supported" : @"NOT 24A/24B"]];
}

- (void)appendLog:(NSString *)line {
    if (!line.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.log appendFormat:@"%@\n", line];
        if (self.log.length > 6000) {
            self.log = [[self.log substringFromIndex:self.log.length - 6000] mutableCopy];
        }
        self.logView.text = self.log;
        NSRange r = NSMakeRange(self.logView.text.length, 0);
        [self.logView scrollRangeToVisible:r];
    });
}

- (void)reloadProcs {
    NSArray *all = nil;
    KExt *k = [KExt shared];
    if (k.cachedProcs.count > 0) all = k.cachedProcs;
    else all = [UE4Ext processList];
    _procs = [all sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] caseInsensitiveCompare:b[@"name"]];
    }];
    [_table reloadData];
}

- (void)autoDetect {
    for (NSDictionary *p in _procs) {
        NSString *n = [p[@"name"] lowercaseString];
        if ([n containsString:@"shadowtracker"] || [n containsString:@"pubg"] ||
            [n containsString:@"pubgmobile"] || [n containsString:@"game"]) {
            self.selectedPid = [p[@"pid"] intValue];
            [self appendLog:[NSString stringWithFormat:@"auto-selected %@ (pid %@)",
                             p[@"name"], p[@"pid"]]];
            break;
        }
    }
}

- (void)refreshStatus {
    KExt *k = [KExt shared];
    UE4Ext *u = [UE4Ext shared];
    self.status.text = [NSString stringWithFormat:
        @"kernel: %@ | port: %@\npid: %d (%@)  team %d\nbase: 0x%llx\nworld: 0x%llx\n"
        @"objects: %llu  local: 0x%llx\n%@",
        k.kernelReady ? @"ok" : @"no",
        k.taskPortReady ? @"armed" : @"-",
        u.gamePid, u.gameName ?: @"-", u.localTeam,
        u.baseAddress, u.world, u.objectCount, u.localPawn,
        k.status ?: @""];
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return _procs.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"c";
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
    NSDictionary *p = _procs[ip.row];
    c.textLabel.text = p[@"name"];
    c.textLabel.textColor = [UIColor whiteColor];
    c.textLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightMedium];
    c.detailTextLabel.text = [NSString stringWithFormat:@"pid %@", p[@"pid"]];
    c.detailTextLabel.textColor = [UIColor lightGrayColor];
    c.detailTextLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    c.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1.0];
    c.accessoryType = ([p[@"pid"] intValue] == _selectedPid)
        ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    _selectedPid = [_procs[ip.row][@"pid"] intValue];
    [tv reloadData];
    [self appendLog:[NSString stringWithFormat:@"selected %@ (pid %d)",
                     _procs[ip.row][@"name"], _selectedPid]];
}

#pragma mark - actions

- (void)runTapped {
    if (_busy) return;
    if (!_exploited) {
        [self runPhase1];
    } else if (!_attached) {
        [self runPhase2];
    } else {
        [self menuTapped];
    }
}

- (void)runPhase1 {
    _busy = YES;
    _runBtn.enabled = NO;
    gPendingTargetPid = 0;
    gHookResult = -99;
    [self appendLog:@"phase 1: sandbox escape"];
    __weak typeof(self) weak = self;

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            char last[512] = {0};
            for (int i = 0; i < 1800 && weak.busy; i++) {
                const char *line = terminus_last_log_line();
                if (line && line[0] && strcmp(last, line) != 0) {
                    strncpy(last, line, sizeof last - 1);
                    [weak appendLog:@(line)];
                }
                usleep(200000);
            }
        });

        int r = terminus_sandbox_escape();
        [weak appendLog:[NSString stringWithFormat:@"sandbox_escape -> %d", r]];
        const char *st = terminus_last_status();
        if (st && st[0]) [weak appendLog:@(st)];

        BOOL ok = (r == 0);
        if (ok) {
            KExt *k = [KExt shared];
            [weak appendLog:[NSString stringWithFormat:@"kernel procs: %lu",
                              (unsigned long)k.cachedProcs.count]];
        }
        weak.busy = NO;

        dispatch_async(dispatch_get_main_queue(), ^{
            weak.exploited = ok;
            if (ok) {
                [weak reloadProcs];
                [weak autoDetect];
                [weak.runBtn setTitle:@"ARM & ATTACH"
                             forState:UIControlStateNormal];
            }
            weak.runBtn.enabled = YES;
            [weak refreshStatus];
        });
    });
}

- (void)runPhase2 {
    pid_t pid = _selectedPid;
    if (pid <= 1) {
        [self appendLog:@"select the game process first"];
        return;
    }
    _busy = YES;
    _runBtn.enabled = NO;
    [self appendLog:[NSString stringWithFormat:@"phase 2: arm + attach pid %d", pid]];
    __weak typeof(self) weak = self;

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        int ar = terminus_arm_pid(pid);
        [weak appendLog:[NSString stringWithFormat:@"arm -> %d", ar]];
        BOOL ok = (ar == 0);
        if (ok) {
            UE4Ext *u = [UE4Ext shared];
            NSString *err = nil;
            ok = [u attachToPid:pid error:&err];
            [weak appendLog:ok ? @"UE4 attach OK"
                               : [NSString stringWithFormat:@"UE4 attach failed: %@", err]];
            if (ok) {
                BOOL w = [u refreshWorld];
                [weak appendLog:[NSString stringWithFormat:
                    @"world %s (0x%llx, %llu objs)",
                    w ? "OK" : "not found", u.world, u.objectCount]];
            }
        }
        weak.busy = NO;
        weak.attached = ok;
        dispatch_async(dispatch_get_main_queue(), ^{
            weak.runBtn.enabled = YES;
            if (ok) {
                [weak.runBtn setTitle:@"OPEN MENU"
                             forState:UIControlStateNormal];
                weak.menuBtn.enabled = YES;
                weak.menuBtn.alpha = 1.0;
            }
            [weak refreshStatus];
        });
    });
}

- (void)menuTapped {
    MenuController *m = [MenuController new];
    m.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:m animated:YES completion:nil];
}

@end
