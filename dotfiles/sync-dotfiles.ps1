<#
.SYNOPSIS
    Syncs Chezmoi managed dotfiles with remote repository.
.DESCRIPTION
    Pulls remote updates, applies them locally, re-adds local modifications to the
    chezmoi source directory, and pushes any new local changes to origin/main.
#>
[CmdletBinding()]
param(
    [switch]$Loop,
    [int]$IntervalSeconds = 300
)

$chezmoiSource = "C:\Users\aminj\.local\share\chezmoi"

function Invoke-DotfilesSync {
    Write-Host "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] Starting dotfiles synchronization..." -ForegroundColor Cyan

    try {
        # 1. Pull changes from remote repository
        Write-Host "Fetching and pulling latest changes from origin..."
        & git -C $chezmoiSource pull --rebase origin main

        # 2. Apply any pulled changes to local destination
        Write-Host "Applying chezmoi changes locally..."
        & chezmoi apply

        # 3. Check for local modifications in managed files and re-add them
        Write-Host "Checking for local modifications to managed files..."
        & chezmoi re-add

        # 4. Check if chezmoi source directory has uncommitted changes
        $status = & git -C $chezmoiSource status --porcelain
        if ($status) {
            Write-Host "Detected local changes in dotfiles. Committing and pushing..." -ForegroundColor Yellow
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            & git -C $chezmoiSource add .
            & git -C $chezmoiSource commit -m "sync(dotfiles): auto-update $timestamp"
            & git -C $chezmoiSource push origin main
            Write-Host "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] Successfully committed and pushed local changes." -ForegroundColor Green
        } else {
            Write-Host "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] Dotfiles are clean and up to date." -ForegroundColor Green
        }
    }
    catch {
        Write-Error "Error during dotfiles sync: $_"
    }
}

if ($Loop) {
    Write-Host "Starting dotfiles auto-sync loop (Interval: ${IntervalSeconds}s)... Press Ctrl+C to stop." -ForegroundColor Magenta
    while ($true) {
        Invoke-DotfilesSync
        Start-Sleep -Seconds $IntervalSeconds
    }
} else {
    Invoke-DotfilesSync
}
