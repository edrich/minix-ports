use std::collections::HashMap;
use std::io::Write;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    println!("hello from Rust on {} ({}), args {:?}", std::env::consts::OS,
             std::env::consts::ARCH, args);
    let mut m = HashMap::new();
    for w in "the quick brown fox jumps over the lazy dog the end".split(' ') {
        *m.entry(w).or_insert(0) += 1;
    }
    println!("the: {}", m["the"]);
    let t = std::thread::spawn(|| 6 * 7);
    println!("thread: {}", t.join().unwrap());
    std::io::stdout().flush().unwrap();
}
