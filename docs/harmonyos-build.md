# HarmonyOS 自构建指南

Folio 的 HarmonyOS 端采用 **ArkUI 原生外壳 + ArkWeb 承载共享 React/Vite bundle + `FolioNative` JavaScript bridge** 的架构。仓库公开的是源码与构建配置，**不包含任何签名证书、Profile、设备 UDID 或已签名安装包**。用户需要在本机 DevEco Studio 中完成签名后，才能安装到自己的鸿蒙设备。

## 1. 前置条件

| 项目 | 要求 |
|---|---|
| Node.js | `>= 22`，与项目 `package.json` 的 `engines` 一致 |
| DevEco Studio | 与工程 `targetSdkVersion` / `compatibleSdkVersion` 匹配的版本；当前工程配置为 `26.0.0` |
| HarmonyOS 设备 | HarmonyOS NEXT 设备；需开启开发者模式与 USB 调试 |
| Python 3 + Pillow | 仅当修改 `public/icon-192.png` 并需要重新生成分层图标时才需要 |
| 华为开发者账号 | 真机调试签名需要；用于自动签名与设备 UDID 登记 |

> 仓库不提供 `.p12`、`.cer`、`.p7b`、`.csr`、密码或已签名 HAP/APP。请不要把这些文件提交到 Git。

## 2. 构建源码包

```bash
npm ci
npm run harmony:build
```

`npm run harmony:build` 会依次完成：

1. 检查版本一致性（`npm run audit:version`）；
2. 用相对路径构建 Web 资源（`npm run build -- --base=./`）；
3. 把 `dist/` 同步到 `harmony/entry/src/main/resources/rawfile/`；
4. 将 Vite 产出的 JS/CSS 内联进单个 `index.html`；
5. 调用本机 Hvigor 执行 `assembleHap`。

第 4 步是必需的：ArkWeb 从 `resource://rawfile` 加载页面时 origin 为 `null`，外部 JS/CSS 子资源会被 CORS 拦截。不要直接用普通 `npm run build` 的产物替换 rawfile。

构建脚本默认按 macOS DevEco 安装路径查找 Hvigor。其他安装位置可显式设置环境变量：

```bash
# macOS 示例
export HARMONY_HVIGOR_BIN="/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw"
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
npm run harmony:build
```

```powershell
# Windows PowerShell 示例，路径按实际安装位置调整
$env:HARMONY_HVIGOR_BIN = "<DevEco 安装目录>\tools\hvigor\bin\hvigorw.bat"
$env:DEVECO_SDK_HOME = "<DevEco SDK 目录>"
npm run harmony:build
```

生成的 `rawfile/`、`entry/build/`、`*.hap` 均为本地产物，已被 `.gitignore` 忽略。

## 3. 配置真机签名

1. 用 DevEco Studio 打开仓库内的 `harmony/` 工程。
2. 通过 USB 连接鸿蒙手机，开启开发者模式与 USB 调试。
3. 登录华为开发者账号。
4. 进入：

   ```text
   File > Project Structure... > Project > Signing Configs
   ```

5. 勾选 **Automatically generate signature**。
6. DevEco 会为当前设备生成调试证书与调试 Profile，并把设备 UDID 写入 Profile。
7. 重新执行构建，得到已签名 HAP。

调试 Profile 与设备 UDID 绑定。只有登记在 Profile 中的设备可以安装；换设备时需要重新生成 Profile 并重新构建。

如需查询设备 UDID：

```bash
hdc shell bm get --udid
```

安装 HAP：

```bash
hdc install -r <已签名 HAP 路径>
```

## 4. Fork 分发时的身份约定

公开源码默认保留上游包名：

```text
io.localfiction.harness.harmony
```

如果你要发布自己的 fork，建议修改：

```json5
// harmony/AppScope/app.json5
{
  "app": {
    "bundleName": "io.example.folio-harmony",
    "vendor": "Your Name",
    "versionCode": 50003,
    "versionName": "0.5.2"
  }
}
```

注意：

- 不同签名的版本不能互相覆盖安装；从官方签名版切换到 fork 版前需要先卸载。
- fork 版应使用自己的华为开发者账号签名。
- 不要复用官方签名材料或冒充官方应用身份。
- 若仅本地试用且不分发，保留默认包名也可以，但仍需用自己的账号签名。

## 5. 图标生成

HarmonyOS 分层图标源文件是：

```text
public/icon-192.png
```

如需重新生成：

```bash
python3 scripts/generate-harmony-icons.py
```

该脚本会更新 AppScope 与 entry 模块下的：

```text
background.png
foreground.png
layered_image.json
startIcon.png
```

脚本输出是幂等的；只有图标源变更时才需要重跑。

## 6. 已知平台边界

- HarmonyOS 端目前提供安全区、沉浸式状态栏、启动动效、主题同步、系统返回手势、剪贴板和原生文件保存。
- Android 专属的流式传输、密钥库、应用内更新等插件暂未在鸿蒙端提供。
- Folio 是客户端工具，不运行自建模型中转服务；用户需要在应用设置中自行配置模型 API Key。
- 本仓库不提供签名 HAP/APP，也不提供邀请测试或应用市场发布服务。

## 7. 排查清单

| 现象 | 处理 |
|---|---|
| 页面白屏，日志出现 rawfile CORS | 使用 `npm run harmony:build`，确认生成的是单文件内联 `index.html` |
| 找不到 `hvigorw` | 设置 `HARMONY_HVIGOR_BIN` 指向 DevEco 安装目录中的 `hvigorw` |
| 签名校验失败 / 设备不在 Profile 中 | 用 DevEco 自动签名重新登记当前设备 UDID，再重新构建 |
| 覆盖安装失败 | 签名证书或 `versionCode` 变化；先卸载旧版或递增版本号 |
| 图标未刷新 | 递增 `versionCode`，确认已替换 AppScope 与 entry 两处 media 资源 |
| Windows 下构建失败 | 显式设置 `HARMONY_HVIGOR_BIN` 与 `DEVECO_SDK_HOME`，路径使用实际安装位置 |
