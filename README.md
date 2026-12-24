# WCGlassPlus

WCGlass 5.0.0 独立伴生增强插件（纯原生 UIKit + Objective-C Runtime，零 CydiaSubstrate 强依赖，双架构 `arm64` + `arm64e` 通用 `.dylib`）。

## 核心功能
1. **BYOK AI 聊天副驾**：支持任意 OpenAI 兼容接口（DeepSeek / OpenAI / Gemini / 硅基流动 / 本地 Ollama）；支持一键总结当前群聊/单聊近期消息、上下文智能帮回、输入框草稿润色与双向翻译、剪贴板解析与多轮追问。
2. **崩溃安全模式看门狗 & 多插件冲突审计**：启动期异常重启监测自动触发安全回退；实时枚举同进程第三方插件、检查 `WCGlassXiuTu.dylib` 状态，并通过 `dladdr()` 实时审计核心微信类的 Hook 归属。
3. **整套主题快照 & 昼夜自动切换**：一键打包当前全部 WCGlass 偏好键为命名快照，支持绑定浅色/深色系统外观自动切换。
4. **本地 `.wgpbackup` 与 WebDAV 云端同步**：支持导出至文件 App / iCloud Drive，或通过标准 WebDAV（坚果云 / Alist / Nextcloud / 群晖）一键备份与无损还原。
5. **一键防社死（纯净伪装模式）与性能/发热守护**：一键暂存当前皮肤切回纯净原生观感、后台高内存与设备发热自动释放缓存。

## 唤起方式
- 全局任意界面 **三指双击** 唤起控制中心；
- 进入任意微信单聊/群聊页后，点击右侧贴边 **AI+** 悬浮胶囊（短按 AI 菜单，长按控制中心，可拖动吸边）；
- 如安装有 `WCPluginsMgr`，自动注册在「我 → 设置 → 插件 → WCGlass Plus」。
