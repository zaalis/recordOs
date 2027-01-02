//! Record OS for macOS: the desktop app that hosts the agent and its window.

use std::sync::Arc;
use tauri::{Emitter, Manager};
use tauri_plugin_autostart::ManagerExt;
use tauri_plugin_global_shortcut::{GlobalShortcutExt, ShortcutState};
use vp_agent::agent::Agent;
use vp_agent::config::Settings;
use vp_agent::paths::data_dir;
use vp_agent::platform::{apps, permissions};
use vp_agent::profiles;
use vp_agent::store::Permission;

type SharedAgent = Arc<Agent>;

fn json<T: serde::Serialize>(value: T) -> Result<serde_json::Value, String> {
    serde_json::to_value(value).map_err(|error| error.to_string())
}

#[tauri::command]
fn get_status(agent: tauri::State<'_, SharedAgent>) -> Result<serde_json::Value, String> {
    json(agent.status())
}

#[tauri::command]
fn get_settings(agent: tauri::State<'_, SharedAgent>) -> Result<serde_json::Value, String> {
    json(agent.settings())
}

#[tauri::command]
fn save_settings(
    app: tauri::AppHandle,
    agent: tauri::State<'_, SharedAgent>,
    settings: serde_json::Value,
) -> Result<(), String> {
    let settings: Settings = serde_json::from_value(settings).map_err(|error| error.to_string())?;
    let previous = agent.settings();

    // "Open at login" is a separate LaunchAgent (~/Library/LaunchAgents). Only
    // touch it when the user actually toggles it, so an unrelated setting can
    // never fail because the login item is missing or managed elsewhere.
    if previous.advanced.launch_at_login != settings.advanced.launch_at_login {
        let autolaunch = app.autolaunch();
        let enabled = autolaunch.is_enabled().map_err(|error| error.to_string())?;
        if settings.advanced.launch_at_login && !enabled {
            autolaunch.enable().map_err(|error| error.to_string())?;
        } else if !settings.advanced.launch_at_login && enabled {
            autolaunch.disable().map_err(|error| error.to_string())?;
        }
    }
    agent
        .update_settings(settings)
        .map_err(|error| error.to_string())
}

#[tauri::command]
fn get_devices(agent: tauri::State<'_, SharedAgent>) -> Result<serde_json::Value, String> {
    json(agent.devices())
}

#[tauri::command]
fn get_audit(
    agent: tauri::State<'_, SharedAgent>,
    limit: usize,
) -> Result<serde_json::Value, String> {
    json(agent.audit(limit))
}

#[tauri::command]
fn set_service(agent: tauri::State<'_, SharedAgent>, running: bool) -> Result<(), String> {
    if running {
        agent.start_service().map_err(|error| error.to_string())
    } else {
        agent.stop_service();
        Ok(())
    }
}

#[tauri::command]
fn open_connect(
    agent: tauri::State<'_, SharedAgent>,
    refresh: bool,
) -> Result<serde_json::Value, String> {
    json(
        agent
            .open_connect_window(refresh)
            .map_err(|error| error.to_string())?,
    )
}

#[tauri::command]
fn close_connect(agent: tauri::State<'_, SharedAgent>) {
    agent.close_connect_window();
}

#[tauri::command]
fn respond_pairing(agent: tauri::State<'_, SharedAgent>, id: String, approve: bool) -> bool {
    agent.respond_pairing(&id, approve)
}

#[tauri::command]
fn device_action(
    agent: tauri::State<'_, SharedAgent>,
    id: String,
    action: String,
    value: Option<String>,
) -> Result<bool, String> {
    let changed = match action.as_str() {
        "trust" => agent.trust_device(&id),
        "rename" => agent.rename_device(&id, value.as_deref().unwrap_or("iPad")),
        "view" => agent.set_device_permission(&id, Permission::View),
        "control" => agent.set_device_permission(&id, Permission::Control),
        "disconnect" => agent.disconnect_device(&id) > 0,
        "revoke" => agent.revoke_device(&id),
        "forget" => agent.forget_device(&id),
        _ => return Err("Unknown device action".into()),
    };
    Ok(changed)
}

#[tauri::command]
fn emergency_disconnect(agent: tauri::State<'_, SharedAgent>) -> usize {
    agent.disconnect_all()
}

#[tauri::command]
fn unlock_sources(agent: tauri::State<'_, SharedAgent>) {
    agent.unlock_sources();
}

/// Screen Recording and Accessibility state (macOS privacy permissions).
#[tauri::command]
fn get_permissions() -> Result<serde_json::Value, String> {
    json(permissions::status())
}

/// Shows the system prompt when possible, otherwise opens the matching System Settings pane.
#[tauri::command]
fn request_permission(kind: String) -> Result<(), String> {
    let permission =
        permissions::Permission::parse(&kind).ok_or_else(|| "Unknown permission".to_string())?;
    permissions::request(permission);
    Ok(())
}

/// Re-checks a tablet's cable network: macOS needs no firewall change for it.
#[tauri::command]
async fn allow_usb_link(agent: tauri::State<'_, SharedAgent>, id: String) -> Result<(), String> {
    let agent = agent.inner().clone();
    tauri::async_runtime::spawn_blocking(move || agent.allow_usb_link(&id))
        .await
        .map_err(|error| error.to_string())?
        .map_err(|error| error.to_string())
}

#[tauri::command]
fn enable_houdini() -> Result<(), String> {
    use std::fs;
    use std::io::Write;
    let base = std::env::var_os("HOME").ok_or("Dossier personnel introuvable")?;
    let prefs = std::path::PathBuf::from(base).join("Library/Preferences/houdini/22.0");
    if !prefs.is_dir() {
        return Err("Dossier de préférences Houdini 22 introuvable".into());
    }
    let root = prefs.join("vision-pro");
    let scripts = root.join("python3.13libs");
    let packages = prefs.join("packages");
    fs::create_dir_all(&scripts).map_err(|e| e.to_string())?;
    fs::create_dir_all(&packages).map_err(|e| e.to_string())?;
    let package = serde_json::json!({"path": root}).to_string();
    for (path, body) in [
        (
            scripts.join("uiready.py"),
            include_str!("../../../../agent/crates/vp-agent/assets/houdini_keys.py"),
        ),
        (packages.join("vision-pro.json"), package.as_str()),
    ] {
        if fs::read_to_string(&path).as_deref().ok() == Some(body) {
            continue;
        }
        fs::File::create_new(path)
            .and_then(|mut file| file.write_all(body.as_bytes()))
            .map_err(|e| e.to_string())?;
    }
    Ok(())
}

#[tauri::command]
fn shortcut_snapshot(app: String) -> Option<serde_json::Value> {
    let name = match app.as_str() {
        "blender" => "blender-keys.json",
        "houdini" => "houdini-keys.json",
        _ => return None,
    };
    let path = vp_agent::bridge::directory().join(name);
    let meta = path.metadata().ok()?;
    if meta.len() > 8192 || meta.modified().ok()?.elapsed().ok()?.as_secs() > 30 {
        return None;
    }
    serde_json::from_slice(&std::fs::read(path).ok()?).ok()
}

#[tauri::command]
fn get_ring() -> Result<serde_json::Value, String> {
    json(vp_agent::ring::load())
}

#[tauri::command]
fn get_look() -> Result<serde_json::Value, String> {
    json(vp_agent::look::load())
}

#[tauri::command]
fn set_ring(
    items: std::collections::BTreeMap<String, vp_agent::ring::Shortcut>,
) -> Result<serde_json::Value, String> {
    json(vp_agent::ring::edit(items).map_err(|error| error.to_string())?)
}

fn text_error(error: impl std::fmt::Display) -> String {
    error.to_string()
}

/// Files, icons and system dialogs must not hold up the window.
async fn aside<T: Send + 'static>(
    work: impl FnOnce() -> Result<T, String> + Send + 'static,
) -> Result<T, String> {
    tauri::async_runtime::spawn_blocking(work)
        .await
        .map_err(text_error)?
}

/// macOS panels are application-modal: they need no owner window.
fn owner(_window: &tauri::WebviewWindow) -> isize {
    0
}

/// Punctuation keys as they are printed on this keyboard (`;` in France is not `;` elsewhere).
#[tauri::command]
fn key_names() -> std::collections::BTreeMap<u16, String> {
    (186..=226)
        .filter_map(|code| Some((code, vp_agent::platform::system::key_name(code)?)))
        .collect()
}

#[tauri::command]
fn get_profiles() -> Vec<profiles::Profile> {
    profiles::load()
}

/// The programs found on this PC, without their icons.
#[tauri::command]
async fn list_apps() -> Result<Vec<apps::App>, String> {
    aside(|| Ok(apps::list())).await
}

#[tauri::command]
async fn app_icon(path: String) -> Result<Option<apps::Icon>, String> {
    aside(|| Ok(apps::icon(path))).await
}

#[tauri::command]
async fn choose_app(window: tauri::WebviewWindow) -> Result<Option<apps::App>, String> {
    let owner = owner(&window);
    aside(move || Ok(apps::ask_program(owner))).await
}

#[tauri::command]
async fn add_profile(name: String, exe: String, path: String) -> Result<profiles::Profile, String> {
    aside(move || {
        let (icon, tint) = match apps::icon(path) {
            Some(icon) => (Some(icon.png), icon.tint),
            None => (None, profiles::tint_of(&[])),
        };
        profiles::create(&data_dir(), &name, &exe, &tint, icon).map_err(text_error)
    })
    .await
}

#[tauri::command]
fn rename_profile(id: String, name: String) -> Result<(), String> {
    profiles::rename(&data_dir(), &id, &name).map_err(text_error)
}

#[tauri::command]
fn remove_profile(id: String) -> Result<(), String> {
    profiles::remove(&data_dir(), &id).map_err(text_error)
}

/// Saves a ring where the user chooses. `false` when they change their mind.
#[tauri::command]
async fn export_profile(window: tauri::WebviewWindow, id: String) -> Result<bool, String> {
    let owner = owner(&window);
    aside(move || {
        let package = profiles::export(&data_dir(), &id).map_err(text_error)?;
        let bytes = serde_json::to_vec_pretty(&package).map_err(text_error)?;
        let Some(path) = apps::ask_save(owner, package.file_name()) else {
            return Ok(false);
        };
        std::fs::write(path, bytes).map_err(text_error)?;
        Ok(true)
    })
    .await
}

/// What a file holds: the ring without its harmful shortcuts, those shortcuts, and what it would
/// replace. Nothing is installed yet.
fn read_ring(path: &std::path::Path) -> Result<serde_json::Value, String> {
    if path.metadata().map_err(text_error)?.len() > profiles::MAX_FILE {
        return Err("Ce fichier n’est pas une roue Record OS.".into());
    }
    let bytes = std::fs::read(path).map_err(text_error)?;
    let mut package = profiles::Package::parse(&bytes).map_err(text_error)?;
    let blocked = package.make_safe();
    let replaces = profiles::replaced_by(&data_dir(), &package);
    Ok(serde_json::json!({ "package": package, "blocked": blocked, "replaces": replaces }))
}

#[tauri::command]
async fn open_profile(window: tauri::WebviewWindow) -> Result<Option<serde_json::Value>, String> {
    let owner = owner(&window);
    aside(move || {
        apps::ask_ring(owner)
            .map(|path| read_ring(&path))
            .transpose()
    })
    .await
}

/// The ring file that was double-clicked, until the window asks for it.
#[derive(Default)]
struct Opened(std::sync::Mutex<Option<std::path::PathBuf>>);

impl Opened {
    fn take_from(&self, arguments: &[String], folder: &std::path::Path) -> bool {
        let file = arguments.iter().skip(1).map(|a| folder.join(a)).find(|p| {
            p.extension()
                .is_some_and(|e| e.eq_ignore_ascii_case(profiles::EXTENSION))
        });
        let found = file.is_some();
        if let (Some(file), Ok(mut slot)) = (file, self.0.lock()) {
            *slot = Some(file);
        }
        found
    }
}

#[tauri::command]
async fn opened_profile(
    opened: tauri::State<'_, Opened>,
) -> Result<Option<serde_json::Value>, String> {
    let path = opened.0.lock().map_err(text_error)?.take();
    aside(move || path.map(|path| read_ring(&path)).transpose()).await
}

#[tauri::command]
fn import_profile(package: profiles::Package) -> Result<String, String> {
    profiles::import(&data_dir(), package).map_err(text_error)
}

/// The installed app has no console: its log goes to `logs` in the data folder, one file a day,
/// five days kept, so that a cut can be explained afterwards.
fn start_log() {
    let filter = tracing_subscriber::EnvFilter::try_from_default_env()
        .unwrap_or_else(|_| "info,str0m=warn".into());
    let builder = tracing_subscriber::fmt().with_env_filter(filter);
    let file = vp_agent::paths::ensure_data_dir().ok().and_then(|dir| {
        tracing_appender::rolling::Builder::new()
            .rotation(tracing_appender::rolling::Rotation::DAILY)
            .filename_prefix("vision-pro")
            .filename_suffix("log")
            .max_log_files(5)
            .build(dir.join("logs"))
            .ok()
    });
    match file {
        Some(file) => builder.with_ansi(false).with_writer(file).init(),
        None => builder.init(),
    }
}

fn show(app: &tauri::AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.show();
        let _ = window.unminimize();
        let _ = window.set_focus();
    }
}

fn main() {
    start_log();

    let opened = Opened::default();
    opened.take_from(
        &std::env::args_os()
            .map(|a| a.to_string_lossy().into_owned())
            .collect::<Vec<_>>(),
        &std::env::current_dir().unwrap_or_default(),
    );

    let app = tauri::Builder::default()
        .manage(opened)
        // The service owns a fixed LAN port. Letting a second desktop process
        // start would leave that window alive but without a reconnectable
        // service when the first process exits.
        .plugin(tauri_plugin_single_instance::init(
            |app, arguments, folder| {
                if app
                    .state::<Opened>()
                    .take_from(&arguments, std::path::Path::new(&folder))
                {
                    let _ = app.emit("ring-file", ());
                }
                show(app);
            },
        ))
        .plugin(tauri_plugin_autostart::init(
            tauri_plugin_autostart::MacosLauncher::LaunchAgent,
            None,
        ))
        .plugin(tauri_plugin_global_shortcut::Builder::new().build())
        .setup(|app| {
            let agent = Arc::new(Agent::new(vp_agent::platform::media_engine())?);
            if agent.settings().advanced.start_service_on_launch {
                if let Err(error) = agent.start_service() {
                    eprintln!("Record OS service did not start: {error}");
                }
            }
            let mut events = agent.subscribe();
            let handle = app.handle().clone();
            tauri::async_runtime::spawn(async move {
                while let Ok(event) = events.recv().await {
                    let _ = handle.emit("agent-event", event);
                }
            });
            let emergency_agent = agent.clone();
            let emergency_shortcut = agent.settings().security.emergency_shortcut;
            // ⌘⌥⇧⌫ by default. A shortcut already taken by another app must not
            // prevent Record OS from starting: the Disconnect button still works.
            if let Err(error) = app.global_shortcut().on_shortcut(
                emergency_shortcut.as_str(),
                move |handle, _shortcut, event| {
                    if event.state == ShortcutState::Pressed {
                        let disconnected = emergency_agent.disconnect_all();
                        let _ = handle.emit("emergency-disconnect", disconnected);
                    }
                },
            ) {
                eprintln!("Record OS emergency shortcut {emergency_shortcut} unavailable: {error}");
            }
            app.manage(agent);
            Ok(())
        })
        // Like other Mac utilities, closing the window keeps the service available:
        // the Dock icon reopens it and ⌘Q quits.
        .on_window_event(|window, event| {
            if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                if window.label() == "main" {
                    api.prevent_close();
                    let _ = window.hide();
                }
            }
        })
        .invoke_handler(tauri::generate_handler![
            get_status,
            get_settings,
            save_settings,
            get_devices,
            get_audit,
            set_service,
            open_connect,
            close_connect,
            respond_pairing,
            device_action,
            emergency_disconnect,
            unlock_sources,
            get_permissions,
            request_permission,
            allow_usb_link,
            shortcut_snapshot,
            enable_houdini,
            get_ring,
            set_ring,
            get_look,
            key_names,
            get_profiles,
            list_apps,
            app_icon,
            choose_app,
            add_profile,
            rename_profile,
            remove_profile,
            export_profile,
            open_profile,
            opened_profile,
            import_profile,
        ])
        .build(tauri::generate_context!())
        .expect("failed to build Record OS");

    app.run(|handle, event| match event {
        // A ring file double-clicked in the Finder arrives as an event, not as an argument.
        tauri::RunEvent::Opened { urls } => {
            let files: Vec<String> = std::iter::once(String::new())
                .chain(
                    urls.iter()
                        .filter_map(|url| url.to_file_path().ok())
                        .map(|path| path.to_string_lossy().into_owned()),
                )
                .collect();
            if handle
                .state::<Opened>()
                .take_from(&files, std::path::Path::new("/"))
            {
                let _ = handle.emit("ring-file", ());
                show(handle);
            }
        }
        tauri::RunEvent::Reopen { .. } => show(handle),
        tauri::RunEvent::Exit => handle.state::<SharedAgent>().shutdown(),
        _ => {}
    });
}
