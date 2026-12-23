# ZFilter 1.12 · 按目录选片与视频预览

## 直接打开未整理的项目

添加拍摄目录后，在左侧展开当前项目。点「第一天」会同时显示其下各个机位的素材，点「第一天 / 机位 A」只看这个分支。点击项目根目录可回到全部文件夹。选片页顶部的文件夹菜单在折叠侧栏后仍然可用。正式池与待删池各自记住当前目录。

浏览目录不会重排原文件。希望暂存的内容与项目平行且保留目录层次时，可以先在整理页启用影子模式。普通模式的视频暂存到项目内的 `DVideo-ZFilter`，该目录名保留给待删池使用。

## 操作

1. 点底部蓝色「视频」。纯视频项目会自动进入视频范围。预览条显示原始视频的首帧。
2. 用空格播放或暂停，用播放器进度条定位。左右键或 A、D 切换片段。按 T 切换预览条，按 I 看文件信息。
3. 用 Mac 右上角或 Windows 播放器下方的 LUT 菜单，选择拍摄时使用的曲线及色域。选「原片」可随时对照，切换视频时保留当前选择。普通 SDR 素材请关闭 LUT。
4. W 暂存当前视频，在待删池按 W 恢复。S 或 Delete 把当前视频移到系统废纸篓或回收站，按 ⌘Z 或 Ctrl+Z 撤回。视频操作仅针对当前文件，旁边的照片、代理对应的 RAW 视频和其他同名文件不会跟随。删除整个待删池会处理所有目录和媒体类型。

## 选择 Log 预设

| 相机 | 曲线与色域 |
| --- | --- |
| Nikon | N-Log / BT.2020 |
| Sony | S-Log3 / S-Gamut3.Cine、S-Log3 / S-Gamut3、S-Log2 / S-Gamut |
| Canon | C-Log2 / Cinema Gamut、C-Log3 / Cinema Gamut、C-Log3 / BT.2020 |
| Panasonic | V-Log / V-Gamut |
| Fujifilm | F-Log / F-Gamut、F-Log2 / F-Gamut、F-Log2 C / F-Gamut C |
| DJI | D-Log / D-Gamut。D-Log M 请导入相机对应的 LUT |
| Apple | Apple Log / BT.2020 |
| ARRI | LogC3 EI800 / AWG3、LogC4 / AWG4 |
| RED | Log3G10 / REDWideGamutRGB |

16 个内置预设由 [生成脚本](../tools/generate_luts.py) 使用 [Colour 0.4.7 的 Log 解码函数](https://colour.readthedocs.io/en/latest/generated/colour.log_decoding.html) 生成。每张 33 阶表使用相机曲线的逆变换、色域转换、高光压缩和 Rec.709 输出曲线。播放器按照用户选择处理解码后的 RGB，未自动判定机型、曲线或电平。文件的色彩标记、解码器的范围转换和显示设备都会影响观感。

内置表用于快速选片，未逐机校准。需要与厂商预览匹配时，导入厂商提供的标准三维 `.cube` 文件，支持 2–65 阶、0–1 输入、最大 32 MB。LUT 仅用于播放，不转码、不写回原文件。1D 曲线、组合 LUT 和非标准输入范围暂不支持。

## 播放兼容性

扫描识别 MOV、MP4、M4V、AVI、MKV、MTS、M2TS。播放取决于容器中的编码及系统解码能力。Mac 使用 AVFoundation 和 Core Image，Windows 使用 Qt Multimedia。建议优先使用 H.264 或 HEVC 的 MOV／MP4。NEV、R3D 等摄影机 RAW 视频保留原有整理能力，选片时可播放对应的普通视频代理。

本次验证使用生成的视频测试图和灰阶信号。Mac 实测 H.264 MP4、10 位 HEVC MOV、LUT 输出像素、视频切换、暂存恢复、系统废纸篓撤销和影子目录。N-Log 合成中灰在应用预设前后，解码帧的 8 位通道数值从 93 变为 105，接近 Rec.709 的目标值 104。该检查不覆盖各相机的实际录制差异。
