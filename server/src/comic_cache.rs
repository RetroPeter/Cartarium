//! Umgepackte Comics: CBR und CB7 werden beim ersten Öffnen einmal als CBZ abgelegt.
//! Danach ist jede Seite sofort da, auch bei Archiven, die sich nur am Stück entpacken lassen.

use crate::media::{BoxError, comic};
use sha2::{Digest, Sha256};
use std::fs::File;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::SystemTime;

/// Darüber fliegen die am längsten nicht gelesenen Comics raus.
const LIMIT_BYTES: u64 = 2 << 30;

/// Es wird immer nur ein Comic umgepackt: Der Leser fragt mehrere Seiten gleichzeitig an, und
/// viele Anfragen auf einmal sollen den Server nicht lahmlegen.
static REPACKING: Mutex<()> = Mutex::new(());

/// Pfad zur lesbaren CBZ: das Original, wenn es schon eine ist, sonst die umgepackte Fassung.
/// Blockiert; aus asynchronem Code nur über `spawn_blocking`.
pub fn readable(dir: &Path, original: &Path) -> Result<PathBuf, BoxError> {
    if !comic::needs_repacking(original)? {
        return Ok(original.to_path_buf());
    }
    let target = cached(dir, original)?;
    if touch(&target) {
        return Ok(target);
    }
    let _guard = REPACKING.lock().unwrap_or_else(|e| e.into_inner());
    if touch(&target) {
        return Ok(target);
    }
    std::fs::create_dir_all(dir)?;
    let part = dir.join("part");
    let done = comic::repack(original, &part).and_then(|()| Ok(std::fs::rename(&part, &target)?));
    if let Err(e) = done {
        let _ = std::fs::remove_file(&part);
        return Err(e);
    }
    prune(dir, &target, LIMIT_BYTES)?;
    Ok(target)
}

/// Wo die umgepackte Fassung liegt. Eine geänderte Datei bekommt einen neuen Namen, die alte
/// Fassung läuft aus.
fn cached(dir: &Path, original: &Path) -> std::io::Result<PathBuf> {
    let stat = original.metadata()?;
    let key = format!("{original:?} {} {:?}", stat.len(), stat.modified()?);
    Ok(dir.join(format!("{}.cbz", crate::hex(&Sha256::digest(key)))))
}

/// Die umgepackte Fassung wird nicht mehr gebraucht: Das Original ist jetzt selbst eine CBZ.
/// Aufzurufen, solange es das Original noch gibt.
pub fn forget(dir: &Path, original: &Path) {
    if let Ok(path) = cached(dir, original) {
        let _ = std::fs::remove_file(path);
    }
}

/// Merkt sich „gerade gelesen“ am Änderungsdatum. `false`, wenn es die Datei nicht gibt.
fn touch(path: &Path) -> bool {
    File::options()
        .append(true)
        .open(path)
        .is_ok_and(|f| f.set_modified(SystemTime::now()).is_ok())
}

fn prune(dir: &Path, keep: &Path, limit: u64) -> std::io::Result<()> {
    let mut files = Vec::new();
    for entry in std::fs::read_dir(dir)? {
        let entry = entry?;
        let stat = entry.metadata()?;
        files.push((stat.modified()?, stat.len(), entry.path()));
    }
    files.sort();
    let mut total: u64 = files.iter().map(|f| f.1).sum();
    for (_, size, path) in files {
        if total <= limit {
            break;
        }
        if path != keep {
            std::fs::remove_file(&path)?;
            total -= size;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn prunes_oldest_but_keeps_current() {
        let dir = tempfile::tempdir().unwrap();
        let path = |name: &str| dir.path().join(name);
        for (name, age) in [("alt", 30), ("neu", 10), ("aktuell", 60)] {
            std::fs::write(path(name), [0; 10]).unwrap();
            let time = SystemTime::now() - std::time::Duration::from_secs(age);
            File::options()
                .append(true)
                .open(path(name))
                .unwrap()
                .set_modified(time)
                .unwrap();
        }
        prune(dir.path(), &path("aktuell"), 20).unwrap();
        assert!(!path("alt").exists());
        assert!(path("neu").exists() && path("aktuell").exists());
    }
}
