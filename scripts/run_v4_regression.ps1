
$ErrorActionPreference = 'Stop'

$Root = Split-Path -Parent $PSScriptRoot
$Rtl = Join-Path $Root 'rtl\v4'
$Sim = Join-Path $Root 'simulation\v4'
$Build = Join-Path $Sim 'build'

New-Item -ItemType Directory -Force -Path $Build | Out-Null

$Passed = 0
$Failed = 0
$Results = @()

$Top = Join-Path $Rtl 'mac_puf_top_v4.v'
$Array = Join-Path $Rtl 'mac_puf_array_v4.v'

function Invoke-Test {
    param(
        [string]$Name,
        [string[]]$Sources,
        [string[]]$Parameters = @(),
        [string]$ExpectedPassText
    )

    $Out = Join-Path $Build (($Name -replace '[^A-Za-z0-9_-]', '_') + '.out')

    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "TEST: $Name" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan

    $CompileArgs = @('-g2012') + $Parameters + @('-o', $Out) + $Sources

    & iverilog @CompileArgs

    if ($LASTEXITCODE -ne 0) {
        Write-Host "COMPILE FAILED: $Name" -ForegroundColor Red
        $script:Failed++
        $script:Results += "FAIL | $Name | Compilation"
        return
    }

    $Output = & vvp $Out 2>&1
    $SimExitCode = $LASTEXITCODE

    $Output | ForEach-Object { Write-Host $_ }

    $Text = $Output -join "`n"

    $HasPass = $Text -match [regex]::Escape($ExpectedPassText)
    $HasFail = $Text -match '\bFAIL\b'

    if (($SimExitCode -eq 0) -and $HasPass -and (-not $HasFail)) {
        Write-Host "REGRESSION PASS: $Name" -ForegroundColor Green
        $script:Passed++
        $script:Results += "PASS | $Name"
    }
    else {
        Write-Host "REGRESSION FAILED: $Name" -ForegroundColor Red
        $script:Failed++
        $script:Results += "FAIL | $Name | Test output or simulator status"
    }
}

# -------------------------------------------------
# 1. Single MAC
# -------------------------------------------------

Invoke-Test `
    -Name 'V4 Single MAC' `
    -Sources @(
        $Top,
        (Join-Path $Sim 'mac_puf_top_v4_tb.v')
    ) `
    -ExpectedPassText 'V4 SINGLE MAC PASS'

# -------------------------------------------------
# 2. Array scaling
# -------------------------------------------------

foreach ($N in @(8, 16, 32, 64, 80, 100)) {

    Invoke-Test `
        -Name "V4 Array ${N} MACs" `
        -Sources @(
            $Top,
            $Array,
            (Join-Path $Sim 'mac_puf_array_v4_tb.v')
        ) `
        -Parameters @("-Pmac_puf_array_v4_tb.NUM_MACS=$N") `
        -ExpectedPassText "V4 ARRAY PASS: $N MAC instances"
}

# -------------------------------------------------
# 3. Challenge verification
# -------------------------------------------------

Invoke-Test `
    -Name 'V4 Challenge Verification' `
    -Sources @(
        $Top,
        (Join-Path $Sim 'mac_puf_top_v4_challenge_tb.v')
    ) `
    -ExpectedPassText 'V4 CHALLENGE PASS'

# -------------------------------------------------
# 4. Final summary
# -------------------------------------------------

Write-Host "`n========================================"
Write-Host "       V4 REGRESSION SUMMARY"
Write-Host "========================================"

foreach ($Result in $Results) {
    if ($Result.StartsWith('PASS')) {
        Write-Host $Result -ForegroundColor Green
    }
    else {
        Write-Host $Result -ForegroundColor Red
    }
}

Write-Host "----------------------------------------"
Write-Host "Passed: $Passed"
Write-Host "Failed: $Failed"
Write-Host "Total : $($Passed + $Failed)"
Write-Host "----------------------------------------"

if ($Failed -eq 0) {
    Write-Host "ALL V4 REGRESSION TESTS PASSED" -ForegroundColor Green
    exit 0
}
else {
    Write-Host "V4 REGRESSION FAILED" -ForegroundColor Red
    exit 1
}
