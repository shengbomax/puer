# 普尔查 0.6.2 验证范围

| 范围 | 本版覆盖 |
| --- | --- |
| Mac | 主程序和内置运行时都有 arm64 与 x86_64。在 Intel 与 Apple 芯片的 macOS 15 上运行账号、SQLite 和工作台自检。挂载只读镜像，以 0.6.1 副本验证升级、备份、拒绝篡改和重复安装。 |
| Windows | x64、ARM64 和 x86 安装包分别检查机器类型、账号和工作台窗口、覆盖安装、凭据保护、卸载和项目保留。x64 还验证了从 0.6.1 升级。x86 测试在 64 位 Windows 上执行。 |
| Linux | Ubuntu 22.04 的 x64 与 ARM64 云端桌面安装 DEB，解压并启动 RPM 和 tar.xz 中的程序，检查密钥环、沙箱与界面。在 x64、ARM64 的 Debian 12 和 Fedora 45 官方容器中分别安装 DEB 和 RPM，验证依赖、架构、沙箱权限与桌面入口。容器检查未覆盖完整图形桌面。 |
| 账号与业务 | 用模拟账号检验访客权限、语言切换、登录和会话撤销。用合成数据测试查询、来源核对、脱敏、引用、导出和旧库迁移。用公开 DOI 实测文献查询、撤稿标记和关键词检索。 |
| 版本一致性 | [发布清单](desktop.json) 列出 10 个常规安装包。运行 [版本检查](../Tools/VerifyDesktop.py) 核对工程、客户端、工作流和说明。兼容旧升级器的两个附件另列。 |

## 本次发布的检查记录

[普尔查 0.6.2](https://github.com/shengbomax/wudengcha/releases/tag/0.6.2) 有 10 个常规安装包，另有 2 个供旧版升级的兼容包。下面的记录可查看具体运行环境和各项结果。

- [Mac 通用版](https://github.com/shengbomax/wudengcha/actions/runs/52762380623)分别在 Intel 和 Apple 芯片上挂载同一份 DMG，检查主程序、内置运行时和工作台。
- [Windows 三种架构](https://github.com/shengbomax/wudengcha/actions/runs/52762387293)和[Linux 两种架构](https://github.com/shengbomax/wudengcha/actions/runs/52762387574)的测试从发布页获取正式文件，先校验摘要，再运行程序。
- [官网实际下载](https://github.com/shengbomax/wudengcha/actions/runs/52763050613)覆盖 10 个安装包。Chrome 和 Edge 分别从下载页及教程页取得 Mac 通用版和 Windows x64 版，再安装 Windows x64 版。其他 8 个安装包由 Chrome 下载并校验。
- [旧版升级检查](https://github.com/shengbomax/wudengcha/actions/runs/52762405870)验证 Windows 客户端能找到本版，当前版本不会重复提示更新。[版本一致性检查](https://github.com/shengbomax/wudengcha/actions/runs/52764596111)核对主分支、发布标签、GitHub 工作流菜单、两个官网入口和三份 PDF 教程。

## 使用边界

- 设备会话和备案可跨设备使用，本机研究项目需要导出后另行迁移。会话隔离检查包含独立会话和模拟数据，未覆盖所有个人电脑、系统策略和网络组合。
- 登录需联网。验证码到达时间会受邮件服务、限流和垃圾邮件过滤影响。过期或已撤销的会话需要重新验证。
- 显示号段或网络归属无法确认个人身份、地址或实时位置。IP 和 AI 的功能测试包含模拟响应，第三方服务的即时可用性、返回数量与准确度可能变化。
- Mac 使用本机临时签名，未经 Apple 公证。Windows 安装包未做代码签名。下载后请先[核对对应文件的 SHA-256](Build.md)。
- 测试未覆盖所有实体设备、第三方登录和付费 AI 调用。

[数据处理范围](Account.md)　·　[使用说明](../README.md)
