# ripgrep 16: recursive regex search (Phase 14, Rust).  The default
# features (Rust regex engine; no PCRE2).
COMMENT="Line-oriented search tool that recursively searches directories"
HOMEPAGE=https://github.com/BurntSushi/ripgrep
LICENSE="mit OR unlicense"
CATEGORIES=textproc
VERSION=16.0.0
URL=https://static.crates.io/crates/ripgrep/ripgrep-$VERSION.crate
CARGO_BINS=rg
port_configure() { cargo_configure; }
port_build() { cargo_build; }
port_install() { cargo_install; }
