//! mpkg - package manager for MINIX (minix-ports Phase 17).
//!
//! Installs binary packages (pkgsrc format) from a signed repository: the
//! repository's pkg_summary.gz, checked against its ed25519 signature,
//! lists the packages, their dependencies and SHA-256 checksums.  mpkg
//! works out what to install, downloads and checks it, and leaves the
//! installing and removing to the base system's pkg_add and pkg_delete, so
//! pkg_install's database (/usr/pkg/var/db/pkg) and tools stay the truth.

mod db;
mod fetch;
mod repo;
mod version;

use std::collections::{BTreeMap, BTreeSet};
use std::env;
use std::fs;
use std::io::{self, BufRead, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};

use repo::{Entry, Summary};
use version::{Pattern, Version};

const VERSION: &str = env!("CARGO_PKG_VERSION");
/// The packages for the running release: <this>-<uname -r>-<arch>.
const DEFAULT_REPO_BASE: &str =
    "https://github.com/hyprminix/minix-ports/releases/download/packages-minix";
#[cfg(target_arch = "x86_64")]
const ARCH: &str = "amd64";
#[cfg(target_arch = "x86")]
const ARCH: &str = "i386";
const CONF: &str = "/usr/pkg/etc/mpkg.conf";
const KEYDIR: &str = "/usr/pkg/etc/mpkg/keys";
const STATE: &str = "/usr/pkg/var/db/mpkg";
const CACHE: &str = "/usr/pkg/var/cache/mpkg";
const PKG_DBDIR: &str = "/usr/pkg/var/db/pkg";
/// The minix-ports signing key (pkg/signrepo.sh).
const BUILTIN_KEYS: &str = include_str!("../keys/minix-ports.pub");

const USAGE: &str = "usage: mpkg [-y] [-q] command [args]

commands:
  update             fetch the package list from the repository
  search WORD...     list packages whose name or description has every WORD
  info PKG...        show a package (repository and installed versions)
  list               list installed packages (* = installed as a dependency)
  install PKG...     install packages and what they need
  upgrade [PKG...]   upgrade installed packages (all without arguments)
  remove PKG...      remove packages (-r: and the packages that need them)
  autoremove         remove dependencies nothing needs any more
  clean              empty the download cache
  version            print mpkg's version

options:
  -y   do not ask for confirmation
  -q   less output
  -r   (remove) also remove the packages that depend on them

The repository is MPKG_REPO, else the \"repo =\" line of /usr/pkg/etc/mpkg.conf,
else the minix-ports packages on GitHub for this release (uname -r).";

struct Ctx {
    yes: bool,
    quiet: bool,
    recursive: bool,
    repo: String,
    keys: Vec<String>,
    dbdir: PathBuf,
}

type Res<T> = Result<T, String>;

fn main() -> ExitCode {
    let mut args: Vec<String> = env::args().skip(1).collect();
    let mut ctx = Ctx {
        yes: false,
        quiet: false,
        recursive: false,
        repo: String::new(),
        keys: Vec::new(),
        dbdir: PathBuf::from(env::var("PKG_DBDIR").unwrap_or_else(|_| PKG_DBDIR.into())),
    };
    args.retain(|a| match a.as_str() {
        "-y" | "--yes" => { ctx.yes = true; false }
        "-q" | "--quiet" => { ctx.quiet = true; false }
        "-r" | "--recursive" => { ctx.recursive = true; false }
        _ => true,
    });
    if args.is_empty() || matches!(args[0].as_str(), "-h" | "--help" | "help") {
        println!("{}", USAGE);
        return if args.is_empty() { ExitCode::FAILURE } else { ExitCode::SUCCESS };
    }
    ctx.repo = repo_url();
    ctx.keys = trusted_keys();
    let cmd = args.remove(0);
    let r = match cmd.as_str() {
        "update" => cmd_update(&ctx),
        "search" => cmd_search(&ctx, &args),
        "info" => cmd_info(&ctx, &args),
        "list" => cmd_list(&ctx),
        "install" => cmd_install(&ctx, &args),
        "upgrade" => cmd_upgrade(&ctx, &args),
        "remove" | "delete" => cmd_remove(&ctx, &args),
        "autoremove" => cmd_autoremove(&ctx),
        "clean" => cmd_clean(),
        "version" | "--version" => { println!("mpkg {}", VERSION); Ok(()) }
        _ => Err(format!("unknown command {:?} (mpkg help)", cmd)),
    };
    match r {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("mpkg: {}", e);
            ExitCode::FAILURE
        }
    }
}

fn repo_url() -> String {
    if let Ok(r) = env::var("MPKG_REPO") {
        if !r.is_empty() {
            return r;
        }
    }
    if let Ok(t) = fs::read_to_string(CONF) {
        for line in t.lines() {
            let line = line.split('#').next().unwrap_or("").trim();
            if let Some((k, v)) = line.split_once('=') {
                if k.trim() == "repo" && !v.trim().is_empty() {
                    return v.trim().to_string();
                }
            }
        }
    }
    format!("{}-{}-{}", DEFAULT_REPO_BASE, os_release(), ARCH)
}

#[repr(C)]
struct Utsname {
    sysname: [u8; 256],
    nodename: [u8; 256],
    release: [u8; 256],
    version: [u8; 256],
    machine: [u8; 256],
}

extern "C" {
    fn uname(u: *mut Utsname) -> i32;
}

/// uname -r: "4.0.0"
fn os_release() -> String {
    let mut u = Utsname {
        sysname: [0; 256],
        nodename: [0; 256],
        release: [0; 256],
        version: [0; 256],
        machine: [0; 256],
    };
    // SAFETY: uname() fills the struct (sys/utsname.h, _SYS_NMLN 256).
    if unsafe { uname(&mut u) } != 0 {
        return "unknown".into();
    }
    let n = u.release.iter().position(|&c| c == 0).unwrap_or(256);
    String::from_utf8_lossy(&u.release[..n]).into_owned()
}

fn trusted_keys() -> Vec<String> {
    let mut keys: Vec<String> = BUILTIN_KEYS
        .lines()
        .map(|l| l.trim())
        .filter(|l| !l.is_empty() && !l.starts_with('#'))
        .map(String::from)
        .collect();
    if let Ok(rd) = fs::read_dir(KEYDIR) {
        for e in rd.flatten() {
            if e.path().extension().map(|x| x == "pub").unwrap_or(false) {
                if let Ok(t) = fs::read_to_string(e.path()) {
                    keys.extend(
                        t.lines()
                            .map(|l| l.trim())
                            .filter(|l| !l.is_empty() && !l.starts_with('#'))
                            .map(String::from),
                    );
                }
            }
        }
    }
    keys
}

fn mkdirs(p: &str) -> Res<()> {
    fs::create_dir_all(p).map_err(|e| format!("{}: {}", p, e))
}

// ---- the package list ------------------------------------------------

fn cmd_update(ctx: &Ctx) -> Res<()> {
    mkdirs(STATE)?;
    let gz = Path::new(STATE).join("pkg_summary.gz.new");
    let sig = Path::new(STATE).join("pkg_summary.gz.sig.new");
    if !ctx.quiet {
        println!("Fetching the package list from {}", ctx.repo);
    }
    fetch::fetch(&ctx.repo, "pkg_summary.gz", &gz, true)?;
    fetch::fetch(&ctx.repo, "pkg_summary.gz.sig", &sig, true)
        .map_err(|e| format!("{} (the repository is not signed?)", e))?;
    let data = fs::read(&gz).map_err(|e| e.to_string())?;
    let sigtext = fs::read_to_string(&sig).map_err(|e| e.to_string())?;
    let key = repo::verify(&data, &sigtext, &ctx.keys)?;
    let summary = repo::parse_summary(&repo::gunzip(&data)?)?;
    fs::rename(&gz, Path::new(STATE).join("pkg_summary.gz")).map_err(|e| e.to_string())?;
    fs::rename(&sig, Path::new(STATE).join("pkg_summary.gz.sig")).map_err(|e| e.to_string())?;
    fs::write(Path::new(STATE).join("repo"), format!("{}\n", ctx.repo)).map_err(|e| e.to_string())?;
    if !ctx.quiet {
        println!(
            "{} packages, signed by key {}…",
            summary.len(),
            &key[..16.min(key.len())]
        );
    }
    Ok(())
}

/// The verified package list (fetched first when there is none, or when
/// it came from another repository).
fn summary(ctx: &Ctx) -> Res<Summary> {
    let gz = Path::new(STATE).join("pkg_summary.gz");
    let same_repo = fs::read_to_string(Path::new(STATE).join("repo"))
        .map(|r| r.trim() == ctx.repo)
        .unwrap_or(false);
    if !gz.exists() || !same_repo {
        cmd_update(ctx)?;
    }
    let data = fs::read(&gz).map_err(|e| format!("{}: {}", gz.display(), e))?;
    let sig = fs::read_to_string(Path::new(STATE).join("pkg_summary.gz.sig"))
        .map_err(|e| format!("signature: {}", e))?;
    repo::verify(&data, &sig, &ctx.keys)?;
    repo::parse_summary(&repo::gunzip(&data)?)
}

fn human(n: u64) -> String {
    let f = n as f64;
    if f >= 1e9 {
        format!("{:.1} GB", f / 1e9)
    } else if f >= 1e6 {
        format!("{:.1} MB", f / 1e6)
    } else if f >= 1e3 {
        format!("{:.0} KB", f / 1e3)
    } else {
        format!("{} B", n)
    }
}

fn cmd_search(ctx: &Ctx, words: &[String]) -> Res<()> {
    let s = summary(ctx)?;
    let inst = db::read(&ctx.dbdir);
    let words: Vec<String> = words.iter().map(|w| w.to_lowercase()).collect();
    let mut n = 0;
    for e in s.values() {
        let hay = format!("{} {} {}", e.name, e.comment, e.description.join(" ")).to_lowercase();
        if words.iter().all(|w| hay.contains(w)) {
            let mark = if inst.contains_key(&e.name) { "i" } else { " " };
            println!("{} {:<32} {}", mark, e.pkgname, e.comment);
            n += 1;
        }
    }
    if n == 0 {
        return Err("no package matches".into());
    }
    Ok(())
}

fn cmd_info(ctx: &Ctx, names: &[String]) -> Res<()> {
    if names.is_empty() {
        return Err("info: which package?".into());
    }
    let s = summary(ctx)?;
    let inst = db::read(&ctx.dbdir);
    for (k, n) in names.iter().enumerate() {
        let e = s.get(n.as_str());
        let i = inst.get(n.as_str());
        if e.is_none() && i.is_none() {
            return Err(format!("no package {}", n));
        }
        if k > 0 {
            println!();
        }
        println!("Package:     {}", n);
        if let Some(e) = e {
            println!("Version:     {}", e.version);
        }
        match i {
            Some(i) => println!(
                "Installed:   {}{}",
                i.version,
                if i.automatic { " (as a dependency)" } else { "" }
            ),
            None => println!("Installed:   no"),
        }
        if let Some(e) = e {
            println!("Summary:     {}", e.comment);
            if !e.homepage.is_empty() {
                println!("Homepage:    {}", e.homepage);
            }
            if !e.license.is_empty() {
                println!("License:     {}", e.license);
            }
            println!("Download:    {} ({} installed)", human(e.file_size), human(e.size_pkg));
            if !e.depends.is_empty() {
                println!("Depends on:  {}", e.depends.join(", "));
            }
            println!("Description:");
            for l in &e.description {
                println!("  {}", l);
            }
        }
        if let Some(i) = i {
            if !i.required_by.is_empty() {
                println!("Needed by:   {}", i.required_by.join(", "));
            }
        }
    }
    Ok(())
}

fn cmd_list(ctx: &Ctx) -> Res<()> {
    let inst = db::read(&ctx.dbdir);
    for i in inst.values() {
        println!(
            "{}{:<32} {}",
            if i.automatic { "*" } else { " " },
            i.pkgname,
            i.comment
        );
    }
    Ok(())
}

// ---- installing ------------------------------------------------------

#[derive(Debug, Clone)]
struct Step {
    entry: Entry,
    automatic: bool,
    /// installed version it replaces
    replaces: Option<String>,
}

/// Add `name` and what it needs to `plan` (dependencies first).
/// `want_newest`: the package was asked for (install/upgrade), so an
/// older installed version is replaced; a dependency is only replaced
/// when the installed version does not satisfy the pattern.
fn visit(
    name: &str,
    pattern: Option<&Pattern>,
    automatic: bool,
    want_newest: bool,
    s: &Summary,
    inst: &BTreeMap<String, db::Installed>,
    plan: &mut Vec<Step>,
    seen: &mut BTreeSet<String>,
) -> Res<()> {
    if seen.contains(name) {
        return Ok(());
    }
    let e = s.get(name).ok_or_else(|| match pattern {
        Some(_) => format!("dependency {} is not in the repository", name),
        None => format!("no package {} (mpkg search)", name),
    })?;
    if let Some(p) = pattern {
        if !p.matches(&e.name, &e.version) {
            return Err(format!(
                "the repository has {}, but a package needs a version matching {:?}",
                e.pkgname, p
            ));
        }
    }
    let installed = inst.get(name);
    let need = match installed {
        None => true,
        Some(i) => {
            let newer = Version::parse(&e.version) > Version::parse(&i.version);
            let ok = pattern.map(|p| p.matches(name, &i.version)).unwrap_or(true);
            !ok || (want_newest && newer)
        }
    };
    seen.insert(name.to_string());
    if !need {
        return Ok(());
    }
    for d in &e.depends {
        let p = Pattern::parse(d);
        visit(&p.name.clone(), Some(&p), true, false, s, inst, plan, seen)?;
    }
    plan.push(Step {
        entry: e.clone(),
        automatic: automatic && installed.map(|i| i.automatic).unwrap_or(true),
        replaces: installed.map(|i| i.version.clone()),
    });
    Ok(())
}

fn confirm(ctx: &Ctx, q: &str) -> bool {
    if ctx.yes {
        return true;
    }
    print!("{} [Y/n] ", q);
    let _ = io::stdout().flush();
    let mut line = String::new();
    if io::stdin().lock().read_line(&mut line).unwrap_or(0) == 0 {
        println!();
        return false;
    }
    let a = line.trim().to_lowercase();
    a.is_empty() || a == "y" || a == "yes"
}

fn run_plan(ctx: &Ctx, plan: &[Step]) -> Res<()> {
    if plan.is_empty() {
        println!("Nothing to do.");
        return Ok(());
    }
    let dl: u64 = plan.iter().map(|p| p.entry.file_size).sum();
    let size: u64 = plan.iter().map(|p| p.entry.size_pkg).sum();
    println!(
        "{} package{} ({} to download, {} installed):",
        plan.len(),
        if plan.len() == 1 { "" } else { "s" },
        human(dl),
        human(size)
    );
    for p in plan {
        let what = match &p.replaces {
            Some(v) => format!("upgrade from {}", v),
            None if p.automatic => "dependency".to_string(),
            None => String::new(),
        };
        println!(
            "  {:<32} {}",
            p.entry.pkgname,
            if what.is_empty() { String::new() } else { format!("({})", what) }
        );
    }
    if !confirm(ctx, "Proceed?") {
        return Err("cancelled".into());
    }
    mkdirs(CACHE)?;
    // Download and check everything before changing the system.
    for p in plan {
        let f = Path::new(CACHE).join(&p.entry.file_name);
        let good = |f: &Path| {
            fs::read(f)
                .map(|d| repo::sha256_hex(&d) == p.entry.sha256)
                .unwrap_or(false)
        };
        if !good(&f) {
            if !ctx.quiet {
                println!("Fetching {} ({})", p.entry.file_name, human(p.entry.file_size));
            }
            fetch::fetch(&ctx.repo, &p.entry.file_name, &f, ctx.quiet)?;
            if p.entry.sha256.is_empty() || !good(&f) {
                let _ = fs::remove_file(&f);
                return Err(format!(
                    "{}: checksum mismatch: download damaged or not the signed file",
                    p.entry.file_name
                ));
            }
        }
    }
    for p in plan {
        let f = Path::new(CACHE).join(&p.entry.file_name);
        if !ctx.quiet {
            println!(
                "{} {}",
                if p.replaces.is_some() { "Upgrading" } else { "Installing" },
                p.entry.pkgname
            );
        }
        let mut c = Command::new("pkg_add");
        // pkg_add looks for dependencies itself: all are in the cache
        c.env("PKG_PATH", CACHE);
        if p.automatic {
            c.arg("-A");
        }
        if p.replaces.is_some() {
            c.arg("-U");
        }
        c.arg(&f);
        let st = c.status().map_err(|e| format!("pkg_add: {}", e))?;
        if !st.success() {
            return Err(format!("pkg_add {} failed", p.entry.pkgname));
        }
    }
    Ok(())
}

fn cmd_install(ctx: &Ctx, names: &[String]) -> Res<()> {
    if names.is_empty() {
        return Err("install: which packages?".into());
    }
    let s = summary(ctx)?;
    let inst = db::read(&ctx.dbdir);
    let (mut plan, mut seen) = (Vec::new(), BTreeSet::new());
    for n in names {
        if let Some(i) = inst.get(n.as_str()) {
            let newer = s
                .get(n.as_str())
                .map(|e| Version::parse(&e.version) > Version::parse(&i.version))
                .unwrap_or(false);
            if !newer {
                println!("{} is installed.", i.pkgname);
                if i.automatic {
                    mark_manual(&i.pkgname)?;
                }
                continue;
            }
        }
        visit(n, None, false, true, &s, &inst, &mut plan, &mut seen)?;
    }
    run_plan(ctx, &plan)
}

/// A package asked for by name is no longer just a dependency.
fn mark_manual(pkgname: &str) -> Res<()> {
    let st = Command::new("pkg_admin")
        .args(["unset", "automatic", pkgname])
        .status()
        .map_err(|e| format!("pkg_admin: {}", e))?;
    if !st.success() {
        return Err(format!("pkg_admin unset automatic {} failed", pkgname));
    }
    Ok(())
}

fn cmd_upgrade(ctx: &Ctx, names: &[String]) -> Res<()> {
    let s = summary(ctx)?;
    let inst = db::read(&ctx.dbdir);
    let targets: Vec<String> = if names.is_empty() {
        inst.keys().cloned().collect()
    } else {
        for n in names {
            if !inst.contains_key(n.as_str()) {
                return Err(format!("{} is not installed", n));
            }
        }
        names.to_vec()
    };
    let (mut plan, mut seen) = (Vec::new(), BTreeSet::new());
    for n in &targets {
        if !s.contains_key(n.as_str()) {
            if !ctx.quiet {
                eprintln!("mpkg: {} is not in the repository: kept", n);
            }
            continue;
        }
        let auto = inst[n.as_str()].automatic;
        visit(n, None, auto, true, &s, &inst, &mut plan, &mut seen)?;
    }
    run_plan(ctx, &plan)
}

// ---- removing --------------------------------------------------------

fn pkg_delete(pkgnames: &[String]) -> Res<()> {
    let st = Command::new("pkg_delete")
        .args(pkgnames)
        .status()
        .map_err(|e| format!("pkg_delete: {}", e))?;
    if !st.success() {
        return Err("pkg_delete failed".into());
    }
    Ok(())
}

fn cmd_remove(ctx: &Ctx, names: &[String]) -> Res<()> {
    if names.is_empty() {
        return Err("remove: which packages?".into());
    }
    let inst = db::read(&ctx.dbdir);
    let mut set: BTreeSet<String> = BTreeSet::new();
    for n in names {
        if !inst.contains_key(n.as_str()) {
            return Err(format!("{} is not installed", n));
        }
        set.insert(n.clone());
    }
    // The packages that need them (by full name in +REQUIRED_BY).
    let byfull: BTreeMap<&str, &str> = inst
        .iter()
        .map(|(n, i)| (i.pkgname.as_str(), n.as_str()))
        .collect();
    loop {
        let mut more = Vec::new();
        for n in &set {
            for r in &inst[n.as_str()].required_by {
                if let Some(rn) = byfull.get(r.as_str()) {
                    if !set.contains(*rn) {
                        more.push(rn.to_string());
                    }
                }
            }
        }
        if more.is_empty() {
            break;
        }
        if !ctx.recursive {
            return Err(format!(
                "needed by {}: remove those too, or use mpkg remove -r",
                more.join(", ")
            ));
        }
        set.extend(more);
    }
    println!("Removing:");
    for n in &set {
        println!("  {}", inst[n.as_str()].pkgname);
    }
    if !confirm(ctx, "Proceed?") {
        return Err("cancelled".into());
    }
    pkg_delete(&set.iter().map(|n| inst[n.as_str()].pkgname.clone()).collect::<Vec<_>>())?;
    let orphans = orphans(&db::read(&ctx.dbdir));
    if !orphans.is_empty() && !ctx.quiet {
        println!(
            "{} dependenc{} no longer needed (mpkg autoremove): {}",
            orphans.len(),
            if orphans.len() == 1 { "y is" } else { "ies are" },
            orphans.join(" ")
        );
    }
    Ok(())
}

/// Packages installed as dependencies that nothing needs, including the
/// ones that only such packages need.
fn orphans(inst: &BTreeMap<String, db::Installed>) -> Vec<String> {
    let mut gone: BTreeSet<String> = BTreeSet::new();
    loop {
        let more: Vec<String> = inst
            .values()
            .filter(|i| i.automatic && !gone.contains(&i.pkgname))
            .filter(|i| i.required_by.iter().all(|r| gone.contains(r) || !is_installed(inst, r)))
            .map(|i| i.pkgname.clone())
            .collect();
        if more.is_empty() {
            break;
        }
        gone.extend(more);
    }
    gone.into_iter().collect()
}

fn is_installed(inst: &BTreeMap<String, db::Installed>, pkgname: &str) -> bool {
    inst.values().any(|i| i.pkgname == pkgname)
}

fn cmd_autoremove(ctx: &Ctx) -> Res<()> {
    let o = orphans(&db::read(&ctx.dbdir));
    if o.is_empty() {
        println!("Nothing to do.");
        return Ok(());
    }
    println!("Removing dependencies nothing needs:");
    for p in &o {
        println!("  {}", p);
    }
    if !confirm(ctx, "Proceed?") {
        return Err("cancelled".into());
    }
    pkg_delete(&o)
}

fn cmd_clean() -> Res<()> {
    let mut n = 0;
    if let Ok(rd) = fs::read_dir(CACHE) {
        for e in rd.flatten() {
            if fs::remove_file(e.path()).is_ok() {
                n += 1;
            }
        }
    }
    println!("{} file{} removed from {}", n, if n == 1 { "" } else { "s" }, CACHE);
    Ok(())
}
