# sanfeng-suikouji — 三丰随口记

iOS 个人本地语音记账 App。**按住底部麦克风说一句话**即可记一笔账：语音转文字后由 DeepSeek 智能解析（可选）+ 本地规则兜底，结果卡确认 3 秒后自动保存。所有数据保存在手机本地，不配置任何 API Key 也能完整使用。

## 功能特性

### 语音记账闭环
- 中央 FAB **按住即录**（UIKit 触摸零延迟 + 权限/引擎启动预热），松手结束识别
- 底部半屏悬浮识别层：**实时转写** + **麦克风电平驱动的渐变波形丝带**（非假动画）
- 结果卡：大金额 + 分类/平台/日期/归属人/城市芯片 + 🔄重录 / ✍️补全 / ✓保存
- 3 秒倒计时自动保存；重录回等待态；解析不出金额自动转补全表单
- 保存成功 → 自动切回首页 → 滚动定位新账单 → 紫色高亮 3 秒

### 智能解析（DeepSeek 优先 + 本地兜底）
- 语音转文字后**优先交给 DeepSeek** 解析金额/类型/分类/备注/渠道/城市；未配 Key、网络失败、超时（5s）、返回无效时**自动静默回落本地规则**
- 日期 100% 由 App 本地判断，模型禁止输出日期：
  - 今天/昨天/前天/大前天/N天前
  - `10月20号` → 今年 10 月 20 日；仅 `10月份` → **当月最后一天**（如 10 月 31 日）
  - 支持 去年/前年/今年 与四位年份前缀；结果落在未来自动回退去年
  - 支持中文数字（十月二十号）
- **文本地名优先**：说出「我在山西太原买苹果…」时位置记录为文本中的地名（山西太原），不依赖手机定位；34 省级 + 主要城市内置表 + DeepSeek 城市字段双路识别，省市连写自动合并
- **AI 徽章**：DeepSeek 解析被采纳的账单，在结果卡与首页/明细列表行上带 ✨AI 渐变小徽章（持久化字段，历史数据零迁移）
- 设置页可**一键检测 DeepSeek 可用性**（Key 有效 / 余额 / 网络 / 响应耗时），API Key 支持明文/密文切换显示，只存钥匙串

### 账单管理
- 首页：汇总卡（结余/支出/收入/笔数）+ 快捷区**固定不动**，明细独立滚动，iPhone 13 尺寸下固定区仅 ~250px
- 首页与明细页一致的**点击编辑 + 左滑删除**；保存后定位高亮
- 明细按「今天/昨天/M月d日」分组；分类图标为 emoji（🍜餐饮 🚗交通 🛒购物 💰工资…）
- 本人/配偶显示名可自由修改，历史账单即时生效（账单只存归属 id）
- 统计页本地图表；可选云端备份/恢复（按 id 合并去重）

### 其他
- 黑猫警长头像 App Icon（源图备份于 `design/black-cat-logo-source.jpg`）
- 明细/统计 100% 本地计算；每次保存写盘后读回校验，绝不误报成功

## 工程信息

| 项 | 值 |
|----|----|
| 桌面展示名 | 三丰随口记 |
| 工程名 | SanFengVoiceNote |
| Bundle ID | com.zhangfeng.SanFengVoiceNote |
| 平台 | iOS 17+ / SwiftUI / MVVM |
| 工程生成 | xcodegen（`project.yml`） |

## 打开与构建

```bash
brew install xcodegen   # 如未安装
xcodegen generate       # 从 project.yml 生成 SanFengVoiceNote.xcodeproj
open SanFengVoiceNote.xcodeproj
```

命令行构建（真机示例）：

```bash
xcodebuild -project SanFengVoiceNote.xcodeproj -scheme SanFengVoiceNote \
  -destination 'generic/platform=iOS' build
```

侧载安装见 `ios-sideload.md`。

## 结构

```
SanFengVoiceNote/
  App/              入口、RootTabView（自定义底栏 + 中央 FAB + 悬浮识别层联动）
  Models/           Transaction / Category / Member / AppSettings / StatsSummary / VoiceDraft
  Services/
    LocalStore                JSON 落盘（Documents/PersonalLedger）+ 旧目录迁移
    LedgerDataStore           全局单一数据源，save/delete 落盘校验后刷新全部页面
    TransactionRepository     保存/编辑/删除统一入口（含校验，绝不误报成功）
    SystemSpeechRecognizer    SFSpeechRecognizer 流式识别 + 实时 RMS 电平；预热与同步快路径
    VoiceDraftParser          本地规则解析：金额/类型/分类/备注/地点/城市/日期（日期一律本地）
    DeepSeekParser            优先解析 + checkAvailability() 可用性检测；Key 存钥匙串
    DeepSeekKeyStore          钥匙串读写
    LocationService           Core Location 解析城市，文本含地名时不使用；失败静默降级
    CloudBackupService        备份/恢复（按 id 合并去重），失败不影响本地
  ViewModels/       首页 / 明细 / 统计 / 语音捕获（悬浮层状态机）/ 设置
  Views/            四个 Tab + VoiceCaptureOverlayView + PressDetector + TransactionFormView + 图表
  Assets.xcassets   AppIcon（1024×1024）
design/             交互稿（interaction-redesign.html）与 App Icon 源图
```

## 核心原则

- **本地优先**：明细/统计 100% 本地计算，无网络也能记账。
- **日期可信**：相对词与月份推断全部本地判断，任何情况下不被模型覆盖。
- **地名优先**：原话中出现省市/区县时优先于手机定位。
- **数据可靠**：保存写盘后重新读回校验，失败明确抛错。
- **优雅降级**：DeepSeek 未配置/不可用时无感回落本地规则，不阻塞、不弹错。

## 云端（可选）

按 `aliyun-setup.md` 部署后，在「设置」页填接口地址与 Token 即可使用备份/恢复。
需求与验收标准见 `三丰随口记-需求与开发提示词.md`。
