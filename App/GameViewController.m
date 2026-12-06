#import "GameViewController.h"
#import "NodeRunner.h"

#import <WebKit/WebKit.h>
#import <stdio.h>

static NSString *const kServerPort = @"41875";
static NSString *const kGameFolder = @"game";
static const NSTimeInterval kStartupTimeout = 20 * 60;   // Node 在无 JIT 的解释器模式下可能很慢

@interface GameViewController () <WKNavigationDelegate, WKUIDelegate>

@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIView *splashView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;

@property (nonatomic, strong) UITextView *diagView;
@property (nonatomic, strong) UIButton *refreshButton;
@property (nonatomic, strong) UIButton *clipboardButton;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, assign) NSInteger layoutMode;   // 0=9:16 完整显示 1=拉伸铺满 2=裁边铺满
@property (nonatomic, copy) NSString *diagReason;

@property (nonatomic, copy) NSURL *gameRootURL;
@property (nonatomic, copy) NSString *logPath;
@property (nonatomic, assign) NSInteger pollCount;
@property (nonatomic, assign) BOOL serverReady;
@property (nonatomic, assign) BOOL nodeStarted;
@property (nonatomic, assign) BOOL nodeFinished;
@property (nonatomic, assign) BOOL failureShown;
@property (nonatomic, assign) int nodeReturnCode;
@property (nonatomic, strong) NSDate *startDate;

@end

@implementation GameViewController

#pragma mark - 生命周期

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    [self buildSplash];
    [self buildWebView];

    [UIApplication sharedApplication].idleTimerDisabled = YES;

    NSInteger storedMode = [[NSUserDefaults standardUserDefaults] integerForKey:@"worldolLayoutMode"];  // 存的是 mode+1，0 表示没设置过
    self.layoutMode = (storedMode == 0) ? 1 : (storedMode - 1);
    if (self.layoutMode < 0 || self.layoutMode > 2) { self.layoutMode = 1; }

    // 双指长按切换画面呈现方式（不拦游戏点击）：9:16 完整 → 拉伸铺满 → 裁边铺满
    UILongPressGestureRecognizer *cycle = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onCycleLayout:)];
    cycle.numberOfTouchesRequired = 2;
    cycle.minimumPressDuration = 0.8;
    cycle.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:cycle];

    NSURL *docs = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
    NSString *logsDir = [[docs URLByAppendingPathComponent:@"logs" isDirectory:YES] path];
    self.logPath = [logsDir stringByAppendingPathComponent:@"node.log"];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { return; }
        BOOL ok = [strongSelf installGameIfNeeded];
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self2 = weakSelf;
            if (!self2) { return; }
            if (!ok) {
                [self2 showFailure:@"资源释放失败" detail:@"请卸载重装 App 后再试。"];
                return;
            }
            [self2 startNode];
            [self2 pollServer];
        });
    });
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.splashView.frame = self.view.bounds;
    self.diagView.frame = self.view.bounds;

    // 游戏是 720×1280（9:16）设计的，手机是 9:19.5 之类的长屏。
    // 三种呈现方式，默认第一种（完整显示，多出来的部分留黑），双指长按可切换。
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGRect bounds = self.view.bounds;
    CGRect area = UIEdgeInsetsInsetRect(bounds, safe);
    const CGFloat designW = 720.0, designH = 1280.0;

    CGFloat x, y, width, height;
    switch (self.layoutMode) {
        case 1: {   // 拉伸铺满：不留黑边，画面轻微变形
            x = area.origin.x; y = area.origin.y;
            width = area.size.width; height = area.size.height;
            break;
        }
        case 2: {   // 裁边铺满：等比放大到填满，边缘会被裁掉一点
            CGFloat scale = MAX(area.size.width / designW, area.size.height / designH);
            width = designW * scale; height = designH * scale;
            x = area.origin.x + (area.size.width - width) / 2.0;
            y = area.origin.y + (area.size.height - height) / 2.0;
            break;
        }
        default: {  // 9:16 完整显示
            width = area.size.width;
            height = width / (designW / designH);
            if (height > area.size.height) {
                height = area.size.height;
                width = height * (designW / designH);
            }
            x = area.origin.x + (area.size.width - width) / 2.0;
            y = area.origin.y + (area.size.height - height) / 2.0;
            break;
        }
    }
    self.webView.frame = CGRectMake(round(x), round(y), round(width), round(height));

    if (self.refreshButton) {
        CGFloat top = safe.top + 8;
        self.clipboardButton.frame = CGRectMake(area.origin.x + 12, top, 96, 34);
        self.refreshButton.frame = CGRectMake(CGRectGetMaxX(area) - 108, top, 96, 34);
    }

    self.hintLabel.frame = CGRectMake(0, CGRectGetMaxY(bounds) - safe.bottom - 64, CGRectGetWidth(bounds), 32);
}

- (void)onCycleLayout:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) { return; }
    self.layoutMode = (self.layoutMode + 1) % 3;
    [[NSUserDefaults standardUserDefaults] setInteger:(self.layoutMode + 1) forKey:@"worldolLayoutMode"];

    NSString *text = @[ @"画面：9:16 完整显示", @"画面：铺满（推荐）", @"画面：裁边铺满" ][self.layoutMode];
    if (!self.hintLabel) {
        UILabel *hint = [UILabel new];
        hint.textAlignment = NSTextAlignmentCenter;
        hint.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        hint.textColor = [UIColor whiteColor];
        hint.backgroundColor = [UIColor colorWithWhite:0 alpha:0.72];
        hint.layer.cornerRadius = 8;
        hint.clipsToBounds = YES;
        hint.userInteractionEnabled = NO;
        hint.alpha = 0;
        [self.view addSubview:hint];
        self.hintLabel = hint;
    }
    self.hintLabel.text = text;
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];

    [UIView animateWithDuration:0.15 animations:^{ self.hintLabel.alpha = 1; } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.25 delay:1.2 options:0 animations:^{
            self.hintLabel.alpha = 0;
        } completion:nil];
    }];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (BOOL)prefersStatusBarHidden { return NO; }

#pragma mark - UI

- (void)buildSplash {
    UIView *splash = [[UIView alloc] initWithFrame:self.view.bounds];
    splash.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    splash.backgroundColor = [UIColor colorWithRed:0.043 green:0.082 blue:0.137 alpha:1.0];

    UILabel *title = [UILabel new];
    title.text = @"世界OL · 妄想";
    title.textColor = [UIColor colorWithRed:0.933 green:0.871 blue:0.698 alpha:1.0];
    title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightSemibold];
    title.textAlignment = NSTextAlignmentCenter;
    title.translatesAutoresizingMaskIntoConstraints = NO;

    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.color = [UIColor colorWithRed:0.933 green:0.871 blue:0.698 alpha:0.85];
    spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [spinner startAnimating];

    UILabel *status = [UILabel new];
    status.text = @"正在启动本地世界…";
    status.textColor = [UIColor colorWithRed:0.933 green:0.871 blue:0.698 alpha:0.65];
    status.font = [UIFont systemFontOfSize:14];
    status.textAlignment = NSTextAlignmentCenter;
    status.numberOfLines = 0;
    status.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *detail = [UILabel new];
    detail.text = @" ";
    detail.textColor = [UIColor colorWithRed:0.933 green:0.871 blue:0.698 alpha:0.4];
    detail.font = [UIFont systemFontOfSize:12];
    detail.textAlignment = NSTextAlignmentCenter;
    detail.numberOfLines = 0;
    detail.translatesAutoresizingMaskIntoConstraints = NO;

    [splash addSubview:title];
    [splash addSubview:spinner];
    [splash addSubview:status];
    [splash addSubview:detail];

    [NSLayoutConstraint activateConstraints:@[
        [title.centerXAnchor constraintEqualToAnchor:splash.centerXAnchor],
        [title.centerYAnchor constraintEqualToAnchor:splash.centerYAnchor constant:-60],
        [spinner.centerXAnchor constraintEqualToAnchor:splash.centerXAnchor],
        [spinner.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:28],
        [status.centerXAnchor constraintEqualToAnchor:splash.centerXAnchor],
        [status.topAnchor constraintEqualToAnchor:spinner.bottomAnchor constant:16],
        [status.leadingAnchor constraintGreaterThanOrEqualToAnchor:splash.leadingAnchor constant:24],
        [status.trailingAnchor constraintLessThanOrEqualToAnchor:splash.trailingAnchor constant:-24],
        [detail.centerXAnchor constraintEqualToAnchor:splash.centerXAnchor],
        [detail.topAnchor constraintEqualToAnchor:status.bottomAnchor constant:10],
        [detail.leadingAnchor constraintGreaterThanOrEqualToAnchor:splash.leadingAnchor constant:32],
        [detail.trailingAnchor constraintLessThanOrEqualToAnchor:splash.trailingAnchor constant:-32],
    ]];

    [self.view addSubview:splash];
    self.splashView = splash;
    self.statusLabel = status;
    self.detailLabel = detail;
    self.spinner = spinner;
}

- (void)buildWebView {
    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    config.allowsInlineMediaPlayback = YES;
    config.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    config.preferences.javaScriptCanOpenWindowsAutomatically = YES;

    WKWebView *webView = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:config];
    webView.navigationDelegate = self;
    webView.UIDelegate = self;
    webView.opaque = NO;
    webView.backgroundColor = [UIColor blackColor];
    webView.scrollView.backgroundColor = [UIColor blackColor];
    webView.scrollView.scrollEnabled = NO;
    webView.scrollView.bounces = NO;
    webView.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    webView.allowsBackForwardNavigationGestures = NO;
#if TARGET_OS_SIMULATOR
    if (@available(iOS 16.4, *)) { webView.inspectable = YES; }
#endif

    [self.view insertSubview:webView belowSubview:self.splashView];
    self.webView = webView;
}

- (void)setStatus:(NSString *)status detail:(NSString *)detail {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self setStatus:status detail:detail]; });
        return;
    }
    self.statusLabel.text = status ?: @"";
    self.detailLabel.text = detail ?: @" ";
}

- (void)showFailure:(NSString *)status detail:(NSString *)detail {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.spinner stopAnimating];
        self.statusLabel.text = status;
        self.detailLabel.text = detail ?: @"";
        self.splashView.hidden = NO;
    });
}

#pragma mark - 诊断界面

- (void)buildDiagView {
    UITextView *tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.backgroundColor = [UIColor colorWithRed:0.03 green:0.05 blue:0.09 alpha:1.0];
    tv.textColor = [UIColor colorWithRed:0.85 green:0.9 blue:0.95 alpha:1.0];
    tv.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightRegular];
    tv.editable = NO;
    tv.selectable = YES;
    tv.textContainerInset = UIEdgeInsetsMake(40, 12, 40, 12);
    tv.hidden = YES;
    [self.view addSubview:tv];
    self.diagView = tv;

    UIButton *refresh = [UIButton buttonWithType:UIButtonTypeSystem];
    [refresh setTitle:@"刷新日志" forState:UIControlStateNormal];
    refresh.titleLabel.font = [UIFont systemFontOfSize:13];
    refresh.backgroundColor = [UIColor colorWithRed:0.16 green:0.28 blue:0.42 alpha:0.95];
    [refresh setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    refresh.layer.cornerRadius = 8;
    [refresh addTarget:self action:@selector(onRefreshTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:refresh];
    self.refreshButton = refresh;

    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    [copy setTitle:@"复制全部" forState:UIControlStateNormal];
    copy.titleLabel.font = [UIFont systemFontOfSize:13];
    copy.backgroundColor = [UIColor colorWithRed:0.16 green:0.28 blue:0.42 alpha:0.95];
    [copy setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    copy.layer.cornerRadius = 8;
    [copy addTarget:self action:@selector(onCopyTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:copy];
    self.clipboardButton = copy;

    [self.view setNeedsLayout];
}

- (void)onRefreshTap {
    [self refreshDiagnostics:nil];
}

- (void)onCopyTap {
    [UIPasteboard generalPasteboard].string = self.diagView.text ?: @"";
    [self setStatus:@"日志已复制" detail:@"可以直接粘贴发出来"];
}

- (NSString *)tailOfLog {
    NSError *error = nil;
    NSData *data = [NSData dataWithContentsOfFile:self.logPath options:0 error:&error];
    if (!data || data.length == 0) {
        return @"（空文件：Node 一行输出都没有。说明 node_start 没真正跑起来，或 V8 初始化阶段就崩了）";
    }
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!text) { text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding]; }
    if (!text) { return @"（日志编码无法解析）"; }
    if (text.length > 9000) {
        text = [@"…（只保留末尾 9000 字符）\n" stringByAppendingString:[text substringFromIndex:text.length - 9000]];
    }
    return text;
}

- (NSString *)readVersionIn:(NSURL *)dir {
    NSURL *url = [dir URLByAppendingPathComponent:@"VERSION"];
    NSString *text = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)refreshDiagnostics:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshDiagnostics:reason]; });
        return;
    }
    if (reason.length) { self.diagReason = reason; }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *docs = [[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
    NSURL *bundleGame = [NSBundle.mainBundle URLForResource:kGameFolder withExtension:nil];
    NSURL *docsGame = [docs URLByAppendingPathComponent:kGameFolder isDirectory:YES];
    NSString *bootstrap = [[docsGame URLByAppendingPathComponent:@"ios-bootstrap.cjs"] path];

    NSTimeInterval waited = self.startDate ? -[self.startDate timeIntervalSinceNow] : 0;

    NSMutableString *s = [NSMutableString string];
    [s appendString:@"世界OL iOS · 启动诊断\n"];
    [s appendFormat:@"状态：%@\n", self.diagReason ?: @"?"];
    [s appendFormat:@"已等待：%d 秒\n", (int)waited];
    if (self.nodeFinished) {
        [s appendFormat:@"node_start：已返回 %d（进程结束）\n", self.nodeReturnCode];
    } else {
        [s appendString:@"node_start：还没返回（Node 线程仍在跑）\n"];
    }
    [s appendFormat:@"包内 VERSION：%@\n", [self readVersionIn:bundleGame] ?: @"（读不到）"];
    [s appendFormat:@"已装 VERSION：%@\n", [self readVersionIn:docsGame] ?: @"（读不到）"];
    [s appendFormat:@"bootstrap：%@\n", [fm fileExistsAtPath:bootstrap] ? @"在位" : @"缺失"];
    [s appendFormat:@"日志：%@\n", self.logPath];
    [s appendString:@"\n---------- node.log 尾部 ----------\n"];
    [s appendString:[self tailOfLog]];

    self.diagView.text = s;
    self.diagView.hidden = NO;
    self.splashView.hidden = YES;
    NSLog(@"[ios] 诊断：%@", self.diagReason);
}

- (void)showDiagnostics:(NSString *)reason {
    if (self.failureShown) {
        [self refreshDiagnostics:reason];
        return;
    }
    self.failureShown = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.spinner stopAnimating];
        if (!self.diagView) { [self buildDiagView]; }
        [self refreshDiagnostics:reason];
    });
}

#pragma mark - 资源安装（App 包 → Documents）

- (BOOL)installGameIfNeeded {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *docs = [[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
    NSURL *bundleGame = [NSBundle.mainBundle URLForResource:kGameFolder withExtension:nil];
    if (!bundleGame) {
        NSLog(@"[ios] 包内找不到 game 目录");
        return NO;
    }
    NSURL *target = [docs URLByAppendingPathComponent:kGameFolder isDirectory:YES];
    self.gameRootURL = target;

    NSString *bundleVersion = [self readVersionIn:bundleGame];
    NSString *installedVersion = [self readVersionIn:target];

    // 存档写在 Documents/saves，不在 game 目录里，所以整目录替换不会丢档。
    if (installedVersion.length > 0 && bundleVersion.length > 0 && [installedVersion isEqualToString:bundleVersion]) {
        NSLog(@"[ios] 资源已安装：%@", installedVersion);
        [self hotPatchOverlayFrom:bundleGame to:target];
        return YES;
    }

    [self setStatus:@"首次启动，正在释放资源…" detail:@"约 400MB，只需要这一次"];
    NSLog(@"[ios] 复制 game → Documents");

    NSError *error = nil;
    if ([fm fileExistsAtPath:target.path]) {
        [fm removeItemAtURL:target error:&error];
        if (error) { NSLog(@"[ios] 清理旧资源失败 %@", error); error = nil; }
    }
    [fm copyItemAtURL:bundleGame toURL:target error:&error];
    if (error) {
        NSLog(@"[ios] 复制资源失败 %@", error);
        return NO;
    }
    [self hotPatchOverlayFrom:bundleGame to:target];
    return YES;
}

/// 资源目录已装好时，只把启动脚本这类小文件覆盖过去，避免为了改一行代码重拷 400MB。
- (void)hotPatchOverlayFrom:(NSURL *)bundleGame to:(NSURL *)target {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *name in @[ @"ios-bootstrap.cjs", @"VERSION" ]) {
        NSURL *src = [bundleGame URLByAppendingPathComponent:name];
        if (![fm fileExistsAtPath:src.path]) { continue; }
        NSURL *dst = [target URLByAppendingPathComponent:name];
        NSData *srcData = [NSData dataWithContentsOfURL:src];
        NSData *dstData = [NSData dataWithContentsOfURL:dst];
        if (srcData.length > 0 && [srcData isEqualToData:dstData]) { continue; }
        [fm removeItemAtURL:dst error:nil];
        NSError *error = nil;
        [fm copyItemAtURL:src toURL:dst error:&error];
        NSLog(@"[ios] 覆盖 %@：%@", name, error ?: @"ok");
    }
}

#pragma mark - Node

- (void)startNode {
    if (self.nodeStarted) { return; }
    self.nodeStarted = YES;
    self.nodeFinished = NO;
    self.nodeReturnCode = 0;

    NSString *dataDir = [self.gameRootURL URLByDeletingLastPathComponent].path;
    NSString *bootstrap = [self.gameRootURL.path stringByAppendingPathComponent:@"ios-bootstrap.cjs"];

    setenv("WORLDOL_IOS_DATA", dataDir.UTF8String, 1);
    setenv("WORLDOL_PORT", kServerPort.UTF8String, 1);

    [[NSFileManager defaultManager] createDirectoryAtPath:[self.logPath stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSFileManager defaultManager] removeItemAtPath:self.logPath error:nil];

    self.startDate = [NSDate date];

    NSArray<NSString *> *args = @[ @"node", bootstrap ];
    NSLog(@"[ios] 启动 Node：%@", args);

    __weak typeof(self) weakSelf = self;
    NSString *logPath = self.logPath;
    NSThread *thread = [[NSThread alloc] initWithBlock:^{
        @autoreleasepool {
            int rc = [NodeRunner startEngineWithArguments:args logPath:logPath];
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) { return; }
                strongSelf.nodeReturnCode = rc;
                strongSelf.nodeFinished = YES;
                if (!strongSelf.serverReady) {
                    [strongSelf showDiagnostics:[NSString stringWithFormat:@"Node 进程已退出（node_start 返回 %d）", rc]];
                }
            });
        }
    }];
    thread.name = @"worldol-node";
    thread.stackSize = 2 * 1024 * 1024;
    [thread start];
}

#pragma mark - 就绪探测

- (void)pollServer {
    if (self.serverReady || self.failureShown || !self.nodeStarted) { return; }
    self.pollCount += 1;

    NSTimeInterval waited = self.startDate ? -[self.startDate timeIntervalSinceNow] : 0;
    if (self.nodeFinished) {
        [self showDiagnostics:[NSString stringWithFormat:@"Node 进程已退出（node_start 返回 %d）", self.nodeReturnCode]];
        return;
    }
    if (waited > kStartupTimeout) {
        [self showDiagnostics:@"等了 20 分钟，Node 没崩溃但端口始终没通"];
        return;
    }

    [self setStatus:[NSString stringWithFormat:@"正在启动本地世界… 已等待 %d 秒", (int)waited]
             detail:@"首次启动要起 Node，慢一点是正常的"];

    NSURL *probe = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%@/android-shell.js", kServerPort]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:probe];
    request.timeoutInterval = 3.0;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;

    __weak typeof(self) weakSelf = self;
    [[NSURLSession.sharedSession dataTaskWithRequest:request
                                  completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) { return; }
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        if (code >= 200 && code < 500) {
            dispatch_async(dispatch_get_main_queue(), ^{ [strongSelf serverDidStart]; });
        } else {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [strongSelf pollServer];
            });
        }
    }] resume];
}

- (void)serverDidStart {
    if (self.serverReady) { return; }
    self.serverReady = YES;
    NSLog(@"[ios] 本地服就绪，载入客户端");
    [self setStatus:@"正在载入世界…" detail:@" "];
    self.diagView.hidden = YES;

    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%@/", kServerPort]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [self.webView loadRequest:request];
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.spinner stopAnimating];
        self.splashView.hidden = YES;
    });
    NSLog(@"[ios] 客户端载入完成 %@", webView.URL);
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    NSLog(@"[ios] 载入失败 %@", error);
    [self showFailure:@"连不上本地服务" detail:error.localizedDescription ?: @""];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.serverReady) {
            self.splashView.hidden = YES;
            [self.webView reload];
        }
    });
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    NSLog(@"[ios] WebContent 进程被回收，重载");
    [webView reload];
}

#pragma mark - WKUIDelegate

- (void)webView:(WKWebView *)webView
    runJavaScriptAlertPanelWithMessage:(NSString *)message
                      initiatedByFrame:(WKFrameInfo *)frame
                     completionHandler:(void (^)(void))completionHandler {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"世界OL" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { completionHandler(); }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView
    runJavaScriptConfirmPanelWithMessage:(NSString *)message
                        initiatedByFrame:(WKFrameInfo *)frame
                       completionHandler:(void (^)(BOOL))completionHandler {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"世界OL" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) { completionHandler(NO); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { completionHandler(YES); }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end