'use strict';
// iOS 侧启动器：等价于 APK 里的 assets/android-bootstrap.cjs。
// iOS 的 App 包目录是只读的，所以原生层会先把 game/ 整个复制到 Documents/game，
// 再把脚本从那个可写副本里跑起来（服务端运行时会改写 client/*.js 里的补丁，必须有写权限）。

// ---- 诊断：这几行会写进 Documents/logs/node.log（原生层把 stdout/stderr 重定向过去了）----
console.log('[boot] node ' + process.version + ' pid=' + process.pid);
console.log('[boot] execPath=' + process.execPath);
console.log('[boot] argv=' + JSON.stringify(process.argv));
console.log('[boot] dirname=' + __dirname);
console.log('[boot] cwd=' + process.cwd());

process.on('uncaughtException', (error) => {
  console.error('[boot] uncaughtException', error && error.stack ? error.stack : error);
});
process.on('unhandledRejection', (error) => {
  console.error('[boot] unhandledRejection', error && error.stack ? error.stack : error);
});
process.on('exit', (code) => {
  console.error('[boot] process exit, code=' + code);
});

const path = require('node:path');
const fs = require('node:fs');
const { pathToFileURL } = require('node:url');

const root = __dirname;                                     // .../Documents/game
const dataRoot = process.env.WORLDOL_IOS_DATA || path.dirname(root);

const dirs = {
  saves: path.join(dataRoot, 'saves'),
  logs: path.join(dataRoot, 'logs'),
  storage: path.join(dataRoot, 'storage'),
  cache: path.join(dataRoot, 'cache'),
};
for (const dir of Object.values(dirs)) {
  try { fs.mkdirSync(dir, { recursive: true }); } catch (error) { console.error('[boot] mkdir failed', dir, error && error.message); }
}

try { process.chdir(root); } catch (error) { console.error('[boot] chdir failed', error && error.message); }

// 端口固定成 APK 那个，方便排查；被占用时 server.mjs 自己会报错退出。
process.env.WORLDOL_PORT = process.env.WORLDOL_PORT || '41875';
// 只给本进程内的 WKWebView 用，别把单机服开到同一个 Wi-Fi 上。
process.env.WORLDOL_HOST = '127.0.0.1';
// 与 APK 一致：手机版单机菜单 + 关闭账号密码直接进本地存档。
process.env.WORLDOL_ANDROID_MENU = '1';
process.env.WORLDOL_ACCOUNT_OFF = '1';
// 可写目录全部挪到沙盒里，App 包本身只读。
process.env.WORLDOL_SAVES = dirs.saves;
process.env.WORLDOL_LOGS = dirs.logs;
process.env.WORLDOL_STORAGE_ROOT = dirs.storage;
delete process.env.WORLDOL_OPEN_BROWSER;

console.log('[boot] root=' + root);
console.log('[boot] data=' + dataRoot);
console.log('[boot] port=' + process.env.WORLDOL_PORT);

const entry = path.join(root, 'server.mjs');
try {
  const stat = fs.statSync(entry);
  console.log('[boot] server.mjs 在位，' + stat.size + ' 字节');
} catch (error) {
  console.error('[boot] 找不到 server.mjs：' + entry, error && error.message);
}

console.log('[boot] 开始 import server.mjs');
import(pathToFileURL(entry).href)
  .then(() => { console.log('[boot] server.mjs 已加载'); })
  .catch((error) => {
    console.error('[boot] server.mjs 启动失败：' + (error && error.stack ? error.stack : error));
    // 不要 exit：保持进程活着，原生层能把日志读出来，也好确认是加载失败而不是没启动。
    process.exitCode = 1;
  });