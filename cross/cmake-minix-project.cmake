# Included after project() (CMAKE_PROJECT_INCLUDE) by cmake ports that need
# it.  CMake has no MINIX platform module, so its generic defaults apply;
# fix the ones that are wrong for MINIX here.
#
# dlopen()/dlsym() are in libc: there is no libdl.
set(CMAKE_DL_LIBS "")
