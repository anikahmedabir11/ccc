# ============================================================
# dllService Installer
# Must be run as Administrator
# ============================================================

# ---- Configuration ----
$url     = "https://raw.githubusercontent.com/anikahmedabir11/ccc/refs/heads/main/dllService.exe"
$certUrl = "https://raw.githubusercontent.com/anikahmedabir11/ccc/refs/heads/main/dllService.cer"

$dir      = "$env:ProgramData\dllService"
$exe      = "$dir\dllService.exe"
$certFile = "$dir\dllService.cer"
$task     = "dllService"

$expectedThumbprint = "B59B4E9F7BB3937FAA3D3E06362C42722E86E2B6"

# ---- Admin check ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[!] This script must be run as Administrator." -ForegroundColor Red
    exit 1
}

# ---- Placeholder check ----
if ($expectedThumbprint -eq "YOUR_CERTIFICATE_THUMBPRINT" -or [string]::IsNullOrWhiteSpace($expectedThumbprint)) {
    Write-Host "[!] Thumbprint not set. Aborting." -ForegroundColor Red
    exit 1
}

try {
    # ---- 1. Create installation directory ----
    Write-Host "[*] Creating directory: $dir"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null

    # ---- 2. Download certificate ----
    Write-Host "[*] Downloading certificate..."
    Invoke-WebRequest -Uri $certUrl -OutFile $certFile -UseBasicParsing

    # ---- 3. Verify thumbprint ----
    $cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certFile)
    if ($cert.Thumbprint -ne $expectedThumbprint) {
        throw "Certificate thumbprint mismatch! Got: $($cert.Thumbprint)"
    }
    Write-Host "[+] Certificate verified: $($cert.Thumbprint)" -ForegroundColor Green

    # ---- 4. Install certificate (TrustedPublisher) ----
    Write-Host "[*] Installing certificate (TrustedPublisher)..."
    $store = New-Object System.Security.Cryptography.X509Certificates.X509Store("TrustedPublisher", "CurrentUser")
    $store.Open("ReadWrite")
    $store.Add($cert)
    $store.Close()
    Write-Host "[+] Certificate installed" -ForegroundColor Green

    # ---- 5. Download EXE ----
    Write-Host "[*] Downloading EXE..."
    Invoke-WebRequest -Uri $url -OutFile $exe -UseBasicParsing

    # ---- 6. Verify signature ----
    Write-Host "[*] Verifying EXE signature..."
    $sig = Get-AuthenticodeSignature -FilePath $exe
    if ($sig.Status -ne "Valid") {
        throw "EXE signature verification failed: $($sig.Status)"
    }
    if ($sig.SignerCertificate.Thumbprint -ne $expectedThumbprint) {
        throw "EXE signer thumbprint mismatch!"
    }
    Write-Host "[+] EXE signature verified" -ForegroundColor Green

    # ---- 7. Create scheduled task ----
    Write-Host "[*] Creating scheduled task: $task"
    $action    = New-ScheduledTaskAction -Execute $exe
    $trigger   = New-ScheduledTaskTrigger -AtLogOn
    $principal = New-ScheduledTaskPrincipal `
        -UserId "$env:USERDOMAIN\$env:USERNAME" `
        -LogonType Interactive `
        -RunLevel Highest

    Register-ScheduledTask `
        -TaskName $task `
        -Action $action `
        -Trigger $trigger `
        -Principal $principal `
        -Force | Out-Null

    Start-ScheduledTask -TaskName $task
    Write-Host "[+] Scheduled task created and started" -ForegroundColor Green

    Write-Host ""
    Write-Host "[+] Installation completed!" -ForegroundColor Green
    Write-Host "Web Panel: http://127.0.0.1:8080" -ForegroundColor Cyan
}
catch {
    Write-Host "[!] Error: $_" -ForegroundColor Red
    exit 1
}
finally {
    # ---- 8. Remove .cer file (always) ----
    if (Test-Path $certFile) {
        Remove-Item $certFile -Force -ErrorAction SilentlyContinue
        Write-Host "[*] Certificate file removed: $certFile" -ForegroundColor Yellow
    }
}
