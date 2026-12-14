#!/usr/bin/env bash
set -euo pipefail

case "${INPUT_ROOT_SOLUTION:?}" in
  "Build all 3 featured SUSFS variants (batch)")
    roots='["SukiSU Ultra + SUSFS + NoMount + KPM (experimental)","BakaSU + SUSFS + NoMount (experimental)","KernelSU-Next + SUSFS + NoMount (experimental)"]'
    ;;
  "Build all 3 ZeroMount variants (batch)")
    roots='["SukiSU Ultra + SUSFS + ZeroMount + KPM (experimental)","BakaSU + SUSFS + ZeroMount (experimental)","KernelSU-Next + SUSFS + ZeroMount (experimental)"]'
    ;;
  *)
    roots="$(jq -cn --arg root "$INPUT_ROOT_SOLUTION" '[$root]')"
    ;;
esac

export INPUT_BUILD_PROFILE="SM7550 | OnePlus Nord CE4 | crDroid (recommended for crDroid)"
export INPUT_BRANCH_MODE=manual INPUT_KERNEL_BRANCH=17.0
export INPUT_CLANG_CHOICE="Recommended (auto-select based on branch)"
export MATRIX_KERNEL_BRANCHES='["selected"]' MATRIX_ROOT_SOLUTIONS="$roots"
exec bash scripts/plan-build.sh
