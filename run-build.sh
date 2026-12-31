#!/bin/bash
export PATH="/c/Program Files/LLVM/bin:/usr/bin:/bin:$PATH"
export MSYS2_ARG_CONV_EXCL="*"
cd "$(dirname "$0")" || exit 1
./build.sh --patch || exit 1
./build.sh --kernel-only
echo "BUILD_EXIT=$?"
