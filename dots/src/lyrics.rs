use crate::config::{cache_dir, data_dir};
use serde::{Deserialize, Serialize};
use std::hash::{Hash, Hasher};
use std::path::{Path, PathBuf};
use std::time::Duration;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Lyrics {
    pub synced: bool,
    pub lines: Vec<Line>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Line {
    pub t: f64,
    pub text: String,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Track {
    pub title: String,
    pub artist: String,
    pub album: String,
    pub duration: f64,
    pub url: String,
}

impl Track {
    pub fn key(&self) -> String {
        format!("{}|{}", self.artist, self.title)
    }
}

/// "mm:ss.xx" in seconds.
fn stamp(s: &str) -> Option<f64> {
    let (m, s) = s.split_once(':')?;
    let (m, s): (u32, f64) = (m.trim().parse().ok()?, s.trim().replace(':', ".").parse().ok()?);
    (s >= 0.0 && s.is_finite()).then_some(m as f64 * 60.0 + s)
}

/// Reads LRC text; a file without any time stamp becomes unsynced lyrics.
pub fn parse(src: &str) -> Lyrics {
    let mut offset = 0.0;
    let mut lines = Vec::new();
    let mut plain = Vec::new();
    for raw in src.trim_start_matches('\u{feff}').lines() {
        let mut rest = raw.trim();
        let mut stamps = Vec::new();
        let mut tag = false;
        while let Some((inner, after)) = rest.strip_prefix('[').and_then(|r| r.split_once(']')) {
            if let Some(t) = stamp(inner) {
                stamps.push(t);
            } else if let Some(o) = inner.strip_prefix("offset:") {
                offset = o.trim().parse::<f64>().unwrap_or(0.0) / 1000.0;
                tag = true;
            } else if stamps.is_empty() && inner.split_once(':').is_some_and(|(k, _)| k.chars().all(|c| c.is_ascii_alphabetic())) {
                tag = true;
            } else {
                break;
            }
            rest = after.trim_start();
        }
        for t in &stamps {
            lines.push(Line { t: *t, text: rest.into() });
        }
        if stamps.is_empty() && !tag {
            plain.push(Line { t: 0.0, text: rest.into() });
        }
    }
    if lines.is_empty() {
        if plain.iter().all(|l| l.text.is_empty()) {
            plain.clear();
        }
        return Lyrics { synced: false, lines: plain };
    }
    for l in &mut lines {
        l.t = (l.t - offset).max(0.0);
    }
    lines.sort_by(|a, b| a.t.total_cmp(&b.t));
    Lyrics { synced: true, lines }
}

fn percent_decode(s: &str) -> PathBuf {
    use std::os::unix::ffi::OsStringExt;
    let b = s.as_bytes();
    let (mut out, mut i) = (Vec::new(), 0);
    while i < b.len() {
        let byte = (b[i] == b'%').then(|| b.get(i + 1..i + 3)).flatten().and_then(|h| std::str::from_utf8(h).ok()).and_then(|h| u8::from_str_radix(h, 16).ok());
        out.push(byte.unwrap_or(b[i]));
        i += if byte.is_some() { 3 } else { 1 };
    }
    std::ffi::OsString::from_vec(out).into()
}

fn local(t: &Track, dir: &Path) -> Option<Lyrics> {
    let beside = t.url.strip_prefix("file://").map(|p| percent_decode(p).with_extension("lrc"));
    let named = dir.join(format!("{} - {}.lrc", t.artist, t.title).replace('/', "_"));
    beside.into_iter().chain([named]).find_map(|p| std::fs::read(p).ok()).map(|b| parse(&String::from_utf8_lossy(&b))).filter(|l| !l.lines.is_empty())
}

#[derive(Default, Deserialize)]
#[serde(default, rename_all = "camelCase")]
struct Reply {
    synced_lyrics: Option<String>,
    plain_lyrics: Option<String>,
    duration: f64,
}

impl Reply {
    fn lyrics(&self) -> Lyrics {
        parse(self.synced_lyrics.as_deref().filter(|s| !s.is_empty()).or(self.plain_lyrics.as_deref()).unwrap_or(""))
    }
}

/// Err means "could not ask"; an empty result means lrclib has nothing.
fn online(t: &Track) -> Result<Lyrics, String> {
    let agent = ureq::AgentBuilder::new().timeout(Duration::from_secs(12)).try_proxy_from_env(true).user_agent("dots-lyrics").build();
    let known = t.duration.is_finite() && t.duration >= 1.0;
    if known && !t.album.is_empty() {
        let r = agent.get("https://lrclib.net/api/get").query("track_name", &t.title).query("artist_name", &t.artist).query("album_name", &t.album).query("duration", &format!("{:.0}", t.duration)).call();
        match r {
            Ok(r) => return r.into_json::<Reply>().map(|r| r.lyrics()).map_err(|e| e.to_string()),
            Err(ureq::Error::Status(404, _)) => {}
            Err(e) => return Err(e.to_string()),
        }
    }
    let r = agent.get("https://lrclib.net/api/search").query("track_name", &t.title).query("artist_name", &t.artist).call().map_err(|e| e.to_string())?;
    let found: Vec<Reply> = r.into_json().map_err(|e| e.to_string())?;
    // Another version of the song would scroll out of step.
    let mut fit: Vec<_> = found.iter().filter(|r| !known || (r.duration - t.duration).abs() <= 3.0).collect();
    fit.sort_by_key(|r| r.synced_lyrics.is_none());
    Ok(fit.first().map(|r| r.lyrics()).unwrap_or_default())
}

pub fn find(t: &Track) -> Lyrics {
    find_with(t, &data_dir().join("lyrics"), &cache_dir().join("lyrics"), online)
}

fn find_with(t: &Track, dir: &Path, cache: &Path, ask: impl Fn(&Track) -> Result<Lyrics, String>) -> Lyrics {
    if t.title.trim().is_empty() {
        return Lyrics::default();
    }
    if let Some(l) = local(t, dir) {
        return l;
    }
    if t.artist.trim().is_empty() {
        return Lyrics::default(); // a title alone would match somebody else's song
    }
    let mut h = std::collections::hash_map::DefaultHasher::new();
    (t.key(), t.duration.round() as i64).hash(&mut h);
    let file = cache.join(format!("{:016x}.json", h.finish()));
    if let Some(l) = std::fs::read(&file).ok().and_then(|b| serde_json::from_slice(&b).ok()) {
        return l;
    }
    let l = ask(t).unwrap_or_default();
    if !l.lines.is_empty() {
        let _ = crate::config::write_atomic(&file, &serde_json::to_string(&l).unwrap_or_default());
    }
    l
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    fn times(l: &Lyrics) -> Vec<f64> {
        l.lines.iter().map(|l| l.t).collect()
    }

    #[test]
    fn parses_lrc() {
        let l = parse("\u{feff}[ar:Someone]\n[offset:500]\n[00:12.50]One\n[01:00.00][00:20.5] Twice\n[bad]\njunk\n[00:30]\n");
        assert!(l.synced);
        assert_eq!(times(&l), [12.0, 20.0, 29.5, 59.5]);
        assert_eq!(l.lines[1].text, "Twice");
        assert_eq!(l.lines[2].text, "");
    }

    #[test]
    fn plain_text_and_nonsense() {
        let l = parse("First\n[Chorus]\nSecond");
        assert!(!l.synced);
        assert_eq!(l.lines.len(), 3);
        for s in ["", "\n\n", "[ti:Only tags]", "[00:nan]", "[", "[]", "[-1:00]"] {
            assert!(!parse(s).synced, "{s}");
        }
        assert!(parse("[ti:Only tags]\n").lines.is_empty());
    }

    #[test]
    fn incomplete_tracks_never_ask() {
        let d = tempfile::tempdir().unwrap();
        for t in [Track::default(), Track { title: "Live radio".into(), ..Track::default() }] {
            assert_eq!(find_with(&t, d.path(), d.path(), |_| panic!("asked")), Lyrics::default());
        }
        let t = Track { title: "T".into(), artist: "A".into(), duration: f64::NAN, ..Track::default() };
        assert_eq!(find_with(&t, d.path(), d.path(), |_| Err("offline".into())), Lyrics::default());
    }

    #[test]
    fn cache_and_local_files_avoid_requests() {
        let d = tempfile::tempdir().unwrap();
        let cache = d.path().join("cache");
        let n = Cell::new(0);
        let ask = |_: &Track| { n.set(n.get() + 1); Ok(parse("[00:01.00]Hi")) };
        let mut t = Track { title: "T/1".into(), artist: "A".into(), duration: 100.0, ..Track::default() };
        let first = find_with(&t, d.path(), &cache, ask);
        assert_eq!(find_with(&t, d.path(), &cache, ask), first);
        assert_eq!(n.get(), 1);
        std::fs::write(d.path().join("my song.lrc"), "[00:02.00]Local").unwrap();
        t.url = format!("file://{}/my%20song.flac", d.path().display());
        assert_eq!(find_with(&t, d.path(), &cache, ask).lines[0].text, "Local");
        assert_eq!(n.get(), 1);
    }
}
