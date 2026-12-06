'use strict';
// iOS 侧启动器：等价于 APK 里的 assets/android-bootstrap.cjs。
// iOS 的 App 包目录是只读的，所以原生层会先把 game/ 整个复制到 Documents/game，
// 再把脚本从那个可写副本里跑起来（服务端运行时会改写 client/*.js 里的补丁，必须有写权限）。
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
  try { fs.mkdirSync(dir, { recursive: true }); } catch (error) { console.error('[ios] mkdir failed', dir, error); }
}

try { process.chdir(root); } catch (error) { console.error('[ios] chdir failed', error); }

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

console.log('[ios] root=' + root);
console.log('[ios] data=' + dataRoot);
console.log('[ios] port=' + process.env.WORLDOL_PORT);

import(pathToFileURL(path.join(root, 'server.mjs')).href).catch((error) => {
  console.error('[ios] server.mjs 启动失败', error);
  process.exitCode = 1;
});