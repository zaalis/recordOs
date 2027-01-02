//! The programs of this Mac, their icons, and the macOS file windows.

use super::ffi;
use super::system::program_id;
use base64::Engine;
use serde::Serialize;
use std::collections::BTreeMap;
use std::ffi::{c_char, CString};
use std::path::{Path, PathBuf};

const ICON: u32 = 64;
const SAVE_RING: i32 = 0;
const OPEN_RING: i32 = 1;
const OPEN_APP: i32 = 2;

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct App {
    pub name: String,
    /// Program name shared with Windows (`figma.exe`), as reported for the window in front.
    pub exe: String,
    /// The `.app` bundle, where its icon is read.
    pub path: String,
    pub running: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct Icon {
    /// PNG, base64.
    pub png: String,
    pub tint: String,
}

fn is_bundle(path: &Path) -> bool {
    path.extension()
        .is_some_and(|e| e.eq_ignore_ascii_case("app"))
}

fn bundle_id(path: &Path) -> String {
    plist::Value::from_file(path.join("Contents/Info.plist"))
        .ok()
        .and_then(|value| {
            value
                .as_dictionary()?
                .get("CFBundleIdentifier")?
                .as_string()
                .map(str::to_string)
        })
        .unwrap_or_default()
}

/// Uninstallers, installers and this application itself.
fn unwanted(name: &str) -> bool {
    let name = name.to_lowercase();
    [
        "uninstall",
        "désinstall",
        "desinstall",
        "installer",
        "updater",
    ]
    .iter()
    .any(|word| name.contains(word))
        || matches!(name.as_str(), "record os" | "vision-pro")
}

fn app_at(path: &Path, running: bool) -> Option<App> {
    if !is_bundle(path) {
        return None;
    }
    let name = path.file_stem()?.to_string_lossy().into_owned();
    if unwanted(&name) {
        return None;
    }
    Some(App {
        exe: program_id(&bundle_id(path), &name),
        name,
        path: path.to_string_lossy().into_owned(),
        running,
    })
}

/// `.app` bundles of a folder and of its sub-folders (`/Applications/Autodesk/maya2027/Maya.app`).
fn bundles(folder: &Path, depth: usize, found: &mut Vec<PathBuf>) {
    for entry in std::fs::read_dir(folder).into_iter().flatten().flatten() {
        let path = entry.path();
        if is_bundle(&path) {
            found.push(path);
        } else if depth > 0 && entry.file_type().is_ok_and(|kind| kind.is_dir()) {
            bundles(&path, depth - 1, found);
        }
    }
}

/// One entry per program. Two versions share a name: the latest one is kept.
fn merge(all: Vec<App>) -> Vec<App> {
    let mut by_exe: BTreeMap<String, App> = BTreeMap::new();
    for app in all {
        match by_exe.get_mut(&app.exe) {
            Some(known) => {
                let running = known.running || app.running;
                // A running program only confirms the entry found on disk.
                if !app.running && app.name > known.name {
                    *known = app;
                }
                known.running = running;
            }
            None => {
                by_exe.insert(app.exe.clone(), app);
            }
        }
    }
    let mut list: Vec<App> = by_exe.into_values().collect();
    list.sort_by_key(|app| (!app.running, app.name.to_lowercase()));
    list
}

fn running() -> Vec<PathBuf> {
    ffi::read_string(64 * 1024, |out, len| unsafe {
        ffi::vp_running_apps(out, len)
    })
    .map(|text| text.lines().map(PathBuf::from).collect())
    .unwrap_or_default()
}

/// Programs of the Applications folders, and those that are open now.
pub fn list() -> Vec<App> {
    let mut found = vec![];
    bundles(Path::new("/Applications"), 3, &mut found);
    if let Some(home) = std::env::var_os("HOME") {
        bundles(&PathBuf::from(home).join("Applications"), 3, &mut found);
    }
    let mut all: Vec<App> = found
        .iter()
        .filter_map(|path| app_at(path, false))
        .collect();
    all.extend(running().iter().filter_map(|path| app_at(path, true)));
    merge(all)
}

/// The icon of a program and the colour that stands out in it.
pub fn icon(path: String) -> Option<Icon> {
    let file = CString::new(path).ok()?;
    let mut data = vec![0u8; (ICON * ICON * 4) as usize];
    if !unsafe { ffi::vp_file_icon(file.as_ptr(), data.as_mut_ptr(), data.len()) } {
        return None;
    }
    let mut bytes = vec![];
    {
        let mut encoder = png::Encoder::new(&mut bytes, ICON, ICON);
        encoder.set_color(png::ColorType::Rgba);
        encoder.set_depth(png::BitDepth::Eight);
        encoder.set_compression(png::Compression::Best);
        encoder.write_header().ok()?.write_image_data(&data).ok()?;
    }
    Some(Icon {
        png: base64::engine::general_purpose::STANDARD.encode(bytes),
        tint: crate::profiles::tint_of(&data),
    })
}

/// `None` when the user closes the window.
fn panel(kind: i32, name: &str) -> Option<PathBuf> {
    let name = CString::new(name).ok()?;
    ffi::read_string(4096, |out: *mut c_char, len| unsafe {
        ffi::vp_file_panel(kind, name.as_ptr(), out, len)
    })
    .map(PathBuf::from)
}

pub fn ask_save(_owner: isize, name: String) -> Option<PathBuf> {
    panel(SAVE_RING, &name)
}

pub fn ask_ring(_owner: isize) -> Option<PathBuf> {
    panel(OPEN_RING, "")
}

/// Any program, for one that is neither in the Applications folders nor running.
pub fn ask_program(_owner: isize) -> Option<App> {
    app_at(&panel(OPEN_APP, "")?, false)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn app(name: &str, exe: &str, running: bool) -> App {
        App {
            name: name.into(),
            exe: exe.into(),
            path: String::new(),
            running,
        }
    }

    #[test]
    fn one_entry_per_program() {
        let list = merge(vec![
            app("Adobe Premiere Pro 2026", "adobe premiere pro.exe", false),
            app("Adobe Premiere Pro 2027", "adobe premiere pro.exe", false),
            app("Adobe Premiere Pro 2026", "adobe premiere pro.exe", true),
            app("Zed", "zed.exe", false),
        ]);
        let names: Vec<_> = list.iter().map(|a| (a.name.as_str(), a.running)).collect();
        assert_eq!(names, [("Adobe Premiere Pro 2027", true), ("Zed", false)]);
        assert!(unwanted("Uninstall Maya 2027"));
    }

    #[test]
    fn reads_the_programs_of_this_mac() {
        for app in list() {
            assert!(app.exe.ends_with(".exe") && !app.name.is_empty());
        }
    }
}
