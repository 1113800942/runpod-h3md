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
#   H3MD_UPDATE        1 = git pull H3MD on every start            (default: 0)
#   H3MD_TEXT_ENCODER  32b | 4b | both                             (default: 32b)
#   H3MD_STYLE_LORAS   1 = optional LoRAs the Control Panel recommends (default: 1)
#   H3MD_MOTION_COPY   1 = TARA motion-copy LoRA                   (default: 0)
#   H3MD_FACE_REFINE   1 = SAM 3.1 for face refine                 (default: 0)
#   H3MD_EXPRESSION    1 = H3MD Expression Studio + LivePortrait weights (default: 1)
#   H3MD_QWEN_IMAGE    1 = Qwen Image 2.1 editing (large download)  (default: 0)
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
DEMO_PLAN_URL=https://github.com/1113800942/comfy-h3md-director/releases/download/0.6.6/H3MD_demo_bluedress_seg1_v0.6.6_20261128_001.zip

H3MD_REF="${H3MD_REF:-main}"
H3MD_UPDATE="${H3MD_UPDATE:-0}"
H3MD_TEXT_ENCODER="${H3MD_TEXT_ENCODER:-32b}"
H3MD_STYLE_LORAS="${H3MD_STYLE_LORAS:-1}"
H3MD_MOTION_COPY="${H3MD_MOTION_COPY:-0}"
H3MD_FACE_REFINE="${H3MD_FACE_REFINE:-0}"
H3MD_EXPRESSION="${H3MD_EXPRESSION:-1}"
H3MD_QWEN_IMAGE="${H3MD_QWEN_IMAGE:-0}"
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
  if [ "$H3MD_FACE_REFINE" = "1" ]; then
    echo "checkpoints|sam3.1_multiplex_fp16.safetensors|$HF/Comfy-Org/sam3.1/resolve/main/checkpoints/sam3.1_multiplex_fp16.safetensors|1745546848"
  fi
}

# One line per example workflow: <node pack folder>|<file in its example_workflows>
workflows() {
  echo "$H3MD_DIR_NAME|H3MD Director simple.json"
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
  if [ ! -s "$COMFY/input/H3MD_demo_bluedress_seg1_v0.6.6_20261128_001.zip" ]; then
    curl -fsSL --retry 5 -o "$COMFY/input/H3MD_demo_bluedress_seg1_v0.6.6_20261128_001.zip" "$DEMO_PLAN_URL" </dev/null \
      || { say "WARNING: could not download the demo plan"; rm -f "$COMFY/input/H3MD_demo_bluedress_seg1_v0.6.6_20261128_001.zip"; }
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
