#import "NodeRunner.h"

#include <NodeMobile/NodeMobile.h>

#include <string>
#include <vector>
#include <cstdlib>
#include <cstring>
#include <cstdio>

@implementation NodeRunner

/// 把进程级 stdout / stderr 落到文件：Node 的 console.log/console.error、
/// 以及 C++ 层的崩溃前输出都会写进去，方便在没有 Xcode 的情况下排查。
+ (void)redirectStdToPath:(NSString *)path {
    if (path.length == 0) { return; }
    const char *cpath = path.fileSystemRepresentation;

    FILE *out = freopen(cpath, "a+", stdout);
    if (out) { setvbuf(out, NULL, _IOLBF, 0); }

    FILE *err = freopen(cpath, "a+", stderr);
    if (err) { setvbuf(err, NULL, _IONBF, 0); }

    fprintf(stderr, "\n===== shell: 开始重定向 stdout/stderr =====\n");
    fflush(stderr);
}

+ (int)startEngineWithArguments:(NSArray<NSString *> *)arguments logPath:(NSString *)logPath {
    [self redirectStdToPath:logPath];

    fprintf(stderr, "[shell] 准备 node_start，参数个数=%d\n", (int)arguments.count);
    for (NSString *arg in arguments) {
        fprintf(stderr, "[shell]   argv: %s\n", arg.UTF8String ?: "(null)");
    }
    fflush(stderr);

    // Node 的 libuv 要求所有 argv 落在同一块连续内存里。
    std::vector<std::string> storage;
    storage.reserve(arguments.count);
    for (NSString *arg in arguments) {
        storage.emplace_back(arg.UTF8String ?: "");
    }

    std::vector<char *> argv;
    argv.reserve(storage.size());
    for (std::string &item : storage) {
        argv.push_back(const_cast<char *>(item.c_str()));
    }

    fprintf(stderr, "[shell] 调用 node_start…\n");
    fflush(stderr);

    int rc = node_start(static_cast<int>(argv.size()), argv.data());

    fprintf(stderr, "[shell] node_start 已返回：%d\n", rc);
    fflush(stderr);
    return rc;
}

@end