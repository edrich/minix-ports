# minix-ports — out-of-tree ports overlay for HyprMinix (Hyprland project)

HyprMinix is MINIX 3 with a Hyprland desktop: the OS from
[edrich/minix](https://github.com/edrich/minix) (release 4.0.0) and the
packages built here.  To programs it is still MINIX (`uname -s` is
`Minix`, target `x86_64-unknown-minix`, package repository
`packages-minix-<release>-<arch>`); the name is what users see: boot
menu, banners, motd, desktop.

This repository is the companion of the main MINIX source repo,
[edrich/minix](https://github.com/edrich/minix). It lives **outside** the
MINIX source tree (checked out as a sibling of `../obj.i386` and of the
`minix` checkout) and holds everything that should not be part of the OS
build itself: a modern cross toolchain and the third-party ports (wayland,
wlroots, Hyprland ...) built with it.

```
git clone https://github.com/edrich/minix.git
git clone https://github.com/edrich/minix-ports.git
```

**Architecture.** amd64 (LP64, `x86_64-elf64-minix`) is the main
architecture since 2026-12-10: every script (`build-*.sh`, `mksysroot.sh`,
`stage-payload.sh`, `run-hyprland.sh`, `test-*.sh`) defaults to
`ARCH=amd64`.  i386 is still built and gated at milestones: pass
`ARCH=i386`.  Sections below that predate the switch show the i386 paths
(`tc/`, `rootfs/`, `build/...`) for commands without `ARCH=`; with the
default they use the amd64 ones (`tc/amd64`, `rootfs-amd64/`,
`build/amd64/...`).

## Layout

- `build-toolchain.sh` — builds the `i586-elf32-minix` cross toolchain
  (binutils 2.43.1 + gcc 13.3.0) into `tc/`. With `ARCH=amd64` it builds
  `x86_64-elf64-minix` into `tc/amd64/` instead. Sources are vanilla GNU
  tarballs in `src/` with MINIX target patches in `patches/` applied on
  first extraction. Iterating: `rm -rf build/gcc` then re-run.
- `test-toolchain.sh` — Phase-1 gate: cross-compiles C/C++ probes and runs
  them through `minix/releasetools/x86_qemu.py`. It checks the data model,
  static and dynamic linking, static constructors, iostream/STL/exceptions,
  C++20 threads, and shared-libgcc unwinding/emutls. `ARCH=amd64` selects
  the LP64 compiler, guest image, and separate log.
- `cross/` — cross-build integration: `meson-minix.txt.in` (Meson
  `--cross-file` template, filled in by build-port.sh), `cmake-minix.cmake`
  (`-DCMAKE_TOOLCHAIN_FILE=...`), and target-prefixed pkg-config wrappers.
  Both resolve .pc files inside the sysroot selected by `ARCH`; the wrappers
  are installed alongside the cross tools.
- `mksysroot.sh` — creates `sysroot/`: symlinks into the MINIX OS destdir
  plus `usr/pkg -> rootfs/usr/pkg`. `ARCH=amd64` uses `sysroot-amd64/` and
  `rootfs-amd64/` instead. Ports compile with `--sysroot=sysroot` and install
  into `rootfs/usr/pkg` (guest prefix `/usr/pkg`, rpath `/usr/pkg/lib`).
  They cannot go into the OS destdir: the release build's flist check rejects
  files missing from the set lists.
- `build-port.sh <name> [clean]` — builds one port from `ports/<name>.sh`;
  `ARCH=amd64` selects the LP64 tools, `sysroot-amd64`, `rootfs-amd64`, and
  `build/amd64/<name>`. Recipes use `ports/<name>.sh`
  (VERSION, URL, MESON_OPTS; meson by default, recipes may override
  `port_configure/port_build/port_install`; helpers: `autotools_*` for
  configure-based ports, which also fixes the generated libtool script
  (libtool thinks MINIX has no shared libraries); `host_meson` for native
  tools a cross build must run, installed into `host/`, e.g.
  wayland-scanner).  The tarball goes to `src/`,
  `patches/<name>-<VERSION>-minix.patch` is applied on first extraction,
  the build tree is `build/<name>/`.  To change a patch: edit the tree in
  `src/`, regenerate with `diff -ruN` against a pristine extract, and check
  that a clean rebuild reproduces it.
- `mkpatch.sh <name> <version>` — regenerates
  `patches/<name>-<version>-minix.patch` from the edited `src/` tree and
  verifies it against a pristine extract.
- Ports so far: `libdrm` (2.4.123; `minix_drm.c` emulates the Linux KMS
  ioctls on the MINIX DRM-lite device /dev/drm0, see the patch header),
  `libffi` 3.4.6, `wayland` 1.23.1, `wayland-protocols` 1.38, `pixman`
  0.43.4, `xkeyboard-config` 2.43 (data), `libxkbcommon` 1.7.0.  Build
  order: libdrm; libffi, wayland, wayland-protocols, pixman,
  xkeyboard-config, libxml2, libxkbcommon.
- `local/<name>/` — MINIX-specific code built like a port (recipe sets
  `LOCAL=yes`, no download/patch): `libudev-minix`, the libudev API over
  a static view of MINIX devices (`/dev/input/event*` from the input
  server, `/dev/drm0` as drm `card0` with a PCI parent), no hotplug.
- Ports so far (`ports/*.sh`, in build order): libdrm; libffi, wayland,
  wayland-protocols, pixman, xkeyboard-config, libxml2, libxkbcommon (Phase 4);
  libevdev (also installs `<linux/input.h>` & co. into /usr/pkg/include),
  mtdev, libudev-minix, libinput, libseat (noop backend only) (Phase 5);
  os-pc (pkg-config files for the OS's expat and zlib), libpng, freetype,
  fontconfig, pcre2, glib, cairo, dejavu-fonts, libdisplay-info, weston (Phase 6);
  mesa 24.0.9 (Phase 7: EGL wayland/surfaceless/GBM, GLES2, GBM with the
  DRI backend, kms_swrast over /dev/drm0 dumb buffers; the recipe puts
  /opt/py, the container's python with mako, first in PATH; Phase 12:
  llvmpipe over the llvm port, softpipe with GALLIUM_DRIVER=softpipe).
- `stage-payload.sh <dir>` — copies the runtime part of the selected rootfs
  (`ARCH=amd64` uses `rootfs-amd64`) (no headers, .pc files or static
  libraries; ELF files stripped with the selected toolchain, hard
  links kept - Mesa's DRI drivers are one file under several names) plus
  `tests/weston/*.sh` into a harness payload directory.  Use the
  unstripped files in `rootfs/` for addr2line.
- `tests/crashmap.c` — debugging aid: build as a shared object and
  `LD_PRELOAD` it; on a crash it prints every loaded object's base address
  (MINIX has no ASLR and its ld.so ignores LD_TRACE_LOADED_OBJECTS), so
  the kernel's stack trace can be resolved with addr2line.
- `test-gl.sh` — Phase-7 gate: `tests/egl-gate.c surfaceless` (EGL
  surfaceless + pbuffer, GLSL, glReadPixels check), `dmabuf` (PRIME and
  EGLImage rendering/sharing), and `gbm` (GBM + EGL on /dev/drm0, animated
  frames with page flips; last frame checked by `tests/checkgl.py`).
  `ARCH=amd64` selects the LP64 compiler, rootfs, guest, and log.
- `test-weston-gl.sh` — Phase-7 gate: Weston's GL renderer on the headless
  and DRM backends with weston-simple-egl, including a screendump check.
  `ARCH=amd64` selects the LP64 rootfs, guest, and log.
- `test-weston.sh` — Phase-6 gate: Weston headless (desktop shell +
  weston-simple-shm), then Weston on /dev/drm0 with the desktop shell and
  weston-terminal; QEMU types a shell command into the terminal and takes
  a screendump, checked by `tests/checkweston.py`. `ARCH=amd64` selects
  the LP64 rootfs, guest, and log.
- `test-input.sh` — Phase-5 gate: `tests/input-gate.c` opens a seat with
  libseat, lets libinput's udev backend find and open the evdev devices,
  and checks keyboard text (via xkbcommon) and pointer motion/clicks
  injected through QEMU's monitor (`x86_qemu.py --input`). `ARCH=amd64`
  selects the LP64 compiler, rootfs, guest, and log.
- `test-wlroots.sh` — tinywl on /dev/drm0 with GLES2/GBM/PRIME and
  weston-simple-egl, including an RGB screendump check. `ARCH=amd64`
  selects the LP64 tinywl, rootfs, guest, and log.
- `test-hyprland.sh` — Hyprland with a tiled weston-simple-egl client,
  hyprctl monitors/clients, and an active-border/RGB screendump check.
  `ARCH=amd64` selects the LP64 rootfs, guest, and log and uses 512 MB;
  `MEM=<MB>` overrides this.
- `test-wayland.sh` — Phase-4 gate: `tests/wl-gate.c`, a forked minimal
  compositor + client (shm buffer via fd passing, pixman, frame
  callback, signalfd/timerfd event sources) and an xkbcommon keymap,
  run inside MINIX with the ports installed into the guest's /usr/pkg.
  `ARCH=amd64` selects the LP64 ports, guest, build directory, and log.
- `test-drm.sh` — Phase-3 gate: `tests/drm-demo.c` drives /dev/drm0 via
  the libdrm API only (modeset, PRIME, 30 event-paced page flips) inside
  MINIX and checks the screendump (`tests/checkcard.py`). `ARCH=amd64`
  selects the LP64 compiler, rootfs, guest, build directory, and log.
- `binutils` toolchains: `i586-elf32-minix` (ld emulation
  `elf_i386_minix`) and `x86_64-elf64-minix` (`elf_x86_64_minix`); ELF,
  dynamic linker `/usr/libexec/ld.elf_so`.
- gcc: C and C++, shared libgcc (libstdc++ is normally linked statically),
  `--enable-threads=posix` over MINIX libpthread (kernel threads; built
  against libmthread before Phase 13.5, see below), and `--disable-tls` so
  `__thread`/`thread_local` use per-thread emutls. `-pthread` supplies
  `-D_REENTRANT` and `-lpthread`. The target predefines `unix`, `__unix`,
  `__unix__` and `__minix`/`__minix__`/`__Minix__` (=3).

## amd64 toolchain and Wayland stack

MINIX `master` provides the LP64 OS sysroot and boot image. From a
`minix-dev` container, build and test the matching modern toolchain and
foundational Wayland stack with:

```
ARCH=amd64 ./build-toolchain.sh
ARCH=amd64 ./mksysroot.sh
ARCH=amd64 ./test-toolchain.sh
for p in libffi wayland wayland-protocols pixman xkeyboard-config libxml2 libxkbcommon; do
    ARCH=amd64 ./build-port.sh $p || exit
done
ARCH=amd64 ./test-wayland.sh
ARCH=amd64 ./build-port.sh libdrm
ARCH=amd64 ./test-drm.sh
ARCH=amd64 ./build-port.sh mesa
ARCH=amd64 ./test-gl.sh
for p in libevdev mtdev libudev-minix libinput libseat wlroots \
    os-pc libpng freetype fontconfig pcre2 glib cairo dejavu-fonts libdisplay-info weston; do
    ARCH=amd64 ./build-port.sh $p || exit
done
ARCH=amd64 ./test-input.sh
ARCH=amd64 ./test-weston.sh
ARCH=amd64 ./test-weston-gl.sh
ARCH=amd64 ./test-wlroots.sh
ARCH=amd64 ./build-port.sh hyprland
ARCH=amd64 ./test-hyprland.sh
for p in tllist fcft foot zlib openssl curl git vim links libjpeg-turbo netsurf; do
    ARCH=amd64 ./build-port.sh $p || exit
done
# Desktop shell dependencies (see below for upgrading an existing build).
for p in fribidi harfbuzz pango atk libepoxy gdk-pixbuf gtk3 libsigc++ \
    glibmm cairomm pangomm gtkmm gtk-layer-shell fmt spdlog jsoncpp swaybg waybar; do
    ARCH=amd64 ./build-port.sh $p || exit
done
for t in blit foot mouse git vim links netsurf desktop desktop-shell; do
    ARCH=amd64 ./test-$t.sh || exit
done
ARCH=amd64 SPROF=1 ./test-perf.sh
# WPE WebKit and cog (Phase 13.6; harfbuzz again, now with ICU).
for p in icu harfbuzz sqlite3 libpsl nghttp2 libsoup3 glib-networking \
    libtasn1 libwebp libgpg-error libgcrypt shared-mime-info libwpe \
    wpebackend-fdo wpewebkit cog; do
    ARCH=amd64 ./build-port.sh $p || exit
done
ARCH=amd64 ./test-wpewebkit.sh
ARCH=amd64 ./test-cog.sh
```

The products are separate from i386: `build/amd64/`, `tc/amd64/`,
`rootfs-amd64/`, and `sysroot-amd64/`. Both gates pass on amd64 and i386
(2026-11-29), including C++ exceptions and threads with shared libgcc, and
Wayland client/server IPC with a pixman-painted shared buffer and xkbcommon.
The DRM gate also passes on both architectures, including libdrm modesetting,
PRIME buffer sharing, 30 event-paced page flips, and a pixel-checked card.
Mesa (softpipe, and since Phase 12 llvmpipe) passes its EGL surfaceless,
dma-buf, and GBM gates on both architectures. The input gate passes on amd64; Weston also passes its
headless and DRM gates there and on i386 (2026-11-30), with both pixman and
GL rendering, typed terminal input, and screendump checks. Tinywl runs
weston-simple-egl with a correct RGB screendump. Hyprland also passes on
both architectures with hyprctl, a tiled client, and an active-border/RGB
screendump; the LP64 gate uses
512 MB (`MEM=<MB>` overrides it). The amd64 target libraries use `-fPIC` so the
static libstdc++ can be embedded in shared objects such as Mesa's DRI driver.
The amd64 unwinder uses `dl_iterate_phdr()` and `PT_GNU_EH_FRAME`; the target
patch enables both in libgcc. This stack also needs the amd64 ld.elf_so
`.init_array` fix in the MINIX tree, or pixman's constructor does not run.

The generic autotools/Meson helpers, CMake file, pkg-config wrapper, payload
staging, and the Wayland/DRM/GL/input/Weston (pixman and GL)/wlroots/Hyprland
gates support amd64.  The blit, foot, mouse, desktop, git, vim, Links and
NetSurf gates pass on both architectures (2026-12-01), including HTTPS,
interactive input, the unprivileged desktop session, and rc.d autostart.
`ARCH=amd64 ./run-hyprland.sh` prepares and boots
`build/amd64/desktop/minix-desktop.img`; the interactive gates that start
Hyprland default to 512 MB on LP64 (`MEM=<MB>` overrides it).
`test-perf.sh` and sprof also run on both architectures; `SPROF=1` writes
`tests/last-sprof-amd64.txt` for amd64 and resolves symbols with the selected
cross tools and rootfs.

## Kernel threads: rebuilding after the libpthread switch (Phase 13.5)

MINIX now ships NetBSD's libpthread over kernel threads, and `<pthread.h>`
has NetBSD's types (minix docs/UPDATING 20261211).  Everything built
against the old libmthread `<pthread.h>` must be rebuilt, in this order,
for each ARCH:

```
rm -rf build/amd64/gcc/x86_64-elf64-minix   # i386: build/gcc/i586-elf32-minix
./build-toolchain.sh gcc                    # libgcc (emutls) + libstdc++
./test-toolchain.sh
for p in <every port>; do ./build-port.sh $p clean; done
```

Until then a fresh libstdc++/libgcc_s and old ports do not mix (old ports
load libmthread.so.0 and hand it NetBSD-layout pthread objects).  Rebuilt
binaries need `libpthread.so.1`, none libmthread.  `os-pc` no longer
replaces the zlib port's `zlib.pc`, so the build order does not matter
there.

## Prereqs

- A checkout of [edrich/minix](https://github.com/edrich/minix) (`master`)
  next to this one (`../minix`); paths like `minix/docker/` and
  `minix/releasetools/` below refer to it.
- The MINIX OS must be built once (sysroot is `../obj.docker.i386/destdir.i386`
  by default — from the docker/ workflow; override with `MINIX_SYSROOT`) and
  the boot image produced (`minix/minix_x86.img`). `master` includes the
  dual-stack i386 csu/rtld change the toolchain relies on (merged from the
  former `hyprland-support` branch).
- Host: docker (see `minix/docker/README.md`) or: gcc/g++, flex, bison,
  texinfo, gmp/mpfr/mpc dev libs, qemu-system-i386 (and
  qemu-system-x86_64 for `ARCH=amd64`), mke2fs, python3.
- `src/` (tarballs + patched source trees, ~1.8G) and `build/` are
  regenerable via `./build-toolchain.sh`; only `tc/` (~740M) is the product.
  `build/` can be deleted any time.

## Notable toolchain decisions / gotchas

- gcc is configured `--disable-fixincludes`: fixincludes mangles MINIX's
  NetBSD-style `_BSD_*` headers.
- `gcc/ginclude/stddef.h` gets a small patch: its three `#if
  defined(__NetBSD__)` blocks also match `__minix`, keeping the
  `_BSD_SIZE_T_`/etc. typedef dance coherent between gcc and MINIX libc
  headers (otherwise `typedef _BSD_SIZE_T_ size_t;` breaks in C++11 mode).
- `libstdc++-v3` uses the NetBSD cross-config answers (MINIX's libc is
  NetBSD-8 derived).
- gcc patches add the `i586-elf32-minix` target: `gcc/config/minix.h` +
  `i386/minix.h` (link recipe: `-m elf_i386_minix`, crt0/crti/crtn from the
  sysroot, crtbegin/crtend from gcc, dynamic linker
  `/usr/libexec/ld.elf_so`), plus `netbsd-stdint.h` in `tm_file` and
  `extra_parts` in `libgcc/config.host` so crtbegin/crtend are built.
- binutils' `elf32-i386-minix` vector is the generic i386 one under its own
  name, defined right after it in `bfd/elf32-i386.c`.  Until 2026-12-13 it
  was defined after the VxWorks variant and inherited its backend
  (target OS VxWorks, its symbol hooks, PLT symbols): links worked, but
  `ld -s` (gcc -s, Rust `strip = true`) died on a BFD assertion.  i386
  links made before then were made with that backend.

## Test

```
./build-toolchain.sh        # once / after patch changes
./test-toolchain.sh         # in-guest integration gate
./build-port.sh libdrm      # ports (inside docker/dev.sh)
./test-drm.sh               # libdrm + DRM-lite gate
for p in libffi wayland wayland-protocols pixman xkeyboard-config \
    libxkbcommon; do ./build-port.sh $p; done
./test-wayland.sh           # wayland stack gate
./test-input.sh             # input stack gate (libinput/libseat/udev)
./test-weston.sh            # Weston desktop gate (Phase 6)
```

## Applications (git, curl, vim, links, NetSurf)

Every recipe and gate below accepts `ARCH=amd64`; the amd64 OpenSSL build
uses its BSD-x86_64 target and Links uses the LP64 type sizes.

```
./build-port.sh zlib; ./build-port.sh openssl; ./build-port.sh curl
./build-port.sh git; ./build-port.sh vim
./test-git.sh               # gate: local git work + https clone (needs network)
NONET=1 ./test-git.sh       # local part only
./test-vim.sh               # gate: scripted edits + vim typed into in foot
```

- `vim` 9.1.2148: huge feature set, terminal only (base libterminfo; foot
  runs it with `TERM=xterm-256color`), Wayland clipboard support, no
  scripting-language interfaces.  The base system's `vi` (nvi) stays
  `/usr/bin/vi`; this one is `/usr/pkg/bin/vim` (`view`, `vimdiff`, `xxd`).
  The gate needs a MINIX libc with the eventfd/epoll_pwait fixes of
  2026-11-14 (minix repo, docs/UPDATING): without them foot does not
  close when the program in it exits.
- `zlib` 1.3.1 and `openssl` 3.5.4 are installed in `/usr/pkg` next to the
  base system's much older ones (zlib 1.2.3, OpenSSL 1.0.1p); ports find
  them first through the `-I`/`-L` order and the `/usr/pkg/lib` RPATH.
- `curl` 8.17.0: static libcurl, OpenSSL TLS, Mozilla's CA bundle in
  `/usr/pkg/etc/ssl/cert.pem` (fetched from curl.se at build time, kept in
  `src/cacert.pem`; delete that file to refresh it).
- `git` 2.52.0: https remotes through libcurl; no ssh in the MINIX base
  system, so no `ssh://` remotes yet.  Built without threads, mmap, iconv,
  perl, python, Tcl/Tk and gettext (see `ports/git.sh`).  Needs a MINIX
  libc with `getpgid()` (minix repo, docs/UPDATING 20261114).
- `links` 2.30: text-mode browser for the terminal (https, no graphics
  mode).  `./test-links.sh`.

### NetSurf (graphical browser)

```
./build-port.sh libjpeg-turbo; ./build-port.sh netsurf
./test-netsurf.sh           # gate: click, typed URL, resize, https, close
  desk$ netsurf-fb -f wl https://example.com/     # or MOD+B in the session
```

- NetSurf 3.11's framebuffer frontend (`/usr/pkg/bin/netsurf-fb`) on a
  Wayland window.  `patches/netsurf-3.11-minix.patch` adds the libnsfb
  surface `wlxdg.c` (xdg-shell + wl_shm; libnsfb's own Wayland surface
  uses the obsolete wl_shell): tiled/resized by the compositor, pointer,
  keyboard (US layout) with key repeat.
- HTML/CSS engine of NetSurf, https through curl + openssl, PNG, GIF, BMP,
  SVG and JPEG (`libjpeg-turbo`, static).  JavaScript (Duktape) is built
  in but off by default: `enable_javascript:1` in `~/.netsurf/Choices`.
  Good for documentation and simple sites, not for web applications.
- Fonts: the `dejavu-fonts` port installs regular, bold, italic and bold
  italic DejaVu Sans, Serif and Sans Mono (12 files, also seen by
  fontconfig).  The patch adds serif and monospace italic faces to the
  framebuffer frontend, which had only sans italics (options
  `fb_face_serif_italic[_bold]`, `fb_face_monospace_italic[_bold]`);
  cursive text uses DejaVu Serif Italic.  The gate checks that all 12
  load and shows them on page C.
- The build needs a host libpng for one of NetSurf's build tools; the
  recipe builds a static one into `host/` from the libpng port's tarball
  (build the `libpng` port first).

- Network in QEMU: the harness option `--net` (and `run-hyprland.sh` by
  default) attaches an e1000 NIC on user-mode networking; in the guest
  `dhcpcd -qM -4 -w em0` configures it (the desktop image does so at boot
  through `/etc/ifconfig.em0`).

### WPE WebKit and cog (Phase 13.6)

```
./test-wpewebkit.sh     # gate: jsc, a page in a headless view, https
./test-cog.sh           # gate: cog under Hyprland: click, typing, resize, close
  desk$ web https://example.com/      # or MOD+W in the session
```

- WPE WebKit 2.44.4 (the last release that paints with cairo) and cog
  0.18.4, a single-window browser shell, on its Wayland platform.  A modern
  engine: current CSS, ES2023 JavaScript, Web Workers, https/HTTP2.
- JavaScriptCore runs on its portable interpreter (C_LOOP): no JIT and no
  WebAssembly, so script-heavy sites are slow; system malloc instead of
  bmalloc/libpas.  No media (GStreamer), WebGL, accessibility, sandbox or
  Web Inspector; see the list in `ports/wpewebkit.sh`.
- Needs MINIX kernel threads (Phase 13): WebKit runs a UI, a web and a
  network process with many threads each.  OS fixes it needed (minix
  tree): `mmap(MAP_ALIGNED)`, partial `munmap()` of huge regions,
  `posix_memalign()` beyond the page size, passing a UNIX socket over
  itself, more select slots, select results for a thread whose stack
  another thread's fork made copy-on-write, epoll from several threads,
  and ld.elf_so's own error messages.
- `patches/wpewebkit-2.44.4-minix.patch`: `OS(MINIX)` in WTF (a Unix
  without `SA_SIGINFO`, per-thread CPU clocks, `mincore()` or resident
  size), no Linux real-time threads or pid socket.  WebKit's own xdgmime
  (and GLib's, in the glib patch) also look in `/usr/pkg/share`, where
  the `shared-mime-info` port puts the MIME database: without it local
  files are shown as text.
- `patches/cog-0.18.4-minix.patch`: the Wayland platform tells WebKit its
  activity state (visible, in a window, keyboard focus): without it typing
  reached a page only after a click.  The MINIX keys and the `minix-web:`
  scheme for the desktop start page are there too: without the bubblewrap
  sandbox WebKit lets a `file:` page open only files on its own partition
  (`/usr` vs `/`), so the start page hands typed addresses to cog.
- The headless gate draws through WPEBackend-fdo's SHM export with Mesa's
  software EGL (`LIBGL_ALWAYS_SOFTWARE=1`) in the web process; amd64 needs
  `MEM=2048` (the default of both gates there), i386 1024.
- CMake ports: `cross/cmake-minix-project.cmake` (included after
  `project()`) corrects CMake's generic defaults for MINIX, such as
  `CMAKE_DL_LIBS` (no libdl); the pkg-config sysroot is now a find root of
  `cross/cmake-minix.cmake`.

### llvmpipe (Phase 12)

```
./build-port.sh llvm                # LLVM 17.0.6 static libraries, X86 only
./build-port.sh mesa clean          # llvmpipe + softpipe
./test-gl.sh; ./test-perf.sh        # gate; glbench llvmpipe vs softpipe
```

- Mesa renders with llvmpipe: shaders are compiled to x86 code by LLVM's
  JIT instead of interpreted (softpipe).  glbench at 1024x768, ms per
  full-screen draw, softpipe -> llvmpipe (2026-12-10): amd64 textured quad
  40 -> 4.2, blended 46 -> 5.8, interpolated triangles 11.7 -> 0.8; i386
  66 -> 5.0, 72 -> 5.0, 18.3 -> 0.8.  Hyprland with a full-screen GL
  client: 20 -> 60 fps (the display rate).  The first draw of a process
  pays for loading the driver (~70 MB, LLVM is linked in) and compiling;
  later new shader variants take tens of ms.  GALLIUM_DRIVER=softpipe
  still selects softpipe.
- Needs the OS's mprotect(2) (the JIT maps code RW, then RX) and
  posix_madvise(3) (LLVM's mapped files), both new on 2026-12-10.
- LLVM cross build: a native LLVM of the same configuration
  (`build/llvm-host`) provides tablegen and llvm-config.  A copy of that
  llvm-config in `host/llvm-<arch>` (lib and include linked to the target
  LLVM) behind `host/bin/<target>-llvm-config` (`cross/llvm-config-minix.in`:
  sysroot paths, MINIX triple, `-lm`) answers Mesa's meson, named in the
  cross file through the recipe's `MESON_BINARIES`.  CMake try-compiles
  link executables (`MINIX_TRY_COMPILE_EXE=1`, see
  `cross/cmake-minix.cmake`), so LLVM's function checks are right.
- LLVM is built with threads (since Phase 13.5, so concurrent JIT use is
  safe); llvmpipe starts no rasterizer threads on the single-CPU guest.
  The LLVM patch only
  gives MINIX NetBSD's statvfs field name; Mesa's meson.build now checks
  that reallocarray is declared (NetBSD hides it behind _OPENBSD_SOURCE).
- Desktop effects (2026-12-10): the start-hyprland default config turns
  on rounding (8), drop shadows, blur and animations; configs written for
  softpipe (all off) are upgraded on the next start unless their
  decoration/animations blocks were edited.  `EFFECTS=1 ./test-perf.sh`
  measures each effect with a full-screen translucent GL client (amd64,
  fps): plain 60, rounding 60, shadow 60, blur 51, all 30; all with an
  opaque client 60.  Shadows used to cost half the frame rate (30 fps):
  Hyprland shaded the whole window twice (stencil pass and shadow quad)
  only for the stencil to drop the inside.  The Hyprland patch clips both
  passes to the band the shadow can show (HYPRLAND_MINIX_NOSHADOWBAND=1
  turns that off).  The test configs (hyprland, foot, ...) keep effects
  off so their screenshots stay comparable.

### neovim and tig

```
for p in lua utf8proc tree-sitter libuv luv neovim; do ./build-port.sh $p; done
./build-port.sh tig
./test-neovim.sh        # gate: headless Lua/libuv checks, then nvim in foot
./test-tig.sh           # gate: tig main/diff/status views in foot
```

- neovim 0.13.0 with PUC Lua 5.1 (`PREFER_LUA`; LuaJIT is not ported),
  over new ports `lua` 5.1.5, `libuv` 1.53.0, `luv`, `utf8proc` and
  `tree-sitter` 0.27.2 (all static libraries).  The 8 tree-sitter parsers
  neovim bundles are built as shared objects in `lib/nvim/parser`
  (loaded with dlopen).  No unibilium (neovim's built-in terminfo; MINIX's
  terminfo is a NetBSD .cdb), gettext or wasmtime.
- `patches/libuv-1.53.0-minix.patch`: a MINIX platform (`src/unix/minix.c`,
  procfs system information; posix-poll backend as for Haiku/QNX) and
  NetBSD's thread-name calls.  Until Phase 13.5 it also had a synchronous
  (inline) threadpool for cooperative libmthread; the threadpool now runs
  real workers (the neovim gate checks one computes while the loop runs).
  Also: no thread priorities, source-specific multicast; statvfs.
- `patches/neovim-0.13.0-minix.patch`: NetBSD's <stdint.h> makes int64_t
  and uint32_t macros, which broke the type names pasted by neovim's
  Map()/Set() (neovim already handled uint64_t for NetBSD); KERN_PROC2
  for child process lists; <util.h> + libutil for forkpty; no
  WCONTINUED; the file watcher (autoread, new in 0.13) polls files when
  libuv has no file system events.
- Cross build: neovim generates code at build time.  The recipe builds a
  native neovim once (`build/neovim-host`, its own bundled deps incl.
  LuaJIT) for LUA_GEN_PRG, NLUA0_HOST_PRG and NVIM_HOST_PRG (help tags);
  COMPILE_LUA=OFF (PUC Lua bytecode depends on the word size).  CMake has
  no Minix platform file: UNIX, iconv, libm and libpthread are given by
  hand, and FindLibuv's library probes are preset (the ports' toolchain
  file makes try-compiles static, so every check_library_exists() passes).
- Needs the OS pty fix of 2026-12-10 (output written before the slave side
  closes reached the master as EOF only): neovim's jobs/`:terminal`,
  vim.system() on ptys.
- tig 2.6.1 over the base NetBSD curses (wide characters) and terminfo,
  unpatched; no PCRE, no readline.  Stands in for lazygit (Go has no
  MINIX target).

### kitty (and Python)

```
../minix/docker/dev.sh ./build-port.sh go     # first: the kitten is Go
for p in wayland-protocols xxhash simde lcms2 dbus python kitty; do
	../minix/docker/dev.sh ./build-port.sh $p; done
./test-kitty.sh     # gate: python checks, then kitty in Hyprland, typed
                    # into, then kittens (kitten @, query-terminal, icat)
./gen-kitty-go.sh   # after a kitty update: regenerate the kitten's Go code
```

- kitty 0.48.2: from 0.49 on the build runs the new kitty (Slang shader
  generation), which a cross build cannot.  OpenGL 3.1 core on llvmpipe
  through EGL, Wayland backend only.  setup.py runs under the host python
  of the python port; `KITTY_CROSS_PLATFORM=minix` (patch) gives it the
  target platform (no X11, no libGL, no -lrt/-ldl) and `WAYLAND_SCANNER`
  the native scanner.  It builds in a copy of the source
  (`build/amd64/kitty/src`; setup.py writes into its tree).
- The kitten (`bin/kitten`: the kittens and the internal commands kitty
  runs itself) is built by the recipe with the go port (below), after
  setup.py (which skips it).  Its Go code is generated by running kitty
  (`gen/go_code.py`), which only runs in MINIX: `gen-kitty-go.sh` boots
  the image, runs `ports/kitty-gen-go.py` with the MINIX kitty and packs
  the result into `patches/kitty-<version>-go-generated.tar.xz`
  (tracked; rerun it after a kitty update).  The SIMD assembly
  (`tools/simdstring`, pure Go) is generated on the host.  The Go modules
  are vendored (`go mod vendor`, downloads cached in `src/go-mod`) and
  patched by `patches/kitty-<version>-vendor-minix.patch`:
  golang.org/x/sys/unix for minix (from
  `patches/golang-x-sys-0.47.0-minix.patch`), a polling fswatcher
  backend (config reload; MINIX has neither kqueue nor inotify), go-shm
  in /dev/shm (where MINIX's shm_open keeps its objects), dbus.
  hyperlinked-grep wants `rg` (the ripgrep port).
- Source patches: NetBSD paths for MINIX (thread names, explicit_memset,
  <sys/endian.h>'s be16dec & co.), poll() for ppoll(), ftruncate for
  posix_fallocate, the executable's path from AT_SUN_EXECNAME, no
  mlock (memory is never paged out) or sigqueue (kill).
- terminfo: kitty sets TERMINFO=lib/kitty/terminfo (ncurses format);
  NetBSD's libterminfo opens `<TERMINFO>.cdb`, so the recipe compiles
  kitty.terminfo with the OS tooldir's `nbtic -x` into
  `lib/kitty/terminfo.cdb`.
- python 3.14.11 (shared libpython, no test suite/tkinter/idle; no
  readline or curses modules): configure learns a `Minix` system (as
  NetBSD for shared libraries); config.site answers the cross-compile
  questions and keeps out minix/config.h (it would define _POSIX_SOURCE),
  <libutil.h> (MINIX's lacks forkpty) and kqueue (declared, not
  implemented).  NetBSD code paths for thread names/ids (_lwp_self) and
  the CPU count.  Needs the OS's aligned_alloc() (HACL BLAKE2) and the
  getpgid() prototype (2026-12-13).  pymalloc, not mimalloc.
- New small ports: xxhash 0.8.4 (has an rpath now: loaded first without
  one, its libgcc_s dependency bound the base system's older
  /usr/lib/libgcc_s for everything after it), simde, lcms2, libdbus
  (client library only; there is no session bus, kitty just logs that).
  wayland-protocols 1.47 (kitty wants xdg-toplevel-tag; XML only, built
  ports are unaffected; a version bump needs `rm -rf
  build/amd64/wayland-protocols`, its meson dir remembers the old source).

## Rust (Phase 14)

```
../minix/docker/dev.sh ./build-rust.sh            # std for x86_64-unknown-minix
../minix/docker/dev.sh env ARCH=i386 ./build-rust.sh   # i586-unknown-minix
../minix/docker/dev.sh ./build-port.sh ripgrep    # crates: ports/ripgrep.sh, fd.sh
../minix/docker/dev.sh ./build-port.sh fd
../minix/docker/dev.sh ./test-rust.sh             # gate (ARCH=i386 likewise)
cd <crate> && ../minix-ports/cargo-minix.sh build --release   # (in the container)
```

- The container has a pinned nightly (`nightly-2026-12-13`, rust-src
  included) in `/opt/rust`.  `build-rust.sh` copies it to `host/rust` and
  builds std for the MINIX target into it with `-Z build-std`; programs
  are then built with `cargo-minix.sh` (any cargo command; `rust/env.sh`
  sets the linker, sysroot and target).  Custom targets in
  `rust/targets/*.json`, derived from NetBSD's (`os: minix`), with:
  `tls-model: emulated` (MINIX has no ELF TLS: gcc uses emutls, rtld has
  no TLS support), `-static-libgcc` (the base `libgcc_s.so.1` is a stub),
  no PIE, no RELRO.
- std itself: `src/rust-library-<nightly>` is rust-src with every
  `target_os = "netbsd"` widened to also mean minix (`rust/minixify.py`;
  a line with a `MINIX` comment is left alone, which is how a deliberately
  NetBSD-only cfg is marked), then
  `patches/rust-library-<nightly>-minix.patch` (regenerate with
  `rust/regen-library-patch.sh`; `./build-rust.sh clean` re-extracts).
  The patch makes MINIX std fall back where MINIX lacks the calls: no
  cpusets, no librt; `current_exe()` from `AT_SUN_EXECNAME`; accept4,
  clock_nanosleep and (amd64 only, where MINIX has `SA_SIGINFO`) the
  stack-overflow handler on a sigaltstack are NetBSD's; the
  vendored `libc` crate (0.2.191, used through a `[patch]`) gets a minix
  link block.  Unwinding uses libc's unwinder (NetBSD libunwind).
- Cargo does not notice a rebuilt std (nor edits to the build-std sources:
  `build-rust.sh` always starts from an empty target dir).  After
  rebuilding std, clean the target dirs of programs built against it.
- Crates as ports: a recipe with a crates.io `.crate` URL, `CARGO_BINS`,
  `CARGO_ARGS` and the `cargo_configure`/`cargo_build`/`cargo_install`
  helpers of build-port.sh.  `cargo_configure` vendors the locked
  dependencies into `build/<arch>/<name>/vendor` and minixifies every
  crate there (`minixify.py --crates`: build scripts comparing the target
  OS with "netbsd" too; nix and rustix would otherwise take their Linux
  code); the lock file must ask for the libc crate version of the std
  build (0.2.191).  `cargo_build` builds in a copy of the source (the
  libc `[patch]` rewrites the lock file), without git (ripgrep's build
  script reported the minix-ports revision), and drops its target
  directory when std changed.  ripgrep 16 (default features) and fd 10
  (no jemalloc) need no patches; the gate checks them against grep and
  find (`tests/rust/crates.sh`).
- Needs these OS changes (2026-12-13): the *at() calls (openat, fstatat,
  unlinkat, ... with a directory fd: std's `ReadDir`/`remove_dir_all` and
  fd's faccessat use them); libexec accepts more program headers
  than fit in 512 bytes (Rust binaries have nine on amd64); VFS gives
  the full path in `AT_SUN_EXECNAME` for programs under a mount point;
  libc's unwinder no longer double-counts `DW_CFA_GNU_args_size` (all
  i386 Rust backtraces and panics failed with END_OF_STACK).  And (2026-12-13) accept4/paccept, clock_nanosleep, sigaltstack and,
  on amd64, `SA_SIGINFO` handlers with the fault address: the gate's
  stdcheck overflows the main and a named thread's stack and expects
  std's "has overflowed its stack" message.

## Go

```
../minix/docker/dev.sh ./build-port.sh go   # host/go + /usr/pkg/go
./test-go.sh        # gate: tests/go/hello cross-built, then built, vetted
                    # and tested in MINIX with the native toolchain
GOOS=minix GOARCH=amd64 host/go/bin/go build ...   # cross build
./go/mkzfiles.sh std|xsys   # regenerate the syscall zerrors/ztypes
```

- Go 1.27.5 with `GOOS=minix` (amd64 only; `patches/go-1.27.5-minix.patch`).
  OpenBSD's design: no raw system calls (MINIX's are messages to its
  servers), programs are dynamically linked against libc.so.12 and
  libpthread.so.1 (`/usr/libexec/ld.elf_so`), and the runtime and
  syscall package call libc through trampolines.  Threads are pthreads,
  g is in ELF TLS (`-8(FS)`), the M semaphores are `_lwp_park`/
  `_lwp_unpark` (PM keeps an unpark that comes before the park), the
  netpoller is AIX's poll(2) one with a wakeup pipe (level-triggered:
  `netpollarm`), signals are `SA_SIGINFO` with NetBSD's mcontext.
  Errno, signal and most struct layouts are NetBSD's; libc symbols are
  imported under their `__RENAME`d names (`__stat50`, `__socket30`, ...).
  No cgo, no race detector, no FIPS module, no kqueue (os/signal and
  net work without it).
- The linker puts read-only data in the text segment for minix: MINIX's
  ld.elf_so (NetBSD 8's) maps exactly two PT_LOAD segments.
- The tool ID of a release toolchain is its version, so after a compiler
  or linker change outputs built by the old one stay "up to date": delete
  them and the GOCACHE (`test-go.sh` uses a fresh one).
- The recipe runs make.bash with `GOOS=minix` in `host/go`: `bin/go` is
  the cross toolchain, `bin/minix_amd64` and `pkg/tool/minix_amd64` the
  native one, installed as the GOROOT `/usr/pkg/go` (add
  `/usr/pkg/go/bin` to PATH; it finds its GOROOT from its own path).
  stage-payload.sh leaves it out (248 MB); `test-go.sh` puts it on the
  test disk.  A native `go build` of the test program takes about 20 s.
- The go command, compiler and linker read files instead of mmapping
  them on minix: every mapped file holds a descriptor in VM's own
  descriptor table (255 for all processes together), which parallel
  compiles exhausted ("too many open files", "VFS dupvm: getfd failed").
- Generated files: the syscall zerrors/ztypes come from mkerrors.sh and
  cgo -godefs against the sysroot with uname faked as "Minix", and the
  error/signal tables from the program mkerrors.sh builds, run in MINIX
  (`go/mkzfiles.sh`); zsyscall from `mksyscall_minix.sh` in each
  directory.  golang.org/x/sys/unix (the same for Go's own
  `cmd/vendor` copy) is ported the same way.
- Known gap: MINIX's VFS ignores `O_NOFOLLOW`; Go falls back to its
  generic ELOOP check.

### Go programs (lazygit)

```
../minix/docker/dev.sh ./build-port.sh lazygit
./test-lazygit.sh   # gate: lazygit in foot under Hyprland: stage, commit, quit
```

- A Go program is a port whose recipe runs `host/go/bin/go build` with
  `GOOS=minix GOARCH=amd64 CGO_ENABLED=0 -mod=vendor` (ports/lazygit.sh).
  Its vendored modules need minix support: golang.org/x/sys/unix (copy in
  the `*minix*` files of `patches/golang-x-sys-0.47.0-minix.patch` and
  its build tags; they also fit x/sys 0.50.0), and every package with
  per-OS files: `go/addminix.py FILE...` widens a build constraint that
  names netbsd to minix (most BSD code fits MINIX, whose headers are
  NetBSD's).  A file named `*_netbsd.go` is netbsd-only whatever its tags
  say: copy it to `*_minix.go`.  Look for packages that silently fall
  back to an "unsupported" file (x/term, creack/pty): `grep -rl
  'go:build.*netbsd' vendor | xargs grep -L minix`.
- lazygit 0.68.0: vendored in its tarball, so the patch is an ordinary
  `regen-patch.sh` one.  Needs the git port at run time.
- tcell (lazygit's terminal library) redraws only changed cells, so a
  frame foot draws in part stays wrong.  That happened until libpthread's
  sem_wait() honoured SA_RESTART (minix 1f22cce19); `foot -o workers=0`
  avoids it on an older image.  The gate checks the screendump for
  lazygit's selection bar.

## Packages (Phase 17)

```
../minix/docker/dev.sh ./build-port.sh <port>   # also fills build/amd64/<port>/stage
pkg/mkpkgs.py [port...]   # -> build/amd64/packages/All/*.tgz + pkg_summary.gz
pkg/signrepo.sh           # -> pkg_summary.gz.sig (after every mkpkgs run)
./test-pkg.sh             # gate: pkg_add lazygit (+ deps) on a clean MINIX, pkg_delete
./test-mpkg.sh            # gate: the mpkg client over HTTP (needs the mpkg package)
pkg/publish.py --dry-run  # what publishing to GitHub Releases would do
pkg/publish.py            # publish (gh, logged in)
```

- `build-port.sh` runs `port_install` with `DESTDIR` = the port's stage
  (`build/<arch>/<port>/stage`), then copies the stage into the rootfs.
  The stage is the port's file list.  Configure and build still see
  `DESTDIR` = the rootfs; a recipe reads earlier ports' files from
  `$SYSROOT$PREFIX`, never from `$DESTDIR`.
- Packages are pkgsrc binary packages for the base system's pkg_install
  (20130131): `pkg_add`, `pkg_info`, `pkg_delete`, `pkg_admin check`,
  database in `/usr/pkg/var/db/pkg`.  `+BUILD_INFO` says `OPSYS=Minix`,
  `MACHINE_ARCH=x86_64`, `OS_VERSION=` the tree's `OS_RELEASE`.  ELF files
  are stripped; static libraries and headers stay (native builds).
- Dependencies: every ELF file's `DT_NEEDED`, mapped to the package that
  ships the library (base system libraries need none), plus the recipe's
  `DEPENDS=` for what ELF does not show (programs run, data, fonts).
  `pkg_add` installs them from `PKG_PATH` (a directory or URL).
- Recipe metadata: `COMMENT` (one line, what it is), `HOMEPAGE`,
  `LICENSE` (pkgsrc names: `mit`, `gnu-lgpl-v2.1`, `apache-2.0`, ...),
  `CATEGORIES`, `DEPENDS`, and the description for users in
  `pkg/descr/<port>` (the recipe's comment is for porters); mkpkgs.py
  warns about a port missing any of these.  Optional: `PKGREVISION`
  (rebuild of the same version: `-<version>nb<N>`), `PKGVERSION` (when
  `VERSION` is no package version, e.g. a commit).
- `DEPENDS` for what ELF does not show: `fontconfig` -> `dejavu-fonts`,
  `libxkbcommon` -> `xkeyboard-config`, `openssl` -> `ca-certificates`
  (Mozilla's CA bundle, `/usr/pkg/etc/ssl/cert.pem`; its own port so that
  git and the TLS users need not install curl), `libsoup3`/`cog` ->
  `glib-networking` (https), `gtk3`/`wpewebkit`/`cog` ->
  `shared-mime-info`, `lazygit`/`tig` -> `git`.
- `pkg/closure.py pkg_summary.gz <pkg>...` lists the package files a set
  of packages needs (test-pkg.sh copies lazygit's onto the payload disk).
- In the guest: `PKG_PATH=/path/to/All pkg_add lazygit`.  Root's login
  `PATH` (etc/root/dot.profile) has /usr/pkg/bin; the harness shell
  does not.
- Install scripts: `pkg/scripts/<port>.<phase>` (phase `pre-install`,
  `post-install`, `deinstall`, `post-deinstall`) become the package's
  `+INSTALL` / `+DEINSTALL`, which pkg_add and pkg_delete run as root,
  `PREFIX` set.  mkpkgs.py adds triggers itself: a package with files in
  `share/fonts/` runs `fc-cache -s` after install and removal (when
  fontconfig is there; fontconfig makes the cache when installed and
  removes `/usr/pkg/var/cache/fontconfig` when removed), one with
  `share/mime/packages/*.xml` runs `update-mime-database` (built for MINIX
  in shared-mime-info, whose generated database is left out of the
  package, `PKG_OMIT`, and removed with it).  `minix-desktop` adds its user
  and rc.d script this way.
- `PKG_OMIT="glob..."` in a recipe: stage files (relative to /usr/pkg) that
  are not packaged, e.g. what an install script generates.
- Package file names keep only `[A-Za-z0-9._-]` (`libsigc__-2.12.1.tgz`
  for `libsigc++-2.12.1`): GitHub renames other characters in asset
  names.  `FILE_NAME` in pkg_summary gives the file.

### mpkg, the client (`local/mpkg`, Rust)

```
pkg_add https://github.com/edrich/minix-ports/releases/download/packages-minix-4.0.0-amd64/mpkg-0.2.1.tgz
mpkg update | search WORD... | info PKG... | list
mpkg install PKG... | upgrade [PKG...] | remove [-r] PKG... | autoremove | clean
```

- The MINIX image comes with mpkg: `releasetools/x86_hdimage.sh` installs
  `build/amd64/packages/All/mpkg-*.tgz` into /usr/pkg when it exists
  (`PREINSTALL_PACKAGES`); the `pkg_add` above is for other images.
- The repository: `MPKG_REPO`, else `repo =` in `/usr/pkg/etc/mpkg.conf`
  (example in /usr/pkg/share/examples/mpkg), else the GitHub release
  `packages-minix-<uname -r>-amd64` of this repository: each MINIX
  release gets its own (packages record `OS_VERSION`; pkg_add only warns
  about another).  An https or
  http URL, a `file://` URL or a directory.
- Trust: `pkg_summary.gz.sig` is the ed25519 signature (hex) of
  `pkg_summary.gz`; the index holds every package's SHA-256.  mpkg
  refuses an index no trusted key signed, and a package whose checksum
  differs, before changing anything.  Trusted keys: the minix-ports key
  built in (`local/mpkg/keys/minix-ports.pub`), plus
  `/usr/pkg/etc/mpkg/keys/*.pub`.  The private key is
  `~/.config/minix-ports/pkg-signing-key.pem` (`MPKG_SIGNING_KEY`), never
  in this repository; `pkg/signrepo.sh` refuses any other key.
- mpkg plans (dependencies first; a dependency is upgraded only when the
  installed version does not match the pattern), downloads into
  `/usr/pkg/var/cache/mpkg`, checks, then runs `pkg_add` (`-A` for
  dependencies, `-U` to upgrade) and `pkg_delete`: pkg_install's database
  stays the truth, and `pkg_info`/`pkg_admin` keep working.
- Downloads go through the base system's libfetch (as pkg_add's): https,
  redirects (GitHub's), and GitHub's 4 KB header lines, which the base
  `ftp(1)` rejected before minix 4fb68f365.
- GitHub Releases have no directory listing, so `PKG_PATH=<release URL>
  pkg_add <name>` cannot work; pkg_add takes the full file URL (above).
- Versions compare as pkgsrc's (`alpha` < `beta` < `rc` < release < `pl`,
  `nbN` last); unit tests: `cargo test` with a stock toolchain.
- `pkg/publish.py` checks the signature and every checksum, uploads new or
  changed packages (by asset digest), the index last, then deletes assets
  the index no longer names.

## Desktop image (Hyprland session)

`run-hyprland.sh` makes `build/amd64/desktop/minix-desktop.img` from
packages: the OS image (which has mpkg) plus `mpkg install minix-desktop
git curl vim` (`DESKTOP_PKGS`) from a repository on the payload disk (the
closure out of `build/amd64/packages/All`, signed index), and boots it with
the screen on VNC and the serial console in the terminal.  The
`minix-desktop` package (`ports/minix-desktop.sh`) is the session files of
`desktop/` and depends on Hyprland, Waybar, swaybg, kitty, foot, cog and NetSurf;
`run-hyprland.sh` remakes it when `desktop/` is newer.  The same works on
any MINIX 4.0.0 with network: `mpkg install minix-desktop`.

```
./run-hyprland.sh           # prepare when stale, then boot (VNC :1)
ARCH=amd64 ./run-hyprland.sh # amd64: build/amd64/desktop/; 1024 MB (i386 768) default
                            # Hyprland starts at boot as "desk"; SUPER/ALT+Return = kitty
  minix# start-hyprland ctl clients | status | stop
  minix# start-hyprland             # start it again
  minix# start-hyprland disable     # not at boot (use PERSIST=1); enable: again
./test-desktop.sh           # gate: autostart at boot, session as desk, kitty, foot, web, Power, disable
ARCH=amd64 ./test-desktop.sh
ARCH=amd64 NOPREPARE=1 ./test-desktop-shell.sh
./test-hyprland.sh ./test-foot.sh ./test-mouse.sh ./test-blit.sh
```

- `desktop/start-hyprland.sh` -> `/usr/pkg/bin/start-hyprland`: session
  environment (wlroots software-rendering variables, `LANG=en_US.UTF-8`,
  `XDG_RUNTIME_DIR=/tmp/xdg-<user>`, `ulimit -c 0`), default
  `~/.config/hypr/hyprland.conf` on first start (key list in the script
  header).  Root hands over to the desktop user.
- MOD+Return opens kitty, MOD+SHIFT+Return foot (light; starts at once).
  Configurations from before get the kitty binding where theirs was the
  bundled foot one.
- `desktop/power-menu.sh` -> `/usr/pkg/bin/power-menu`: the bar's Power
  button (Waybar `custom/power`) opens a small floating foot window
  (window rules for app-id `power-menu`) asking to power off, restart or
  end the session; any other key cancels.  Power off and restart go
  through `su root` (no password while root has none, else su asks in the
  window: desk is in group wheel).  DejaVu has no power symbol, so the
  button says "Power".
- `desktop/web.sh` -> `/usr/pkg/bin/web` (MOD+W): cog on the start page
  `desktop/start.html` (`/usr/pkg/share/minix-desktop/start.html`): an
  address field (a URI, a path, a host name, or words to search) and a few
  links.  Ctrl+L brings it back with the current address, Ctrl+[ / Ctrl+]
  go back/forward (cog's Alt+arrows are the session's focus keys), Ctrl+W
  closes.  Configurations written before MOD+W existed get it added.
- The package's +INSTALL (`pkg/scripts/minix-desktop.*`): user `desk`
  (`useradd -G operator -G wheel`: /dev/drm0 and /dev/input/event* are
  root:operator 660; operator is gid 0 on MINIX, so `ls` shows "wheel";
  su checks wheel's member list by name, so desk is in it too and can su
  to root from the session's terminal),
  `/etc/rc.d/hyprland` + `hyprland=YES` in `/etc/rc.conf` (the session
  starts at boot; an existing `hyprland=` setting is kept).
  `desktop/install.sh` (run in the guest by the prepare step) runs mpkg,
  then writes `/etc/ifconfig.em0` (DHCP at boot; `NONET=1
  ./run-hyprland.sh` boots without a NIC).
- `pkg/release-image.sh [--publish]`: the downloadable HyprMinix image.
  A fresh prepare, then `build/amd64/release/hyprminix-<release>-amd64.img.xz`
  and its `.sha256`; `--publish` uploads both to the GitHub release
  `hyprminix-<release>` of edrich/minix (tagged at the minix commit; it
  refuses unpushed or uncommitted trees).  The image boots with plain
  QEMU through its own boot loader: see the Quick start in the minix
  README.
- While Hyprland runs it owns keyboard and mouse: the VGA text console
  gets no keys.  Serial console and network logins are unaffected.

### Wallpaper and status bar

The default session starts swaybg 1.2.0 with `desktop/wallpaper-minix.png` and
Waybar 0.9.17 with `desktop/waybar.json` and `desktop/waybar.css`. The bar
shows the active workspace and local date/time. Existing session configs
receive the two startup commands if missing. The previous bundled
`wallpaper.png` setting is upgraded to `wallpaper-minix.png`; custom wallpaper
paths are preserved. Files are installed under
`/usr/pkg/share/minix-desktop`; logs are `/tmp/swaybg.log` and
`/tmp/waybar.log`.

To add the shell to an existing ports build, run inside the container:

```sh
export ARCH=amd64                    # or i386
for p in pcre2 glib libxml2; do ./build-port.sh "$p" || exit; done
# Reconfigure these older ports: cairo-gobject, xkbregistry, and PIC JPEG.
for p in cairo libxkbcommon libjpeg-turbo; do
    ./build-port.sh "$p" clean || exit
done
for p in fribidi harfbuzz pango atk libepoxy gdk-pixbuf gtk3 libsigc++ \
    glibmm cairomm pangomm gtkmm gtk-layer-shell fmt spdlog jsoncpp swaybg waybar; do
    ./build-port.sh "$p" || exit
done
./test-desktop-shell.sh              # prepares an updated desktop image
NOPREPARE=1 ./test-desktop.sh         # terminal, session stop, and rc autostart
```

Since MINIX has kernel threads (Phase 13.5), Pango resolves Fontconfig
requests on its background thread and Waybar's clock uses its upstream
sleeper thread, as on other systems. Waybar runs without a session D-Bus
service. Threaded optional
modules (such as custom commands or Hyprland IPC modules) are not covered by
this port's gate; the default workspace module uses the Wayland protocol.

`test-desktop-shell.sh` checks that wallpaper and bar run as `desk`, switches
to workspace 2, and checks that both clients exit with the session. It uses
a one-second clock in a disposable guest snapshot. The two screendumps are
checked for wallpaper, visible workspace/clock text, and changes to both
labels. Logs and screenshots are `tests/last-desktop-shell-<arch>*`.

Validated on 2026-12-08: the visual shell gate and existing desktop
session/autostart gate pass on amd64 (512 MB) and i386 (256 MB). Pango and
Waybar were rebuilt cleanly for amd64; the complete new shell stack was
built for i386. All seven new port patches were replayed against pristine
upstream extracts and matched the edited source files.
