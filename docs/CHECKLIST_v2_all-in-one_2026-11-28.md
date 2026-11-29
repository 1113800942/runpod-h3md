# 清单 runpod-h3md v2：一条龙模板（导演台 + 微表情 + Ref Splice + Qwen Image 2.1 开关）2026-11-28

## 0. 目标与范围（2026-11-28 16:07 用户确认）

- 起因：有人问微表情能不能上 RunningHub。结论：RH 的 AI 应用只露普通输入，表情工作台（拖滑条即时看效果）用不了，每改一次就得重跑，没有意义 → **不做 RH 专用版**。
- 改为：在现有 RunPod 模板（z2l9rlh12s，一个链接）里做成一条龙：Qwen Image 2.1 出参考图 → 导演台出视频 → 微表情编辑表情 → Ref Splice 剪辑。
- runpod-h3md 仓库以后专门放 RunPod 的各种启动脚本。
- 默认开：导演台、微表情、Ref Splice。开关：Qwen Image 2.1（模型大，**默认关**，部署时设 `H3MD_QWEN_IMAGE=1` 才下载）。
- 不在范围：RH 版、单独新模板、改导演台 / 微表情本身的代码。

## 1. 新旧对照

### 新增

| 项目 | 旧 | 新 |
|---|---|---|
| 微表情节点包 | 没装 | 开机装 ComfyUI-H3MD-Expression（0.8.0，无 pip 依赖） |
| LivePortrait 权重（5 个，约 0.52 GB） | — | 写进下载清单，后台预下载到 models/liveportrait，第一次打开工作台不用等 |
| 微表情示例工作流 | — | 复制 H3MD_Expression.json 到工作流列表 |
| Ref Splice 示例工作流 | 节点已在导演台包里，但工作流没放进列表 | 复制 H3MD_Ref_Splice_0.6.2.json 到工作流列表 |
| Qwen Image 2.1 开关 | — | `H3MD_QWEN_IMAGE`（默认 0）：下载用户 "Qwen2.1 image editor" 工作流用到的模型 + 放入该工作流 |

### 修改

| 项目 | 旧 | 新 |
|---|---|---|
| 工作流复制 | 只复制 "H3MD Director simple" | 复制全部一条龙工作流（缺哪个跳过哪个） |
| 模板说明 README | 只讲导演台 | 加微表情 / Ref Splice / Qwen 开关的说明和用法；中文段同步 |
| docs/TEMPLATE_SETTINGS.md | 环境变量没有 Qwen | 加 `H3MD_QWEN_IMAGE=0`；硬盘大小按 Qwen 开时的总量复核 |
| 日志开头一行 | 只列导演台开关 | 加 qwen_image 开关 |

### 删除 / 不变

| 项目 | 说明 |
|---|---|
| 删除 | 无 |
| 不变 | 导演台下载清单、密码逻辑、推广文字和链接、模板 id |

## 2. 待确认 / 未知

- [ ] Qwen Image 2.1 工作流文件 "Qwen2.1 image editor.json" 在用户电脑上，需要读到它才能确定模型文件名、来源和要装的节点包（含官方提示词增强器用的是什么）。
- [ ] Qwen 开时总下载量和硬盘建议（读到工作流后算）。

## 2b. Qwen 开关的来源清单（16:30 查清）

工作流：用户 Civitai 版（EP07，E:\教学视频\EP07-QWEN IAMGE 2.1\qwen_image_2_1_图片编辑+官方提示词增强.json，149 333 字节 = Civitai 145.83 KB）。Civitai 下载要登录 → 文件放进本仓库，改英文名。范围：主流程 + 旁路部分（ControlNet、AnyAngle、SeedVR2、VOSR2）都下载（用户 16:22 确认）。

| 工作流里的文件 | 公开来源 | 备注 |
|---|---|---|
| qwen-image-2.1-UC-BF16_bf16.safetensors | KasugaiSakura/Qwen-Image-2.1-Uncensored-Abenzerps-GGUF | 那里的 BF16 是 GGUF 格式（核对过文件头）；用户本地的是从它转出来的。决定：模板用同仓库的 qwen-image-2.1-UC-int8_convrot.safetensors（7.26 GB，核心 UNETLoader 直接能读），工作流文件改指向它 |
| qwen3-vl-8b-heretic-1.3.0-int8convrot.safetensors | craftingmod/Qwen3-VL-8B-Heretic-INT8 | 大小一致 10 979 853 342 |
| Qwqen21 2 step lora v1.5 …v1_5.safetensors | linoyts/Qwen-Image-2.1-DMD2-2steps / pytorch_lora_weights_v1_5.safetensors | 大小一致；按工作流里的名字存盘 |
| qwenimage-pe/pe_i2i_heretic-Q4_K_M.gguf + mmproj | pottokao/Qwen-Image-2.1-PE-I2I-Heretic-GGUF | |
| qwenimage-pe/pe_t2i_heretic-Q4_K_M.gguf | pottokao/Qwen-Image-2.1-PE-T2I-Heretic-GGUF | |
| qwen_image_2.1_vae_bf16.safetensors | Comfy-Org/Qwen-Image-2.1 | |
| 旁路：qwen_image_2.1_bf16 / turbo_bf16 | Comfy-Org/Qwen-Image-2.1 | 各 14.2 GB —— 待定是否下载（只是备选主模型） |
| 旁路：Qwen-Image-2.1-Fun-Controlnet-Union-ComfyUI、QI2.1_AnyAngle、SeedVR2 3b fp16 + ema_vae、VOSR2 | 待查 | |

节点包（共 15 个，都要装，工作流才不出红框）：Comfyroll、Custom-Scripts、KJNodes、xiaowuapple-pixel/ComfyUI-Prompt-Enhancer（提示词增强 GGUF）、controlnet_aux、LayerStyle、T8 MultiAngle、T8 Fun-Controlnet-Union、rgthree、WAS、CRT-Nodes（计时器）、Comfy-Canvas、tl2012tl 的 TE-Speed-VOSR2 / TE-Speed-SeedVR2 / TE_MAN（文字显示、服装/姿势图库）。
风险：controlnet_aux、LayerStyle、WAS 的 pip 依赖多，可能和官方镜像的 torch 冲突 → 装之前逐个查 requirements，有冲突先报告。

### 2c. 16:55 新发现：有 3 个节点包只有 Windows 版

tl2012tl 的 TE-Speed-VOSR2、TE-Speed-SeedVR2、TE_MAN 都是编译好的 Windows 文件（.pyd，README 写明只支持 Windows x64），在 RunPod（Linux）上加载不了。工作流里 TE-Speed-VOSR2 那三个节点是开着的（主流程），SeedVR2 和文字显示是旁路的。
另外 CRT-Nodes（只为一个计时器节点）依赖很重（whisper、omnivoice、ultralytics 等），可能动到 torch。
服装 / 姿势图库来自 wangweihong/comfyui-costume-gallery、comfyui-pose-gallery：纯 Python，Linux 能用（仓库分别 2.9 GB、1.4 GB，自带图库）。
提示词增强：xiaowuapple-pixel/ComfyUI-Prompt-Enhancer + JamePeng 的 llama-cpp-python 0.3.46 cu128 Linux 预编译轮子（和镜像的 CUDA 12.8 对得上），GGUF 放 models/LLM/qwenimage-pe/。
旁路模型来源：ControlNet union = t8star/Qwen-Image-2.1-Fun-Controlnet-Union-Comfy（大小一致）；AnyAngle = lilylilith/QI_2.1_AnyAngle；SeedVR2 3b fp16 + ema_vae = numz/SeedVR2_comfyUI。
备选主模型 bf16 / turbo：不下（用户 16:44）。

建议：模板里放一份"Linux 版"工作流 —— TE-Speed-VOSR2 换成官方 ComfyUI-VOSR2（ylchen333），TE-Speed-SeedVR2 换成官方 SeedVR2（numz/ComfyUI-SeedVR2_VideoUpscaler），文字显示换 pysssss ShowText，删掉计时器。用户本机两个官方包都装着，可以先在本机打开核对没有红框。待用户同意。

## 3. 行动计划（先全局、后单项）

1. 读 Qwen 工作流 → 列出模型 / 节点包 / 许可证，检查依赖会不会和导演台冲突。
2. 全局改动：脚本里把"装包"和"复制工作流"改成列表式（一处改，所有工具通用）。
3. 单项：加微表情包 + LivePortrait 权重。
4. 单项：放入 Ref Splice 工作流。
5. 单项：Qwen 开关（模型 + 节点 + 工作流）。
6. 更新 README（英文 + 中文段）、TEMPLATE_SETTINGS.md。
7. 自查：bash -n、清单里每个下载地址 + 大小核对一遍。
8. **真机测试（花钱）**：先报价，用户同意后开一台 4090，测：三个工作流都在、微表情工作台界面在 RunPod 上正常显示、Qwen 开关一次。测完关机删机。
9. 推送到 main（模板拉的是 main 上的脚本，所以测过才推）；更新本清单结果。

## 3b. 17:05 已实现（分支 all-in-one）

| 项目 | 做法 |
|---|---|
| Linux 版 Qwen 工作流 | workflows/Qwen_Image_2.1_AIO_Edit.json：TE-Speed-VOSR2 → 官方 VOSR2ModelLoader + VOSR2Upscale（倍率 1、tile 512/32、VAE tile 1024/32、wavelet，同原设置）；TE-Speed-SeedVR2 → 官方 DiT 加载 + VAE 加载 + SeedVR2VideoUpscaler（仍旁路；2160、lab）；删 TE 文字显示（用户 16:57）和 CRT 计时器；主模型保持 UC BF16（17:20 改正）。其余节点、连线、分组、LoRA 原样。连线前后对应已脚本校验 |
| 本机核对用副本 | D:\Comfy-Desktop\ComfyUI-Shared\output\Qwen_Image_2.1_AIO_Edit_Runpod_check.json |
| 节点包安装 | 15 个包；首次开机脚本先替 /start.sh 做它自己的两步（复制 baked ComfyUI、同样方式建 venv），依赖装进卷上的持久 venv，带镜像的 torch 锁定 + numpy 锁定；每包成功后打标记，下次开机跳过 |
| 同名模块冲突 | 装完后 opencv 只留 contrib 版、onnxruntime 只留 GPU 版 |
| 提示词增强 | llama-cpp-python 0.3.46 cu128 cp312 Linux 轮子（地址核对 200） |
| 下载清单 | Qwen 15 个文件 52.4 GB，22 个新地址逐个核对大小全部一致；VOSR2 的 DINOv2 由节点首次使用时自己下载转换 |
| 风格 LoRA | 不下载（Civitai 页本来就不含；rgthree 遇到缺的会跳过不报错） |
| 说明 | README（英文 + 中文段）、TEMPLATE_SETTINGS 已更新；Qwen 开时硬盘建议 200 GB |

## 4. 变更记录

- 2026-11-28 16:10 清单建立。
- 2026-11-28 16:20 分支 all-in-one：完成第 2–4 步（工作流改为列表复制；装微表情包；LivePortrait 5 个权重排在下载清单最前面，几秒就到位，避免工作台首次打开时自己去下；放入 Ref Splice 和微表情工作流；新开关 H3MD_EXPRESSION 默认 1，H3MD_QWEN_IMAGE 先占位默认 0）。bash -n 通过，清单输出核对过。main 未动，模板不受影响。
- 卡在第 1/5 步：需要读到 Qwen2.1 image editor.json。
- 2026-11-28 16:35 Qwen 来源查清（见 2b）；还差旁路模型来源 + 15 个节点包的依赖检查。
- 2026-11-28 17:05 第 1–7 步完成（见 3b）。等：用户本机打开核对副本有没有红框；然后报价真机测试。
- 2026-11-28 17:20 **改正**（用户 17:10）：主模型不能换 int8 —— 2 步加速 LoRA 是在 BF16 上调的。改为：开机下载公开的 UC BF16 GGUF（14.23 GB），用 tools/gguf_bf16_to_safetensors.py（纯标准库）原样转成 qwen-image-2.1-UC-BF16_bf16.safetensors，再删 GGUF；工作流的主模型名恢复原样。核对：转出来的表头（297 个张量的名字、BF16、形状、偏移）与用户本机文件的表头哈希完全一致（530a2eae…）；抽三个张量（第一个、中间、最后一个）各 64 KB 字节哈希也一致。Qwen 下载变为 59.4 GB，转换时多占 14 GB；200 GB 硬盘仍够。
- 2026-11-28 17:30 服装 / 姿势图库（wangweihong 两个包，用户本机没装）改用 ComfyUI-PoseAtlas（MIT，用户本机已装；一个包含姿势 + 服饰 + 肖像三套图库）：工作流里 702 / 703 换成两个 PoseAtlasLoader（服饰 / 姿势），位置、连线目标、旁路状态不变；节点包变 14 个，少下 4.3 GB；开机后台用它自带脚本下缩略图 + 姿势和服饰原图（肖像原图 4.6 GB 不下）。
- 2026-11-28 17:40 源工作流改为用户 17:27 刚改好的本机版（D:\Comfy-Desktop\ComfyUI-Installs\ComfyUI (1)\ComfyUI\user\default\workflows\qwen_image_2_1_图片编辑+官方提示词增强.json）：与 EP07 相比只差两个图库节点换成**一个** PoseAtlas 节点（姿势 / 服饰 / 肖像三合一，连到文本编码和提示词增强各一个图片口）。按这份的开关状态：VOSR2 旁路、SeedVR2 开启。Linux 版 84 个节点、88 条连线，校验通过。
- 2026-11-28 18:05 真机测试中发现（用户截图）：**H3MD Expression 0.8.0 示例工作流的分组标题中文是乱码**（UTF-8 被当成 cp1252 存了）。E 盘发布副本和 D 盘安装已修好；GitHub main 已推（2e0b471，用户 18:10 同意）。用户截图里的其他红框：模型还在下载（缺模型提示是正常的）；Ref Splice 的 Load Video 是占位文件名 your_source_video.mp4（本机一样，需用户自己拖视频进去）。
- 2026-11-28 18:38 真机测试（Pod vfptygmalnzjt1，RTX 4090 Secure $0.89/h，EUR-IS-2，200 GB）：
  - 首次开机：节点包 + pip 6 分钟；模型 114 GB 约 41 分钟下完（约 70 MB/s；含旧脚本里 PoseAtlas 挡了 3 分钟）；GGUF→BF16 转换 1 分 47 秒；转出文件表头哈希 530a2eae… 和抽样数据哈希与用户本机一致。
  - ComfyUI 节点表核对：Qwen 工作流 84 个节点全部存在；微表情、Ref Splice 无缺失。llama-cpp-python、opencv-contrib（含 ximgproc）、onnxruntime-gpu（CUDA/TensorRT provider）在 venv 里都能 import。
  - 关机→开机：16 个包"已安装"跳过，模型 0 GB 待下，ComfyUI 约 1 分钟起来。顺手修：opencv 清理只看 venv 自己的包（3bad025），不再每次开机重做。
  - 修掉的问题：llama-cpp-python --no-deps（d7c8265）；PoseAtlas 图片后台下（d7c8265）；微表情示例工作流标题乱码（Expression main 2e0b471）。
  - 旧问题（与本次无关，待查）：H3MD Director simple 里 BFSMiniMaxH3NativeTemporal 节点在模板机上缺失（BFSNodes 未装）。
  - 待用户：浏览器里拖微表情滑条看即时效果；Qwen 跑一张图（含提示词增强）。Pod 已暂停（只算存储费），用户回来后再开。
- 2026-11-28 19:58 用户在测试机上把所有工作流跑了一遍，都正常（微表情、Qwen 含提示词增强、导演台、Ref Splice）。all-in-one 已快进合并到 main（c843b99），公开模板从现在起用新脚本；模板环境变量加上 H3MD_EXPRESSION=1、H3MD_QWEN_IMAGE=0（已回读确认）。测试机 vfptygmalnzjt1 已删除（回读 404）。测试共开机约 1 小时 20 分钟，约 1.2 美元。
- 2026-11-28 20:03 Runpod 控制台模板说明页已换成新 README（用户 19:57 同意；用 Chrome 在控制台保存，API 回读确认，环境变量保持不变）。BFSMiniMaxH3NativeTemporal：用户确认它只在点开动作复刻模块时启用，平时旁路，不算问题。本次全部完成。
