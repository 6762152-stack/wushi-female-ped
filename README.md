# wushi_female — GitHub Actions 云端编译包

不用 Windows 电脑，把 CodeWalker XML 编译成游戏用的二进制 `.ydd` / `.yft` / `.ytd`
并打成 `dlc.rpf` 的方案：用 GitHub 免费的 Windows 云端机器跑，**不用花钱**。

## 原理

- 编译用 **GTAExtractor**（gta5-mods.com 上的免费命令行工具，作者 InfiniteQuestion，
  用的就是 CodeWalker 的 API，所以转出来的二进制和 CodeWalker 手工编译的一样）。
  它是 .NET 8 程序，GitHub 的 Windows 机器自带 .NET 8，直接能跑。
- `GTAExtractor.exe xxx.ydd.xml` → 生成二进制 `.ydd`；传一个文件夹给它 → 打成 `.rpf`。
- 打包结构按经典 addon ped（meth0d 的 addonpeds 布局）和已验证的 DLC 规范：
  `dlc.rpf` → `content.xml`、`setup2.xml`、`x64/data/peds.meta`、
  `x64/models/cdimages/streamedpeds.rpf`（里面是 `.yft` `.ymt` `.ydd` `.ytd`）。
- 脚本最后会把 `dlc.rpf` 再解开一遍，确认 4 个二进制文件都在且文件头正确
  （`RSC7`），才算成功。

## 这个包里有什么

```
gh-actions/
├── README.md                          # 本文件
├── build.ps1                          # 编译 + 打包 + 验证脚本（在云端机器上跑）
├── .github/workflows/build-ped.yml    # GitHub Actions 工作流
└── source/
    ├── codewalker_source/             # 3 个 XML + 二进制 .ymt + 9 个 DDS 贴图
    ├── peds.meta                      # 注册信息（模型名 wushi_female）
    ├── content.xml                    # DLC 清单（按已验证的 DLC 规范写）
    └── setup2.xml                     # DLC 注册信息（设备名 dlc_wushifemale）
```

## 使用步骤（需要用户操作，约 10 分钟）

1. 在 GitHub 上新建一个仓库（建议 **Public** 公开仓库，Actions 免费额度无限；
   私有仓库免费版每月也有 2000 分钟 Windows 额度，这次构建只要几分钟）。
   仓库名随便起，比如 `wushi-female-ped`。
2. 把 `gh-actions/` 里的**全部内容**传进仓库根目录
   （`.github/` 文件夹也要传，`source/` 也要传）。
   可以在 GitHub 网页上点 "Add file → Upload files" 直接拖进去；
   或者用 git push。
3. 打开仓库的 **Actions** 标签页 → 左边选
   **"Build wushi_female ped (XML -> binary -> dlc.rpf)"** → 点
   **"Run workflow"** → **"Run workflow"**。
4. 等几分钟，构建成功后点进去，底部 **Artifacts** 里下载
   **`wushi_female_dlc`**，里面就是 `dlc.rpf`。
5. 把 `dlc.rpf` 传到手机 → GTAV Master → 模组管理 → 资源模组 →
   导入 MOD → 进游戏用 Menyoo 刷 `wushi_female`。

## 注意事项（实话）

- **这套流程还没在云端真正跑过**，是按工具文档准备好的。YAML 和 XML 我都校验过，
  但 GTAExtractor 在云端机器上的实际表现（比如它会不会因为找不到 GTA5.exe 而
  报错）只有跑一次才知道。如果构建失败，把失败日志发回来，我再修。
- GTAExtractor 是社区工具（不是 CodeWalker 官方出品），从 gta5-mods.com 下载，
  gta5-mods 页面标注了已通过病毒扫描。它只在一次性的 GitHub 云端机器里运行，
  不碰你的电脑和手机。
- 如果云端构建失败，备选方案：**gta.mics.dev 的 XML Converter**（网页工具，
  免费版单次上传上限 25 MB，这套 XML + 贴图约 22 MB 刚好够；XML 转游戏文件
  需要 Discord 登录），或者找一台 Windows 电脑用 CodeWalker 手工编译
  （步骤在 `../README_IMPORT.md`）。
- `dlc.rpf` 拿到后也不能保证 100% 进游戏不闪退：骨架验证通过了，但袍子是整件
  网格、剑焊在身上，效果见 `../REPORT.md`。
