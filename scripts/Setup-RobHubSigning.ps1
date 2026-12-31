#Requires -Version 5.1
<#
Run once on Windows with a JDK and GitHub CLI signed into github.com.
Use -Resume only after an interrupted upload from this same computer.
Keep an encrypted offline copy of both files. Losing the key breaks updates.
Do not run two setups at once. GitHub has no create-only secret operation.
#>
[CmdletBinding()]
param([switch]$Resume)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'This setup requires Windows.' }
if ($env:GH_DEBUG) { throw 'Disable GH_DEBUG before running setup.' }
$gh = (Get-Command gh.exe -CommandType Application).Source
$keytool = (Get-Command keytool.exe -CommandType Application).Source
$repo = 'Novakanator/RobHub'
$keyName = 'ROBHUB_KEYSTORE_BASE64'
$passwordName = 'ROBHUB_KEYSTORE_PASSWORD'
$backup = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'RobHubSigning'
$keyFile = Join-Path $backup 'robhub.p12'
$passwordFile = Join-Path $backup 'password.txt'
$receipt = Join-Path $backup 'keystore-uploaded.txt'
$owner = [Security.Principal.WindowsIdentity]::GetCurrent().User

function Get-SigningSecrets {
    $names = & $gh api --hostname github.com --paginate "repos/$repo/actions/secrets?per_page=100" --jq '.secrets[].name'
    if ($LASTEXITCODE -ne 0) { throw 'Cannot list Actions secrets. Check gh auth status and repository permissions.' }
    $names | Where-Object { $_ -in @($keyName, $passwordName) }
}

function Assert-PrivatePath([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Cannot use a linked backup path.' }
    $acl = Get-Acl -LiteralPath $Path
    if ($acl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $owner) { throw 'Unexpected backup owner.' }
    $rules = $acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])
    if ($rules.Count -eq 0) { throw 'Could not verify backup permissions.' }
    foreach ($rule in $rules) {
        if ($rule.IdentityReference -ne $owner) { throw 'The signing backup is not private.' }
    }
}

function Send-NewSecret([string]$Name, [string]$Value) {
    if (@(Get-SigningSecrets) -contains $Name) { throw "Refusing to overwrite $Name." }
    # Send exact ASCII bytes on stdin, without a shell, command-line value or newline.
    $process = [Diagnostics.Process]::new()
    $process.StartInfo.FileName = $gh
    $process.StartInfo.Arguments = "secret set $Name --repo github.com/$repo --app actions"
    $process.StartInfo.UseShellExecute = $false
    $process.StartInfo.RedirectStandardInput = $true
    try {
        [void]$process.Start()
        $bytes = [Text.Encoding]::ASCII.GetBytes($Value)
        $stream = $process.StandardInput.BaseStream
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Close()
        $process.WaitForExit()
        if ($process.ExitCode -ne 0) { throw "Uploading $Name failed. Keep the backup and retry with -Resume." }
    } finally {
        $process.Dispose()
    }
}

for ($dir = [IO.Directory]::GetParent($backup); $null -ne $dir; $dir = $dir.Parent) {
    if (Test-Path -LiteralPath (Join-Path $dir.FullName '.git')) { throw 'Refusing to store signing files inside a Git checkout.' }
}
$existing = @(Get-SigningSecrets)
if ($Resume) {
    if ($existing -contains $passwordName) { throw 'Signing password already exists. No changes made.' }
    Assert-PrivatePath $backup
} else {
    if ($existing.Count -gt 0) { throw 'RobHub signing secrets already exist. No changes made.' }
    if (Test-Path -LiteralPath $backup) { throw "Signing folder already exists at $backup. For an interrupted upload use -Resume." }
    [void](New-Item -ItemType Directory -Path $backup)
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true, $false)
    $acl.SetOwner($owner)
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $owner, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
    Set-Acl -LiteralPath $backup -AclObject $acl
    Assert-PrivatePath $backup
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random = [byte[]]::new(32)
    try { $rng.GetBytes($random) } finally { $rng.Dispose() }
    $password = [BitConverter]::ToString($random).Replace('-', '')
    [IO.File]::WriteAllText($passwordFile, $password, [Text.Encoding]::ASCII)
    & $keytool -genkeypair -alias robhub -keyalg RSA -keysize 3072 -validity 10000 `
        -dname 'CN=RobHub' -storetype PKCS12 -keystore $keyFile '-storepass:file' $passwordFile
    if ($LASTEXITCODE -ne 0) { throw "Key generation failed. Inspect $backup before retrying." }
}

Assert-PrivatePath $keyFile
Assert-PrivatePath $passwordFile
& $keytool -list -alias robhub -storetype PKCS12 -keystore $keyFile '-storepass:file' $passwordFile | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Unable to verify the local signing key. Nothing uploaded.' }
$digest = (Get-FileHash -LiteralPath $keyFile -Algorithm SHA256).Hash
if ($existing -contains $keyName) {
    if (!(Test-Path -LiteralPath $receipt) -or [IO.File]::ReadAllText($receipt) -ne $digest) {
        throw 'Existing GitHub key has no matching local upload receipt. Stopping to avoid a mismatched password.'
    }
} else {
    if (Test-Path -LiteralPath $receipt) { throw 'Previously uploaded key is missing from GitHub. Review manually.' }
    Send-NewSecret $keyName ([Convert]::ToBase64String([IO.File]::ReadAllBytes($keyFile)))
    [IO.File]::WriteAllText($receipt, $digest)
}
Send-NewSecret $passwordName ([IO.File]::ReadAllText($passwordFile))
if (@(Get-SigningSecrets).Count -ne 2) { throw 'Check GitHub Actions secret names before building.' }
Write-Host "Configured signing for $repo. Keep an encrypted offline backup of $backup."
