---
status: accepted
---

# HarmonyOS：ArkUI 原生外壳 + ArkWeb 共享 Web 运行时

> 演进 [ADR 0004](0004-capacitor-monorepo-and-platform-runtime-seam.md) 的平台 seam：Android 继续走 Capacitor 插件，HarmonyOS 采用 ArkUI 原生外壳承载 ArkWeb，并通过 `FolioNative` JavaScript bridge 提供有限原生能力。

## Decision

1. **不把现有 React UI 重写为 ArkTS**：Folio 的界面主体、Harness 逻辑、状态管理与 Markdown 渲染继续由共享 Vite/React bundle 提供；HarmonyOS 端只实现原生外壳、窗口与系统能力适配。

2. **ArkUI 原生外壳承载 ArkWeb**：`harmony/entry/src/main/ets/pages/Index.ets` 作为根页面，使用 `Web` 组件加载 rawfile 中的单文件 HTML；`EntryAbility` 负责窗口全生命周期、系统栏、主题与安全区；`FolioSystemBars` 统一处理透明沉浸式状态栏；`FolioBridge` 暴露 `window.FolioNative`。

3. **构建产物采用单文件内联**：`scripts/build-harmony.mjs` 先同步 `dist/` 到 ArkWeb rawfile，再把 Vite 的 JS/CSS 内联进 `index.html`。原因是 ArkWeb 从 `resource://rawfile` 加载时 origin 为 `null`，外部 JS/CSS 会被 CORS 拦截。内联替换必须使用函数式 `String.replace`，避免 bundle 中的 `$&` / `$'` 被当成替换模式导致截断。

4. **主题与安全区以 Web 实际结果为准**：Web 通过 `data-theme` 上报真实 resolved theme，native 用 `setResolvedTheme` 镜像系统栏颜色；`prefers-color-scheme` 通过 `WebDarkMode.Auto` + `forceDarkAccess(false)` 跟随系统；安全区通过 native 的 `getSafeAreaTop/Bottom` 与 CSS `data-harmony` 令牌共同落地。

5. **平台 seam 只开放必要的原生能力**：`FolioNative` 提供握手、主题/字号偏好、resolved theme、安全区、剪贴板、震动反馈、系统文件保存、返回手势协同与 Web 历史栈状态上报。业务逻辑、模型 API 调用与数据持久化仍保持在共享 Web 层。

6. **开源边界采用“源码开放、签名私有”**：公开 `harmony/` 源码、bridge 适配、构建脚本、图标生成器、文档与 ADR；不公开 `.p12`、`.cer`、`.p7b`、`.csr`、签名密码、设备 UDID、已签名 HAP/APP、生成的 rawfile 与本机环境文件。Fork 分发者必须使用自己的 `bundleName` 与华为账号签名。

## Considered Options

- **完整 ArkTS 重写 React UI**：可以最大化原生一致性，但需要复制全部界面与 Harness 逻辑，长期双份维护且行为容易漂移；成本远高于当前目标。
- **沿用 Android/Capacitor 路径打包 HarmonyOS**：复用成本低，但无法自然实现鸿蒙沉浸式状态栏、返回手势、安全区、系统文件选择等原生体验。
- **公开发布已签名 HAP/APP**：调试 HAP 绑定设备 UDID，别人通常无法安装；发布包应通过 AGC/应用市场分发。公开签名材料还会泄露开发者身份凭据，不可接受。
- **仅开源 main 主线**：Web/Android 可以构建，但 HarmonyOS 源码、构建脚本与文档不会公开，用户无法自行完成鸿蒙端构建。

## Consequences

- 用户需要 DevEco Studio、匹配的 HarmonyOS SDK 与自己的华为开发者账号才能完成真机签名安装。
- Android 专属的流式传输、密钥库与应用内更新插件暂未在鸿蒙端提供，渠道发布前仍需单独验收。
- 共享 Web 层的 CSS 令牌与 `FolioNative` bridge 契约成为跨端兼容边界，后续改动必须同步检查 Android/iOS/HarmonyOS 三端。
- 仓库保持可复现的源码开源形态，同时避免签名私钥、设备白名单和用户数据进入版本库。
