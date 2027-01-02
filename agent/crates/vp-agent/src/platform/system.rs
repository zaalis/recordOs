//! Foreground application detection, computer name and sleep prevention.

use super::ffi;
use super::keymap::{self, MacKey};

/// Characters a program name may not hold in a ring file (`profiles.rs`).
const FORBIDDEN: &str = r#"\/:*?"<>|"#;

/// Creative applications recognised by their bundle identifier (versioned bundles match by prefix).
fn bundle_profile(bundle_id: &str) -> Option<&'static str> {
    const PROFILES: &[(&str, &str)] = &[
        ("org.blenderfoundation.blender", "blender"),
        ("com.autodesk.maya", "maya"),
        ("com.pixologic.zbrush", "zbrush"),
        ("com.maxon.zbrush", "zbrush"),
        ("com.sidefx.houdini", "houdini"),
        ("com.adobe.photoshop", "photoshop"),
    ];
    let id = bundle_id.to_ascii_lowercase();
    PROFILES
        .iter()
        .find(|(prefix, _)| id.starts_with(prefix))
        .map(|(_, profile)| *profile)
}

/// The name a program has on the wire and in ring files, the same as on Windows (`figma.exe`):
/// the iPad and shared `.recordring` files then work with a Mac and a PC alike. A trailing version
/// (`Adobe Photoshop 2027`) is left out so that a ring survives upgrades.
pub fn program_id(bundle_id: &str, name: &str) -> String {
    if let Some(profile) = bundle_profile(bundle_id) {
        return format!("{profile}.exe");
    }
    let mut words: Vec<&str> = name.split_whitespace().collect();
    while words.len() > 1
        && words
            .last()
            .is_some_and(|w| w.chars().all(|c| c.is_ascii_digit() || c == '.'))
    {
        words.pop();
    }
    let mut base = String::new();
    for c in words.join(" ").to_lowercase().chars() {
        if c.is_control() || FORBIDDEN.contains(c) {
            continue;
        }
        if base.len() + c.len_utf8() > 76 {
            break;
        }
        base.push(c);
    }
    format!("{base}.exe")
}

/// Built-in profile id for a program (the iPad can still override with its own mapping).
pub fn profile_for(exe: &str) -> Option<&'static str> {
    match exe {
        "blender.exe" | "blender-launcher.exe" => Some("blender"),
        "maya.exe" | "mayabatch.exe" => Some("maya"),
        "zbrush.exe" | "zbrushcore.exe" => Some("zbrush"),
        "houdini.exe" | "houdinifx.exe" | "houdiniapprentice.exe" => Some("houdini"),
        "photoshop.exe" => Some("photoshop"),
        _ => None,
    }
}

/// Program name of the application in front, e.g. `blender.exe`.
pub fn foreground_executable() -> Option<String> {
    foreground_process().map(|(_, exe)| exe)
}

/// Process id and program name of the application in front.
pub fn foreground_process() -> Option<(u32, String)> {
    let mut pid = 0i32;
    let mut bundle = vec![0 as std::ffi::c_char; 256];
    let mut path = vec![0 as std::ffi::c_char; 1024];
    let found = unsafe {
        ffi::vp_frontmost_app(
            &mut pid,
            bundle.as_mut_ptr(),
            bundle.len(),
            path.as_mut_ptr(),
            path.len(),
        )
    };
    if !found || pid <= 0 {
        return None;
    }
    let path = ffi::c_buffer_to_string(&path);
    let name = std::path::Path::new(&path)
        .file_stem()?
        .to_string_lossy()
        .into_owned();
    Some((
        pid as u32,
        program_id(&ffi::c_buffer_to_string(&bundle), &name),
    ))
}

/// The character printed on a key of the current keyboard layout (`code`: wire key code).
pub fn key_name(code: u16) -> Option<String> {
    let MacKey::Key { code, .. } = keymap::translate(code)? else {
        return None;
    };
    unsafe { ffi::vp_layout_refresh() };
    char::from_u32(u32::from(unsafe { ffi::vp_key_char(code) }))
        .filter(|c| !c.is_control() && !c.is_whitespace())
        .map(|c| c.to_string())
}

/// Keeps the calling thread responsive while a 3D application uses every processor core.
pub fn prioritize_thread() {
    unsafe { ffi::vp_prioritize_thread() }
}

/// "Bryan's MacBook Pro", as set in System Settings → General → About.
pub fn computer_name() -> Option<String> {
    ffi::read_string(256, |out, len| unsafe { ffi::vp_computer_name(out, len) })
}

/// Keeps the display and the Mac awake while held (IOKit power assertion).
pub struct WakeLock(u32);

impl WakeLock {
    pub fn acquire() -> WakeLock {
        let assertion = unsafe { ffi::vp_wake_acquire() };
        if assertion == 0 {
            tracing::warn!("could not prevent sleep during the session");
        }
        WakeLock(assertion)
    }
}

impl Drop for WakeLock {
    fn drop(&mut self) {
        unsafe { ffi::vp_wake_release(self.0) }
    }
}

#[cfg(test)]
mod tests {
    use super::{profile_for, program_id};

    #[test]
    fn names_programs_like_windows_does() {
        for (bundle, name, expected) in [
            ("org.blenderfoundation.blender", "Blender", "blender.exe"),
            ("com.autodesk.Maya.2027", "Maya", "maya.exe"),
            ("com.maxon.zbrush", "ZBrush 2027", "zbrush.exe"),
            (
                "com.adobe.Photoshop",
                "Adobe Photoshop 2027",
                "photoshop.exe",
            ),
            ("com.figma.Desktop", "Figma", "figma.exe"),
            (
                "com.adobe.PremierePro",
                "Adobe Premiere Pro 2027",
                "adobe premiere pro.exe",
            ),
        ] {
            assert_eq!(program_id(bundle, name), expected);
        }
        assert_eq!(profile_for("houdini.exe"), Some("houdini"));
        assert_eq!(profile_for("textedit.exe"), None);
        assert!(program_id("a.b", &"é".repeat(90)).len() <= 80);
    }
}
