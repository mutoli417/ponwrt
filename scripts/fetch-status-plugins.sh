#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# =============================================================
# fetch-status-plugins.sh —— 拉取三个第三方 LuCI 状态插件到 package/custom
#
# 背景（已核实）：
#   feeds.conf.default 所列 pon_drivers / pon_userspace / helloworld 均不提供
#   下列三个包，它们来自外部仓库：
#     qwe-qaq/luci-app             main → luci-app-natmode
#                                        luci-app-pon-status
#     Enceka/luci-app-airoha-npu  main → luci-app-airoha-npu
#
# 用法:
#   bash scripts/fetch-status-plugins.sh [openwrt_dir]
#
# 执行时机:
#   必须在 "Update & install feeds" 之前；package/custom 属顶层 package/
#   目录，由 buildroot 自动扫描，无需在 feeds.conf.default 加 src-link。
#
# 与 custom-packages.zip 的关系:
#   仓库根目录的 custom-packages.zip 会在前一步解压到 package/custom/，
#   三个包可能已被预置。因此这里一律先克隆到临时目录再拷贝覆盖；
#   远程克隆失败时保留 zip 预置版本（只警告），两边都缺 Makefile 才报错。
# =============================================================

set -uo pipefail

WS="${1:-${GITHUB_WORKSPACE:-.}}"
PKG_DIR="$WS/package/custom"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

LUCI_APP_URL="https://github.com/qwe-qaq/luci-app"
NPU_URL="https://github.com/Enceka/luci-app-airoha-npu"
FLUENT_URL="https://github.com/LazuliKao/luci-theme-fluent"
BRANCH="main"

clone() { # clone <url> <dest> [branch]
  local url="$1" dest="$2" br="${3:-$BRANCH}" log rc
  echo "--- git clone $url ($br) -> $dest"
  # 日志落临时文件再 tail：直接管道会把退出码吞成 tail 的 0，失败被误判成功
  log="$(mktemp)"
  git clone --depth 1 -b "$br" "$url" "$dest" >"$log" 2>&1; rc=$?
  tail -3 "$log"
  rm -f "$log"
  return "$rc"
}

# 从临时目录拷贝一个包进 PKG_DIR；源里缺 Makefile 时不动现有目录
install_pkg() { # install_pkg <pkg> <src_dir>
  local p="$1" src="$2"
  if [ ! -f "$src/$p/Makefile" ]; then
    echo "::warning::$src/$p/Makefile 不存在，保留 package/custom 现有版本（如有）"
    return 1
  fi
  rm -rf "$PKG_DIR/$p"
  cp -r "$src/$p" "$PKG_DIR/"
  rm -rf "$PKG_DIR/$p/.git"
  echo "✅ $p 已就位: package/custom/$p"
}

mkdir -p "$PKG_DIR"

# 1) qwe-qaq/luci-app：luci-app-natmode + luci-app-pon-status（先克隆到临时目录）
if clone "$LUCI_APP_URL" "$TMP/luci-app"; then
  for p in luci-app-natmode luci-app-pon-status; do
    install_pkg "$p" "$TMP/luci-app" || true
  done
else
  echo "::warning::拉取 $LUCI_APP_URL 失败，沿用 custom-packages.zip 预置目录"
fi

# 2) Enceka/luci-app-airoha-npu（v1.4.0）：仓库根目录即包目录。
#    不能直接 clone 进 $PKG_DIR/luci-app-airoha-npu —— zip 预置时该目录已
#    存在且非空，git clone 会拒绝克隆非空目标。先克隆到 TMP 再拷贝。
if clone "$NPU_URL" "$TMP/airoha-npu"; then
  rm -rf "$PKG_DIR/luci-app-airoha-npu"
  cp -r "$TMP/airoha-npu" "$PKG_DIR/luci-app-airoha-npu"
  rm -rf "$PKG_DIR/luci-app-airoha-npu/.git"
  echo "✅ luci-app-airoha-npu 已就位: package/custom/luci-app-airoha-npu"
else
  echo "::warning::拉取 $NPU_URL 失败，沿用 custom-packages.zip 预置目录"
fi

# 2.8) LazuliKao/luci-theme-fluent：备用主题（默认皮肤仍为 bootstrap，可在 LuCI 设置里切换）。
#      包在仓库 package/ 子目录下，先克隆到 TMP 再拷出子目录，否则 buildroot 扫不到 Makefile。
if clone "$FLUENT_URL" "$TMP/fluent"; then
  if [ -f "$TMP/fluent/package/luci-theme-fluent/Makefile" ]; then
    rm -rf "$PKG_DIR/luci-theme-fluent"
    cp -r "$TMP/fluent/package/luci-theme-fluent" "$PKG_DIR/luci-theme-fluent"
    rm -rf "$PKG_DIR/luci-theme-fluent/.git"
    echo "✅ luci-theme-fluent 已就位: package/custom/luci-theme-fluent（备用主题）"
  else
    echo "::warning::$TMP/fluent/package/luci-theme-fluent/Makefile 不存在，跳过 fluent 主题"
  fi
else
  echo "::warning::拉取 $FLUENT_URL 失败，沿用现有版本（如有）"
fi

# 2.5) po 改名（与 AN diy-part.sh 对齐）：luci.mk 按 po 主名生成 lmo，
#      运行时按 LUCI_BASENAME(=airoha-npu) 查找；不改名则中文 lmo 不加载。
#      Enceka v1.4.0 已自带 airoha-npu.po，下面的 mv 仅作旧命名兼容（no-op）。
PODIR="$PKG_DIR/luci-app-airoha-npu/po"
if [ -f "$PODIR/zh_Hans/luci-app-airoha-npu.po" ]; then
  # 确保 Language 头是 zh_Hans（上游头部缺字段时 po2lmo 可能识别异常）
  grep -q '^"Language:' "$PODIR/zh_Hans/luci-app-airoha-npu.po" || \
    sed -i 's/^msgstr ""$/msgstr ""\n"Language: zh_Hans\\n"/' "$PODIR/zh_Hans/luci-app-airoha-npu.po"
  mv "$PODIR/zh_Hans/luci-app-airoha-npu.po" "$PODIR/zh_Hans/airoha-npu.po"
  echo "✅ po 改名: luci-app-airoha-npu.po -> airoha-npu.po（luci.mk 按 LUCI_BASENAME 查找）"
fi
if [ -f "$PODIR/es/luci-app-airoha-npu.po" ]; then
  mv "$PODIR/es/luci-app-airoha-npu.po" "$PODIR/es/airoha-npu.po"
fi
echo "   po/zh_Hans: $(ls -1 "$PODIR/zh_Hans/" 2>/dev/null | tr '\n' ' ')"

# 2.6) 中文覆盖翻译（scripts/patch-airoha-npu-i18n.py，与 AN 仓同源）：
#      补齐上游漏译/保留英文的五处——菜单标题 SoC Status、超频确认长句、
#      CPU DMA 1/2、SoC 行标签。幂等；条目未生效即 exit 1。
if [ ! -f "$PODIR/zh_Hans/airoha-npu.po" ]; then
  echo "::error::NPU 中文 po 缺失（改名后应为 zh_Hans/airoha-npu.po）"
  exit 1
fi
python3 "$WS/scripts/patch-airoha-npu-i18n.py" \
  "$PODIR/zh_Hans/airoha-npu.po" \
  || { echo "::error::NPU 中文覆盖翻译补丁未命中"; exit 1; }

# 2.7) NPU 安全加固（与 AN diy-part.sh 同源）：超频闸门默认关闭、超频上限
#      1600->1200MHz、NPU 频率取值回退 clk_summary（an7581 无 per-clock
#      clk_rate 目录）；另修固件版本提取：busybox tr 的 [:print:] 类在
#      complement 下失效、版本串被打散，改 grep -a 直取二进制。先跑自检（含
#      「未打补丁必须验不过」反向对照与幂等性），再打补丁并校验不变量；
#      任何一步失败即 exit 1，宁可构建失败也不产出「看似打了补丁」的固件。
NPU_RPCD="$PKG_DIR/luci-app-airoha-npu/root/usr/libexec/rpcd/luci.airoha_npu"
if [ ! -f "$NPU_RPCD" ]; then
  echo "::error::rpcd 后端缺失: $NPU_RPCD"
  exit 1
fi
bash "$WS/scripts/verify-npu-patch-selftest.sh" "$WS" "$NPU_RPCD" \
  || { echo "::error::NPU 补丁自检失败"; exit 1; }
python3 "$WS/scripts/patch-airoha-npu-safety.py" "$NPU_RPCD" \
  || { echo "::error::NPU 安全加固补丁未命中锚点"; exit 1; }
python3 "$WS/scripts/patch-airoha-npu-fwversion.py" "$NPU_RPCD" \
  || { echo "::error::NPU 固件版本提取补丁未命中锚点"; exit 1; }
python3 "$WS/scripts/verify-airoha-npu-guards.py" "$NPU_RPCD" \
  || { echo "::error::NPU 空值保护不变量校验失败"; exit 1; }

# 3) 执行权限：拷贝/解压不保留 rpcd 后端、/usr/sbin 工具、init.d 脚本可执行位
find "$PKG_DIR" -path "*/libexec/rpcd/*"  -type f -exec chmod 0755 {} \;
find "$PKG_DIR" -path "*/usr/sbin/*"      -type f -exec chmod 0755 {} \;
find "$PKG_DIR" -path "*/etc/init.d/*"     -type f -exec chmod 0755 {} \;

# 4) 完整性复核：三个包都必须有 Makefile（远程克隆或 zip 预置任一来源即可）
MISSING=""
for p in luci-app-airoha-npu luci-app-pon-status luci-app-natmode; do
  if [ ! -f "$PKG_DIR/$p/Makefile" ]; then
    MISSING="$MISSING $p"
  fi
done
if [ -n "$MISSING" ]; then
  echo "::error::状态插件 Makefile 缺失:$MISSING（远程拉取失败且 custom-packages.zip 未预置）"
  exit 1
fi

echo "✅ 状态插件全部就位:"
ls -1 "$PKG_DIR"
