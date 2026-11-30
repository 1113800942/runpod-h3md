# H3MD Director - MiniMax H3 Long Video One-Click

Make 2-3 minute MiniMax H3 videos in ComfyUI: multi-shot stories, seamless long takes, motion copy, redraw of just a few seconds. This template gives you a ready ComfyUI with the whole H3MD toolchain installed and its models downloaded for you:

- **H3MD Director** - long MiniMax H3 videos (workflow *H3MD Director simple*)
- **H3MD Expression Studio** - drag sliders and see a face's expression change live, then export a RefMod or a picture (workflow *H3MD_Expression*)
- **H3MD Ref Splice** - cut and re-order a reference video into a new one (workflow *H3MD_Ref_Splice*)
- **Qwen Image 2.1 all-in-one edit** (optional, `H3MD_QWEN_IMAGE=1`) - make the reference pictures: edit, outfit swap, text, official prompt enhancer (workflow *Qwen_Image_2.1_AIO_Edit*)

Free and open source (AGPL-3.0). Author: YJ - [GitHub](https://github.com/1113800942/comfy-h3md-director) | [YouTube: YJ Lab](https://www.youtube.com/channel/UC1H4UDuSqD6M7BqLUlVy9lA) | [Civitai](https://civitai.com/user/1113800942188)

## Deploy

**[Deploy this template on Runpod](https://console.runpod.io/deploy?template=z2l9rlh12s&ref=l0on1mra)** (referral link)

No Runpod account yet? See **New to Runpod?** at the bottom first.

1. **GPU**: 24 GB VRAM or more (RTX 4090, RTX 5090, or a 48 GB card). 16 GB is the minimum H3MD supports.
2. **Password** (optional): add `COMFYUI_PASSWORD` (12+ characters) under *Environment Variables*. If you skip it, a password is made for you and printed in the pod's **Logs** (`[h3md] ... ComfyUI login`).
3. Keep the **volume at 120 GB** (the models take about 62 GB) and click **Deploy**. Want Qwen Image 2.1 too? Add `H3MD_QWEN_IMAGE=1` and make the volume **200 GB** (about 122 GB of models; the first start also installs its node packs, a few minutes longer).
4. Open **Logs** and wait for these two lines:
   - `ComfyUI is READY on port 8188` - the interface is up;
   - `[h3md] ... ALL MODELS READY` - the models are in place. About 5 minutes.
5. **Connect -> port 8188**. Any user name; password = your `COMFYUI_PASSWORD` or the one from the Logs.

## First video

1. In ComfyUI press **W** (Workflows) and open **H3MD Director simple**. A fresh ComfyUI starts on an empty canvas, so this step is needed.
2. Download the demo plan to your computer: [H3MD_demo_bluedress_seg1_v0.6.7_20261130_001.zip](https://github.com/1113800942/comfy-h3md-director/releases/download/0.6.7/H3MD_demo_bluedress_seg1_v0.6.7_20261130_001.zip) (one 12 s shot with its picture and music).
3. On the **H3MD Director** node click **Import plan...** -> pick the zip -> **Plan only** -> **Run**.

**Plan only** puts the demo's shot, picture and music into the workflow you already have open. *Plan + all settings* opens the package's own copy of the same 0.6.6 workflow in a new tab; both work.

Measured on an RTX 4090 pod (2026-11-28, H3MD 0.6.6): models ready 4.5 minutes after the pod started; this 12 s clip (704x1280, with audio) rendered in about 9 minutes.

To write your own shots, use the prompt guide that ships with H3MD: `custom_nodes/ComfyUI-H3MD-Director/skills/h3md-prompt/SKILL.md` (paste it into any chat AI).

## When you are done

**Stop or terminate the pod** - a running pod is billed by the hour even when idle. With the volume kept, a stopped pod only costs storage and the models are still there next time. Download your videos first (ComfyUI output panel, or FileBrowser on port 8080 if you set `FILEBROWSER_PASSWORD`).

## Options (environment variables)

| Variable | Default | What it does |
|---|---|---|
| `COMFYUI_PASSWORD` | made for you | ComfyUI login password, 12+ characters. Not set: one is made and printed in the Logs |
| `H3MD_TEXT_ENCODER` | `32b` | `32b` follows prompts best. `4b` saves 10+ GB of VRAM (also installs ComfyUI-ClipProj; switch the encoder inside the workflow's *Models & speed* subgraph). `both` downloads both |
| `H3MD_STYLE_LORAS` | `1` | Optional LoRAs the Control Panel recommends (H3MD skips any that are missing) |
| `H3MD_MOTION_COPY` | `0` | `1` also downloads the TARA motion-copy LoRA (install ComfyUI-BFSNodes from the Extensions manager) |
| `H3MD_FACE_REFINE` | `0` | `1` also downloads SAM 3.1 for face refine (the refine node pack is installed from the Extensions manager) |
| `H3MD_EXPRESSION` | `1` | H3MD Expression Studio and its face models (0.5 GB) |
| `H3MD_QWEN_IMAGE` | `0` | `1` adds the Qwen Image 2.1 all-in-one edit workflow: its 14 node packs and about 59 GB of models (the main model arrives as a BF16 GGUF and is turned into the BF16 safetensors the workflow loads), including the parts the workflow keeps switched off (ControlNet, AnyAngle, SeedVR2). Use a 200 GB volume. Style LoRAs are not included (the workflow skips missing ones) |
| `H3MD_UPDATE` | `1` | updates H3MD to the newest version on every start; `0` keeps the installed copy |
| `H3MD_REF` | `main` | H3MD branch or tag to install |
| `HF_TOKEN` | - | Optional Hugging Face token |

Multi-person swap needs ComfyUI-Viggle-Remake and its model; see the H3MD README.

## What this template is

- Runpod's official ComfyUI image, unchanged, plus one start script: [h3md-runpod.sh](https://github.com/1113800942/runpod-h3md/blob/main/h3md-runpod.sh). The script installs H3MD Director and downloads the models.
- Every model is downloaded by your pod straight from its author's Hugging Face repository. Each model has its own licence - check its model page before commercial use.
- Setup log: `/workspace/h3md-setup.log`. A download that was cut off resumes when you restart the pod.

## Trouble?

- **Asked for a password**: any user name; the password is your `COMFYUI_PASSWORD`, or the one printed in the Logs after `[h3md] ... ComfyUI login`.
- **Red nodes / missing models**: the download is still running - wait for `ALL MODELS READY`, then press `R` in ComfyUI.
- **Not enough disk space** in the log: redeploy with a 120 GB volume.
- Anything else: on the Director click **Report**, and attach the zip to a [GitHub issue](https://github.com/1113800942/comfy-h3md-director/issues).

## New to Runpod?

Create your account with this referral link **before** you deploy, and choose **Sign in with Google** (Runpod only counts referrals for Google sign-ups): https://runpod.io?ref=l0on1mra

After your first $10 top-up we both get bonus credits from Runpod (usually $5). It costs you nothing and supports H3MD's development.

---

**中文**：这是 H3MD 导演台的 Runpod 一键模板，一条龙：导演台出视频、微表情工作台（拖滑条即时看表情）、Ref Splice 剪参考视频；部署时加环境变量 `H3MD_QWEN_IMAGE=1` 还会装好 Qwen Image 2.1 全能编辑工作流（做参考图，硬盘请开 200 GB）。选 24 GB 以上显卡，在环境变量里填 `COMFYUI_PASSWORD`（至少 12 位），硬盘保持 120 GB，点 Deploy。日志出现 `ALL MODELS READY` 后打开 8188 端口，载入工作流 "H3MD Director simple"，在导演台点 Import plan 导入示例计划包就能跑。用完请关机，开着机器就一直计费。还没有 Runpod 账号的话，请先用这个推荐链接、选 Google 登录注册：https://runpod.io?ref=l0on1mra
