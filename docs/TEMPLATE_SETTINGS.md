# Runpod template settings (draft, before the first test)

Status legend: [verified] read or run today - [planned] my choice, not yet run on a real pod - [open] needs a decision or the test

| Setting | Value | Status |
|---|---|---|
| Name | H3MD Director - MiniMax H3 Long Video (One-Click) | [planned] |
| Type | Pod, NVIDIA, private until the test passes | [planned] |
| Image | runpod/comfyui:2.5.0-comfyuiv0.45.0-cuda12.8 | [verified] tag exists (Runpod catalog, 2026-11-27); [open] cuda12.8 vs cuda13.2 on RTX 5090 hosts - check in the test |
| Start command | entrypoint `bash -c`, cmd: `curl -fsSL --retry 5 -o /tmp/h3md-runpod.sh https://raw.githubusercontent.com/1113800942/runpod-h3md/main/h3md-runpod.sh && bash /tmp/h3md-runpod.sh; exec /start.sh` | [planned] same pattern as the public "Vidubus MiniMax H3" template; [open] https://raw.githubusercontent.com/1113800942/runpod-h3md/main/h3md-runpod.sh needs a GitHub home |
| Ports | 8188/http (ComfyUI), 8080/http (FileBrowser), 8888/http (Jupyter), 22/tcp | [verified] same as the official template |
| Container disk | 30 GB | [open] official uses 150 GB; confirm the smaller size in the test |
| Volume | 120 GB at /workspace | [planned] default models 61.1 GB + ComfyUI + cache + outputs |
| Env | COMFYUI_PASSWORD (user fills in, 12+ chars), H3MD_TEXT_ENCODER=32b, H3MD_STYLE_LORAS=1, H3MD_MOTION_COPY=0, H3MD_FACE_REFINE=0, H3MD_EXPRESSION=1, H3MD_QWEN_IMAGE=0 | [planned] v2 adds the last two |
| Volume with Qwen | 200 GB (default 62.2 GB + Qwen 59.4 GB = 121.6 GB of models, +14 GB briefly while the GGUF is converted, + venv packages, node packs 4.5 GB, outputs) | [planned] v2 |
| Recommended GPUs | RTX 4090, RTX 5090, L40S, RTX 6000 Ada, A40 | [planned] |
| Min VRAM | 24 GB | [planned] H3MD supports 16 GB, 24 GB+ recommended |

## Default downloads (sizes read from Hugging Face on 2026-11-27)

| Folder | File | GB |
|---|---|---|
| diffusion_models | minimax_h3_hybrid_fl2va_ref2va_b25-49-int8.safetensors | 21.0 |
| text_encoders | qwen3vl_32b_minimax_h3_int8_convrot.safetensors | 27.1 |
| vae | minimax_h3_video_vae_fp16.safetensors | 5.2 |
| vae | minimax_h3_audio_vae_fp32.safetensors | 0.6 |
| loras | minimax_h3_fl2v_turbo_4step_v1.2_768p_comfyui_bf16.safetensors | 2.0 |
| latent_upscale_models | h3_upscaler_lms_v0.1_fp32.safetensors | 1.4 |
| model_patches | minimax_h3_fun_controlnet_union_pruned_int8_convrot.safetensors | 2.3 |
| loras | minimax_h3_lms_v1.0_r64_r.safetensors | 1.2 |
| loras | H3_Combat_V2.safetensors | 0.2 |
| loras | H3 Motion_Repair_V2.safetensors (renamed from Motion_Repair_V2) | 0.2 |
| | **Total** | **61.1** |

Optional: 4B text encoder 5.1 + ClipProj 0.5 (H3MD_TEXT_ENCODER=4b/both), TARA LoRA 0.1 (H3MD_MOTION_COPY=1), SAM 3.1 1.7 (H3MD_FACE_REFINE=1). Everything on: 68.5 GB.

## What the real-pod test has to show

1. H3MD nodes are loaded on the very first ComfyUI start (no restart needed).
2. All default files download and pass the size check; time taken.
3. "H3MD Director simple" opens with no red nodes and no missing-model popup.
4. The demo plan imports and its 12 s shot renders to a video file.
5. Container disk 30 GB is enough; cuda12.8 image starts on the chosen GPU.
6. Stop -> Start keeps the models (second boot skips the downloads).
