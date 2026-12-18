use std::path::PathBuf;
use std::process::Command;

fn find_rc() -> String {
    if let Ok(p) = std::env::var("RC") {
        if !p.trim().is_empty() {
            return p;
        }
    }
    let sdk_rc = r"C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\rc.exe";
    if std::path::Path::new(sdk_rc).exists() {
        return sdk_rc.to_string();
    }
    "rc.exe".to_string()
}

fn main() {
    println!("cargo:rerun-if-changed=app.rc");
    println!("cargo:rerun-if-changed=../LarpSandwich.ico");

    let out_dir = PathBuf::from(std::env::var_os("OUT_DIR").expect("OUT_DIR"));
    let res = out_dir.join("app.res");
    let status = Command::new(find_rc())
        .args(["/nologo", "/fo"])
        .arg(&res)
        .arg("app.rc")
        .status()
        .expect("failed to execute rc.exe");
    assert!(status.success(), "rc.exe failed with status {status}");
    println!("cargo:rustc-link-arg={}", res.display());
}
