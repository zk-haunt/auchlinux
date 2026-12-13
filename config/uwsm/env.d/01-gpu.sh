# shellcheck shell=sh
# finds the GPUs and sets their driver variables (a later file can override)
# key: AMD, Intel, Nouveau, NVIDIA as 1/0, e.g. 0101 = Intel + NVIDIA

cmd_exists() {
  command -v "$1" >/dev/null 2>&1
}

detect_nvidia() {
  if cmd_exists nvidia-smi && nvidia-smi >/dev/null 2>&1; then
    echo 1
  elif lsmod | grep -q 'nvidia'; then
    echo 1
  else
    echo 0
  fi
}

detect_amd() {
  if cmd_exists lspci && lspci -nn | grep -E "(VGA|3D)" | grep -iq "1002" 2>&1; then
    echo 1
  else
    echo 0
  fi
}

detect_intel() {
  if cmd_exists lspci && lspci -nn | grep -E "(VGA|3D)" | grep -iq "8086"; then
    echo 1
  else
    echo 0
  fi
}

detect_nouveau() {
  if lsmod | grep -q 'nouveau'; then
    echo 1
  else
    echo 0
  fi
}

detect_nvidia_vaapi() {
  if [ -f "/usr/lib/dri/nvidia_drv_video.so" ] || [ -f "/usr/lib64/dri/nvidia_drv_video.so" ]; then
    echo 1
  else
    echo 0
  fi
}

NVIDIA=$(detect_nvidia)
AMD=$(detect_amd)
INTEL=$(detect_intel)
NOUVEAU=$(detect_nouveau)
NVIDIA_VAAPI=$(detect_nvidia_vaapi)

key="${AMD}${INTEL}${NOUVEAU}${NVIDIA}"

case "$key" in
0101)
  GPU_SETUP="hybrid-intel-nvidia"
  export __GLX_VENDOR_LIBRARY_NAME=nvidia
  export VK_LAYER_NV_optimus=1
  # no GBM_BACKEND: it can crash Firefox
  if [ "$NVIDIA_VAAPI" = "1" ]; then
    export NVD_BACKEND=direct # Requires 'libva-nvidia-driver' package
  fi
  ;;

1100)
  GPU_SETUP="hybrid-amd-intel"
  ;;

0110)
  GPU_SETUP="hybrid-intel-nouveau"
  ;;

0001)
  GPU_SETUP="nvidia-only"
  export LIBVA_DRIVER_NAME=nvidia
  export __GLX_VENDOR_LIBRARY_NAME=nvidia
  export __GL_VRR_ALLOWED=1
  if [ "$NVIDIA_VAAPI" = "1" ]; then
    export NVD_BACKEND=direct # Requires 'libva-nvidia-driver' package
  fi
  ;;

1000)
  GPU_SETUP="amd-only"
  ;;

0010)
  GPU_SETUP="nouveau-only"
  ;;

0100)
  GPU_SETUP="intel-only"
  ;;

*)
  GPU_SETUP="unknown or we don't need to do anything"
  ;;
esac

export GPU_SETUP
echo "GPU setup detected: $GPU_SETUP"
