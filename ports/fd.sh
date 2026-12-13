# fd 10: a simple, fast find (Phase 14, Rust).  Without jemalloc (a C
# library with its own configure; std's allocator is libc malloc).
COMMENT="Simple, fast and user-friendly alternative to find"
HOMEPAGE=https://github.com/sharkdp/fd
LICENSE="mit OR apache-2.0"
CATEGORIES=sysutils
VERSION=10.5.2
URL=https://static.crates.io/crates/fd-find/fd-find-$VERSION.crate
SRCNAME=fd-find-$VERSION
CARGO_BINS=fd
CARGO_ARGS="--no-default-features --features completions"
port_configure() { cargo_configure; }
port_build() { cargo_build; }
port_install() { cargo_install; }
