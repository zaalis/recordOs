//! The user's changes to the iPad's action ring, editable on either side: the newest edit wins.

use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::path::Path;

/// Enough for a full ring in every application; the bytes are what the iPad can take in one message.
const MAX_ITEMS: usize = 512;
const MAX_BYTES: usize = 48 * 1024;
const MAX_ID: usize = 40;
const MAX_LABEL: usize = 24;
const MAX_KEYS: usize = 4;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Shortcut {
    pub label: String,
    /// Windows virtual-key codes, modifiers first.
    pub keys: Vec<u16>,
    /// Another seat of the iPad's catalogue (`"section.seat"` or `"menu:section"`) put in this one.
    /// `keys` may then be empty.
    #[serde(default, rename = "use", skip_serializing_if = "Option::is_none")]
    pub source: Option<String>,
}

pub(crate) fn plain(id: &str, extra: &[u8]) -> bool {
    !id.is_empty()
        && id.len() <= MAX_ID
        && id.bytes().all(|b| {
            b.is_ascii_alphanumeric() || matches!(b, b'.' | b'-' | b'_') || extra.contains(&b)
        })
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Ring {
    /// Milliseconds of the latest edit.
    #[serde(default)]
    pub updated: u64,
    /// `"<section>.<seat>"` to what replaces it.
    #[serde(default)]
    pub items: BTreeMap<String, Shortcut>,
}

/// Keys that act on Windows itself, close programs or erase for good. The user may still choose them
/// by hand, but a file made by someone else never brings them in. The iPad applies the same rule
/// (`Shortcut.harmful`), checked against the same cases: `tests/harmful-keys.json`.
pub fn harmful(keys: &[u16]) -> bool {
    let holds = |codes: &[u16]| keys.iter().any(|key| codes.contains(key));
    let (shift, ctrl, alt) = (
        holds(&[16, 160, 161]),
        holds(&[17, 162, 163]),
        holds(&[18, 164, 165]),
    );
    let mut others = keys
        .iter()
        .filter(|key| !matches!(key, 16..=18 | 91 | 92 | 160..=165));
    let main = others.next();
    // The Windows key opens and runs everything; two plain keys could erase and confirm at once.
    holds(&[91, 92])
        || others.next().is_some()
        || match main {
            // Delete, for good or through the security screen.
            Some(46) => shift || alt,
            // F4, Tab, Space: close the program, leave it, open its window menu.
            Some(115 | 9 | 32) => alt,
            // On a Mac Ctrl is ⌘: with Shift, Q logs out and Backspace empties the Trash.
            Some(81 | 8) => ctrl && shift,
            // Escape: Start menu, Task Manager.
            Some(27) => ctrl || alt,
            // Sleep, home page, mail, media and program launchers.
            Some(95 | 172 | 180..=183) => true,
            _ => false,
        }
}

impl Shortcut {
    pub fn valid(&self) -> bool {
        self.source
            .as_deref()
            .is_none_or(|source| plain(source, b":"))
            && !self.label.is_empty()
            && self.label.chars().count() <= MAX_LABEL
            && !self.label.chars().any(char::is_control)
            && (self.source.is_some() || !self.keys.is_empty())
            && self.keys.len() <= MAX_KEYS
            && self.keys.iter().all(|key| (8..=254).contains(key))
    }
}

impl Ring {
    pub fn valid(&self) -> bool {
        self.updated <= 9_000_000_000_000
            && self.items.len() <= MAX_ITEMS
            && self
                .items
                .iter()
                .all(|(id, shortcut)| plain(id, b"") && shortcut.valid())
            && serde_json::to_vec(self).is_ok_and(|bytes| bytes.len() <= MAX_BYTES)
    }
}

/// The window, the iPad and an import may all write the ring: one at a time.
static WRITING: parking_lot::Mutex<()> = parking_lot::Mutex::new(());

fn file(directory: &Path) -> std::path::PathBuf {
    directory.join("ring.json")
}

pub fn load_from(directory: &Path) -> Ring {
    std::fs::read(file(directory))
        .ok()
        .and_then(|bytes| serde_json::from_slice::<Ring>(&bytes).ok())
        .filter(Ring::valid)
        .unwrap_or_default()
}

pub fn save_to(directory: &Path, ring: &Ring) -> std::io::Result<()> {
    if !ring.valid() {
        return Err(std::io::Error::from(std::io::ErrorKind::InvalidInput));
    }
    std::fs::create_dir_all(directory)?;
    crate::paths::write_atomic(&file(directory), &serde_json::to_vec(ring)?)
}

pub fn load() -> Ring {
    load_from(&crate::paths::data_dir())
}

/// Takes the iPad's ring if it is newer than the one here.
pub fn receive(directory: &Path, ring: &Ring) -> std::io::Result<bool> {
    let _writing = WRITING.lock();
    if ring.updated <= load_from(directory).updated {
        return Ok(false);
    }
    save_to(directory, ring).map(|()| true)
}

/// An edit made on this PC: it is newer than whatever was there.
pub fn change(
    directory: &Path,
    edit: impl FnOnce(&mut BTreeMap<String, Shortcut>),
) -> std::io::Result<Ring> {
    let _writing = WRITING.lock();
    let mut ring = load_from(directory);
    edit(&mut ring.items);
    ring.updated = crate::util::now_ms().max(ring.updated + 1);
    save_to(directory, &ring)?;
    Ok(ring)
}

pub fn edit(items: BTreeMap<String, Shortcut>) -> std::io::Result<Ring> {
    change(&crate::paths::data_dir(), |current| *current = items)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn knows_the_harmful_shortcuts() {
        #[derive(Deserialize)]
        struct Cases {
            blocked: Vec<Vec<u16>>,
            allowed: Vec<Vec<u16>>,
        }
        let cases: Cases =
            serde_json::from_str(include_str!("../tests/harmful-keys.json")).unwrap();
        for keys in cases.blocked {
            assert!(harmful(&keys), "{keys:?}");
        }
        for keys in cases.allowed {
            assert!(!harmful(&keys), "{keys:?}");
        }
    }

    #[test]
    fn keeps_only_well_formed_rings() {
        let dir = std::env::temp_dir().join(format!("vp-ring-test-{}", std::process::id()));
        let mut ring = Ring {
            updated: 3,
            ..Ring::default()
        };
        ring.items.insert(
            "maya.object.2".into(),
            Shortcut {
                label: "Go".into(),
                keys: vec![17, 87],
                source: None,
            },
        );
        save_to(&dir, &ring).unwrap();
        assert_eq!(load_from(&dir), ring);
        ring.updated = u64::MAX;
        assert!(save_to(&dir, &ring).is_err());
        ring.updated = 4;
        for keys in [vec![0], vec![255], vec![17, 16, 18, 87, 90], vec![]] {
            ring.items.get_mut("maya.object.2").unwrap().keys = keys;
            assert!(save_to(&dir, &ring).is_err());
        }
        assert!(save_to(&dir, &ring).is_err());
        assert_eq!(load_from(&dir).updated, 3);
        // A seat replaced by a sub-menu needs no keys, and keeps its reference on disk.
        let seat = ring.items.get_mut("maya.object.2").unwrap();
        seat.source = Some("menu:maya.display".into());
        save_to(&dir, &ring).unwrap();
        assert_eq!(load_from(&dir), ring);
        ring.items.get_mut("maya.object.2").unwrap().source = Some("../x y".into());
        assert!(save_to(&dir, &ring).is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }
}
