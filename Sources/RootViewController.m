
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

    // TITLE
    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"HMOOD\nSAFE DIAGNOSTICS";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 2;
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.8;
    [self.view addSubview:title];

    // STATUS
    self.status = [UILabel new];
    self.status.translatesAutoresizingMaskIntoConstraints = NO;
    self.status.numberOfLines = 0;
    self.status.textColor =
        [UIColor colorWithRed:0.55 green:0.95 blue:0.68 alpha:1];
    self.status.font =
        [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    [self.view addSubview:self.status];

    // RUN BUTTON
    UIButton *run = [UIButton buttonWithType:UIButtonTypeSystem];
    run.translatesAutoresizingMaskIntoConstraints = NO;
    [run setTitle:@"RUN SAFE DIAGNOSTICS"
          forState:UIControlStateNormal];
    [run setTitleColor:UIColor.blackColor
              forState:UIControlStateNormal];
    run.backgroundColor =
        [UIColor colorWithRed:0.35 green:0.95 blue:0.55 alpha:1];
    run.titleLabel.font =
        [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    run.layer.cornerRadius = 14;
    [run addTarget:self
            action:@selector(runDiagnostics)
  forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:run];

    // EXPORT BUTTON
    UIButton *export = [UIButton buttonWithType:UIButtonTypeSystem];
    export.translatesAutoresizingMaskIntoConstraints = NO;
    [export setTitle:@"EXPORT DIAGNOSTIC LOG"
            forState:UIControlStateNormal];
    [export setTitleColor:UIColor.whiteColor
                 forState:UIControlStateNormal];
    export.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1];
    export.titleLabel.font =
        [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    export.layer.cornerRadius = 12;
    [export addTarget:self
               action:@selector(exportLog)
     forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:export];

    // LOG VIEW
    self.logView = [UITextView new];
    self.logView.translatesAutoresizingMaskIntoConstraints = NO;
    self.logView.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1];
    self.logView.textColor = [UIColor colorWithWhite:0.88 alpha:1];
    self.logView.font =
        [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.logView.editable = NO;
    self.logView.scrollEnabled = YES;
    self.logView.layer.cornerRadius = 12;
    self.logView.textContainerInset =
        UIEdgeInsetsMake(14, 12, 14, 12);
    [self.view addSubview:self.logView];

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;

    [NSLayoutConstraint activateConstraints:@[
        // Title
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:12],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [title.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],

        // Status
        [self.status.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:18],
        [self.status.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [self.status.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],

        // Run button
        [run.topAnchor constraintEqualToAnchor:self.status.bottomAnchor constant:20],
        [run.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [run.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [run.heightAnchor constraintEqualToConstant:58],

        // Export button
        [export.topAnchor constraintEqualToAnchor:run.bottomAnchor constant:12],
        [export.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [export.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [export.heightAnchor constraintEqualToConstant:50],

        // Log
        [self.logView.topAnchor constraintEqualToAnchor:export.bottomAnchor constant:16],
        [self.logView.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [self.logView.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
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
        vc.popoverPresentationController.sourceRect =
            CGRectMake(self.view.bounds.size.width / 2,
                       self.view.bounds.size.height / 2,
                       1, 1);
    }

    [self presentViewController:vc animated:YES completion:nil];
}

@end
