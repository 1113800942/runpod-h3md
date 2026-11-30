#!/usr/bin/env bash
# h3md-runpod.sh - H3MD Director on Runpod's official ComfyUI image.
#
# Called from the template's start command, right before /start.sh:
#   1. (blocking, a few seconds) puts ComfyUI-H3MD-Director into custom_nodes, so
#      ComfyUI loads it on its very first start;
#   2. (background) downloads the models the "H3MD Director simple" workflow uses,
#      straight from their authors' Hugging Face repos, and copies the example
#      workflow and demo plan into place.
#
# It does not touch ComfyUI itself, torch or the image's own custom nodes.
# Files that are already complete are skipped (second boot, network volume).
# Log: the pod's "Logs" tab and /workspace/h3md-setup.log
#
# Switches (template environment variables):
#   H3MD_REF           branch or tag of H3MD to install            (default: main)
#   H3MD_UPDATE        1 = update H3MD to the newest on every start (default: 1; 0 = keep the installed copy)
#   H3MD_TEXT_ENCODER  32b | 4b | both                             (default: 32b)
#   H3MD_STYLE_LORAS   1 = optional LoRAs the Control Panel recommends (default: 1)
#   H3MD_MOTION_COPY   1 = TARA motion-copy LoRA                   (default: 0)
#   H3MD_FACE_REFINE   1 = SAM 3.1 for face refine                 (default: 0)
#   H3MD_EXPRESSION    1 = H3MD Expression Studio + LivePortrait weights (default: 1)
#   H3MD_QWEN_IMAGE    1 = Qwen Image 2.1 all-in-one edit workflow: 14 node packs, their pip
#                      dependencies and ~52 GB of models (first boot takes longer) (default: 0)
#   H3MD_SCRIPTS_REF   branch of runpod-h3md to fetch extra files from  (default: main)
#   H3MD_SKIP_MODELS   1 = install the nodes only                  (default: 0)
#   COMFYUI_PASSWORD   ComfyUI login password, 12+ characters. Not set = one is made and
#                      printed in this log.
#   HF_TOKEN           optional Hugging Face token (higher rate limits)
#
# AGPL-3.0-or-later, same as H3MD Director. https://github.com/1113800942/comfy-h3md-director
set -u

COMFY=/workspace/runpod-slim/ComfyUI
BAKED=/opt/comfyui-baked
LOG=/workspace/h3md-setup.log
H3MD_REPO=https://github.com/1113800942/comfy-h3md-director
H3MD_DIR_NAME=ComfyUI-H3MD-Director
CLIPPROJ_REPO=https://github.com/nicolab28/ComfyUI-ClipProj
EXPR_REPO=https://github.com/1113800942/ComfyUI-H3MD-Expression
EXPR_DIR_NAME=ComfyUI-H3MD-Expression
DEMO_PLAN_URL=https://github.com/1113800942/comfy-h3md-director/releases/download/0.6.7/H3MD_demo_bluedress_seg1_v0.6.7_20261130_001.zip

H3MD_REF="${H3MD_REF:-main}"
H3MD_UPDATE="${H3MD_UPDATE:-1}"
H3MD_TEXT_ENCODER="${H3MD_TEXT_ENCODER:-32b}"
H3MD_STYLE_LORAS="${H3MD_STYLE_LORAS:-1}"
H3MD_MOTION_COPY="${H3MD_MOTION_COPY:-0}"
H3MD_FACE_REFINE="${H3MD_FACE_REFINE:-0}"
H3MD_EXPRESSION="${H3MD_EXPRESSION:-1}"
H3MD_QWEN_IMAGE="${H3MD_QWEN_IMAGE:-0}"
H3MD_SCRIPTS_REF="${H3MD_SCRIPTS_REF:-main}"
SCRIPTS_RAW=https://raw.githubusercontent.com/1113800942/runpod-h3md/$H3MD_SCRIPTS_REF
VENV=$COMFY/.venv-cu128
QWEN_WF="Qwen_Image_2.1_AIO_Edit.json"
QWEN_UNET="qwen-image-2.1-UC-BF16_bf16.safetensors"
H3MD_SKIP_MODELS="${H3MD_SKIP_MODELS:-0}"

HF=https://huggingface.co

mkdir -p /workspace
say() { echo "[h3md] $(date -u +%H:%M:%S) $*" | tee -a "$LOG"; }

# ---------------------------------------------------------------- 0. password
# The image starts ComfyUI only when COMFYUI_PASSWORD has 12+ characters. If the pod was deployed
# without one, make one, hand it to /start.sh through /tmp/h3md.env (the template's start command
# sources it) and show it here: this log is visible to the pod's owner only.
PW_NOW="${COMFYUI_PASSWORD:-}"
if [ "${#PW_NOW}" -lt 12 ]; then
  if [ -s /workspace/h3md-password.txt ]; then
    GEN_PW="$(head -n1 /workspace/h3md-password.txt)"
  else
    GEN_PW="h3md-$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-20)"
    ( umask 077; echo "$GEN_PW" > /workspace/h3md-password.txt )
  fi
  printf 'export COMFYUI_PASSWORD=%s\n' "$GEN_PW" > /tmp/h3md.env
  say "No COMFYUI_PASSWORD was set (or it was shorter than 12 characters), so one was made for this pod."
  say "ComfyUI login: any user name, password: $GEN_PW   (also in /workspace/h3md-password.txt)"
fi

# ---------------------------------------------------------------- 1. nodes
# First boot: /workspace has no ComfyUI yet and /start.sh will copy the baked
# one over, custom_nodes included - so the pack goes into the baked copy.
# Later boots: ComfyUI already lives on the volume - the pack goes there.
nodes_root() {
  if [ -d "$COMFY/custom_nodes" ]; then echo "$COMFY/custom_nodes"; else echo "$BAKED/custom_nodes"; fi
}

install_pack() {  # install_pack <repo url> <folder name> [ref]
  local url="$1" name="$2" ref="${3:-}" root dst
  root="$(nodes_root)"; dst="$root/$name"
  mkdir -p "$root"
  if [ -d "$dst/.git" ]; then
    if [ "$H3MD_UPDATE" = "1" ]; then
      say "updating $name"
      { git -C "$dst" fetch --depth 1 origin "${ref:-HEAD}" && git -C "$dst" reset --hard FETCH_HEAD; } </dev/null >>"$LOG" 2>&1 \
        || say "WARNING: could not update $name, keeping the installed copy"
    else
      say "$name already installed"
    fi
    return 0
  fi
  if [ -e "$dst" ]; then
    say "$name exists but is not a git checkout, leaving it alone"
    return 0
  fi
  say "installing $name into $root"
  if [ -n "$ref" ]; then
    git clone --depth 1 --branch "$ref" "$url" "$dst" </dev/null >>"$LOG" 2>&1
  else
    git clone --depth 1 "$url" "$dst" </dev/null >>"$LOG" 2>&1
  fi
  if [ ! -f "$dst/__init__.py" ]; then
    say "ERROR: installing $name failed (see $LOG). ComfyUI will start without it."
    rm -rf "$dst"
    return 1
  fi
}

say "start - H3MD ref=$H3MD_REF text_encoder=$H3MD_TEXT_ENCODER style_loras=$H3MD_STYLE_LORAS motion_copy=$H3MD_MOTION_COPY face_refine=$H3MD_FACE_REFINE expression=$H3MD_EXPRESSION qwen_image=$H3MD_QWEN_IMAGE"
install_pack "$H3MD_REPO" "$H3MD_DIR_NAME" "$H3MD_REF"
if [ "$H3MD_EXPRESSION" = "1" ]; then install_pack "$EXPR_REPO" "$EXPR_DIR_NAME"; fi
case "$H3MD_TEXT_ENCODER" in
  4b|both) install_pack "$CLIPPROJ_REPO" "ComfyUI-ClipProj" ;;
esac

# ---------------------------------------------------------------- 1b. Qwen Image 2.1 (optional)
# The Qwen workflow needs node packs with pip dependencies. They go into the persistent venv on the
# volume, so they are installed once and survive Stop -> Start. On the first boot the script does the
# two first-time steps of the image's /start.sh itself (copy the baked ComfyUI, create the venv the same
# way), so /start.sh then just uses them and ComfyUI loads every pack on its very first start.
# Runtime pip installs keep the image's torch pins (/opt/comfyui-runtime-constraints.txt) plus numpy.
QWEN_PACKS="https://github.com/Suzie1/ComfyUI_Comfyroll_CustomNodes|ComfyUI_Comfyroll_CustomNodes
https://github.com/pythongosssss/ComfyUI-Custom-Scripts|ComfyUI-Custom-Scripts
https://github.com/kijai/ComfyUI-KJNodes|ComfyUI-KJNodes
https://github.com/rgthree/rgthree-comfy|rgthree-comfy
https://github.com/WASasquatch/was-node-suite-comfyui|was-node-suite-comfyui
https://github.com/chflame163/ComfyUI_LayerStyle|ComfyUI_LayerStyle
https://github.com/Fannovel16/comfyui_controlnet_aux|comfyui_controlnet_aux
https://github.com/xiaowuapple-pixel/ComfyUI-Prompt-Enhancer|ComfyUI-Prompt-Enhancer
https://github.com/T8mars/Comfyui-Qwen-Image-2.1-MultiAngle-T8|Comfyui-Qwen-Image-2.1-MultiAngle-T8
https://github.com/T8mars/Comfyui-Qwen-Image-2.1-Fun-Controlnet-Union-T8|Comfyui-Qwen-Image-2.1-Fun-Controlnet-Union-T8
https://github.com/Zlata-Salyukova/Comfy-Canvas|Comfy-Canvas
https://github.com/mugicha-AI/ComfyUI-PoseAtlas|ComfyUI-PoseAtlas
https://github.com/ylchen333/ComfyUI-VOSR2|ComfyUI-VOSR2
https://github.com/numz/ComfyUI-SeedVR2_VideoUpscaler|ComfyUI-SeedVR2_VideoUpscaler"
LLAMA_WHEEL=https://github.com/JamePeng/llama-cpp-python/releases/download/v0.3.46-cu128-linux-20260808/llama_cpp_python-0.3.46+cu128-cp312-cp312-linux_x86_64.whl

vpip() { PIP_CONSTRAINT=/tmp/h3md-constraints.txt "$VENV/bin/python" -m pip install --disable-pip-version-check -q "$@" </dev/null >>"$LOG" 2>&1; }
# installed in the venv itself (the image's own system packages are visible too, but are not ours to touch)
has_dist() { "$VENV/bin/python" -m pip list --local --format=freeze 2>/dev/null | grep -qi "^$1=="; }

qwen_setup() {
  local url name dst
  if [ ! -d "$COMFY" ] && [ -d "$BAKED" ]; then
    say "first boot: copying the baked ComfyUI to the volume (as /start.sh would)"
    mkdir -p "$(dirname "$COMFY")" && cp -r "$BAKED" "$COMFY"
  fi
  if [ ! -d "$VENV" ]; then
    say "first boot: creating the ComfyUI venv (as /start.sh would)"
    ( cd "$COMFY" && python3.12 -m venv --system-site-packages "$VENV" && "$VENV/bin/python" -m ensurepip ) </dev/null >>"$LOG" 2>&1 \
      || { say "ERROR: could not create the venv - Qwen packs skipped"; return 1; }
  fi
  cat /opt/comfyui-runtime-constraints.txt > /tmp/h3md-constraints.txt 2>/dev/null || : > /tmp/h3md-constraints.txt
  "$VENV/bin/python" -c "import numpy; print('numpy==' + numpy.__version__)" >> /tmp/h3md-constraints.txt 2>/dev/null

  while IFS='|' read -r url name; do
    [ -n "$url" ] || continue
    install_pack "$url" "$name" || continue
    dst="$COMFY/custom_nodes/$name"
    if [ -f "$dst/requirements.txt" ] && [ ! -f "$dst/.h3md_deps_ok" ]; then
      say "pip: $name"
      if vpip -r "$dst/requirements.txt"; then touch "$dst/.h3md_deps_ok"
      else say "WARNING: some dependencies of $name did not install (see $LOG); ComfyUI starts anyway"; fi
    fi
  done <<EOF
$QWEN_PACKS
EOF

  # Prompt enhancer (GGUF): CUDA 12.8 build of llama-cpp-python, as its README prescribes.
  if ! "$VENV/bin/python" -c "import llama_cpp" >/dev/null 2>&1; then
    say "pip: llama-cpp-python 0.3.46 cu128 (prompt enhancer)"
    # --no-deps: the wheel's metadata caps numpy at 2.3.2, below the image's numpy; it runs with the image's numpy
    # (checked on a pod 2026-11-28), and downgrading numpy under every other package is the bigger risk.
    { vpip --no-deps "llama-cpp-python @ $LLAMA_WHEEL" && vpip diskcache jinja2; } \
      || say "WARNING: llama-cpp-python did not install - the prompt enhancer will not run"
  fi

  # Packs pull different builds of the same module. One of each, or the module breaks:
  # cv2 - LayerStyle needs the contrib build (a superset); onnxruntime - keep the GPU build.
  if has_dist opencv-contrib-python && { has_dist opencv-python || has_dist opencv-python-headless; }; then
    say "pip: keeping only opencv-contrib-python"
    "$VENV/bin/python" -m pip uninstall -y -q opencv-python opencv-python-headless </dev/null >>"$LOG" 2>&1
    vpip --force-reinstall --no-deps "opencv-contrib-python==$("$VENV/bin/python" -m pip show opencv-contrib-python 2>/dev/null | awk '/^Version:/{print $2}')"
  fi
  if has_dist onnxruntime-gpu && has_dist onnxruntime; then
    say "pip: keeping only onnxruntime-gpu"
    "$VENV/bin/python" -m pip uninstall -y -q onnxruntime </dev/null >>"$LOG" 2>&1
    vpip --force-reinstall --no-deps "onnxruntime-gpu==$("$VENV/bin/python" -m pip show onnxruntime-gpu 2>/dev/null | awk '/^Version:/{print $2}')"
  fi

  # The Qwen workflow (Linux edition of the author's Civitai workflow; ships in this repo).
  mkdir -p "$COMFY/user/default/workflows"
  if [ ! -f "$COMFY/user/default/workflows/$QWEN_WF" ]; then
    curl -fsSL --retry 5 -o "$COMFY/user/default/workflows/$QWEN_WF" "$SCRIPTS_RAW/workflows/$QWEN_WF" </dev/null \
      || { say "WARNING: could not download the Qwen workflow"; rm -f "$COMFY/user/default/workflows/$QWEN_WF"; }
  fi
  say "Qwen Image 2.1 packs done"
}
if [ "$H3MD_QWEN_IMAGE" = "1" ]; then qwen_setup; fi

# ---------------------------------------------------------------- 2. models
# One line per file: <models subfolder>|<file name on disk>|<url>|<size in bytes>
manifest() {
  if [ "$H3MD_EXPRESSION" = "1" ]; then
    # LivePortrait weights for H3MD Expression (~0.5 GB). Listed first so they are in place within seconds:
    # the studio would otherwise fetch them itself on first use.
    echo "liveportrait|appearance_feature_extractor.safetensors|$HF/Kijai/LivePortrait_safetensors/resolve/main/appearance_feature_extractor.safetensors|3361936"
    echo "liveportrait|motion_extractor.safetensors|$HF/Kijai/LivePortrait_safetensors/resolve/main/motion_extractor.safetensors|112496256"
    echo "liveportrait|warping_module.safetensors|$HF/Kijai/LivePortrait_safetensors/resolve/main/warping_module.safetensors|182158564"
    echo "liveportrait|spade_generator.safetensors|$HF/Kijai/LivePortrait_safetensors/resolve/main/spade_generator.safetensors|221771768"
    echo "liveportrait|stitching_retargeting_module.safetensors|$HF/Kijai/LivePortrait_safetensors/resolve/main/stitching_retargeting_module.safetensors|911836"
  fi
  cat <<EOF
diffusion_models|minimax_h3_hybrid_fl2va_ref2va_b25-49-int8.safetensors|$HF/smhfacct/Minimax-H3-fl2va-ref2va-hybrid-models/resolve/main/minimax_h3_hybrid_fl2va_ref2va_b25-49-int8.safetensors|20970379632
vae|minimax_h3_video_vae_fp16.safetensors|$HF/Comfy-Org/MiniMax-H3/resolve/main/vae/minimax_h3_video_vae_fp16.safetensors|5207808496
vae|minimax_h3_audio_vae_fp32.safetensors|$HF/Comfy-Org/MiniMax-H3/resolve/main/vae/minimax_h3_audio_vae_fp32.safetensors|605254808
loras|minimax_h3_fl2v_turbo_4step_v1.2_768p_comfyui_bf16.safetensors|$HF/lightx2v/Minimax-h3-Turbo/resolve/main/minimax_h3_fl2v_turbo_4step_v1.2_768p_comfyui_bf16.safetensors|1956193000
latent_upscale_models|h3_upscaler_lms_v0.1_fp32.safetensors|$HF/Alissonerdx/Minimax-H3-ComfyUI/resolve/main/latent_upscaler/h3_upscaler_lms_v0.1_fp32.safetensors|1381153616
model_patches|minimax_h3_fun_controlnet_union_pruned_int8_convrot.safetensors|$HF/Comfy-Org/MiniMax-H3/resolve/main/model_patches/minimax_h3_fun_controlnet_union_pruned_int8_convrot.safetensors|2296635360
EOF
  case "$H3MD_TEXT_ENCODER" in
    32b|both) echo "text_encoders|qwen3vl_32b_minimax_h3_int8_convrot.safetensors|$HF/Comfy-Org/MiniMax-H3/resolve/main/text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors|27141342152" ;;
  esac
  case "$H3MD_TEXT_ENCODER" in
    4b|both)
      echo "text_encoders|Huihui-Qwen3-VL-4B-Instruct-abliterated-int8_convrot.safetensors|$HF/ahmed22xa/Huihui-Qwen3-VL-4B-Instruct-abliterated-comfy/resolve/main/Huihui-Qwen3-VL-4B-Instruct-abliterated-int8_convrot.safetensors|5064440625"
      echo "clip_projections|mmh3-4b-ClipProj-v3.1-mlp.safetensors|$HF/NicoLab28/ClipProj-MiniMax-H3/resolve/main/mmh3-4b-ClipProj-v3.1-mlp.safetensors|503423800"
      ;;
  esac
  if [ "$H3MD_STYLE_LORAS" = "1" ]; then
    # Optional LoRAs recommended by the Control Panel (official file names). H3MD skips any that are
    # missing. The Enhancer LoRA is on Civitai only (civitai.com/models/3025511) and is not fetched here.
    echo "loras|H3_Combat_V2.safetensors|$HF/JOKER141/MiniMax-H3-Combat-Base-V2/resolve/main/H3_Combat_V2.safetensors|155110280"
    echo "loras|Motion_Repair_V2.safetensors|$HF/JOKER141/MiniMax-H3-General-Motion-Continuity-Repair/resolve/main/Motion_Repair_V2.safetensors|155110272"
    echo "loras|H3-Licon-VBVR-I2V.safetensors|$HF/LiconStudio/Minimax-H3-VBVR/resolve/main/H3-Licon-VBVR-I2V.safetensors|149238584"
    echo "loras|h3-realism-people-t2v-i2v-r2v.safetensors|$HF/fal/MiniMax-H3-Realism-People-LoRA/resolve/main/h3-realism-people-t2v-i2v-r2v.safetensors|131229656"
    echo "loras|minimax_h3_lms_v1.0_r64.safetensors|$HF/Alissonerdx/Minimax-H3-ComfyUI/resolve/main/loras/minimax_h3_lms_v1.0_r64.safetensors|1239664536"
    echo "loras|Bunny_weapon_combatV1.safetensors|$HF/JOKER141/MiniMax-H3-Weapon-Combat-LoRA/resolve/main/Bunny_weapon_combatV1.safetensors|155110272"
    echo "loras|H3_Fight_Flow_V1.safetensors|$HF/JOKER141/H3-Fight-Flow-Fight-Interaction-LoRA/resolve/main/H3_Fight_Flow_V1.safetensors|155110296"
  fi
  if [ "$H3MD_MOTION_COPY" = "1" ]; then
    echo "loras|minimax_h3_motion_transfer_tara_v1.0_ref2va.safetensors|$HF/Alissonerdx/Minimax-H3-ComfyUI/resolve/main/loras/minimax_h3_motion_transfer_tara_v1.0_ref2va.safetensors|126417912"
  fi
  if [ "$H3MD_QWEN_IMAGE" = "1" ]; then
    # Qwen Image 2.1 all-in-one edit: main path first, then the parts the workflow keeps bypassed
    # (ControlNet, AnyAngle, SeedVR2). VOSR2's DINOv2 file is fetched and converted by its node on first use.
    # Main model: the author's UC BF16 safetensors (the 2-step LoRA is tuned on BF16). It is public only as a
    # BF16 GGUF; that is downloaded and turned into the safetensors after the downloads (weights copied byte for byte).
    if [ ! -f "$COMFY/models/diffusion_models/$QWEN_UNET" ]; then
      echo "h3md_tmp|qwen-image-2.1-UC-BF16.gguf|$HF/KasugaiSakura/Qwen-Image-2.1-Uncensored-Abenzerps-GGUF/resolve/main/qwen-image-2.1-UC-BF16.gguf|14230272800"
    fi
    echo "text_encoders|qwen3-vl-8b-heretic-1.3.0-int8convrot.safetensors|$HF/craftingmod/Qwen3-VL-8B-Heretic-INT8/resolve/main/qwen3-vl-8b-heretic-1.3.0-int8convrot.safetensors|10979853342"
    echo "vae|qwen_image_2.1_vae_bf16.safetensors|$HF/Comfy-Org/Qwen-Image-2.1/resolve/main/vae/qwen_image_2.1_vae_bf16.safetensors|675509688"
    echo "loras|Qwqen21 2 step lora v1.5 pytorch_lora_weights_v1_5.safetensors|$HF/linoyts/Qwen-Image-2.1-DMD2-2steps/resolve/main/pytorch_lora_weights_v1_5.safetensors|67144520"
    echo "LLM/qwenimage-pe|pe_t2i_heretic-Q4_K_M.gguf|$HF/pottokao/Qwen-Image-2.1-PE-T2I-Heretic-GGUF/resolve/main/pe_t2i_heretic-Q4_K_M.gguf|5891334688"
    echo "LLM/qwenimage-pe|pe_i2i_heretic-Q4_K_M.gguf|$HF/pottokao/Qwen-Image-2.1-PE-I2I-Heretic-GGUF/resolve/main/pe_i2i_heretic-Q4_K_M.gguf|5891334720"
    echo "LLM/qwenimage-pe|pe_i2i_heretic.mmproj-bf16.gguf|$HF/pottokao/Qwen-Image-2.1-PE-I2I-Heretic-GGUF/resolve/main/pe_i2i_heretic.mmproj-bf16.gguf|921704608"
    echo "vosr2/VOSR2|args.json|$HF/CSWRY/VOSR/resolve/main/VOSR2/args.json|816"
    echo "vosr2/VOSR2/checkpoints|ema_model.safetensors|$HF/CSWRY/VOSR/resolve/main/VOSR2/checkpoints/ema_model.safetensors|5576385424"
    echo "vosr2/VOSR2/Qwen-Image-vae-2d|config.json|$HF/CSWRY/VOSR/resolve/main/Qwen-Image-vae-2d/config.json|811"
    echo "vosr2/VOSR2/Qwen-Image-vae-2d|diffusion_pytorch_model.safetensors|$HF/CSWRY/VOSR/resolve/main/Qwen-Image-vae-2d/diffusion_pytorch_model.safetensors|178418892"
    echo "controlnet|Qwen-Image-2.1-Fun-Controlnet-Union-ComfyUI.safetensors|$HF/t8star/Qwen-Image-2.1-Fun-Controlnet-Union-Comfy/resolve/main/Qwen-Image-2.1-Fun-Controlnet-Union-ComfyUI.safetensors|7550980272"
    echo "loras|QI2.1_AnyAngle.safetensors|$HF/lilylilith/QI_2.1_AnyAngle/resolve/main/QI2.1_AnyAngle.safetensors|119590312"
    echo "SEEDVR2|seedvr2_ema_3b_fp16.safetensors|$HF/numz/SeedVR2_comfyUI/resolve/main/seedvr2_ema_3b_fp16.safetensors|6783018808"
    echo "SEEDVR2|ema_vae_fp16.safetensors|$HF/numz/SeedVR2_comfyUI/resolve/main/ema_vae_fp16.safetensors|501324814"
  fi
  if [ "$H3MD_FACE_REFINE" = "1" ]; then
    echo "checkpoints|sam3.1_multiplex_fp16.safetensors|$HF/Comfy-Org/sam3.1/resolve/main/checkpoints/sam3.1_multiplex_fp16.safetensors|1745546848"
  fi
}

# One line per example workflow: <node pack folder>|<file in its example_workflows>
workflows() {
  echo "$H3MD_DIR_NAME|H3MD Director simple.json"
  echo "$H3MD_DIR_NAME|H3MD Director Advance.json"
  echo "$H3MD_DIR_NAME|H3MD_Ref_Splice_0.6.2.json"
  if [ "$H3MD_EXPRESSION" = "1" ]; then echo "$EXPR_DIR_NAME|H3MD_Expression.json"; fi
}

size_of() { stat -c %s "$1" 2>/dev/null || echo 0; }

fetch() {  # fetch <url> <destination file>
  local url="$1" dst="$2"
  # With a token, curl is used: it drops the Authorization header when Hugging Face
  # redirects to its CDN, which a signed CDN link requires.
  if [ -n "${HF_TOKEN:-}" ] && [ "${url#"$HF"}" != "$url" ]; then
    curl -fsSL -C - --retry 5 --retry-delay 5 -H "Authorization: Bearer $HF_TOKEN" -o "$dst" "$url" </dev/null
  elif command -v aria2c >/dev/null 2>&1; then
    aria2c -c -x16 -s16 -k1M --console-log-level=warn --summary-interval=30 --show-console-readout=false \
      -d "$(dirname "$dst")" -o "$(basename "$dst")" "$url" </dev/null
  else
    curl -fsSL -C - --retry 5 --retry-delay 5 -o "$dst" "$url" </dev/null
  fi
}

models_job() {
  local i failed=0 total=0 need=0 sub name url size dst free pack wf src

  # Wait until /start.sh has put ComfyUI on the volume (first boot copies it).
  for i in $(seq 1 360); do [ -d "$COMFY/models" ] && break; sleep 5; done
  if [ ! -d "$COMFY/models" ]; then
    say "ERROR: ComfyUI was not found at $COMFY after 30 minutes - no models were downloaded."
    return 1
  fi

  # Example workflows and demo plan (small, done first so they are there right away).
  mkdir -p "$COMFY/user/default/workflows"
  while IFS='|' read -r pack wf; do
    [ -n "$pack" ] || continue
    src="$COMFY/custom_nodes/$pack/example_workflows/$wf"
    if [ -f "$src" ]; then cp -n "$src" "$COMFY/user/default/workflows/" 2>/dev/null || true
    else say "WARNING: example workflow not found: $pack/$wf"; fi
  done <<EOF
$(workflows)
EOF
  mkdir -p "$COMFY/input"
  if [ ! -s "$COMFY/input/H3MD_demo_bluedress_seg1_v0.6.7_20261130_001.zip" ]; then
    curl -fsSL --retry 5 -o "$COMFY/input/H3MD_demo_bluedress_seg1_v0.6.7_20261130_001.zip" "$DEMO_PLAN_URL" </dev/null \
      || { say "WARNING: could not download the demo plan"; rm -f "$COMFY/input/H3MD_demo_bluedress_seg1_v0.6.7_20261130_001.zip"; }
  fi

  # PoseAtlas gallery pictures (the pack ships none; its own script fetches them from the public sources):
  # all thumbnails (~59 MB) plus full-size poses and outfits. Portrait originals (4.6 GB) are left out.
  pa="$COMFY/custom_nodes/ComfyUI-PoseAtlas"
  if [ "$H3MD_QWEN_IMAGE" = "1" ] && [ -f "$pa/scripts/download_images.py" ] && [ ! -f "$pa/.h3md_images_ok" ]; then
    # in its own background job: thousands of small files, it must not hold up the model downloads
    say "PoseAtlas: downloading gallery pictures in the background (log: /workspace/poseatlas-images.log)"
    (
      if ( cd "$pa" && python3 scripts/download_images.py && python3 scripts/download_images.py --full --only pose \
           && python3 scripts/download_images.py --full --only costume ) </dev/null >/workspace/poseatlas-images.log 2>&1; then
        touch "$pa/.h3md_images_ok"; say "PoseAtlas pictures ready"
      else
        say "WARNING: some PoseAtlas pictures did not download (see /workspace/poseatlas-images.log); restart the pod to retry"
      fi
    ) &
  fi

  if [ "$H3MD_SKIP_MODELS" = "1" ]; then
    say "H3MD_SKIP_MODELS=1 - nodes installed, models skipped."
    return 0
  fi

  # How much is missing, and is there room for it?
  while IFS='|' read -r sub name url size; do
    [ -n "$sub" ] || continue
    total=$((total + 1))
    [ "$(size_of "$COMFY/models/$sub/$name")" = "$size" ] || need=$((need + size))
  done <<EOF
$(manifest)
EOF
  # the GGUF -> safetensors conversion needs room for the converted copy too
  if [ "$H3MD_QWEN_IMAGE" = "1" ] && [ ! -f "$COMFY/models/diffusion_models/$QWEN_UNET" ]; then need=$((need + 14230286176)); fi
  free=$(df -B1 --output=avail "$COMFY/models" 2>/dev/null | tail -1 | tr -d ' ')
  say "models: $total files, $((need / 1000000000)) GB still to download, $(( ${free:-0} / 1000000000 )) GB free on the volume"
  if [ -n "$free" ] && [ "$need" -gt "$free" ]; then
    say "ERROR: not enough disk space for the models. Recreate the pod with a larger volume (120 GB recommended)."
    return 1
  fi

  if [ "$need" -gt 0 ] && ! command -v aria2c >/dev/null 2>&1; then
    { apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq aria2 >/dev/null; } </dev/null \
      || say "aria2 not available, using curl (slower)"
  fi

  while IFS='|' read -r sub name url size; do
    [ -n "$sub" ] || continue
    dst="$COMFY/models/$sub/$name"
    if [ "$(size_of "$dst")" = "$size" ]; then say "ok   $sub/$name"; continue; fi
    mkdir -p "$COMFY/models/$sub"
    say "get  $sub/$name ($(awk -v s="$size" 'BEGIN{printf "%.1f", s/1e9}') GB)"
    fetch "$url" "$dst"
    if [ "$(size_of "$dst")" = "$size" ]; then
      rm -f "$dst.aria2"
    else
      say "ERROR: $sub/$name is incomplete ($(size_of "$dst") of $size bytes). Restart the pod to resume."
      failed=$((failed + 1))
    fi
  done <<EOF
$(manifest)
EOF

  # Qwen main model: BF16 GGUF -> BF16 safetensors (same file the author's workflow loads), then drop the GGUF.
  src="$COMFY/models/h3md_tmp/qwen-image-2.1-UC-BF16.gguf"
  if [ "$H3MD_QWEN_IMAGE" = "1" ] && [ ! -f "$COMFY/models/diffusion_models/$QWEN_UNET" ] && [ -f "$src" ]; then
    say "converting the Qwen UC BF16 GGUF to $QWEN_UNET (about 1-2 minutes)"
    mkdir -p "$COMFY/models/diffusion_models"
    if curl -fsSL --retry 5 -o /tmp/gguf_bf16_to_safetensors.py "$SCRIPTS_RAW/tools/gguf_bf16_to_safetensors.py" </dev/null \
       && python3 /tmp/gguf_bf16_to_safetensors.py "$src" "$COMFY/models/diffusion_models/$QWEN_UNET" >>"$LOG" 2>&1; then
      rm -f "$src"; rmdir "$COMFY/models/h3md_tmp" 2>/dev/null
      say "ok   diffusion_models/$QWEN_UNET"
    else
      say "ERROR: converting the Qwen model failed (see $LOG). Restart the pod to retry."
      failed=$((failed + 1))
    fi
  fi

  if [ "$failed" = "0" ]; then
    say "ALL MODELS READY ($(du -sh "$COMFY/models" 2>/dev/null | cut -f1)). In ComfyUI press R (refresh) or reload the page, then open the workflow 'H3MD Director simple'."
  else
    say "FINISHED WITH $failed FAILED DOWNLOAD(S) - restart the pod to resume them."
  fi
}

models_job &
disown 2>/dev/null || true
say "nodes step done - ComfyUI starts now; models keep downloading in the background (see $LOG)"
exit 0
