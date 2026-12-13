//! The repository: pkg_summary.gz (pkg_summary(5)) and its signature,
//! pkg_summary.gz.sig: the ed25519 signature of the .gz file's bytes, in
//! hex.  The summary lists every package's SHA-256 (FILE_CKSUM), so a
//! verified summary vouches for every package file.

use ed25519_dalek::{Signature, VerifyingKey};
use flate2::read::GzDecoder;
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;
use std::io::Read;

use crate::version::split_pkgname;

#[derive(Debug, Clone, Default)]
pub struct Entry {
    pub pkgname: String,
    pub name: String,
    pub version: String,
    pub comment: String,
    pub depends: Vec<String>,
    pub file_name: String,
    pub file_size: u64,
    pub size_pkg: u64,
    pub sha256: String,
    pub homepage: String,
    pub license: String,
    pub categories: String,
    pub description: Vec<String>,
}

/// name -> entry (the newest one when a name appears twice).
pub type Summary = BTreeMap<String, Entry>;

pub fn parse_summary(text: &str) -> Result<Summary, String> {
    let mut out = Summary::new();
    for block in text.split("\n\n") {
        if block.trim().is_empty() {
            continue;
        }
        let mut e = Entry::default();
        for line in block.lines() {
            let Some((k, v)) = line.split_once('=') else { continue };
            match k {
                "PKGNAME" => e.pkgname = v.to_string(),
                "COMMENT" => e.comment = v.to_string(),
                "DEPENDS" => e.depends.push(v.to_string()),
                "FILE_NAME" => e.file_name = v.to_string(),
                "FILE_SIZE" => e.file_size = v.parse().unwrap_or(0),
                "SIZE_PKG" => e.size_pkg = v.parse().unwrap_or(0),
                "FILE_CKSUM" => {
                    if let Some(h) = v.strip_prefix("sha256 ") {
                        e.sha256 = h.trim().to_lowercase();
                    }
                }
                "HOMEPAGE" => e.homepage = v.to_string(),
                "LICENSE" => e.license = v.to_string(),
                "CATEGORIES" => e.categories = v.to_string(),
                "DESCRIPTION" => e.description.push(v.to_string()),
                _ => {}
            }
        }
        if e.pkgname.is_empty() {
            return Err("pkg_summary: an entry without PKGNAME".into());
        }
        if e.file_name.is_empty() {
            e.file_name = format!("{}.tgz", e.pkgname);
        }
        let (n, v) = split_pkgname(&e.pkgname);
        e.name = n.to_string();
        e.version = v.to_string();
        let newer = match out.get(&e.name) {
            Some(old) => {
                crate::version::Version::parse(&e.version)
                    > crate::version::Version::parse(&old.version)
            }
            None => true,
        };
        if newer {
            out.insert(e.name.clone(), e);
        }
    }
    Ok(out)
}

pub fn gunzip(data: &[u8]) -> Result<String, String> {
    let mut s = String::new();
    GzDecoder::new(data)
        .read_to_string(&mut s)
        .map_err(|e| format!("pkg_summary.gz: {}", e))?;
    Ok(s)
}

pub fn sha256_hex(data: &[u8]) -> String {
    hex(&Sha256::digest(data))
}

pub fn hex(b: &[u8]) -> String {
    b.iter().map(|x| format!("{:02x}", x)).collect()
}

pub fn unhex(s: &str) -> Option<Vec<u8>> {
    let s = s.trim();
    if s.len() % 2 != 0 {
        return None;
    }
    (0..s.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&s[i..i + 2], 16).ok())
        .collect()
}

/// Check `sig_hex` over `data` with any of `keys` (hex public keys).
/// Returns the key that matched.
pub fn verify(data: &[u8], sig_hex: &str, keys: &[String]) -> Result<String, String> {
    let sig = unhex(sig_hex).ok_or("signature: not hex")?;
    let sig: [u8; 64] = sig.try_into().map_err(|_| "signature: not 64 bytes")?;
    let sig = Signature::from_bytes(&sig);
    for k in keys {
        let Some(kb) = unhex(k) else { continue };
        let Ok(kb) = <[u8; 32]>::try_from(kb.as_slice()) else { continue };
        let Ok(vk) = VerifyingKey::from_bytes(&kb) else { continue };
        if vk.verify_strict(data, &sig).is_ok() {
            return Ok(k.clone());
        }
    }
    Err("the repository's signature does not match a trusted key".into())
}
