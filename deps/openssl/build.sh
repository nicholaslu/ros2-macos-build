#!/usr/bin/env bash
# OpenSSL 3.0.22, the 3.0 LTS line of Ubuntu 24.04 (libssl-dev 3.0.13).
# Fast DDS links it for TLS and its CMake config requires it.
source "$(dirname "$0")/../common.sh"
tgz="$(fetch https://github.com/openssl/openssl/releases/download/openssl-3.0.22/openssl-3.0.22.tar.gz \
  67ebca7e50d17383028045486653492195b83db95f8558709701bb47b5c1ef81)"
src="$DEPS/src/openssl"; prefix="$DEPS/openssl"
unpack "$tgz" "$src"
rm -rf "$prefix"
cd "$src"
# --openssldir: where OpenSSL looks for its config and CA bundle at run time.
# macOS ships /etc/ssl/cert.pem, so TLS verification works without Homebrew.
./Configure "darwin64-$ARCH-cc" shared no-tests no-legacy \
  --prefix="$prefix" --libdir=lib --openssldir=/private/etc/ssl \
  "-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET"
make -j"$JOBS" build_libs
make install_dev   # libraries, headers, pkg-config and CMake files; no binaries or man pages
# OpenSSL records absolute install names; make them relocatable.
for lib in "$prefix"/lib/lib{crypto,ssl}.3.dylib; do
  install_name_tool -id "@rpath/$(basename "$lib")" "$lib"
done
install_name_tool -change "$prefix/lib/libcrypto.3.dylib" @rpath/libcrypto.3.dylib \
  -add_rpath @loader_path "$prefix/lib/libssl.3.dylib"
codesign -f -s - "$prefix"/lib/lib{crypto,ssl}.3.dylib
make_relocatable "$prefix"
install_licenses "$prefix" openssl "$src/LICENSE.txt" "$src/AUTHORS.md"   # Apache-2.0
license_info "$prefix" openssl 3.0.22 Apache-2.0
