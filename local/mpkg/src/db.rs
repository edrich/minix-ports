//! The installed packages: pkg_install's database, /usr/pkg/var/db/pkg
//! (one directory per package: +CONTENTS, +COMMENT, +REQUIRED_BY,
//! +INSTALLED_INFO with "automatic=yes" for packages installed only as
//! dependencies).  mpkg reads it; pkg_add and pkg_delete write it.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use crate::version::split_pkgname;

#[derive(Debug, Clone)]
pub struct Installed {
    pub pkgname: String,
    pub version: String,
    pub comment: String,
    pub automatic: bool,
    pub required_by: Vec<String>,
}

pub fn read(dbdir: &Path) -> BTreeMap<String, Installed> {
    let mut out = BTreeMap::new();
    let Ok(rd) = fs::read_dir(dbdir) else { return out };
    for ent in rd.flatten() {
        let p: PathBuf = ent.path();
        if !p.join("+CONTENTS").is_file() {
            continue;
        }
        let pkgname = ent.file_name().to_string_lossy().to_string();
        let (name, version) = split_pkgname(&pkgname);
        let rd = |f: &str| fs::read_to_string(p.join(f)).unwrap_or_default();
        let automatic = rd("+INSTALLED_INFO")
            .lines()
            .any(|l| l.trim().eq_ignore_ascii_case("automatic=yes"));
        let required_by = rd("+REQUIRED_BY")
            .lines()
            .map(|l| l.trim().to_string())
            .filter(|l| !l.is_empty())
            .collect();
        out.insert(
            name.to_string(),
            Installed {
                pkgname: pkgname.clone(),
                version: version.to_string(),
                comment: rd("+COMMENT").trim().to_string(),
                automatic,
                required_by,
            },
        );
    }
    out
}
