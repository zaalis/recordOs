//! The programs of this PC, their icons, and the Windows file windows.

use base64::Engine;
use serde::Serialize;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use windows::core::{Interface, BOOL, GUID, PCWSTR, PWSTR};
use windows::Win32::Foundation::{CloseHandle, HWND, LPARAM, PROPERTYKEY, SIZE};
use windows::Win32::Graphics::Gdi::{
    DeleteObject, GetDC, GetDIBits, ReleaseDC, BITMAPINFO, BITMAPINFOHEADER, BI_RGB, DIB_RGB_COLORS,
};
use windows::Win32::System::Com::{
    CoCreateInstance, CoInitializeEx, CoTaskMemFree, CoUninitialize, IPersistFile,
    CLSCTX_INPROC_SERVER, COINIT_APARTMENTTHREADED, STGM_READ,
};
use windows::Win32::System::Threading::{
    OpenProcess, QueryFullProcessImageNameW, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
};
use windows::Win32::UI::Shell::Common::COMDLG_FILTERSPEC;
use windows::Win32::UI::Shell::{
    FOLDERID_CommonPrograms, FOLDERID_Desktop, FOLDERID_Programs, FOLDERID_PublicDesktop,
    FileOpenDialog, FileSaveDialog, IFileDialog, IShellItem2, IShellItemImageFactory, IShellLinkW,
    SHCreateItemFromParsingName, SHGetKnownFolderPath, ShellLink, FOS_FORCEFILESYSTEM,
    KF_FLAG_DEFAULT, SIGDN_FILESYSPATH, SIIGBF_ICONONLY,
};
use windows::Win32::UI::WindowsAndMessaging::{
    EnumWindows, GetWindowTextLengthW, GetWindowThreadProcessId, IsWindowVisible,
};

const ICON: i32 = 64;
/// `System.FileDescription`: the name a program gives itself.
const DESCRIPTION: PROPERTYKEY = PROPERTYKEY {
    fmtid: GUID::from_u128(0x0cef7d53_fa64_11d1_a203_0000f81fedee),
    pid: 3,
};

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct App {
    pub name: String,
    /// Lower-case file name, as reported for the window in front.
    pub exe: String,
    /// Where its icon is read.
    pub path: String,
    pub running: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct Icon {
    /// PNG, base64.
    pub png: String,
    pub tint: String,
}

fn wide(text: impl AsRef<std::ffi::OsStr>) -> Vec<u16> {
    use std::os::windows::ffi::OsStrExt;
    text.as_ref().encode_wide().chain(Some(0)).collect()
}

fn text(buffer: &[u16]) -> String {
    let end = buffer.iter().position(|c| *c == 0).unwrap_or(buffer.len());
    String::from_utf16_lossy(&buffer[..end])
}

/// Reads and frees a string handed over by the shell.
unsafe fn take(pointer: PWSTR) -> Option<String> {
    let value = pointer.to_string().ok();
    CoTaskMemFree(Some(pointer.0.cast()));
    value
}

/// The shell wants a thread of its own, in a single-threaded apartment.
fn with_shell<T: Send + 'static>(work: impl FnOnce() -> T + Send + 'static) -> Option<T> {
    std::thread::spawn(move || unsafe {
        let ready = CoInitializeEx(None, COINIT_APARTMENTTHREADED).is_ok();
        let result = work();
        if ready {
            CoUninitialize();
        }
        result
    })
    .join()
    .ok()
}

fn exe_name(path: &str) -> Option<String> {
    let name = path.rsplit(['\\', '/']).next()?.to_lowercase();
    (name.len() > 4 && name.ends_with(".exe")).then_some(name)
}

/// Uninstallers, setup programs and parts of Windows nobody draws in.
fn unwanted(name: &str, exe: &str) -> bool {
    let name = name.to_lowercase();
    ["unins", "désinstall", "desinstall"]
        .iter()
        .any(|word| name.contains(word))
        || exe.starts_with("unins")
        || matches!(
            exe,
            "vision-pro.exe"
                | "applicationframehost.exe"
                | "textinputhost.exe"
                | "systemsettings.exe"
                | "shellexperiencehost.exe"
                | "msiexec.exe"
                | "rundll32.exe"
                | "setup.exe"
                | "update.exe"
        )
}

/// Applications installed by Squirrel (Discord, Figma…) start through `Update.exe`.
fn started_by_updater(target: &str, arguments: &str) -> Option<String> {
    if exe_name(target)? != "update.exe" {
        return None;
    }
    let rest = arguments.split("--processStart").nth(1)?.trim_start();
    let rest = rest.trim_start_matches('=');
    let program = match rest.strip_prefix('"') {
        Some(quoted) => quoted.split('"').next()?,
        None => rest.split_whitespace().next()?,
    };
    exe_name(program)
}

fn part_of_windows(path: &str) -> bool {
    let root = std::env::var("SystemRoot").unwrap_or_else(|_| r"C:\Windows".into());
    path.to_lowercase()
        .starts_with(&format!("{}\\", root.to_lowercase()))
}

fn shortcuts(folder: &Path, depth: usize, found: &mut Vec<PathBuf>) {
    for entry in std::fs::read_dir(folder).into_iter().flatten().flatten() {
        let path = entry.path();
        // A junction could lead back to a parent folder: `file_type` does not follow it.
        if entry.file_type().is_ok_and(|kind| kind.is_dir()) {
            if depth > 0 {
                shortcuts(&path, depth - 1, found);
            }
        } else if path
            .extension()
            .is_some_and(|e| e.eq_ignore_ascii_case("lnk"))
        {
            found.push(path);
        }
    }
}

unsafe fn resolve(link: &Path) -> Option<App> {
    let shell: IShellLinkW = CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER).ok()?;
    let file: IPersistFile = shell.cast().ok()?;
    file.Load(PCWSTR(wide(link).as_ptr()), STGM_READ).ok()?;
    let mut buffer = [0u16; 1024];
    shell.GetPath(&mut buffer, std::ptr::null_mut(), 0).ok()?;
    let target = text(&buffer);
    let mut arguments = [0u16; 1024];
    let _ = shell.GetArguments(&mut arguments);
    let name = link.file_stem()?.to_string_lossy().into_owned();
    let name = name.strip_suffix(".exe").unwrap_or(&name).to_string();
    // Tools of Windows, and folders opened by Explorer. Those really in use show up as running.
    if part_of_windows(&target) {
        return None;
    }
    let app = match started_by_updater(&target, &text(&arguments)) {
        Some(exe) => App {
            name,
            exe,
            path: link.to_string_lossy().into_owned(),
            running: false,
        },
        None => App {
            name,
            exe: exe_name(&target)?,
            path: target.clone(),
            running: false,
        },
    };
    Path::new(&target).is_file().then_some(app)
}

unsafe fn describe(path: &str) -> Option<String> {
    let item: IShellItem2 = SHCreateItemFromParsingName(PCWSTR(wide(path).as_ptr()), None).ok()?;
    take(item.GetString(&DESCRIPTION).ok()?).filter(|name| !name.trim().is_empty())
}

unsafe extern "system" fn collect(window: HWND, found: LPARAM) -> BOOL {
    if IsWindowVisible(window).as_bool() && GetWindowTextLengthW(window) > 0 {
        let mut pid = 0;
        GetWindowThreadProcessId(window, Some(&mut pid));
        (*(found.0 as *mut std::collections::BTreeSet<u32>)).insert(pid);
    }
    true.into()
}

unsafe fn image_of(pid: u32) -> Option<String> {
    let process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid).ok()?;
    let mut buffer = [0u16; 1024];
    let mut size = buffer.len() as u32;
    let result = QueryFullProcessImageNameW(
        process,
        PROCESS_NAME_WIN32,
        PWSTR(buffer.as_mut_ptr()),
        &mut size,
    );
    let _ = CloseHandle(process);
    result.ok()?;
    Some(String::from_utf16_lossy(&buffer[..size as usize]))
}

fn app_at(path: String, running: bool) -> Option<App> {
    let exe = exe_name(&path)?;
    let stem = Path::new(&path).file_stem()?.to_string_lossy().into_owned();
    Some(App {
        name: unsafe { describe(&path) }.unwrap_or(stem),
        exe,
        path,
        running,
    })
}

/// One entry per program. Two versions share a file name: the shortest, then latest name is kept.
fn merge(all: Vec<App>) -> Vec<App> {
    let mut by_exe: BTreeMap<String, App> = BTreeMap::new();
    for app in all {
        if unwanted(&app.name, &app.exe) {
            continue;
        }
        match by_exe.get_mut(&app.exe) {
            Some(known) => {
                let running = known.running || app.running;
                let rank = |a: &App| (std::cmp::Reverse(a.name.chars().count()), a.name.clone());
                // A running program only confirms the entry of the Start menu.
                if !app.running && (known.running || rank(&app) > rank(known)) {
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

/// Programs of the Start menu and the desktop, and those that have a window open now.
pub fn list() -> Vec<App> {
    with_shell(|| unsafe {
        let mut links = vec![];
        for folder in [
            FOLDERID_CommonPrograms,
            FOLDERID_Programs,
            FOLDERID_PublicDesktop,
            FOLDERID_Desktop,
        ] {
            if let Some(path) = SHGetKnownFolderPath(&folder, KF_FLAG_DEFAULT, None)
                .ok()
                .and_then(|path| take(path))
            {
                shortcuts(Path::new(&path), 4, &mut links);
            }
        }
        let mut all: Vec<App> = links.iter().filter_map(|link| resolve(link)).collect();
        let mut pids = std::collections::BTreeSet::<u32>::new();
        let _ = EnumWindows(Some(collect), LPARAM(&raw mut pids as isize));
        all.extend(
            pids.into_iter()
                .filter_map(|pid| image_of(pid))
                .filter_map(|path| app_at(path, true)),
        );
        merge(all)
    })
    .unwrap_or_default()
}

unsafe fn pixels(path: &str) -> Option<Vec<u8>> {
    let factory: IShellItemImageFactory =
        SHCreateItemFromParsingName(PCWSTR(wide(path).as_ptr()), None).ok()?;
    let bitmap = factory
        .GetImage(SIZE { cx: ICON, cy: ICON }, SIIGBF_ICONONLY)
        .ok()?;
    let mut info = BITMAPINFO {
        bmiHeader: BITMAPINFOHEADER {
            biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
            biWidth: ICON,
            // Negative: first row at the top.
            biHeight: -ICON,
            biPlanes: 1,
            biBitCount: 32,
            biCompression: BI_RGB.0,
            ..Default::default()
        },
        ..Default::default()
    };
    let mut data = vec![0u8; (ICON * ICON * 4) as usize];
    let screen = GetDC(None);
    let rows = GetDIBits(
        screen,
        bitmap,
        0,
        ICON as u32,
        Some(data.as_mut_ptr().cast()),
        &mut info,
        DIB_RGB_COLORS,
    );
    ReleaseDC(None, screen);
    let _ = DeleteObject(bitmap.into());
    if rows != ICON {
        return None;
    }
    // Windows gives BGRA, premultiplied; an old icon has no transparency at all.
    let flat = data.chunks_exact(4).all(|p| p[3] == 0);
    for p in data.chunks_exact_mut(4) {
        p.swap(0, 2);
        if flat {
            p[3] = 255;
        } else if p[3] > 0 {
            let alpha = u32::from(p[3]);
            for value in &mut p[..3] {
                *value = (u32::from(*value) * 255 / alpha).min(255) as u8;
            }
        }
    }
    Some(data)
}

/// The icon of a program (or of its shortcut) and the colour that stands out in it.
pub fn icon(path: String) -> Option<Icon> {
    // The shell drops a few icons at random when many are asked for at the same time.
    static ONE_AT_A_TIME: parking_lot::Mutex<()> = parking_lot::Mutex::new(());
    let data = {
        let _turn = ONE_AT_A_TIME.lock();
        with_shell(move || unsafe { pixels(&path) })??
    };
    let mut bytes = vec![];
    {
        let mut encoder = png::Encoder::new(&mut bytes, ICON as u32, ICON as u32);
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

/// `None` when the user closes the window. `owner` is the window it belongs to.
fn dialog(
    owner: isize,
    save_as: Option<String>,
    kind: &'static str,
    extension: &'static str,
) -> Option<PathBuf> {
    with_shell(move || unsafe {
        let dialog: IFileDialog = if save_as.is_some() {
            CoCreateInstance(&FileSaveDialog, None, CLSCTX_INPROC_SERVER)
        } else {
            CoCreateInstance(&FileOpenDialog, None, CLSCTX_INPROC_SERVER)
        }
        .ok()?;
        let (kind, pattern) = (wide(kind), wide(format!("*.{extension}")));
        dialog
            .SetFileTypes(&[COMDLG_FILTERSPEC {
                pszName: PCWSTR(kind.as_ptr()),
                pszSpec: PCWSTR(pattern.as_ptr()),
            }])
            .ok()?;
        dialog
            .SetOptions(dialog.GetOptions().ok()? | FOS_FORCEFILESYSTEM)
            .ok()?;
        dialog
            .SetDefaultExtension(PCWSTR(wide(extension).as_ptr()))
            .ok()?;
        if let Some(name) = save_as {
            dialog.SetFileName(PCWSTR(wide(name).as_ptr())).ok()?;
        }
        dialog.Show(Some(HWND(owner as *mut _))).ok()?;
        let path = dialog.GetResult().ok()?.GetDisplayName(SIGDN_FILESYSPATH);
        take(path.ok()?).map(PathBuf::from)
    })?
}

pub fn ask_save(owner: isize, name: String) -> Option<PathBuf> {
    dialog(
        owner,
        Some(name),
        "Roue Record OS",
        crate::profiles::EXTENSION,
    )
}

pub fn ask_ring(owner: isize) -> Option<PathBuf> {
    dialog(owner, None, "Roue Record OS", crate::profiles::EXTENSION)
}

/// Any program, for one that is neither in the Start menu nor running.
pub fn ask_program(owner: isize) -> Option<App> {
    let path = dialog(owner, None, "Applications", "exe")?;
    with_shell(move || app_at(path.to_string_lossy().into_owned(), false))?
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
            app("Adobe Premiere Pro", "adobe premiere pro.exe", true),
            app("Uninstall Thing", "thing.exe", false),
            app("Zed", "zed.exe", false),
        ]);
        let names: Vec<_> = list.iter().map(|a| (a.name.as_str(), a.running)).collect();
        assert_eq!(names, [("Adobe Premiere Pro 2027", true), ("Zed", false)]);
    }

    #[test]
    fn finds_the_program_behind_an_updater() {
        let target = r"C:\Users\x\AppData\Local\Discord\Update.exe";
        for arguments in [
            "--processStart Discord.exe",
            "--processStart \"Discord.exe\" --flag",
            "--processStart=Discord.exe",
        ] {
            assert_eq!(
                started_by_updater(target, arguments).as_deref(),
                Some("discord.exe")
            );
        }
        assert_eq!(started_by_updater(target, "--uninstall"), None);
        assert!(part_of_windows(r"C:\WINDOWS\system32\charmap.exe"));
        assert!(!part_of_windows(r"C:\Windows Kits\tool.exe"));
        assert_eq!(
            started_by_updater(r"C:\a.exe", "--processStart b.exe"),
            None
        );
    }

    #[test]
    fn reads_the_programs_of_this_pc() {
        let icon = icon(r"C:\Windows\explorer.exe".into()).expect("icon");
        assert!(icon.tint.starts_with('#') && icon.tint.len() == 7);
        assert!(icon.png.len() > 100);
        for app in list() {
            assert!(app.exe.ends_with(".exe") && !app.name.is_empty());
        }
    }

    /// The list of programs asks for all of them at once.
    #[test]
    fn no_icon_is_lost_when_many_are_asked_for_together() {
        let paths: Vec<_> = list().into_iter().map(|app| app.path).collect();
        let alone = paths.iter().filter(|p| icon(p.to_string()).is_some());
        let expected = alone.count();
        let together: Vec<_> = paths
            .into_iter()
            .map(|path| std::thread::spawn(move || icon(path).is_some()))
            .collect();
        let found = together.into_iter().filter_map(|t| t.join().ok());
        assert_eq!(found.filter(|ok| *ok).count(), expected);
    }
}
