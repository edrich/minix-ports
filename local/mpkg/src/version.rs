//! Package versions and dependency patterns, as pkgsrc compares them
//! (pkg_install's dewey.c): numbers, with "alpha" < "beta" < "pre"/"rc" <
//! release < "pl", a lone letter as an extra component ("1.0a" > "1.0"),
//! and "nbN" as the package revision, compared last.

use std::cmp::Ordering;

#[derive(Debug, Clone)]
pub struct Version {
    parts: Vec<i64>,
    revision: i64,
}

const ALPHA: i64 = -3;
const BETA: i64 = -2;
const RC: i64 = -1;
const DOT: i64 = 0;

impl Version {
    pub fn parse(s: &str) -> Version {
        let mut parts = Vec::new();
        let mut revision = 0;
        let b = s.as_bytes();
        let mut i = 0;
        while i < b.len() {
            let rest = &s[i..];
            if b[i].is_ascii_digit() {
                let mut j = i;
                while j < b.len() && b[j].is_ascii_digit() {
                    j += 1;
                }
                parts.push(s[i..j].parse::<i64>().unwrap_or(i64::MAX));
                i = j;
            } else if rest.starts_with("nb") {
                let mut j = i + 2;
                while j < b.len() && b[j].is_ascii_digit() {
                    j += 1;
                }
                revision = s[i + 2..j].parse().unwrap_or(0);
                i = j;
            } else if b[i] == b'.' || b[i] == b'_' {
                parts.push(DOT);
                i += 1;
            } else if let Some((word, v)) = [
                ("alpha", ALPHA),
                ("beta", BETA),
                ("pre", RC),
                ("rc", RC),
                ("pl", DOT),
            ]
            .iter()
            .find(|(w, _)| rest.starts_with(w))
            {
                parts.push(*v);
                i += word.len();
            } else if b[i].is_ascii_alphabetic() {
                parts.push(DOT);
                parts.push((b[i].to_ascii_lowercase() - b'a' + 1) as i64);
                i += 1;
            } else {
                i += 1;
            }
        }
        Version { parts, revision }
    }
}

impl Ord for Version {
    fn cmp(&self, o: &Self) -> Ordering {
        let n = self.parts.len().max(o.parts.len());
        for k in 0..n {
            let a = self.parts.get(k).copied().unwrap_or(0);
            let b = o.parts.get(k).copied().unwrap_or(0);
            match a.cmp(&b) {
                Ordering::Equal => {}
                x => return x,
            }
        }
        self.revision.cmp(&o.revision)
    }
}

impl PartialEq for Version {
    fn eq(&self, o: &Self) -> bool {
        self.cmp(o) == Ordering::Equal
    }
}

impl Eq for Version {}

impl PartialOrd for Version {
    fn partial_cmp(&self, o: &Self) -> Option<Ordering> {
        Some(self.cmp(o))
    }
}

/// "name-1.2nb3" -> ("name", "1.2nb3")
pub fn split_pkgname(full: &str) -> (&str, &str) {
    match full.rfind('-') {
        Some(i) => (&full[..i], &full[i + 1..]),
        None => (full, ""),
    }
}

/// A DEPENDS pattern: "name>=1.2", "name>=1<2", "name-[0-9]*", "name-1.2".
#[derive(Debug, Clone)]
pub struct Pattern {
    pub name: String,
    conds: Vec<(String, Version)>,
    any: bool,
    exact: Option<String>,
}

impl Pattern {
    pub fn parse(p: &str) -> Pattern {
        if let Some(i) = p.find(|c| c == '<' || c == '>') {
            let name = p[..i].to_string();
            let mut conds = Vec::new();
            let mut rest = &p[i..];
            while !rest.is_empty() {
                let op_len = if rest[1..].starts_with('=') { 2 } else { 1 };
                let op = rest[..op_len].to_string();
                let r = &rest[op_len..];
                let end = r.find(|c| c == '<' || c == '>').unwrap_or(r.len());
                conds.push((op, Version::parse(&r[..end])));
                rest = &r[end..];
            }
            return Pattern { name, conds, any: false, exact: None };
        }
        if let Some(i) = p.find("-[") {
            return Pattern { name: p[..i].to_string(), conds: vec![], any: true, exact: None };
        }
        let (name, ver) = split_pkgname(p);
        if !ver.is_empty() && ver.as_bytes()[0].is_ascii_digit() {
            return Pattern {
                name: name.to_string(),
                conds: vec![],
                any: false,
                exact: Some(ver.to_string()),
            };
        }
        Pattern { name: p.to_string(), conds: vec![], any: true, exact: None }
    }

    pub fn matches(&self, name: &str, version: &str) -> bool {
        if name != self.name {
            return false;
        }
        if self.any {
            return true;
        }
        if let Some(e) = &self.exact {
            return Version::parse(e) == Version::parse(version);
        }
        let v = Version::parse(version);
        self.conds.iter().all(|(op, w)| match op.as_str() {
            ">=" => v >= *w,
            ">" => v > *w,
            "<=" => v <= *w,
            "<" => v < *w,
            _ => false,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn lt(a: &str, b: &str) -> bool {
        Version::parse(a) < Version::parse(b)
    }

    #[test]
    fn order() {
        assert!(lt("1.0", "1.0.1"));
        assert!(lt("1.9", "1.10"));
        assert!(lt("0.22.0beta", "0.22.0"));
        assert!(lt("1.0alpha1", "1.0beta1"));
        assert!(lt("1.0rc1", "1.0"));
        assert!(lt("1.0", "1.0pl1"));
        assert!(lt("1.0", "1.0a"));
        assert!(lt("1.0", "1.0nb1"));
        assert!(lt("1.0nb2", "1.0.1"));
        assert!(lt("0.16.99", "0.17.0"));
        assert_eq!(Version::parse("1.0"), Version::parse("1.0.0"));
    }

    #[test]
    fn patterns() {
        assert!(Pattern::parse("git>=2.52.0").matches("git", "2.52.0"));
        assert!(!Pattern::parse("git>=2.52.0").matches("git", "2.51.9"));
        assert!(!Pattern::parse("git>=2.52.0").matches("gitx", "3"));
        assert!(Pattern::parse("a>=1<2").matches("a", "1.5"));
        assert!(!Pattern::parse("a>=1<2").matches("a", "2.0"));
        assert!(Pattern::parse("glib-[0-9]*").matches("glib", "2.78.6"));
        assert!(Pattern::parse("zlib-1.3.1").matches("zlib", "1.3.1"));
        assert!(Pattern::parse("libsigc++").matches("libsigc++", "2.12.1"));
        assert_eq!(split_pkgname("glib-networking-2.78.1"), ("glib-networking", "2.78.1"));
    }
}
