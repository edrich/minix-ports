# CMake toolchain file for MINIX. ARCH=amd64 (default) or i386 selects the
# target; build-port.sh exports ARCH and puts the matching tools in PATH.
set(MINIX_PORTS_ROOT ${CMAKE_CURRENT_LIST_DIR}/..)
get_filename_component(MINIX_PORTS_ROOT ${MINIX_PORTS_ROOT} ABSOLUTE)
set(MINIX_REPO ${MINIX_PORTS_ROOT}/../minix)
get_filename_component(MINIX_REPO ${MINIX_REPO} ABSOLUTE)

set(MINIX_ARCH "$ENV{ARCH}")
if(MINIX_ARCH STREQUAL "")
  set(MINIX_ARCH amd64)
endif()
if(MINIX_ARCH STREQUAL "i386")
  set(MINIX_ARCH i386)
  set(CMAKE_SYSTEM_PROCESSOR i586)
  set(triple i586-elf32-minix)
  set(CMAKE_SYSROOT ${MINIX_REPO}/../obj.docker.i386/destdir.i386)
  set(MINIX_ROOTFS ${MINIX_PORTS_ROOT}/rootfs)
  set(MINIX_PKG_SYSROOT ${MINIX_PORTS_ROOT}/sysroot)
elseif(MINIX_ARCH STREQUAL "amd64")
  set(CMAKE_SYSTEM_PROCESSOR x86_64)
  set(triple x86_64-elf64-minix)
  set(CMAKE_SYSROOT ${MINIX_REPO}/../obj.docker.amd64/destdir.amd64)
  set(MINIX_ROOTFS ${MINIX_PORTS_ROOT}/rootfs-amd64)
  set(MINIX_PKG_SYSROOT ${MINIX_PORTS_ROOT}/sysroot-amd64)
else()
  message(FATAL_ERROR "Unsupported MINIX ARCH=${MINIX_ARCH}")
endif()

set(CMAKE_SYSTEM_NAME Minix)
# CMake's unknown-Minix platform defaults omit SONAME flags.  Without them,
# linking a CMake shared library records its absolute host path in NEEDED.
set(CMAKE_SHARED_LIBRARY_SONAME_C_FLAG "-Wl,-soname,")
set(CMAKE_SHARED_LIBRARY_SONAME_CXX_FLAG "-Wl,-soname,")
set(CMAKE_C_COMPILER   ${triple}-gcc)
set(CMAKE_CXX_COMPILER ${triple}-g++)
set(CMAKE_AR           ${triple}-ar)
set(CMAKE_RANLIB       ${triple}-ranlib)

# The pkg-config wrapper's sysroot (sysroot[-amd64]) is a root too: the
# include/library directories pkg-config reports are already inside it, and
# CMake would otherwise re-root them under the other roots (find_path HINTS
# from pkg-config, e.g. WebKit's Find*.cmake modules).
set(CMAKE_FIND_ROOT_PATH ${CMAKE_SYSROOT} ${MINIX_ROOTFS} ${MINIX_PKG_SYSROOT})
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)

# Try-compiles build static libraries, so check_function_exists() and
# check_library_exists() pass for anything a header declares (false
# positives: link errors later).  MINIX_TRY_COMPILE_EXE=1 in the
# environment links real executables instead (correct results; needs a
# complete sysroot, i.e. a built OS).
if(NOT "$ENV{MINIX_TRY_COMPILE_EXE}" STREQUAL "1")
  set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
endif()
set(CMAKE_EXE_LINKER_FLAGS_INIT "-static-libstdc++")
