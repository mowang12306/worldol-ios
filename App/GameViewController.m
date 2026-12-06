#import "GameViewController.h"
#import "NodeRunner.h"

#import <WebKit/WebKit.h>

static NSString *const kServerPort = @"41875";
static NSString *const kGameFolder = @"game";

@interface GameViewController () <WKNavigationDelegate, WKUIDelegate>

@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIView *splashView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;

@property (nonatomic, copy) NSURL *gameRootURL;
@property (nonatomic, assign) NSInteger pollCount;
@property (nonatomic, assign) BOOL serverReady;
@property (nonatomic, assign) BOOL nodeStarted;

@end

@implementation GameViewController

#pragma mark - 生命周期

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    [self buildSplash];
    [self buildWebView];

    [UIApplication sharedApplication].idleTimerDisabled = YES;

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
    self.webView.frame = self.view.bounds;
    self.splashView.frame = self.view.bounds;
}

#pragma mark - UI

- (void)buildSplash {
    UIView *splash = [[UIView alloc] initWithFrame:self.view.bounds];
    splash.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    splash.backgroundColor = [UIColor colorWithRed:0.043 green:0.082 blue:0.137 alpha:1.0];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectZero];
    title.text = @"世界OL · 妄想";
    title.textColor = [UIColor colorWithRed:0.933 green:0.871 blue:0.698 alpha:1.0];
    title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightSemibold];
    title.textAlignment = NSTextAlignmentCenter;
    title.translatesAutoresizingMaskIntoConstraints = NO;

    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.color = [UIColor colorWithRed:0.933 green:0.871 blue:0.698 alpha:0.85];
    spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [spinner startAnimating];

    UILabel *status = [[UILabel alloc] initWithFrame:CGRectZero];
    status.text = @"正在启动本地世界…";
    status.textColor = [UIColor colorWithRed:0.933 green:0.871 blue:0.698 alpha:0.65];
    status.font = [UIFont systemFontOfSize:14];
    status.textAlignment = NSTextAlignmentCenter;
    status.numberOfLines = 0;
    status.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *detail = [[UILabel alloc] initWithFrame:CGRectZero];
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
    webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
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

    NSString *bundleVersion = [NSString stringWithContentsOfURL:[bundleGame URLByAppendingPathComponent:@"VERSION"]
                                                       encoding:NSUTF8StringEncoding
                                                          error:nil];
    NSString *installedVersion = [NSString stringWithContentsOfURL:[target URLByAppendingPathComponent:@"VERSION"]
                                                          encoding:NSUTF8StringEncoding
                                                             error:nil];

    // 存档写在 Documents/saves，不在 game 目录里，所以整目录替换不会丢档。
    if (installedVersion.length > 0 && bundleVersion.length > 0 && [installedVersion isEqualToString:bundleVersion]) {
        NSLog(@"[ios] 资源已安装：%@", installedVersion);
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
    return YES;
}

#pragma mark - Node

- (void)startNode {
    if (self.nodeStarted) { return; }
    self.nodeStarted = YES;

    NSString *dataDir = [self.gameRootURL URLByDeletingLastPathComponent].path;
    NSString *bootstrap = [self.gameRootURL.path stringByAppendingPathComponent:@"ios-bootstrap.cjs"];

    setenv("WORLDOL_IOS_DATA", dataDir.UTF8String, 1);
    setenv("WORLDOL_PORT", kServerPort.UTF8String, 1);

    NSArray<NSString *> *args = @[ @"node", bootstrap ];
    NSLog(@"[ios] 启动 Node：%@", args);

    NSThread *thread = [[NSThread alloc] initWithTarget:self selector:@selector(runNodeWithArguments:) object:args];
    thread.name = @"worldol-node";
    thread.stackSize = 2 * 1024 * 1024;
    [thread start];
}

- (void)runNodeWithArguments:(NSArray<NSString *> *)args {
    @autoreleasepool {
        [NodeRunner startEngineWithArguments:args];
    }
}

#pragma mark - 就绪探测

- (void)pollServer {
    if (self.serverReady) { return; }
    self.pollCount += 1;
    if (self.pollCount > 600) {   // 约 5 分钟
        [self showFailure:@"本地世界启动超时" detail:@"关掉 App 重新打开试试，存档不会丢。"];
        return;
    }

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