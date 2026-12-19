# Builds the stable larp.exe (portable x86-64-v3, native libopus via clang-cl) and copies it into bin\.
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot 'source')
$env:DXC = 'C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\dxc.exe'
$llvm = 'C:\Program Files\LLVM\bin'
if (Test-Path (Join-Path $llvm 'clang-cl.exe')) { $env:PATH = "$llvm;$env:PATH" }
if (Get-Command clang-cl -ErrorAction SilentlyContinue) { $env:CC = 'clang-cl' } else { Write-Host 'clang-cl not found: pure-Rust Opus will be used' }
$env:RUSTFLAGS = '-C target-cpu=x86-64-v3'
cmd /c "cargo build --release -p larp 2>&1"
if ($LASTEXITCODE -ne 0) { throw "cargo build failed ($LASTEXITCODE)" }
Copy-Item -Force .\target\release\larp.exe ..\bin\larp.exe
Copy-Item -Force .\packaging\shader_tune_table.json ..\bin\shader_tune_table.json
Write-Host "Stable larp.exe copied to bin\larp.exe"
