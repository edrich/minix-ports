//! Downloads.  A repository is an http(s) URL, a file:// URL or a
//! directory.  URLs go through the base system's libfetch (pkg_add's):
//! https, redirects (GitHub Releases answer with one), and header lines
//! of any length (GitHub's are over 4 KB, more than ftp(1) takes).

use std::ffi::{c_char, c_int, c_void, CStr, CString};
use std::fs::{self, File};
use std::io::{IsTerminal, Write};
use std::path::Path;

#[repr(C)]
struct UrlStat {
    size: i64,
    atime: i64,
    mtime: i64,
}

#[link(name = "fetch")]
extern "C" {
    fn fetchXGetURL(url: *const c_char, st: *mut UrlStat, flags: *const c_char) -> *mut c_void;
    fn fetchIO_read(io: *mut c_void, buf: *mut c_void, len: usize) -> isize;
    fn fetchIO_close(io: *mut c_void);
    static fetchLastErrString: [c_char; 256];
    static mut fetchTimeout: c_int;
}

const TRIES: u32 = 3;

pub fn is_remote(repo: &str) -> bool {
    repo.starts_with("http://") || repo.starts_with("https://")
}

fn local_path(repo: &str) -> &str {
    repo.strip_prefix("file://").unwrap_or(repo)
}

fn last_error() -> String {
    // SAFETY: libfetch keeps a NUL-terminated message there.
    unsafe { CStr::from_ptr(std::ptr::addr_of!(fetchLastErrString) as *const c_char) }
        .to_string_lossy()
        .into_owned()
}

fn get(url: &str, out: &mut File, quiet: bool) -> Result<(), String> {
    let curl = CString::new(url).map_err(|_| format!("bad URL {}", url))?;
    let mut st = UrlStat { size: -1, atime: 0, mtime: 0 };
    // SAFETY: plain C calls; io is checked and closed once.
    let io = unsafe {
        fetchTimeout = 60;
        fetchXGetURL(curl.as_ptr(), &mut st, c"".as_ptr())
    };
    if io.is_null() {
        return Err(format!("{}: {}", url, last_error()));
    }
    let tty = !quiet && std::io::stderr().is_terminal() && st.size > 0;
    let mut buf = vec![0u8; 64 * 1024];
    let mut got: i64 = 0;
    let mut shown = -1;
    let r = loop {
        let n = unsafe { fetchIO_read(io, buf.as_mut_ptr() as *mut c_void, buf.len()) };
        if n < 0 {
            break Err(format!("{}: {}", url, last_error()));
        }
        if n == 0 {
            break Ok(());
        }
        if let Err(e) = out.write_all(&buf[..n as usize]) {
            break Err(e.to_string());
        }
        got += n as i64;
        if tty {
            let pct = (got * 100 / st.size) as i32;
            if pct != shown {
                eprint!("\r  {:3}%", pct);
                shown = pct;
            }
        }
    };
    unsafe { fetchIO_close(io) };
    if tty {
        eprint!("\r      \r");
    }
    r?;
    if st.size > 0 && got != st.size {
        return Err(format!("{}: got {} of {} bytes", url, got, st.size));
    }
    Ok(())
}

/// Fetch `name` from `repo` into `dest` (written whole or not at all).
pub fn fetch(repo: &str, name: &str, dest: &Path, quiet: bool) -> Result<(), String> {
    let tmp = dest.with_extension("part");
    let _ = fs::remove_file(&tmp);
    let r = if is_remote(repo) {
        let url = format!("{}/{}", repo.trim_end_matches('/'), name);
        // A connection that times out or breaks off is tried again: one
        // network hiccup should not fail a long install.  Not found is final.
        let mut r = Err(String::new());
        for attempt in 1..=TRIES {
            r = File::create(&tmp)
                .map_err(|e| format!("{}: {}", tmp.display(), e))
                .and_then(|mut f| get(&url, &mut f, quiet));
            match &r {
                Err(e) if attempt < TRIES && !e.ends_with("Not Found") => {
                    eprintln!("mpkg: {} (trying again)", e);
                    std::thread::sleep(std::time::Duration::from_secs(3 * attempt as u64));
                }
                _ => break,
            }
        }
        r
    } else {
        let src = Path::new(local_path(repo)).join(name);
        fs::copy(&src, &tmp).map(|_| ()).map_err(|e| format!("{}: {}", src.display(), e))
    };
    if let Err(e) = r {
        let _ = fs::remove_file(&tmp);
        return Err(e);
    }
    fs::rename(&tmp, dest).map_err(|e| format!("{}: {}", dest.display(), e))
}
