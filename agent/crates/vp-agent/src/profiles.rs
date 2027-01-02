//! Rings for the applications the user adds on this PC, and the files that share a ring.
//!
//! A profile only says which program it is for and what it looks like. Its shortcuts live in the
//! ring document (`ring.rs`) like any other seat, so both sides edit them and stay in step:
//! `<id>.main.<seat>` for the first circle, `<id>.f<seat>.<seat>` for the folder opened by a seat.

use crate::ring::{self, Shortcut};
use anyhow::{bail, ensure, Context};
use base64::Engine;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::path::Path;

const MAX_PROFILES: usize = 40;
const MAX_NAME: usize = 40;
const MAX_EXE: usize = 80;
/// Base64 characters of an icon.
const MAX_ICON: usize = 32 * 1024;
const SEATS: usize = 8;
const FOLDER: &str = "folder";
const FORMAT: &str = "record-os-ring";
const VERSION: u32 = 1;
pub const EXTENSION: &str = "recordring";
pub const MAX_FILE: u64 = 256 * 1024;
/// Applications with a ring of their own.
const BUILT_IN: [(&str, &str); 5] = [
    ("blender", "Blender"),
    ("houdini", "Houdini"),
    ("maya", "Maya"),
    ("zbrush", "ZBrush"),
    ("photoshop", "Photoshop"),
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Profile {
    /// `x` and eight hexadecimal digits: never the name of a built-in application.
    pub id: String,
    pub name: String,
    /// Lower-case file name of the program, e.g. `figma.exe`. Empty for a ring made on the iPad,
    /// which belongs to no program.
    pub exe: String,
    /// `#rrggbb`, taken from the icon.
    pub tint: String,
    /// PNG, base64.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub icon: Option<String>,
}

fn good_name(name: &str) -> bool {
    !name.trim().is_empty()
        && name.chars().count() <= MAX_NAME
        && !name.chars().any(char::is_control)
}

fn good_exe(exe: &str) -> bool {
    exe.len() > 4
        && exe.len() <= MAX_EXE
        && exe.ends_with(".exe")
        && exe == exe.to_lowercase()
        && !exe
            .chars()
            .any(|c| c.is_control() || r#"\/:*?"<>|"#.contains(c))
}

fn good_tint(tint: &str) -> bool {
    tint.len() == 7 && tint.starts_with('#') && tint.bytes().skip(1).all(|b| b.is_ascii_hexdigit())
}

/// A small PNG that really decodes: it is shown here and sent to the iPad.
fn good_icon(icon: &str) -> bool {
    if icon.len() > MAX_ICON {
        return false;
    }
    let Ok(bytes) = base64::engine::general_purpose::STANDARD.decode(icon) else {
        return false;
    };
    let Ok(mut reader) = png::Decoder::new(bytes.as_slice()).read_info() else {
        return false;
    };
    let (width, height) = (reader.info().width, reader.info().height);
    if !(1..=256).contains(&width) || !(1..=256).contains(&height) {
        return false;
    }
    let mut pixels = vec![0; reader.output_buffer_size()];
    reader.next_frame(&mut pixels).is_ok()
}

impl Profile {
    fn valid(&self) -> bool {
        self.id.len() == 9
            && self.id.starts_with('x')
            && self.id.bytes().skip(1).all(|b| b.is_ascii_hexdigit())
            && good_name(&self.name)
            && (self.exe.is_empty() || good_exe(&self.exe))
            && good_tint(&self.tint)
            && self.icon.as_deref().is_none_or(good_icon)
    }
}

fn file(directory: &Path) -> std::path::PathBuf {
    directory.join("profiles.json")
}

/// Changes whenever the profiles do.
pub fn stamp() -> Option<std::time::SystemTime> {
    std::fs::metadata(file(&crate::paths::data_dir()))
        .and_then(|meta| meta.modified())
        .ok()
}

pub fn load() -> Vec<Profile> {
    load_from(&crate::paths::data_dir())
}

pub fn load_from(directory: &Path) -> Vec<Profile> {
    let mut list = std::fs::read(file(directory))
        .ok()
        .and_then(|bytes| serde_json::from_slice::<Vec<Profile>>(&bytes).ok())
        .unwrap_or_default();
    list.retain(Profile::valid);
    list.truncate(MAX_PROFILES);
    list
}

static WRITING: parking_lot::Mutex<()> = parking_lot::Mutex::new(());

fn save_to(directory: &Path, list: &[Profile]) -> std::io::Result<()> {
    std::fs::create_dir_all(directory)?;
    crate::paths::write_atomic(&file(directory), &serde_json::to_vec(list)?)
}

fn new_id(list: &[Profile]) -> String {
    loop {
        let id: String = std::iter::once("x".to_string())
            .chain(
                crate::util::random_bytes::<4>()
                    .iter()
                    .map(|byte| format!("{byte:02x}")),
            )
            .collect();
        if !list.iter().any(|p| p.id == id) {
            return id;
        }
    }
}

/// What nearly every Windows program understands: a new ring is useful at once.
fn starter() -> BTreeMap<String, Shortcut> {
    [
        ("Copier", vec![17, 67]),
        ("Coller", vec![17, 86]),
        ("Rétablir", vec![17, 89]),
        ("Enregistrer", vec![17, 83]),
        ("Rechercher", vec![17, 70]),
        ("Tout", vec![17, 65]),
        ("Annuler", vec![17, 90]),
        ("Couper", vec![17, 88]),
    ]
    .into_iter()
    .enumerate()
    .map(|(seat, (label, keys))| {
        let shortcut = Shortcut {
            label: label.into(),
            keys,
            source: None,
        };
        (format!("main.{seat}"), shortcut)
    })
    .collect()
}

/// Adds the ring of a program. `icon` is its picture, `tint` the colour read from it.
pub fn create(
    directory: &Path,
    name: &str,
    exe: &str,
    tint: &str,
    icon: Option<String>,
) -> anyhow::Result<Profile> {
    let exe = exe.to_lowercase();
    ensure!(
        crate::platform::system::profile_for(&exe).is_none(),
        "Cette application a déjà sa roue."
    );
    let _writing = WRITING.lock();
    let mut list = load_from(directory);
    ensure!(
        !list.iter().any(|p| p.exe == exe),
        "Cette application a déjà sa roue."
    );
    ensure!(list.len() < MAX_PROFILES, "Quarante applications au plus.");
    let profile = Profile {
        id: new_id(&list),
        name: crate::util::sanitize_name(name, MAX_NAME),
        exe,
        tint: tint.into(),
        icon,
    };
    ensure!(profile.valid(), "Application non reconnue.");
    place(directory, &profile.id, starter())?;
    list.push(profile.clone());
    save_to(directory, &list)?;
    Ok(profile)
}

/// A ring made or changed on the iPad. Its shortcuts came with the ring document.
pub fn adopt(directory: &Path, mut profile: Profile) -> anyhow::Result<()> {
    ensure!(profile.valid(), "Profil invalide.");
    let _writing = WRITING.lock();
    let mut list = load_from(directory);
    // A program keeps the ring it already has here: this one then belongs to none.
    if crate::platform::system::profile_for(&profile.exe).is_some()
        || list
            .iter()
            .any(|p| p.id != profile.id && p.exe == profile.exe)
    {
        profile.exe.clear();
    }
    match list.iter_mut().find(|p| p.id == profile.id) {
        Some(known) if *known == profile => return Ok(()),
        Some(known) => *known = profile,
        None => {
            ensure!(list.len() < MAX_PROFILES, "Quarante applications au plus.");
            list.push(profile);
        }
    }
    save_to(directory, &list)?;
    Ok(())
}

pub fn rename(directory: &Path, id: &str, name: &str) -> anyhow::Result<()> {
    let name = name.trim();
    ensure!(good_name(name), "Nom invalide.");
    let _writing = WRITING.lock();
    let mut list = load_from(directory);
    let profile = list
        .iter_mut()
        .find(|p| p.id == id)
        .context("Profil introuvable.")?;
    profile.name = name.into();
    save_to(directory, &list)?;
    Ok(())
}

pub fn remove(directory: &Path, id: &str) -> anyhow::Result<()> {
    let _writing = WRITING.lock();
    let mut list = load_from(directory);
    let before = list.len();
    list.retain(|p| p.id != id);
    ensure!(list.len() < before, "Profil introuvable.");
    save_to(directory, &list)?;
    place(directory, id, BTreeMap::new())
}

/// Replaces every shortcut of one application (`owner`: a profile, or a built-in application).
fn place(directory: &Path, owner: &str, items: BTreeMap<String, Shortcut>) -> anyhow::Result<()> {
    let prefix = format!("{owner}.");
    ring::change(directory, |ring| {
        ring.retain(|id, _| !id.starts_with(&prefix));
        ring.extend(
            items
                .into_iter()
                .map(|(id, item)| (format!("{prefix}{id}"), item)),
        );
    })
    .map(|_| ())
    .context("Trop de raccourcis enregistrés.")
}

/// A ring in a file, to give to someone else.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Package {
    pub format: String,
    pub version: u32,
    /// `figma.exe`, the name of a built-in application, or nothing for a ring of no program.
    pub app: String,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tint: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub icon: Option<String>,
    /// Seats without their owner: `main.0`, `f3.1`, or `object.2` for a built-in application.
    pub items: BTreeMap<String, Shortcut>,
}

fn built_in(app: &str) -> Option<&'static str> {
    BUILT_IN
        .iter()
        .find(|(id, _)| *id == app)
        .map(|(_, name)| *name)
}

fn digit(text: &str) -> Option<usize> {
    let seat: usize = text.parse().ok()?;
    (text.len() == 1 && seat < SEATS).then_some(seat)
}

/// `main.<seat>`, or `f<seat>.<seat>`; folders do not nest.
fn own_seat(id: &str, item: &Shortcut) -> bool {
    let Some((page, seat)) = id.split_once('.') else {
        return false;
    };
    let folder = page.strip_prefix('f').and_then(digit).is_some();
    digit(seat).is_some()
        && match item.source.as_deref() {
            None => page == "main" || folder,
            Some(FOLDER) => page == "main",
            Some(_) => false,
        }
}

impl Package {
    /// Read from a file that someone else wrote: nothing is taken on trust.
    pub fn parse(bytes: &[u8]) -> anyhow::Result<Package> {
        #[derive(Deserialize)]
        struct Header {
            format: String,
            version: u32,
        }
        const FOREIGN: &str = "Ce fichier n’est pas une roue Record OS.";
        ensure!(bytes.len() as u64 <= MAX_FILE, FOREIGN);
        let header: Header = serde_json::from_slice(bytes).context(FOREIGN)?;
        ensure!(header.format == FORMAT, FOREIGN);
        ensure!(
            header.version == VERSION,
            "Cette roue vient d’une version plus récente de Record OS."
        );
        let package: Package = serde_json::from_slice(bytes).context("Fichier abîmé.")?;
        package.check()?;
        Ok(package)
    }

    fn check(&self) -> anyhow::Result<()> {
        let app = self.app.as_str();
        let own = built_in(app).is_none();
        let sound = self.format == FORMAT
            && self.version == VERSION
            && good_name(&self.name)
            && self.items.iter().all(|(id, item)| {
                item.valid()
                    && if own {
                        own_seat(id, item)
                    } else {
                        ring::plain(id, b"") && id.contains('.')
                    }
            })
            && (!own
                || (app.is_empty() || good_exe(app))
                    && crate::platform::system::profile_for(app).is_none()
                    && self.tint.as_deref().is_some_and(good_tint)
                    && self.icon.as_deref().is_none_or(good_icon));
        if !sound {
            bail!("Fichier abîmé.");
        }
        Ok(())
    }

    /// Takes out what could harm this PC and returns it, to be shown to the user.
    pub fn make_safe(&mut self) -> Vec<Shortcut> {
        let mut blocked = vec![];
        self.items.retain(|_, item| {
            let harmful = ring::harmful(&item.keys);
            if harmful {
                blocked.push(item.clone());
            }
            !harmful
        });
        blocked
    }

    /// The ring this one takes the place of: the one of the same program, or of the same name when
    /// it belongs to none.
    fn position(&self, list: &[Profile]) -> Option<usize> {
        list.iter()
            .position(|p| p.exe == self.app && (!self.app.is_empty() || p.name == self.name.trim()))
    }

    pub fn file_name(&self) -> String {
        let name: String = self
            .name
            .chars()
            .map(|c| if r#"\/:*?"<>|"#.contains(c) { '-' } else { c })
            .collect();
        format!("{}.{EXTENSION}", name.trim_end_matches(['.', ' ']))
    }
}

/// The ring of a profile, or the changes made to the ring of a built-in application.
pub fn export(directory: &Path, owner: &str) -> anyhow::Result<Package> {
    let profile = load_from(directory).into_iter().find(|p| p.id == owner);
    let prefix = format!("{owner}.");
    let all: BTreeMap<String, Shortcut> = ring::load_from(directory)
        .items
        .into_iter()
        .filter_map(|(id, item)| Some((id.strip_prefix(&prefix)?.to_string(), item)))
        .collect();
    let package = match (profile, built_in(owner)) {
        (Some(p), _) => {
            // A folder that was replaced by a shortcut leaves nothing behind.
            let items = all
                .iter()
                .filter(|(id, item)| {
                    own_seat(id, item)
                        && match id.strip_prefix('f') {
                            Some(rest) => all
                                .get(&format!("main.{}", &rest[..1]))
                                .is_some_and(|seat| seat.source.as_deref() == Some(FOLDER)),
                            None => true,
                        }
                })
                .map(|(id, item)| (id.clone(), item.clone()))
                .collect();
            Package {
                format: FORMAT.into(),
                version: VERSION,
                app: p.exe,
                name: p.name,
                tint: Some(p.tint),
                icon: p.icon,
                items,
            }
        }
        (None, Some(name)) => Package {
            format: FORMAT.into(),
            version: VERSION,
            app: owner.into(),
            name: name.into(),
            tint: None,
            icon: None,
            items: all,
        },
        _ => bail!("Profil introuvable."),
    };
    package.check()?;
    Ok(package)
}

/// The profile or built-in application whose shortcuts an import would replace.
pub fn replaced_by(directory: &Path, package: &Package) -> Option<String> {
    if built_in(&package.app).is_some() {
        let prefix = format!("{}.", package.app);
        return ring::load_from(directory)
            .items
            .keys()
            .any(|id| id.starts_with(&prefix))
            .then(|| package.name.clone());
    }
    let list = load_from(directory);
    package.position(&list).map(|at| list[at].name.clone())
}

/// Installs a shared ring and returns its owner. The program keeps one ring: the new one.
pub fn import(directory: &Path, mut package: Package) -> anyhow::Result<String> {
    package.check()?;
    package.make_safe();
    if built_in(&package.app).is_some() {
        place(directory, &package.app, package.items)?;
        return Ok(package.app);
    }
    let _writing = WRITING.lock();
    let mut list = load_from(directory);
    let known = package.position(&list);
    ensure!(
        known.is_some() || list.len() < MAX_PROFILES,
        "Quarante applications au plus."
    );
    let profile = Profile {
        id: known.map_or_else(|| new_id(&list), |at| list[at].id.clone()),
        name: package.name.trim().into(),
        exe: package.app,
        tint: package.tint.unwrap_or_default(),
        icon: package.icon,
    };
    let id = profile.id.clone();
    place(directory, &id, package.items)?;
    match known {
        Some(at) => list[at] = profile,
        None => list.push(profile),
    }
    save_to(directory, &list)?;
    Ok(id)
}

/// The colour that stands out in an icon, dark enough for white symbols on top of it.
/// `pixels` are RGBA, not premultiplied.
pub fn tint_of(pixels: &[u8]) -> String {
    const BINS: usize = 24;
    let mut bins = [[0f64; 4]; BINS];
    let (mut opaque, mut coloured) = (0f64, 0f64);
    for p in pixels.chunks_exact(4) {
        let [r, g, b, a] = [p[0], p[1], p[2], p[3]].map(|v| f64::from(v) / 255.0);
        let (high, low) = (r.max(g).max(b), r.min(g).min(b));
        let chroma = high - low;
        opaque += a;
        if a < 0.5 || chroma < 0.12 {
            continue;
        }
        let sector = if high == r {
            ((g - b) / chroma).rem_euclid(6.0)
        } else if high == g {
            (b - r) / chroma + 2.0
        } else {
            (r - g) / chroma + 4.0
        };
        let bin = &mut bins[(sector / 6.0 * BINS as f64) as usize % BINS];
        // A vivid pixel says more about the brand than a dull one.
        let weight = a * chroma * chroma;
        coloured += a;
        for (sum, value) in bin
            .iter_mut()
            .zip([r * weight, g * weight, b * weight, weight])
        {
            *sum += value;
        }
    }
    // Neighbouring hues are one colour to the eye.
    let around = |at: usize| -> [f64; 4] {
        let mut sum = [0f64; 4];
        for bin in [at + BINS - 1, at, at + 1] {
            for (total, value) in sum.iter_mut().zip(bins[bin % BINS]) {
                *total += value;
            }
        }
        sum
    };
    let best = (0..BINS)
        .map(around)
        .max_by(|a, b| a[3].total_cmp(&b[3]))
        .unwrap_or_default();
    let mut rgb = if coloured < opaque * 0.04 || best[3] <= 0.0 {
        // A black, white or grey icon.
        [0.33, 0.33, 0.36]
    } else {
        [best[0] / best[3], best[1] / best[3], best[2] / best[3]]
    };
    let linear = |v: f64| {
        if v <= 0.04045 {
            v / 12.92
        } else {
            ((v + 0.055) / 1.055).powf(2.4)
        }
    };
    // White on the colour keeps a contrast of 3 to 1.
    while 1.05
        / (0.2126 * linear(rgb[0]) + 0.7152 * linear(rgb[1]) + 0.0722 * linear(rgb[2]) + 0.05)
        < 3.0
    {
        rgb = rgb.map(|v| v * 0.97);
    }
    let [r, g, b] = rgb.map(|v| (v * 255.0).round() as u8);
    format!("#{r:02x}{g:02x}{b:02x}")
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Folder(std::path::PathBuf);
    impl Folder {
        fn new(name: &str) -> Folder {
            let path =
                std::env::temp_dir().join(format!("vp-profiles-{name}-{}", std::process::id()));
            let _ = std::fs::remove_dir_all(&path);
            Folder(path)
        }
    }
    impl Drop for Folder {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    fn picture() -> String {
        let mut bytes = vec![];
        let mut encoder = png::Encoder::new(&mut bytes, 2, 2);
        encoder.set_color(png::ColorType::Rgba);
        encoder
            .write_header()
            .unwrap()
            .write_image_data(&[200; 16])
            .unwrap();
        base64::engine::general_purpose::STANDARD.encode(bytes)
    }

    fn seat(label: &str, source: Option<&str>) -> Shortcut {
        Shortcut {
            label: label.into(),
            keys: if source.is_some() {
                vec![]
            } else {
                vec![17, 75]
            },
            source: source.map(Into::into),
        }
    }

    #[test]
    fn a_ring_travels_from_one_pc_to_another() {
        let (here, there) = (Folder::new("here"), Folder::new("there"));
        let made = create(&here.0, "Figma", "Figma.exe", "#a259ff", Some(picture())).unwrap();
        assert_eq!(made.exe, "figma.exe");
        assert_eq!(ring::load_from(&here.0).items.len(), 8);
        assert!(create(&here.0, "Figma", "figma.exe", "#a259ff", None).is_err());
        assert!(create(&here.0, "Blender", "blender.exe", "#a259ff", None).is_err());

        ring::change(&here.0, |items| {
            items.insert(format!("{}.main.2", made.id), seat("Vue", Some("folder")));
            items.insert(format!("{}.f2.0", made.id), seat("Zoom", None));
            // Left over from a folder that is no longer there.
            items.insert(format!("{}.f5.0", made.id), seat("Perdu", None));
            items.insert("maya.object.2".into(), seat("Autre", None));
        })
        .unwrap();
        let package = export(&here.0, &made.id).unwrap();
        assert_eq!(package.items.len(), 9);
        assert!(!package.items.contains_key("f5.0"));

        let file = serde_json::to_vec(&package).unwrap();
        let read = Package::parse(&file).unwrap();
        assert_eq!(read, package);
        assert_eq!(replaced_by(&there.0, &read), None);
        let id = import(&there.0, read.clone()).unwrap();
        assert_eq!(export(&there.0, &id).unwrap(), package);

        // Importing again replaces the ring instead of adding a second one.
        assert_eq!(replaced_by(&there.0, &read).as_deref(), Some("Figma"));
        assert_eq!(import(&there.0, read).unwrap(), id);
        assert_eq!(load_from(&there.0).len(), 1);

        rename(&there.0, &id, "Figma perso").unwrap();
        assert_eq!(load_from(&there.0)[0].name, "Figma perso");
        remove(&there.0, &id).unwrap();
        assert!(load_from(&there.0).is_empty());
        assert!(ring::load_from(&there.0).items.is_empty());
    }

    #[test]
    fn the_changes_to_a_built_in_application_can_be_shared_too() {
        let (here, there) = (Folder::new("base"), Folder::new("base-there"));
        ring::change(&here.0, |items| {
            items.insert(
                "maya.object.2".into(),
                seat("Vue", Some("menu:maya.display")),
            );
        })
        .unwrap();
        ring::change(&there.0, |items| {
            items.insert("maya.object.5".into(), seat("Ancien", None));
            items.insert("blender.object.5".into(), seat("Gardé", None));
        })
        .unwrap();
        let package = export(&here.0, "maya").unwrap();
        assert_eq!(replaced_by(&there.0, &package).as_deref(), Some("Maya"));
        assert_eq!(import(&there.0, package).unwrap(), "maya");
        let items = ring::load_from(&there.0).items;
        assert_eq!(
            items.keys().collect::<Vec<_>>(),
            ["blender.object.5", "maya.object.2"]
        );
    }

    #[test]
    fn refuses_files_that_are_not_sound() {
        let here = Folder::new("bad");
        let made = create(&here.0, "Figma", "figma.exe", "#a259ff", Some(picture())).unwrap();
        let good = export(&here.0, &made.id).unwrap();
        let broken = |change: &dyn Fn(&mut Package)| {
            let mut package = good.clone();
            change(&mut package);
            Package::parse(&serde_json::to_vec(&package).unwrap()).is_err()
        };
        assert!(!broken(&|_| {}));
        assert!(broken(&|p| p.format = "other".into()));
        assert!(broken(&|p| p.version = 2));
        assert!(broken(&|p| p.app = "..\\figma.exe".into()));
        assert!(broken(&|p| p.app = "blender.exe".into()));
        assert!(broken(&|p| p.name = "a\nb".into()));
        assert!(broken(&|p| p.tint = Some("url(x)".into())));
        assert!(broken(&|p| p.icon = Some("AAAA".into())));
        for id in ["main.8", "main", "f9.0", "g1.0", "f1.x", "main.+1"] {
            assert!(
                broken(&|p| {
                    p.items.insert(id.into(), seat("Test", None));
                }),
                "{id}"
            );
        }
        assert!(broken(&|p| {
            p.items.insert("f1.0".into(), seat("Test", Some("folder")));
        }));
        assert!(broken(&|p| {
            p.items
                .insert("main.0".into(), seat("Test", Some("menu:x")));
        }));
        assert!(Package::parse(b"not json").is_err());
    }

    #[test]
    fn a_shared_ring_never_brings_a_harmful_shortcut() {
        let here = Folder::new("harm");
        let made = create(&here.0, "Figma", "figma.exe", "#a259ff", None).unwrap();
        let mut package = export(&here.0, &made.id).unwrap();
        let close = Shortcut {
            label: "Enregistrer".into(),
            keys: vec![18, 115],
            source: None,
        };
        package.items.insert("main.3".into(), close.clone());
        let mut read = Package::parse(&serde_json::to_vec(&package).unwrap()).unwrap();
        // Even when the window forgets to ask.
        let id = import(&here.0, read.clone()).unwrap();
        let items = ring::load_from(&here.0).items;
        assert!(!items.contains_key(&format!("{id}.main.3")));
        assert_eq!(items.len(), 7);
        assert_eq!(read.make_safe(), [close]);
        assert!(read.make_safe().is_empty());
    }

    #[test]
    fn takes_the_rings_made_on_the_ipad() {
        let here = Folder::new("ipad");
        let made = create(&here.0, "Figma", "figma.exe", "#a259ff", None).unwrap();
        let mut white = Profile {
            id: "x0a1b2c3d".into(),
            name: "Ma roue".into(),
            exe: String::new(),
            tint: "#ffffff".into(),
            icon: None,
        };
        adopt(&here.0, white.clone()).unwrap();
        white.name = "Dessin".into();
        adopt(&here.0, white.clone()).unwrap();
        assert_eq!(load_from(&here.0), [made.clone(), white.clone()]);

        // Figma keeps the ring it has here.
        let other = Profile {
            id: "x00000001".into(),
            exe: "figma.exe".into(),
            ..white.clone()
        };
        adopt(&here.0, other).unwrap();
        assert_eq!(load_from(&here.0)[2].exe, "");
        white.name = "a\nb".into();
        assert!(adopt(&here.0, white).is_err());

        // It travels in a file too, and comes back in its place.
        ring::change(&here.0, |items| {
            items.insert("x0a1b2c3d.main.0".into(), seat("Zoom", None));
        })
        .unwrap();
        let package = export(&here.0, "x0a1b2c3d").unwrap();
        assert_eq!(package.app, "");
        assert_eq!(replaced_by(&here.0, &package).as_deref(), Some("Dessin"));
        assert_eq!(import(&here.0, package).unwrap(), "x0a1b2c3d");
        assert_eq!(load_from(&here.0).len(), 3);
    }

    #[test]
    fn the_colour_comes_from_the_icon() {
        let channel = |tint: &str, at: usize| u8::from_str_radix(&tint[at..at + 2], 16).unwrap();
        // Mostly white with a red mark: red.
        let mut pixels = vec![255u8; 4 * 90];
        pixels.extend([230, 20, 30, 255].repeat(10));
        let red = tint_of(&pixels);
        assert!(channel(&red, 1) > 200 && channel(&red, 3) < 60, "{red}");
        // Pale yellow is darkened so that white stays readable.
        let yellow = tint_of(&[255, 230, 40, 255].repeat(20));
        assert!(channel(&yellow, 1) < 190, "{yellow}");
        // No colour at all, or nothing visible.
        assert_eq!(tint_of(&[0, 0, 0, 255].repeat(20)), "#54545c");
        assert_eq!(tint_of(&[255, 0, 0, 0].repeat(20)), "#54545c");
        assert_eq!(tint_of(&[]), "#54545c");
    }
}
