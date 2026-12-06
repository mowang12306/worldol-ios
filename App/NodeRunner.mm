#include "NodeRunner.h"

#include <NodeMobile/NodeMobile.h>

#include <string>
#include <vector>
#include <cstdlib>
#include <cstring>

@implementation NodeRunner

+ (void)startEngineWithArguments:(NSArray<NSString *> *)arguments {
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

    node_start(static_cast<int>(argv.size()), argv.data());
}

@end