# ZFilter 1.12.2 · 按目录选片与视频预览

## 直接打开未整理的项目

添加拍摄目录后，在左侧展开当前项目。点「第一天」会同时显示其下各个机位的素材，点「第一天 / 机位 A」只看这个分支。点击项目根目录可回到全部文件夹。选片页顶部的文件夹菜单在折叠侧栏后仍然可用。正式池与待删池各自记住当前目录。

浏览目录不会重排原文件。希望暂存的内容与项目平行且保留目录层次时，可以先在整理页启用影子模式。普通模式的视频暂存到项目内的 `DVideo-ZFilter`，该目录名保留给待删池使用。

## 操作

1. 点底部蓝色「视频」。纯视频项目会自动进入视频范围。预览条显示原始视频的首帧。
2. 用空格播放或暂停，拖动画面下方的进度条定位。Mac 播放控件与底部菜单对齐，空间不足时在菜单上方单独占一行。左右键或 A、D 切换片段。按 T 切换预览条，按 I 看文件信息。
3. 用 Mac 右上角或 Windows 播放器下方的 LUT 菜单，选择拍摄时使用的曲线及色域。选「原片」可随时对照，切换视频时保留当前选择。普通 SDR 素材请关闭 LUT。
4. W 暂存当前视频，在待删池按 W 恢复。S 或 Delete 把当前视频移到系统废纸篓或回收站，按 ⌘Z 或 Ctrl+Z 撤回。视频操作仅针对当前文件，旁边的照片、代理对应的 RAW 视频和其他同名文件不会跟随。删除整个待删池会处理所有目录和媒体类型。

## 选择 Log 预设

本机包内含 17 份 Resolve 原始三维 LUT。菜单名称标注输入与输出，选取时要同时匹配曲线、色域和机型。

| 相机 | Resolve 预设 |
| --- | --- |
| Nikon | N-Log BT.2020 → Rec.709 BT.1886 |
| Sony | S-Log3 / S-Gamut3.Cine → LC-709、LC-709 Type A、Cine+709 |
| Panasonic | V-Log → V-709 |
| RED | RWG Log3G10 → Rec.709 BT.1886，中或低对比度，R2 Medium |
| Blackmagic | Gen 5 Film → Video、Extended Video，Pocket 4K 和 6K Film → Extended Video v4 |
| DJI | X7、Phantom 4 的 D-Log → Rec.709。D-Log M 请单独导入对应表 |
| Olympus | OM-Log400 → BT.709 |
| Samsung | Samsung Log → Rec.709 |
| ARRI | Alexa LogC → Rec.709 |
| Leica | Pure L-Log → Rec.709 Gamma 2.4 |

文件来自本机 Resolve 系统 LUT 库，Leica 表来自 Resolve 应用资源。原始 33 阶和 65 阶网格保持不变。ARRI DAT 在载入时按蓝通道优先的顺序读取。播放器不会自动推断拍摄曲线。解码器、电平、插值和显示色彩管理会影响与 Resolve 的视觉匹配。

未提供匹配原表的曲线已移除，包含 Canon C-Log2/3、富士 F-Log 和 Apple Log。可以导入标准三维 `.cube` 文件，支持 2–65 阶、0–1 输入、最大 32 MB。LUT 仅用于播放，不转码、不写回原文件。1D 曲线、组合 LUT 和非标准输入范围暂不支持。

本地构建前可运行 `python3 tools/copy_resolve_luts.py`，从已安装的 Resolve 复制本机表格。公开代码和云端测试构建不包含这些资源。

## 播放兼容性

扫描识别 MOV、MP4、M4V、AVI、MKV、MTS、M2TS。播放取决于容器中的编码及系统解码能力。Mac 使用 AVFoundation 和 Core Image，Windows 使用 Qt Multimedia。建议优先使用 H.264 或 HEVC 的 MOV／MP4。NEV、R3D 等摄影机 RAW 视频保留原有整理能力，选片时可播放对应的普通视频代理。
