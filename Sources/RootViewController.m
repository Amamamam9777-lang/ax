
//
// HMOOD External — SAFE DIAGNOSTICS
// No exploit, kernel access, task-port manipulation,
// process enumeration, sandbox escape or game-memory access.
//

#import "RootViewController.h"
#import <UIKit/UIKit.h>
#import <sys/utsname.h>

@interface RootViewController ()
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) NSMutableString *log;
@end

@implementation RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor =
        [UIColor colorWithRed:0.045 green:0.055 blue:0.08 alpha:1.0];

    self.log = [NSMutableString string];

    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"HMOOD — SAFE DIAGNOSTICS";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:21 weight:UIFontWeightBold];
    [self.view addSubview:title];

    self.status = [UILabel new];
    self.status.translatesAutoresizingMaskIntoConstraints = NO;
    self.status.numberOfLines = 0;
    self.status.textColor =
        [UIColor colorWithRed:0.55 green:0.95 blue:0.68 alpha:1];
    self.status.font =
        [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.view addSubview:self.status];

    UIButton *run = [UIButton buttonWithType:UIButtonTypeSystem];
    run.translatesAutoresizingMaskIntoConstraints = NO;
    [run setTitle:@"RUN SAFE DIAGNOSTICS"
          forState:UIControlStateNormal];
    [run setTitleColor:UIColor.blackColor
              forState:UIControlStateNormal];
    run.backgroundColor =
        [UIColor colorWithRed:0.35 green:0.95 blue:0.55 alpha:1];
    run.titleLabel.font =
        [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    run.layer.cornerRadius = 12;
    [run addTarget:self
            action:@selector(runDiagnostics)
  forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:run];

    UIButton *export = [UIButton buttonWithType:UIButtonTypeSystem];
    export.translatesAutoresizingMaskIntoConstraints = NO;
    [export setTitle:@"EXPORT DIAGNOSTIC LOG"
            forState:UIControlStateNormal];
    [export setTitleColor:UIColor.whiteColor
                 forState:UIControlStateNormal];
    export.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1];
    export.layer.cornerRadius = 10;
    [export addTarget:self
               action:@selector(exportLog)
     forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:export];

    self.logView = [UITextView new];
    self.logView.translatesAutoresizingMaskIntoConstraints = NO;
    self.logView.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1];
    self.logView.textColor = [UIColor colorWithWhite:0.88 alpha:1];
    self.logView.font =
        [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.logView.editable = NO;
    self.logView.layer.cornerRadius = 10;
    [self.view addSubview:self.logView];

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:14],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],

        [self.status.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:16],
        [self.status.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [self.status.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],

        [run.topAnchor constraintEqualToAnchor:self.status.bottomAnchor constant:18],
        [run.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [run.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [run.heightAnchor constraintEqualToConstant:54],

        [export.topAnchor constraintEqualToAnchor:run.bottomAnchor constant:10],
        [export.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [export.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [export.heightAnchor constraintEqualToConstant:46],

        [self.logView.topAnchor constraintEqualToAnchor:export.bottomAnchor constant:14],
        [self.logView.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [self.logView.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [self.logView.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-12]
    ]];

    [self runDiagnostics];
}

- (NSString *)hardwareIdentifier {
    struct utsname info;
    if (uname(&info) != 0) return @"unknown";

    return [NSString stringWithUTF8String:info.machine] ?: @"unknown";
}

- (void)addLog:(NSString *)line {
    [self.log appendFormat:@"%@\n", line];
    self.logView.text = self.log;

    [self.logView scrollRangeToVisible:
        NSMakeRange(self.logView.text.length, 0)];
}

- (void)runDiagnostics {
    UIDevice *device = UIDevice.currentDevice;
    device.batteryMonitoringEnabled = YES;

    NSString *model = [self hardwareIdentifier];
    NSString *ios = device.systemVersion ?: @"unknown";

    NSString *appVersion =
        [[NSBundle mainBundle]
         objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";

    NSError *error = nil;

    NSDictionary *attributes =
        [[NSFileManager defaultManager]
         attributesOfFileSystemForPath:NSHomeDirectory()
         error:&error];

    unsigned long long freeBytes =
        [attributes[NSFileSystemFreeSize] unsignedLongLongValue];

    unsigned long long totalBytes =
        [attributes[NSFileSystemSize] unsignedLongLongValue];

    float battery = device.batteryLevel;

    self.status.text = [NSString stringWithFormat:
        @"MODE: SAFE DIAGNOSTICS\n"
         "DEVICE: %@\n"
         "iOS: %@\n"
         "APP VERSION: %@\n"
         "BATTERY: %@\n"
         "FREE STORAGE: %.2f GB\n"
         "EXPLOIT: DISABLED\n"
         "KERNEL ACCESS: NOT USED\n"
         "GAME MEMORY: NOT ACCESSED",
        model,
        ios,
        appVersion,
        battery < 0 ? @"unavailable" :
            [NSString stringWithFormat:@"%.0f%%", battery * 100],
        freeBytes / 1e9
    ];

    [self.log setString:@""];

    [self addLog:@"[SAFE] Diagnostic session started"];
    [self addLog:[NSString stringWithFormat:@"[INFO] Device: %@", model]];
    [self addLog:[NSString stringWithFormat:@"[INFO] iOS: %@", ios]];
    [self addLog:[NSString stringWithFormat:@"[INFO] App: %@", appVersion]];
    [self addLog:[NSString stringWithFormat:
        @"[INFO] Free storage: %.0f MB", freeBytes / 1e6]];

    if (error) {
        [self addLog:[NSString stringWithFormat:
            @"[WARN] Storage query: %@", error.localizedDescription]];
    }

    [self addLog:@"[SAFE] No exploit was executed"];
    [self addLog:@"[SAFE] No kernel memory was accessed"];
    [self addLog:@"[SAFE] No process enumeration was performed"];
    [self addLog:@"[SAFE] No game memory was accessed"];
}

- (void)exportLog {
    NSString *report = [NSString stringWithFormat:
        @"%@\n\n%@", self.status.text, self.log];

    UIActivityViewController *vc =
        [[UIActivityViewController alloc]
         initWithActivityItems:@[report]
         applicationActivities:nil];

    if (vc.popoverPresentationController) {
        vc.popoverPresentationController.sourceView = self.view;
    }

    [self presentViewController:vc animated:YES completion:nil];
}

@end
