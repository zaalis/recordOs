//! How the iPad shows its icons, so that the PC window wears the same colours.

use serde::{Deserialize, Serialize};
use std::path::Path;

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Icons {
    #[default]
    Color,
    Dark,
    Clear,
    Tint,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Look {
    pub icons: Icons,
    /// `#rrggbb`, used by `Tint`.
    pub tint: String,
}

impl Default for Look {
    fn default() -> Self {
        Self {
            icons: Icons::Color,
            tint: "#2f7bff".into(),
        }
    }
}

impl Look {
    /// The tint ends up in a style sheet: nothing but a plain colour goes through.
    pub fn valid(&self) -> bool {
        self.tint.len() == 7
            && self.tint.starts_with('#')
            && self.tint.bytes().skip(1).all(|b| b.is_ascii_hexdigit())
    }
}

pub fn load_from(directory: &Path) -> Look {
    std::fs::read(directory.join("look.json"))
        .ok()
        .and_then(|bytes| serde_json::from_slice::<Look>(&bytes).ok())
        .filter(Look::valid)
        .unwrap_or_default()
}

pub fn save_to(directory: &Path, look: &Look) -> std::io::Result<()> {
    if !look.valid() {
        return Err(std::io::Error::from(std::io::ErrorKind::InvalidInput));
    }
    if load_from(directory) == *look {
        return Ok(());
    }
    std::fs::create_dir_all(directory)?;
    crate::paths::write_atomic(&directory.join("look.json"), &serde_json::to_vec(look)?)
}

pub fn load() -> Look {
    load_from(&crate::paths::data_dir())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keeps_only_plain_colours() {
        let dir = std::env::temp_dir().join(format!("vp-look-test-{}", std::process::id()));
        assert_eq!(load_from(&dir), Look::default());
        let look: Look = serde_json::from_str(r##"{"icons":"tint","tint":"#C9a66b"}"##).unwrap();
        save_to(&dir, &look).unwrap();
        assert_eq!(load_from(&dir), look);
        for tint in ["", "red", "#12345", "#12345g", "#1234567", "url(x)"] {
            let bad = Look {
                tint: tint.into(),
                ..look.clone()
            };
            assert!(save_to(&dir, &bad).is_err());
        }
        assert_eq!(load_from(&dir), look);
        assert!(serde_json::from_str::<Look>(r##"{"icons":"neon","tint":"#000000"}"##).is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn reads_the_message_of_the_ipad() {
        let message = r##"{"t":"look.save","icons":"dark","tint":"#2f7bff"}"##;
        let parsed: crate::protocol::ControlToAgent = serde_json::from_str(message).unwrap();
        assert!(matches!(
            parsed,
            crate::protocol::ControlToAgent::LookSave {
                icons: Icons::Dark,
                ..
            }
        ));
    }
}
