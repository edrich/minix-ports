# Mesa (Phase 7): software OpenGL / OpenGL ES 2 with the gallium swrast
# drivers: llvmpipe (Phase 12: shaders JIT-compiled by the llvm port into
# x86 code; the default) and softpipe (interprets shaders;
# GALLIUM_DRIVER=softpipe), EGL (wayland, surfaceless and drm
# = GBM platforms) and GBM with the DRI backend.  On /dev/drm0 GBM and EGL
# use kms_swrast (softpipe rendering into DRM-lite dumb buffers); on
# Wayland without a usable DRM device EGL falls back to swrast over wl_shm.
# No GLX/X11, Vulkan, video, OpenCL, shader cache (it would now work with
# kernel threads, Phase 13.5, but is not needed yet), no glvnd.
COMMENT="OpenGL and EGL implementation with software rendering"
HOMEPAGE=https://www.mesa3d.org/
LICENSE=mit
CATEGORIES=graphics
VERSION=24.0.9
URL=https://archive.mesa3d.org/mesa-$VERSION.tar.xz
MESON_OPTS="-Dplatforms=wayland -Degl-native-platform=wayland -Dgallium-drivers=swrast -Dvulkan-drivers= -Dllvm=enabled -Dshared-llvm=disabled -Ddraw-use-llvm=true -Dcpp_rtti=false -Dglx=disabled -Degl=enabled -Dgbm=enabled -Dgles1=disabled -Dgles2=enabled -Dopengl=true -Dshared-glapi=enabled -Dglvnd=false -Ddri3=disabled -Dgallium-vdpau=disabled -Dgallium-va=disabled -Dgallium-xa=disabled -Dgallium-nine=false -Dgallium-opencl=disabled -Dgallium-rusticl=false -Dgallium-omx=disabled -Dvideo-codecs= -Dshader-cache=disabled -Dvalgrind=disabled -Dlibunwind=disabled -Dlmsensors=disabled -Dzstd=disabled -Dexpat=disabled -Dxmlconfig=disabled -Dbuild-tests=false -Dosmesa=false -Dtools= -Dperfetto=false -Dselinux=false -Dandroid-libbacktrace=disabled -Dmicrosoft-clc=disabled -Dintel-clc=disabled -Dspirv-to-dxil=false"

# LLVM (static, X86 only, no RTTI) is found through the llvm port's
# llvm-config stand-in (LLVM built with threads, so concurrent JIT use from
# several threads is safe).  llvmpipe starts rasterizer threads only with
# more than one CPU, so on (uniprocessor) MINIX it rasterizes in the
# calling thread.
MESON_BINARIES="llvm-config=${HOST:-}/bin/${TARGET:-}-llvm-config"

# Mesa's code generators need python3 with mako: use the container's venv.
export PATH="/opt/py/bin:$PATH"
# softpipe interprets shaders in floating point: use SSE2 code generation
# instead of the i386 toolchain's i586/x87 default (QEMU's qemu32 CPU and any
# i686+ CPU since the Pentium 4 have SSE2; MINIX saves the SSE state).
# x86_64 already guarantees SSE2; pentium4 is not a valid 64-bit -march.
if [ "$ARCH" = amd64 ]; then
	EXTRA_CFLAGS="-mtune=generic -mfpmath=sse"
else
	EXTRA_CFLAGS="-march=pentium4 -mtune=generic -mfpmath=sse"
fi
