# 图标自定义（IconCustom）

微信图标缩放插件。七个界面各配一个独立开关，比例单独可调，默认 100% 即完全不改变微信外观。
本包是「自定义图标大小」与「图标大小·扩展」两个插件的功能合集，装这一个就够。

| 分组 | 开关 | Hook 的类 | 缩放对象 | 上限 |
| --- | --- | --- | --- | --- |
| 会话与列表 | 好友头像 | `ContactsItemView` / `CommonMessageCellView` / `NewMainFrameCell` | 联系人 `MMHeadImageView` 头像壳 | 125% |
| 会话与列表 | 公众号头像 | 同上（按 `isBrandContact` 分流） | 公众号头像 | 125% |
| 会话与列表 | 聊天输入栏图标 | `MMInputToolView` | 三个按钮的 `imageView` | 150% |
| 会话与列表 | ＋面板功能图标 | `SelectAttachmentView` | `m_arrAttachmentButton` 中的唯一居中内图 | 150% |
| 界面图标 | 底栏 4 个图标 | `MMTabBarItemView` | 子 `MMWebImageView` 27×27 | 150% |
| 界面图标 | 长按菜单图标 | `MMMenuItemView` | 子 `UIImageView` 19×19 | 150% |
| 界面图标 | 其他界面图标（全局） | `MMTableViewCell` | `contentView` 内 22×22 方形图标 | 150% |

## 安装

1. 先卸载旧的两个包（`com.zuotian.customiconsize`、`com.zuotian.iconsizeex`）。本包在
   `control` 里声明了 `Conflicts`，安装器会提示移除；手动先卸载更稳妥。
2. 安装 `com.zuotian.iconcustom_1.0.0_iphoneos-arm64e.deb`。
3. 杀掉微信重开，入口在「我 → 设置」的插件收纳里，标题「图标自定义」。

首次启动会把旧包已调好的比例导入一次（`seeded` 标记，恢复默认后不会重新导入），
所以不用重新调。

## 结构

两个运行时模块互不共享状态，各管各的 IMP 槽、弱引用 owner 表与计数器：

- `Sources/ICCCoreRuntime.m` —— 会话与列表四路，源自 8.0.54 头部结构，运行时校验。
- `Sources/ICCExtraRuntime.m` —— 界面图标三路，源自 8.0.78 真机视图结构证据。
- `Sources/ICCRuntime.m` —— 只做启动/刷新/状态合并，不含任何 hook。

## 安全边界

- **只改表现层**：`CABasicAnimation`（`additive=YES`、`cumulative=NO`、`duration=0`、`fillMode=both`）
  叠加在 `layer` 上；`frame`、`bounds`、点击区域、图片内容一律不动。
- **fail-closed 选叶**：界面图标必须是容器内**唯一**可见、有图、尺寸与方形度都在窗口内的
  `UIImageView`；候选 0 个或 2 个以上即放弃。＋面板要求「恰一个全尺寸背景图 + 恰一个居中内图」。
- **ABI 校验**：hook 前校验类存在、是 `UIView` 子类、目标方法签名匹配，不符即跳过该类。
- **身份校验**：头像只在 `CContact` 与 `MMHeadImageView` 的用户名相等时才处理，仅用于防串行，
  不保留、不导出。
- **无版本号分支**：识别全靠运行时结构与几何约束，结构变更时表现为「不生效」而不是崩溃。
- **隐私**：不打日志、不采集类名样本、不枚举窗口、不读写文件、不联网。

## 构建

推送到 `main` 触发 GitHub Actions（`macos-15` + Xcode 16.4 + RootHide Theos 固定 commit +
iPhoneOS16.5 SDK）。流水线依次执行：源码审计 → 策略 C 测试 → 离线模型测试 → 打包 →
真实产物审计（ar 结构、control 字段、tar 成员与属主、`arm64`+`arm64e` 双切片、注入过滤只含
`com.tencent.xin`）。

本地复现：

```sh
python3 scripts/preflight.py --source .
python3 scripts/test_model.py
cc -std=c11 -Wall -Wextra -Werror -o /tmp/test_policy scripts/test_policy.c -lm && /tmp/test_policy
```

## 已知限制

- 头像上限 125%：行高固定，再放大只会互相重叠。
- 长按菜单里用序列帧动画的项（没有静态图）会被跳过，属设计行为。
- 比例超过约 130% 时图标可能盖住相邻元素——这是叠加缩放，不是重新排版。
