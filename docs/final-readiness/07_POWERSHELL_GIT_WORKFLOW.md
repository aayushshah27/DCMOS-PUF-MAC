# PowerShell: copy, inspect, stage and push the readiness pack

These commands assume the repository is at `C:\Users\AAYUSH\github\DCMOS-PUF-MAC` and the intended branch is `experiment/jan32-acquisition`. Adjust the path if your local checkout differs.

## 1. Extract the downloaded pack

```powershell
$Repo = "C:\Users\AAYUSH\github\DCMOS-PUF-MAC"
$Zip  = Join-Path $HOME "Downloads\AAYUSH_Final_Readiness_Pack.zip"
$Temp = Join-Path $env:TEMP "AAYUSH_Final_Readiness_Pack"

if (Test-Path $Temp) { Remove-Item $Temp -Recurse -Force }
Expand-Archive -LiteralPath $Zip -DestinationPath $Temp
Get-ChildItem (Join-Path $Temp "docs\final-readiness") -Recurse
```

## 2. Copy only the new documentation folder into the repository

```powershell
$Source = Join-Path $Temp "docs\final-readiness"
$Dest   = Join-Path $Repo "docs\final-readiness"

New-Item -ItemType Directory -Force -Path (Split-Path $Dest) | Out-Null
if (Test-Path $Dest) {
    Write-Host "Destination already exists. Review it before overwriting." -ForegroundColor Yellow
    throw "Stop: docs\final-readiness already exists. Compare or back it up first."
}
Copy-Item -LiteralPath $Source -Destination $Dest -Recurse
```

If the destination already exists, do not blindly overwrite it. Compare the folders first and merge deliberately.

## 3. Check the copied files

```powershell
Set-Location $Repo
Get-ChildItem .\docs\final-readiness -Recurse
Get-Content .\docs\final-readiness\01_AAYUSH_WORKPLAN_AND_BRINGUP.md -TotalCount 35
Get-Content .\docs\final-readiness\03_ANALYSIS_HANDOFF.md -TotalCount 35
Import-Csv .\docs\final-readiness\04_EVIDENCE_REGISTER.csv | Format-Table Evidence_ID,Owner,Status -AutoSize
Import-Csv .\docs\final-readiness\templates\05_BOARD_RUN_LOG_TEMPLATE.csv | Format-Table board_id -AutoSize
```

## 4. Confirm branch and inspect the diff

```powershell
Set-Location $Repo
git status --short
git branch --show-current
git log -1 --oneline
```

If you are not already on the intended branch:

```powershell
git fetch origin
git switch experiment/jan32-acquisition
git pull --ff-only origin experiment/jan32-acquisition
```

Then inspect only the documentation addition:

```powershell
git status --short
git diff --no-index -- NUL .\docs\final-readiness\README.md
```

The last command may return a non-zero code because it compares a new file to a nonexistent file; that is expected. Review the files directly. Do not stage any unrelated modifications.

## 5. Stage only the new folder and inspect staged changes

```powershell
git add docs/final-readiness
git diff --cached --stat
git diff --cached --check
git status --short
```

Confirm that the staged changes contain only `docs/final-readiness/`. If any RTL, bitstream, HWH, acquisition script, or unrelated file appears, unstage it before proceeding.

## 6. Commit and push

```powershell
git commit -m "Add final pre-hardware readiness and paper handoff docs"
git push origin experiment/jan32-acquisition
git log -1 --oneline
```

Record the resulting commit hash and add it to the WhatsApp group update if useful. Do not force-push and do not merge into `main` as part of this documentation-only task.

## 7. Post-push verification

```powershell
git status --short
git show --stat --oneline HEAD
```

Expected: clean working tree and only the new documentation files in the commit.
