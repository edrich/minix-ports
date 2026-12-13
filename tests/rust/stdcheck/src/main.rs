//! Rust std on MINIX (minix-ports Phase 14): one check per area; prints
//! "ok <name>" or "FAIL <name>: <why>", then STDCHECK-OK / STDCHECK-FAIL.
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream, UdpSocket};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{mpsc, Arc, Barrier, Condvar, Mutex, RwLock};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use std::{env, fs, panic, thread};

type R = Result<(), String>;

fn e<E: std::fmt::Display>(x: E) -> String {
    x.to_string()
}

fn check(cond: bool, what: &str) -> R {
    if cond { Ok(()) } else { Err(what.to_string()) }
}

fn files() -> R {
    let d = env::temp_dir().join(format!("stdcheck-{}", std::process::id()));
    let _ = fs::remove_dir_all(&d);
    fs::create_dir_all(d.join("sub/deeper")).map_err(e)?;
    let f = d.join("a.txt");
    fs::write(&f, b"line one\nline two\n").map_err(e)?;
    let s = fs::read_to_string(&f).map_err(e)?;
    check(s == "line one\nline two\n", "read back")?;
    let md = fs::metadata(&f).map_err(e)?;
    check(md.len() == 18 && md.is_file(), "metadata")?;
    check(md.modified().is_ok(), "mtime")?;
    let mut h = fs::OpenOptions::new().append(true).open(&f).map_err(e)?;
    h.write_all(b"three\n").map_err(e)?;
    drop(h);
    let lines: Vec<String> = BufReader::new(fs::File::open(&f).map_err(e)?)
        .lines().collect::<Result<_, _>>().map_err(e)?;
    check(lines.len() == 3, "lines")?;
    fs::rename(&f, d.join("sub/b.txt")).map_err(e)?;
    fs::copy(d.join("sub/b.txt"), d.join("c.txt")).map_err(e)?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::{symlink, PermissionsExt};
        symlink("c.txt", d.join("link")).map_err(e)?;
        check(fs::read_link(d.join("link")).map_err(e)? == std::path::Path::new("c.txt"), "readlink")?;
        fs::set_permissions(d.join("c.txt"), fs::Permissions::from_mode(0o600)).map_err(e)?;
        check(fs::metadata(d.join("c.txt")).map_err(e)?.permissions().mode() & 0o777 == 0o600, "chmod")?;
    }
    let mut names: Vec<String> = fs::read_dir(&d).map_err(e)?
        .map(|x| x.unwrap().file_name().into_string().unwrap()).collect();
    names.sort();
    check(names == ["c.txt", "link", "sub"], &format!("readdir {:?}", names))?;
    // DirEntry::metadata() is fstatat() on the directory, without following
    for x in fs::read_dir(&d).map_err(e)? {
        let x = x.map_err(e)?;
        let md = x.metadata().map_err(e)?;
        let by_path = fs::symlink_metadata(x.path()).map_err(e)?;
        let want = md.len() == by_path.len() && match x.file_name().to_str().unwrap() {
            "c.txt" => md.is_file() && md.len() == 24,
            "link" => md.file_type().is_symlink(),
            _ => md.is_dir(),
        };
        check(want, &format!("direntry metadata {:?}", x.file_name()))?;
    }
    check(fs::canonicalize(d.join("sub/../c.txt")).is_ok(), "canonicalize")?;
    fs::remove_dir_all(&d).map_err(e)?;
    check(!d.exists(), "remove_dir_all")
}

fn process() -> R {
    let o = Command::new("/bin/sh").arg("-c").arg("echo out; echo err >&2; exit 3")
        .output().map_err(e)?;
    check(o.stdout == b"out\n" && o.stderr == b"err\n", "output")?;
    check(o.status.code() == Some(3), "exit code")?;
    let mut c = Command::new("/bin/cat").stdin(Stdio::piped()).stdout(Stdio::piped())
        .spawn().map_err(e)?;
    c.stdin.take().unwrap().write_all(b"piped").map_err(e)?;
    let mut s = String::new();
    c.stdout.take().unwrap().read_to_string(&mut s).map_err(e)?;
    check(c.wait().map_err(e)?.success() && s == "piped", "pipe")?;
    let o = Command::new("/bin/sh").arg("-c").arg("echo $STDCHECK_V")
        .env("STDCHECK_V", "val").current_dir("/tmp").output().map_err(e)?;
    check(o.stdout == b"val\n", "env")?;
    let mut k = Command::new("/bin/sleep").arg("30").spawn().map_err(e)?;
    k.kill().map_err(e)?;
    check(!k.wait().map_err(e)?.success(), "kill")?;
    check(Command::new("/nonexistent").status().is_err(), "spawn error")
}

fn net() -> R {
    let l = TcpListener::bind("127.0.0.1:0").map_err(e)?;
    let a = l.local_addr().map_err(e)?;
    let t = thread::spawn(move || {
        let (mut s, _) = l.accept().unwrap();
        let mut b = [0u8; 5];
        s.read_exact(&mut b).unwrap();
        s.write_all(&b).unwrap();
    });
    let mut c = TcpStream::connect(a).map_err(e)?;
    c.set_read_timeout(Some(Duration::from_secs(10))).map_err(e)?;
    c.write_all(b"hello").map_err(e)?;
    let mut b = [0u8; 5];
    c.read_exact(&mut b).map_err(e)?;
    t.join().map_err(|_| "server thread".to_string())?;
    check(&b == b"hello", "tcp echo")?;
    let u1 = UdpSocket::bind("127.0.0.1:0").map_err(e)?;
    let u2 = UdpSocket::bind("127.0.0.1:0").map_err(e)?;
    u1.send_to(b"dgram", u2.local_addr().map_err(e)?).map_err(e)?;
    u2.set_read_timeout(Some(Duration::from_secs(10))).map_err(e)?;
    let mut b = [0u8; 16];
    let (n, from) = u2.recv_from(&mut b).map_err(e)?;
    check(&b[..n] == b"dgram" && from == u1.local_addr().map_err(e)?, "udp")?;
    // a connection that is refused
    let p = { let l = TcpListener::bind("127.0.0.1:0").map_err(e)?; l.local_addr().map_err(e)? };
    check(TcpStream::connect(p).is_err(), "refused")
}

fn time() -> R {
    let t0 = Instant::now();
    thread::sleep(Duration::from_millis(200));
    let el = t0.elapsed();
    check(el >= Duration::from_millis(190) && el < Duration::from_secs(5), &format!("sleep {:?}", el))?;
    let now = SystemTime::now().duration_since(UNIX_EPOCH).map_err(e)?;
    check(now.as_secs() > 1_700_000_000, "system time")
}

fn sync() -> R {
    let n = Arc::new(Mutex::new(0u64));
    let hits = Arc::new(AtomicUsize::new(0));
    let bar = Arc::new(Barrier::new(8));
    let hs: Vec<_> = (0..8).map(|_| {
        let (n, hits, bar) = (n.clone(), hits.clone(), bar.clone());
        thread::spawn(move || {
            bar.wait();
            for _ in 0..10000 { *n.lock().unwrap() += 1; hits.fetch_add(1, Ordering::Relaxed); }
        })
    }).collect();
    for h in hs { h.join().map_err(|_| "join".to_string())?; }
    check(*n.lock().unwrap() == 80000 && hits.load(Ordering::SeqCst) == 80000, "mutex")?;
    let pair = Arc::new((Mutex::new(false), Condvar::new()));
    let p2 = pair.clone();
    let t = thread::spawn(move || { *p2.0.lock().unwrap() = true; p2.1.notify_one(); });
    let mut g = pair.0.lock().unwrap();
    while !*g { g = pair.1.wait(g).unwrap(); }
    drop(g);
    t.join().unwrap();
    let (r, w) = (pair.1.wait_timeout(pair.0.lock().unwrap(), Duration::from_millis(50)).unwrap(), ());
    let _ = w;
    check(r.1.timed_out(), "condvar timeout")?;
    let (tx, rx) = mpsc::channel();
    for i in 0..4 { let tx = tx.clone(); thread::spawn(move || { for j in 0..100 { tx.send(i * 100 + j).unwrap(); } }); }
    drop(tx);
    check(rx.iter().count() == 400, "mpsc")?;
    let rw = RwLock::new(5);
    { let a = rw.read().unwrap(); let b = rw.read().unwrap(); check(*a + *b == 10, "rwlock read")?; }
    *rw.write().unwrap() = 6;
    check(*rw.read().unwrap() == 6, "rwlock write")?;
    let s = thread::scope(|sc| { let h = sc.spawn(|| 7); h.join().unwrap() });
    check(s == 7, "scoped")?;
    check(thread::available_parallelism().is_ok(), "available_parallelism")
}

fn unwind() -> R {
    panic::set_hook(Box::new(|_| {}));
    let r = panic::catch_unwind(|| { let v: Vec<u8> = Vec::new(); v[1] });
    check(r.is_err(), "catch_unwind")?;
    let j = thread::spawn(|| panic!("in thread")).join();
    check(j.is_err(), "thread panic")?;
    struct D<'a>(&'a AtomicUsize);
    impl Drop for D<'_> { fn drop(&mut self) { self.0.fetch_add(1, Ordering::SeqCst); } }
    let c = AtomicUsize::new(0);
    let _ = panic::catch_unwind(panic::AssertUnwindSafe(|| { let _d = D(&c); panic!("x") }));
    let _ = panic::take_hook();
    check(c.load(Ordering::SeqCst) == 1, "drop during unwind")
}

fn misc() -> R {
    env::set_var("STDCHECK_X", "1");
    check(env::var("STDCHECK_X").as_deref() == Ok("1"), "env var")?;
    env::remove_var("STDCHECK_X");
    check(env::var("STDCHECK_X").is_err(), "remove_var")?;
    check(env::current_dir().is_ok() && env::current_exe().is_ok(), "cwd/exe")?;
    check(env::home_dir().is_some() || env::var("HOME").is_err(), "home")?;
    let bt = std::backtrace::Backtrace::force_capture();
    let s = format!("{}", bt);
    check(s.contains("stdcheck") || s.contains("main"), &format!("backtrace: {}", s.lines().next().unwrap_or("")))?;
    let hm: std::collections::HashMap<u32, u32> = (0..1000).map(|i| (i, i * 2)).collect();
    check(hm[&999] == 1998, "hashmap (random keys)")?;
    check(format!("{:.3}", 2.0f64.sqrt()) == "1.414" && "1e3".parse::<f64>() == Ok(1000.0), "float")
}

fn recurse(n: u64) -> u64 {
    let a = std::hint::black_box([n; 64]);
    recurse(n + 1) + a[3]
}

// A stack overflow, of the main thread and of another one, is reported by
// std's handler (on the alternate signal stack) and aborts.
fn overflow() -> R {
    use std::os::unix::process::ExitStatusExt;
    let me = env::current_exe().map_err(e)?;
    for (arg, name) in [("--overflow-main", "main"), ("--overflow-thread", "t1")] {
        let o = Command::new(&me).arg(arg).output().map_err(e)?;
        let err = String::from_utf8_lossy(&o.stderr);
        check(err.contains(&format!("thread '{}'", name)) && err.contains("has overflowed its stack"),
            &format!("{} message: {:?}", arg, err))?;
        check(o.status.signal() == Some(6), &format!("{} status {:?}", arg, o.status))?;
    }
    Ok(())
}

fn main() {
    match env::args().nth(1).as_deref() {
        Some("--overflow-main") => { recurse(0); }
        Some("--overflow-thread") => {
            let _ = thread::Builder::new().name("t1".into()).spawn(|| recurse(0)).unwrap().join();
        }
        _ => {}
    }
    let checks: [(&str, fn() -> R); 8] = [("files", files), ("process", process), ("net", net),
        ("time", time), ("sync", sync), ("unwind", unwind), ("misc", misc), ("overflow", overflow)];
    let only: Vec<String> = env::args().skip(1).collect();
    let mut bad = 0;
    for (name, f) in checks {
        if !only.is_empty() && !only.iter().any(|o| o == name) { continue; }
        let r = panic::catch_unwind(f).unwrap_or_else(|p| Err(format!("panicked: {:?}",
            p.downcast_ref::<String>().cloned().or(p.downcast_ref::<&str>().map(|s| s.to_string())))));
        match r {
            Ok(()) => println!("ok   {}", name),
            Err(why) => { bad += 1; println!("FAIL {}: {}", name, why); }
        }
    }
    println!("{}", if bad == 0 { "STDCHECK-OK" } else { "STDCHECK-FAIL" });
    std::process::exit(if bad == 0 { 0 } else { 1 });
}
