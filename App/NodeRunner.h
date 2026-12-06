#ifndef NodeRunner_h
#define NodeRunner_h

#import <Foundation/Foundation.h>

@interface NodeRunner : NSObject

/// 在调用线程上启动 Node 引擎并阻塞到引擎退出（返回 node_start 的返回值）。
/// 调用前请自己开一条 NSThread（2MB 栈）。
/// logPath 非空时，会把进程级 stdout/stderr 重定向到该文件（追加），
/// 这样 Node 自己的报错能被落盘、显示在诊断页上。
+ (int)startEngineWithArguments:(NSArray<NSString *> *)arguments logPath:(NSString *)logPath;

@end

#endif /* NodeRunner_h */