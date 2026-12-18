#![windows_subsystem = "windows"]

use std::fs;
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::Command;

const CREATE_NO_WINDOW: u32 = 0x0800_0000;
const LAUNCHER_PS1: &[u8] = include_bytes!("../../LarpSandwich-Launcher.ps1");
const LAUNCHER_ICO: &[u8] = include_bytes!("../../LarpSandwich.ico");

fn sync_embedded(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    if let Ok(existing) = fs::read(path) {
        if existing == bytes {
            return Ok(());
        }
    }
    fs::write(path, bytes)
}

fn main() {
    let Ok(exe) = std::env::current_exe() else {
        return;
    };
    let Some(root) = exe.parent() else {
        return;
    };

    let temp_dir = std::env::temp_dir().join("LarpSandwich-launcher");
    if fs::create_dir_all(&temp_dir).is_err() {
        return;
    }

    let script = temp_dir.join("LarpSandwich-Launcher.ps1");
    let icon = temp_dir.join("LarpSandwich.ico");
    if sync_embedded(&script, LAUNCHER_PS1).is_err() {
        return;
    }
    let _ = sync_embedded(&icon, LAUNCHER_ICO);

    let _ = Command::new("powershell.exe")
        .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File"])
        .arg(&script)
        .env("LARPSANDWICH_ROOT", root)
        .current_dir(root)
        .creation_flags(CREATE_NO_WINDOW)
        .spawn();
}
