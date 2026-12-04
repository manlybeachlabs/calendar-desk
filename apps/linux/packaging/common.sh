# Shared by build-deb.sh, build-rpm.sh and build-tarball.sh (sourced). Bash.
#   ARCH=x86_64 (default) or aarch64: the CPU the package is for. aarch64 is cross-compiled on an x86_64 computer (NativeAOT with clang
#   and lld against an arm64 system root that packaging/make-sysroot-arm64.sh makes once in a throw-away container); on an aarch64
#   computer it is a normal build.
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); root=$(cd "$here/.." && pwd)
version=${VERSION:-$(tr -d '[:space:]' < "$root/../../VERSION")}
dotnet=${DOTNET:-$(command -v dotnet || echo "$HOME/.dotnet/dotnet")}
arch=${ARCH:-x86_64}
case "$arch" in
  x86_64)  rid=linux-x64;   deb_arch=amd64 ;;
  aarch64) rid=linux-arm64; deb_arch=arm64 ;;
  *) echo "ARCH must be x86_64 or aarch64, not $arch" >&2; exit 2 ;;
esac

# cd_publish <dir>: the NativeAOT binary calendar-desk for $arch in <dir>
cd_publish() {
  local extra=()
  if [ "$arch" != "$(uname -m)" ]; then
    [ "$arch" = aarch64 ] && [ "$(uname -m)" = x86_64 ] || { echo "cannot build $arch on $(uname -m)" >&2; exit 2; }
    local sysroot=${SYSROOT_ARM64:-$("$here/make-sysroot-arm64.sh")}
    [ -f "$sysroot/usr/lib/aarch64-linux-gnu/libc.so" ] || { echo "no arm64 system root at $sysroot" >&2; exit 2; }
    command -v clang >/dev/null && command -v ld.lld >/dev/null && command -v llvm-objcopy >/dev/null \
      || { echo "cross-building for aarch64 needs clang, lld and llvm-objcopy" >&2; exit 2; }
    extra=(-p:SysRoot="$sysroot" -p:LinkerFlavor=lld -p:ObjCopyName=llvm-objcopy)
  fi
  "$dotnet" publish "$root/src/CalendarDesk.Linux.csproj" -c Release -r "$rid" -p:PublishAot=true -p:DebugType=none \
    -p:Version="${version%%+*}" ${extra[@]+"${extra[@]}"} -o "$1" >/dev/null
  # the binary must be for the CPU asked for (a wrong system root or toolchain would give the host's)
  local want; [ "$arch" = aarch64 ] && want="ARM aarch64" || want="x86-64"
  file -b "$1/calendar-desk" | grep -q "$want" || { echo "calendar-desk is not a $want binary: $(file -b "$1/calendar-desk")" >&2; exit 1; }
}

# cd_stage <tree> <publish dir> <prefix>: the installed files under <tree><prefix> (bin, share, lib)
cd_stage() {
  local tree=$1 pub=$2 prefix=$3 f rel
  install -Dm755 "$pub/calendar-desk" "$tree$prefix/bin/calendar-desk"
  install -Dm644 "$root/data/com.manlybeachlabs.CalendarDesk.desktop" "$tree$prefix/share/applications/com.manlybeachlabs.CalendarDesk.desktop"
  for f in "$root"/data/icons/hicolor/*/apps/*.svg; do rel=${f#"$root"/data/icons/}; install -Dm644 "$f" "$tree$prefix/share/icons/$rel"; done
  install -Dm644 "$here/copyright" "$tree$prefix/share/doc/calendar-desk/copyright"
}
