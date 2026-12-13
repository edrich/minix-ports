# WPE WebKit 2.44 (Phase 13.6): the WebKit engine for embedded/Wayland
# use, driven by cog.  2.44 is the last release that paints with cairo
# (2.46 moved to Skia).
#
# JavaScriptCore runs on its portable interpreter (C_LOOP): no JIT, no
# WebAssembly, no sampling profiler; system malloc instead of bmalloc/libpas.
# Left out: media (no GStreamer: video, Web Audio, media stream/recorder,
# WebCodecs, EME), WebGL/WebXR, gamepad (libmanette), accessibility (ATK +
# at-spi), XSLT, WebDriver, woff2/avif/jxl/lcms, libbacktrace, journald,
# documentation, introspection, the new WPE platform API (DRM/headless/
# Wayland), the bubblewrap sandbox and the Qt API.  GBM/libdrm (DMA-BUF
# sharing) are off: the browser draws through WPEBackend-fdo.  The jsc
# shell is installed (libexec/wpe-webkit-2.0/jsc) for the JavaScriptCore gate.
COMMENT="WebKit port for embedded and Wayland systems"
HOMEPAGE=https://wpewebkit.org/
LICENSE="gnu-lgpl-v2.1 AND 2-clause-bsd"
CATEGORIES=www
DEPENDS=shared-mime-info
VERSION=2.44.4
URL=https://wpewebkit.org/releases/wpewebkit-$VERSION.tar.xz

WEBKIT_OPTS="-DPORT=WPE -DCMAKE_BUILD_TYPE=Release \
	-DENABLE_JIT=OFF -DENABLE_DFG_JIT=OFF -DENABLE_FTL_JIT=OFF \
	-DENABLE_C_LOOP=ON -DENABLE_WEBASSEMBLY=OFF \
	-DENABLE_SAMPLING_PROFILER=OFF -DUSE_SYSTEM_MALLOC=ON \
	-DENABLE_VIDEO=OFF -DENABLE_WEB_AUDIO=OFF -DENABLE_MEDIA_STREAM=OFF \
	-DENABLE_MEDIA_RECORDER=OFF -DENABLE_WEB_CODECS=OFF \
	-DENABLE_ENCRYPTED_MEDIA=OFF -DENABLE_WEB_RTC=OFF \
	-DENABLE_WEBGL=OFF -DENABLE_WEBXR=OFF -DENABLE_GAMEPAD=OFF \
	-DENABLE_SPEECH_SYNTHESIS=OFF -DUSE_ATK=OFF \
	-DENABLE_XSLT=OFF -DENABLE_WEBDRIVER=OFF \
	-DUSE_WOFF2=OFF -DUSE_AVIF=OFF -DUSE_JPEGXL=OFF -DUSE_LCMS=OFF \
	-DUSE_LIBBACKTRACE=OFF -DENABLE_JOURNALD_LOG=OFF \
	-DENABLE_DOCUMENTATION=OFF -DENABLE_INTROSPECTION=OFF \
	-DENABLE_WPE_PLATFORM_DRM=OFF -DENABLE_WPE_PLATFORM_HEADLESS=OFF \
	-DENABLE_WPE_PLATFORM_WAYLAND=OFF -DENABLE_WPE_QT_API=OFF \
	-DENABLE_BUBBLEWRAP_SANDBOX=OFF -DUSE_GBM=OFF -DUSE_LIBDRM=OFF \
	-DENABLE_API_TESTS=OFF -DENABLE_LAYOUT_TESTS=OFF \
	-DENABLE_MINIBROWSER=OFF -DENABLE_COG=OFF -DSHOULD_INSTALL_JS_SHELL=ON"

port_configure() {
	# The cmake sysroot is the OS destdir (no /usr/pkg): -rpath-link lets
	# ld find the libraries that the ports' libraries need in turn.
	# gettext (bindtextdomain) is in MINIX's libintl, not in libc.
	_ld="-Wl,-rpath,$PREFIX/lib -Wl,-rpath-link,$SYSROOT$PREFIX/lib"
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		PKG_CONFIG="$TARGET-pkg-config" MINIX_TRY_COMPILE_EXE=1 \
		cmake -G Ninja -S "$SRC" -B "$BUILD/obj" \
			-DCMAKE_TOOLCHAIN_FILE="$HERE/cross/cmake-minix.cmake" \
			-DCMAKE_INSTALL_PREFIX="$PREFIX" \
			-DCMAKE_PREFIX_PATH="$PREFIX" \
			-DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" \
			-DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
			-DCMAKE_EXE_LINKER_FLAGS="-static-libstdc++ $_ld" \
			-DCMAKE_SHARED_LINKER_FLAGS="$_ld -lintl" \
			-DUNIX=1 \
			-DCMAKE_PROJECT_INCLUDE="$HERE/cross/cmake-minix-project.cmake" \
			$WEBKIT_OPTS
	fi
}
# WebKit's biggest translation units need >1.5 GB each: limit the jobs.
port_build() { ninja -C "$BUILD/obj" -j"${WEBKIT_JOBS:-16}"; }
port_install() { DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install; }
