param(
    [string]$ProfilePath = (Join-Path $env:LOCALAPPDATA 'AssetOne\backend.env'),
    [switch]$Dialog
)

$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $ProfilePath -PathType Leaf)) {
    throw 'Chua tim thay cau hinh backend AssetOne.'
}

$configFile = (Get-Item -LiteralPath $ProfilePath).FullName
$configDir = Split-Path -Parent $configFile
$statusFile = Join-Path $configDir 'gmail-setup-status.txt'
$backend = Split-Path -Parent $PSScriptRoot
$gmailPattern = '^[a-z0-9._+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$'
$passwordPattern = '^[A-Za-z0-9]{16}$'
$copyFormatting = '[\s\p{Cf}]'

function Set-GmailSetupStatus([string]$stage) {
    $script:setupStage = $stage
    Set-Content -LiteralPath $statusFile -Value $stage -Encoding ascii
}

function Read-GmailCredential {
    if (!$Dialog) {
        $address = Read-Host 'Dia chi Gmail dung de gui ma'
        $secret = Read-Host 'Mat khau ung dung Google (16 ky tu)' -AsSecureString
        return [PSCredential]::new($address, $secret)
    }

    $form = [Windows.Forms.Form]::new()
    $form.Text = 'AssetOne - Ket noi Gmail gui ma'
    $form.ClientSize = [Drawing.Size]::new(440, 238)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $addressLabel = [Windows.Forms.Label]::new()
    $addressLabel.Text = 'Gmail dung de gui thu'
    $addressLabel.SetBounds(16, 16, 408, 22)
    $addressInput = [Windows.Forms.TextBox]::new()
    $addressInput.AccessibleName = $addressLabel.Text
    $addressInput.SetBounds(16, 42, 408, 28)
    $passwordLabel = [Windows.Forms.Label]::new()
    $passwordLabel.Text = 'Mat khau ung dung Google (16 ky tu)'
    $passwordLabel.SetBounds(16, 82, 408, 22)
    $passwordInput = [Windows.Forms.TextBox]::new()
    $passwordInput.AccessibleName = $passwordLabel.Text
    $passwordInput.UseSystemPasswordChar = $true
    $passwordInput.SetBounds(16, 108, 408, 28)
    $validation = [Windows.Forms.Label]::new()
    $validation.ForeColor = [Drawing.Color]::Firebrick
    $validation.SetBounds(16, 145, 408, 36)

    $save = [Windows.Forms.Button]::new()
    $save.Text = 'Xac thuc va luu'
    $save.SetBounds(272, 190, 152, 32)
    $save.Tag = @{
        Address = $addressInput
        Password = $passwordInput
        Feedback = $validation
        Form = $form
        GmailPattern = $gmailPattern
        PasswordPattern = $passwordPattern
        CopyFormatting = $copyFormatting
        StatusFile = $statusFile
    }
    $save.Add_Click({
        param($button, $eventArgs)
        $inputFields = $button.Tag
        if ($inputFields.Address.Text.Trim() -notmatch $inputFields.GmailPattern) {
            $inputFields.Feedback.Text = 'Nhap dia chi Gmail day du, gom ca @gmail.com.'
            Set-Content -LiteralPath $inputFields.StatusFile -Value 'INVALID_GMAIL_FORMAT' -Encoding ascii
            [void]$inputFields.Address.Focus()
            return
        }
        if (($inputFields.Password.Text -replace $inputFields.CopyFormatting, '') -notmatch $inputFields.PasswordPattern) {
            $inputFields.Feedback.Text = 'Dan Mat khau ung dung Google gom 16 ky tu.'
            Set-Content -LiteralPath $inputFields.StatusFile -Value 'INVALID_APP_PASSWORD_FORMAT' -Encoding ascii
            [void]$inputFields.Password.Focus()
            return
        }
        $inputFields.Form.DialogResult = [Windows.Forms.DialogResult]::OK
    })

    $cancel = [Windows.Forms.Button]::new()
    $cancel.Text = 'Huy'
    $cancel.DialogResult = [Windows.Forms.DialogResult]::Cancel
    $cancel.SetBounds(176, 190, 84, 32)
    $form.Controls.AddRange(@($addressLabel, $addressInput, $passwordLabel, $passwordInput, $validation, $cancel, $save))
    $form.AcceptButton = $save
    $form.CancelButton = $cancel
    $form.ActiveControl = $addressInput
    try {
        if ($form.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { return $null }
        $secret = [Security.SecureString]::new()
        foreach ($character in $passwordInput.Text.ToCharArray()) {
            $secret.AppendChar($character)
        }
        $secret.MakeReadOnly()
        return [PSCredential]::new($addressInput.Text, $secret)
    }
    finally {
        $passwordInput.Clear()
        $form.Dispose()
    }
}

function Show-GmailSetupResult([string]$message) {
    if ($Dialog) {
        [void][Windows.Forms.MessageBox]::Show($message, 'AssetOne - Gmail', 'OK')
    } else {
        Write-Host $message
    }
}

$verify = @'
import { createGmailRecoveryTransport } from './src/services/recovery-mailer.js';

const transport = createGmailRecoveryTransport(
  process.env.ASSETONE_GMAIL_SETUP_USER,
  process.env.ASSETONE_GMAIL_SETUP_PASSWORD,
);
try {
  await transport.verify();
} catch (error) {
  console.log(error.code === 'EAUTH'
    ? 'Google tu choi xac thuc. Hay kiem tra dia chi va Mat khau ung dung.'
    : 'Khong the ket noi Gmail qua SMTP.');
  process.exitCode = error.code === 'EAUTH' ? 2 : 3;
}
'@

$temporary = Join-Path $configDir ('.backend-gmail-' + [guid]::NewGuid().ToString('n') + '.tmp')
if ($Dialog) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
}
try {
    Set-GmailSetupStatus 'WAITING_INPUT'
    $credential = Read-GmailCredential
    if (!$credential) {
        Set-GmailSetupStatus 'CANCELLED'
        return
    }
    $gmail = $credential.UserName.Trim().ToLowerInvariant()
    $appPassword = $credential.GetNetworkCredential().Password -replace $copyFormatting, ''
    $credential.Password.Dispose()
    $credential = $null
    if ($gmail -notmatch $gmailPattern) {
        Set-GmailSetupStatus 'INVALID_GMAIL_FORMAT'
        throw 'Nhap dia chi Gmail day du, gom ca @gmail.com.'
    }
    if ($appPassword -notmatch $passwordPattern) {
        Set-GmailSetupStatus 'INVALID_APP_PASSWORD_FORMAT'
        throw 'Dan Mat khau ung dung Google gom 16 ky tu.'
    }

    Set-GmailSetupStatus 'CHECKING_GMAIL'
    Push-Location -LiteralPath $backend
    try {
        $env:ASSETONE_GMAIL_SETUP_USER = $gmail
        $env:ASSETONE_GMAIL_SETUP_PASSWORD = $appPassword
        & node.exe --input-type=module -e $verify
        if ($LASTEXITCODE -eq 2) {
            Set-GmailSetupStatus 'GMAIL_AUTH_FAILED'
            throw 'Google tu choi xac thuc. Hay kiem tra Gmail gui thu va Mat khau ung dung.'
        }
        if ($LASTEXITCODE -ne 0) {
            Set-GmailSetupStatus 'GMAIL_CHECK_FAILED'
            throw 'Khong the xac thuc Gmail qua SMTP. Cau hinh chua duoc luu.'
        }
    }
    finally {
        Remove-Item Env:ASSETONE_GMAIL_SETUP_USER -ErrorAction SilentlyContinue
        Remove-Item Env:ASSETONE_GMAIL_SETUP_PASSWORD -ErrorAction SilentlyContinue
        Pop-Location
    }

    Set-GmailSetupStatus 'SAVING'
    $lines = @([IO.File]::ReadAllLines($configFile) | Where-Object {
        $_ -notmatch '^\s*(?:export\s+)?RESET_MAIL_GMAIL_(?:USER|APP_PASSWORD)\s*='
    })
    $lines += "RESET_MAIL_GMAIL_USER=$gmail"
    $lines += "RESET_MAIL_GMAIL_APP_PASSWORD=$appPassword"
    [IO.File]::WriteAllLines($temporary, $lines, [Text.UTF8Encoding]::new($false))
    [IO.File]::Replace($temporary, $configFile, [NullString]::Value)
    Set-GmailSetupStatus 'SAVED'
    Show-GmailSetupResult 'Da xac thuc Gmail va luu cau hinh. Khoi dong lai backend de ap dung.'
}
catch {
    if ($setupStage -eq 'SAVING') {
        Set-GmailSetupStatus 'SAVE_FAILED'
        Show-GmailSetupResult 'Gmail da xac thuc, nhung khong ghi duoc cau hinh backend.'
    } else {
        if ($setupStage -eq 'WAITING_INPUT') {
            Set-GmailSetupStatus 'INPUT_FAILED'
        }
        Show-GmailSetupResult $_.Exception.Message
    }
    exit 1
}
finally {
    $appPassword = $null
    if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
}
