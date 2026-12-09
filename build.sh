#!/usr/bin/env bash
set -euo pipefail

VM_NAME="${JIELI_ORB_VM:-jieli}"
CHIP_NAME="${JIELI_CHIP:-bd19}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'USAGE_EOF'
Usage: ./build.sh [build|clean|cdb|--doctor|--help]

Subcommands:
  (default) / build     通过 OrbStack (jieli) 多核编译固件并生成 .elf/.bin/.fw/.ufw
  clean                 清理编译中间产物与生成的固件文件
  cdb                   通过 bear 拦截完整编译并在根目录生成 CLion 可用的 compile_commands.json
  --doctor              检查 OrbStack 虚拟机架构与 /opt/jieli 工具链完整性
  -h, --help            显示帮助信息

Environment overrides:
  JIELI_ORB_VM          OrbStack 虚拟机名称（默认: jieli）
  JIELI_CHIP            芯片目录代号（默认: bd19）
  BD19_APP_DIR          指定板级 Makefile 相对路径（例如: apps/spp_and_le/board/bd19）
  SDK_ROOT              显式指定 SDK 根目录
USAGE_EOF
}

ACTION="${1:-build}"
if [[ "$ACTION" == "-h" || "$ACTION" == "--help" || "$ACTION" == "help" ]]; then
  usage
  exit 0
fi

run_build_doctor() {
  local ok=1
  echo "[doctor:build] Checking OrbStack CLI and VM '$VM_NAME'..."
  if ! command -v orb >/dev/null 2>&1; then
    echo "  [FAIL] macOS 未安装 orb 命令（请安装并启动 OrbStack）。" >&2
    return 1
  fi

  local vm_arch=""
  if ! vm_arch="$(orb -m "$VM_NAME" uname -m 2>/dev/null | tr -d '\r\n')"; then
    echo "  [FAIL] 无法连接 OrbStack 虚拟机 '$VM_NAME'（请执行 'orb list' 确认虚拟机存在且可启动）。" >&2
    return 1
  fi

  if [[ "$vm_arch" != "x86_64" ]]; then
    echo "  [FAIL] 虚拟机 '$VM_NAME' 架构为 '$vm_arch'，必须为 x86_64 才能运行杰理 Linux 工具链。" >&2
    return 1
  fi
  echo "  [OK]   OrbStack VM '$VM_NAME' online (arch: $vm_arch)"

  if ! orb -m "$VM_NAME" bash -c '
    set -e
    missing=0
    for bin in \
      /opt/jieli/common/bin/clang \
      /opt/jieli/q32s/bin/clang \
      /opt/jieli/q32s/bin/lto-wrapper \
      /opt/jieli/q32s/bin/lto-ar \
      /opt/jieli/q32s/bin/objdump \
      /opt/jieli/q32s/bin/objcopy \
      /opt/jieli/pi32v2/bin/clang \
      /opt/jieli/post-build/isd_download \
      /opt/jieli/post-build/fw_add \
      /opt/jieli/post-build/ufw_maker \
      /opt/jieli/post-build/lz4_packet \
      /opt/jieli/post-build/host-client \
      /opt/utils/strip-ini; do
      if [[ ! -x "$bin" ]]; then
        echo "  [FAIL] 缺失可执行文件: $bin" >&2
        missing=1
      fi
    done
    for cmd in make bear git tar xz python3; do
      if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "  [FAIL] 虚拟机内缺失基础命令: $cmd" >&2
        missing=1
      fi
    done
    exit "$missing"
  '; then
    ok=0
  else
    local clang_ver
    clang_ver="$(orb -m "$VM_NAME" /opt/jieli/q32s/bin/clang --version | head -n 1)"
    echo "  [OK]   /opt/jieli 工具链与 post-build 工具完整 ($clang_ver)"
  fi

  [[ "$ok" -eq 1 ]]
}

if [[ "$ACTION" == "--doctor" || "$ACTION" == "doctor" ]]; then
  run_build_doctor
  exit $?
fi

if [[ -n "${SDK_ROOT:-}" ]]; then
  SDK_DIR="$(cd "$SDK_ROOT" && pwd)"
elif [[ -d "$SCRIPT_DIR/cpu/$CHIP_NAME" && -d "$SCRIPT_DIR/apps" ]]; then
  SDK_DIR="$SCRIPT_DIR"
elif [[ -d "$(pwd)/cpu/$CHIP_NAME" && -d "$(pwd)/apps" ]]; then
  SDK_DIR="$(pwd)"
else
  echo "Error: Current directory is not a Jieli SDK root (missing cpu/$CHIP_NAME or apps)." >&2
  echo "Put build.sh in the SDK root directory, or pass SDK_ROOT=/path/to/sdk ./build.sh" >&2
  exit 1
fi

if [[ -n "${BD19_APP_DIR:-}" ]]; then
  BOARD_REL="$BD19_APP_DIR"
elif [[ -f "$SDK_DIR/apps/rider_core_temp/board/$CHIP_NAME/Makefile" ]]; then
  BOARD_REL="apps/rider_core_temp/board/$CHIP_NAME"
elif [[ -f "$SDK_DIR/apps/spp_and_le/board/$CHIP_NAME/Makefile" ]]; then
  BOARD_REL="apps/spp_and_le/board/$CHIP_NAME"
else
  first_mk="$(find "$SDK_DIR/apps" -maxdepth 4 -path "*/board/$CHIP_NAME/Makefile" | sort | head -n 1 || true)"
  if [[ -z "$first_mk" ]]; then
    echo "Error: Could not find any $CHIP_NAME Makefile under $SDK_DIR/apps" >&2
    exit 1
  fi
  BOARD_REL="${first_mk#"$SDK_DIR/"}"
  BOARD_REL="${BOARD_REL%/Makefile}"
fi

BOARD_DIR="$SDK_DIR/$BOARD_REL"
TOOLS_DIR="$SDK_DIR/cpu/$CHIP_NAME/tools"

if [[ ! -f "$BOARD_DIR/Makefile" ]]; then
  echo "Error: Makefile not found at $BOARD_DIR/Makefile" >&2
  exit 1
fi

if command -v sysctl >/dev/null 2>&1 && sysctl -n hw.ncpu >/dev/null 2>&1; then
  JOBS="$(sysctl -n hw.ncpu)"
else
  JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"
fi

do_clean() {
  echo "[build.sh] Cleaning $BOARD_REL via OrbStack ($VM_NAME)..."
  orb -m "$VM_NAME" bash -c '
    set -e
    sdk_dir="$1"
    board_dir="$2"
    tools_dir="$3"
    chip_name="$4"
    export PATH="/opt/jieli/q32s/bin:/opt/jieli/pi32v2/bin:/opt/jieli/common/bin:/opt/jieli/post-build:/opt/utils:$PATH"
    make -C "$board_dir" -f Makefile clean
    rm -f "$sdk_dir/cpu/$chip_name/sdk.ld" \
          "$sdk_dir/cpu/$chip_name/sdk_used_list.used" \
          "$tools_dir/download.sh" \
          "$tools_dir/isd_config.ini" \
          "$tools_dir/sdk.elf" \
          "$tools_dir/sdk.elf.objs.txt" \
          "$tools_dir/sdk.elf.resolution.txt" \
          "$tools_dir/sdk.elf.o" \
          "$tools_dir/sdk.elf"*.bc \
          "$tools_dir/sdk.map" \
          "$tools_dir/sdk.lst" \
          "$tools_dir/symbol_tbl.txt" \
          "$tools_dir/app.bin" \
          "$tools_dir/text.bin" \
          "$tools_dir/data.bin" \
          "$tools_dir/data_code.bin" \
          "$tools_dir/aec.bin" \
          "$tools_dir/aac.bin" \
          "$tools_dir/aptx.bin" \
          "$tools_dir/common.bin" \
          "$tools_dir/bank"*.bin \
          "$tools_dir/download/data_trans/app.bin" \
          "$tools_dir/download/data_trans/${chip_name}loader.bin" \
          "$tools_dir/download/data_trans/cfg_tool.bin" \
          "$tools_dir/download/data_trans/flash_params.bin" \
          "$tools_dir/download/data_trans/ota.bin" \
          "$tools_dir/download/data_trans/p11_code.bin" \
          "$tools_dir/download/data_trans/script.ver" \
          "$tools_dir/download/data_trans/tone.cfg" \
          "$tools_dir/download/data_trans/jl_isd.bin" \
          "$tools_dir/download/data_trans/jl_isd.fw" \
          "$tools_dir/download/data_trans/jl_isd.ufw" \
          "$tools_dir/download/data_trans/update.ufw"
  ' _ "$SDK_DIR" "$BOARD_DIR" "$TOOLS_DIR" "$CHIP_NAME"
  echo "[build.sh] Clean completed."
}

if [[ "$ACTION" == "clean" ]]; then
  do_clean
  exit 0
fi

if [[ "$ACTION" == "cdb" || "$ACTION" == "compdb" ]]; then
  echo "[build.sh] Generating CLion compile_commands.json for $BOARD_REL via bear..."
  RAW_CDB="$(mktemp "/tmp/jieli_raw_cdb.XXXXXX")"
  trap 'rm -f "$RAW_CDB"' EXIT

  orb -m "$VM_NAME" bash -c '
    set -e
    board_dir="$1"
    chip_name="$2"
    jobs="$3"
    vm_cdb="$(mktemp /tmp/jieli_vm_cdb.XXXXXX.json)"
    trap '\''rm -f "$vm_cdb"'\'' EXIT

    ulimit -n 8192 || true
    jieli_root="/opt/jieli"
    export PATH="$jieli_root/q32s/bin:$jieli_root/pi32v2/bin:$jieli_root/common/bin:$jieli_root/post-build:/opt/utils:$PATH"
    export OBJDUMP="$jieli_root/q32s/bin/objdump"
    export OBJCOPY="$jieli_root/q32s/bin/objcopy"
    export OBJSIZEDUMP="$jieli_root/q32s/bin/objsizedump"

    cd "$board_dir" >&2
    make -f Makefile clean >&2
    make -f Makefile pre_build >&2
    bear --output "$vm_cdb" -- make -j"$jobs" -f Makefile "../../../../cpu/$chip_name/tools/sdk.elf" >&2
    cat "$vm_cdb"
  ' _ "$BOARD_DIR" "$CHIP_NAME" "$JOBS" > "$RAW_CDB"

  python3 - "$RAW_CDB" "$SDK_DIR" "$VM_NAME" <<'CDB_PY_EOF'
import json
import os
import shlex
import sys
from pathlib import Path

raw_path = Path(sys.argv[1])
sdk_dir = Path(sys.argv[2]).resolve()
vm_name = sys.argv[3]

entries = json.loads(raw_path.read_text(encoding="utf-8"))
orb_fs_root = Path.home() / "OrbStack" / vm_name
host_clang = "/usr/bin/clang" if Path("/usr/bin/clang").exists() else "clang"

def map_vm_path(vm_path: str) -> str:
    norm = os.path.normpath(vm_path)
    if norm.startswith("/Users/"):
        return norm
    if norm.startswith("/mnt/mac/"):
        return norm[len("/mnt/mac"):]
    if norm.startswith("/opt/"):
        candidate = orb_fs_root / norm.lstrip("/")
        if candidate.exists():
            return str(candidate)
    return norm

DROP_SINGLE = {
    "-flto",
    "-fprefer-gnu-section",
    "-fallow-pointer-null",
    "-Werror=jl-arg-struct-check",
}
DROP_PAIR = {"-target", "-mllvm"}

out_entries = []
seen_files = set()

for item in entries:
    args = item.get("arguments")
    if not args:
        cmd = item.get("command", "")
        args = shlex.split(cmd) if cmd else []
    if not args or "-cc1" in args:
        continue

    work_dir = map_vm_path(item.get("directory", str(sdk_dir)))
    src_file = map_vm_path(item.get("file", ""))
    if not src_file:
        continue
    if not os.path.isabs(src_file):
        src_file = os.path.normpath(os.path.join(work_dir, src_file))
    if src_file in seen_files:
        continue
    seen_files.add(src_file)

    # Map q32s/pi32v2 32-bit little-endian freestanding semantics to macOS clangd/CLion
    new_args = [
        host_clang,
        "-target", "armv7m-none-eabi",
        "-std=gnu99",
        "-nostdinc",
    ]

    skip = False
    for idx, tok in enumerate(args[1:], start=1):
        if skip:
            skip = False
            continue
        if tok in DROP_PAIR:
            skip = True
            continue
        if tok in DROP_SINGLE:
            continue
        if tok.startswith("-I") and len(tok) > 2:
            inc_raw = tok[2:]
            mapped = map_vm_path(inc_raw)
            if inc_raw.startswith("/opt/"):
                new_args.extend(["-isystem", mapped])
            else:
                if not os.path.isabs(mapped):
                    mapped = os.path.normpath(os.path.join(work_dir, mapped))
                new_args.append(f"-I{mapped}")
            continue
        if tok == "-I" and idx + 1 < len(args):
            inc_raw = args[idx + 1]
            mapped = map_vm_path(inc_raw)
            if inc_raw.startswith("/opt/"):
                new_args.extend(["-isystem", mapped])
            else:
                if not os.path.isabs(mapped):
                    mapped = os.path.normpath(os.path.join(work_dir, mapped))
                new_args.extend(["-I", mapped])
            skip = True
            continue
        if tok == args[-1] and (tok.endswith(".c") or tok.endswith(".S") or tok.endswith(".s") or tok.endswith(".cpp")):
            new_args.append(src_file)
            continue
        new_args.append(tok)

    clang_builtin_inc = map_vm_path("/opt/jieli/common/lib/clang/4.0.1/include")
    if os.path.isdir(clang_builtin_inc):
        new_args.extend(["-isystem", clang_builtin_inc])

    new_args.extend([
        "-Wno-implicit-int",
        "-Wno-implicit-function-declaration",
        "-Wno-incompatible-function-pointer-types",
        "-Wno-int-conversion",
        "-Wno-return-type",
    ])

    out_entries.append({
        "directory": work_dir,
        "file": src_file,
        "arguments": new_args,
    })

out_file = sdk_dir / "compile_commands.json"
out_file.write_text(json.dumps(out_entries, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"[build.sh] Wrote {len(out_entries)} translation units to {out_file}")
CDB_PY_EOF
  exit 0
fi

if [[ "$ACTION" != "build" ]]; then
  echo "Error: Unknown action '$ACTION'." >&2
  usage >&2
  exit 1
fi

echo "[build.sh] Building $BOARD_REL with -j$JOBS via OrbStack ($VM_NAME)..."
orb -m "$VM_NAME" bash -c '
  set -e
  board_dir="$1"
  tools_dir="$2"
  jobs="$3"
  chip_name="$4"

  ulimit -n 8192 || true
  jieli_root="/opt/jieli"
  export PATH="$jieli_root/q32s/bin:$jieli_root/pi32v2/bin:$jieli_root/common/bin:$jieli_root/post-build:/opt/utils:$PATH"
  export OBJDUMP="$jieli_root/q32s/bin/objdump"
  export OBJCOPY="$jieli_root/q32s/bin/objcopy"
  export OBJSIZEDUMP="$jieli_root/q32s/bin/objsizedump"

  cd "$board_dir"
  make -f Makefile pre_build
  make -j"$jobs" -f Makefile "../../../../cpu/$chip_name/tools/sdk.elf"

  echo "+POST-BUILD (Linux packaging in $tools_dir)"
  cd "$tools_dir"
  CPU="$chip_name" bash ./download.sh sdk
  rm -f text.bin data.bin data_code.bin aec.bin aac.bin aptx.bin common.bin bank*.bin

  if [[ -x "/opt/jieli/post-build/isd_download" && -d "$tools_dir/download/data_trans" ]]; then
    cd "$tools_dir/download/data_trans"
    cp -f ../../tone.cfg ../../cfg_tool.bin ../../app.bin "../../${chip_name}loader.bin" ../../p11_code.bin ../../script.ver ../../flash_params.bin ../../ota.bin .
    set +e
    /opt/jieli/post-build/isd_download ../../isd_config.ini \
      -tonorflash -dev "$chip_name" -boot 0x2000 -div8 -wait 300 \
      -uboot ../../uboot.boot \
      -app ../../app.bin ../../cfg_tool.bin \
      -res ../../p11_code.bin \
      -uboot_compress \
      -flash-params flash_params.bin
    isd_rc=$?
    set -e
    if [[ ! -s jl_isd.fw ]]; then
      echo "Error: isd_download failed to generate jl_isd.fw (exit $isd_rc)" >&2
      exit 1
    fi
    /opt/jieli/post-build/fw_add -noenc -fw jl_isd.fw -add ota.bin -type 100 -out jl_isd.fw
    /opt/jieli/post-build/fw_add -noenc -fw jl_isd.fw -add script.ver -out jl_isd.fw
    /opt/jieli/post-build/ufw_maker -fw_to_ufw jl_isd.fw
    cp -f jl_isd.ufw update.ufw
  fi
' _ "$BOARD_DIR" "$TOOLS_DIR" "$JOBS" "$CHIP_NAME"

echo "[build.sh] Build succeeded. Artifacts:"
for artifact in \
  "$TOOLS_DIR/sdk.elf" \
  "$TOOLS_DIR/app.bin" \
  "$TOOLS_DIR/download/data_trans/jl_isd.bin" \
  "$TOOLS_DIR/download/data_trans/jl_isd.fw" \
  "$TOOLS_DIR/download/data_trans/update.ufw"; do
  if [[ -f "$artifact" ]]; then
    ls -lh "$artifact"
  fi
done
