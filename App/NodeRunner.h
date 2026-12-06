#ifndef NodeRunner_h
#define NodeRunner_h

#import <Foundation/Foundation.h>

@interface NodeRunner : NSObject

/// 在调用线程上启动 Node 引擎并阻塞到引擎退出。
/// 调用前请自己开一条 NSThread（2MB 栈）。
+ (void)startEngineWithArguments:(NSArray<NSString *> *)arguments;

@end

#endif /* NodeRunner_h */