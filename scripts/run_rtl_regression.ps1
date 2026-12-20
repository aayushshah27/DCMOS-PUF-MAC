
# DCMOS-PUF-MAC: Consolidated RTL Regression
# Runs each testbench independently using Icarus Verilog.

$ErrorActionPreference = "Stop"

# Always run from repository root.
$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $RepoRoot

$Passed = 0
$Failed = 0
$Results = @()

function Invoke-RegressionTest {
    param(
        [string]$Name,
        [string]$Top,
        [string[]]$Sources,
        [string]$Output
    )

    Write-Host ""
    Write-Host "========================================"
    Write-Host "TEST: $Name"
    Write-Host "========================================"

    & iverilog -g2012 -s $Top -o $Output @Sources

    if ($LASTEXITCODE -ne 0) {
        Write-Host "COMPILE FAILED: $Name" -ForegroundColor Red
        $script:Failed++
        $script:Results += "FAIL - $Name (compile)"
        return
    }

    & vvp $Output

    if ($LASTEXITCODE -ne 0) {
        Write-Host "SIMULATION FAILED: $Name" -ForegroundColor Red
        $script:Failed++
        $script:Results += "FAIL - $Name (simulation)"
        return
    }

    Write-Host "PASS: $Name" -ForegroundColor Green
    $script:Passed++
    $script:Results += "PASS - $Name"
}

# Check required tools.
if (-not (Get-Command iverilog -ErrorAction SilentlyContinue)) {
    throw "Icarus Verilog (iverilog) was not found in PATH."
}

if (-not (Get-Command vvp -ErrorAction SilentlyContinue)) {
    throw "Icarus Verilog runtime (vvp) was not found in PATH."
}

# 1. Standalone MAC unit
Invoke-RegressionTest `
    -Name "MAC Unit Functional Test" `
    -Top "mac_unit_tb" `
    -Sources @(
        "rtl/mac_unit.v",
        "simulation/mac_unit_tb.v"
    ) `
    -Output "simulation/mac_unit_regression.out"

# 2. Standalone shadow sampler
Invoke-RegressionTest `
    -Name "Shadow Sampler Test" `
    -Top "shadow_sampler_tb" `
    -Sources @(
        "rtl/shadow_sampler.v",
        "simulation/shadow_sampler_tb.v"
    ) `
    -Output "simulation/shadow_sampler_regression.out"

# 3. V2 MAC-PUF top functional test
Invoke-RegressionTest `
    -Name "V2 MAC-PUF Functional Test" `
    -Top "mac_puf_top_v2_tb" `
    -Sources @(
        "rtl/v2/mac_puf_top_v2.v",
        "simulation/v2/mac_puf_top_v2_tb.v"
    ) `
    -Output "simulation/v2/mac_puf_top_v2_regression.out"

# 4. V2 MAC-PUF stress test
Invoke-RegressionTest `
    -Name "V2 MAC-PUF Stress Test" `
    -Top "mac_puf_top_v2_stress_tb" `
    -Sources @(
        "rtl/v2/mac_puf_top_v2.v",
        "simulation/v2/mac_puf_top_v2_stress_tb.v"
    ) `
    -Output "simulation/v2/mac_puf_top_v2_stress_regression.out"

# Shared RTL for all array tests
$ArrayRTL = @(
    "rtl/v2/mac_puf_top_v2.v",
    "rtl/v2/mac_puf_array_v2.v"
)

# 5. 8-instance array test
Invoke-RegressionTest `
    -Name "8-Instance MAC Array Test" `
    -Top "mac_puf_array_v2_tb" `
    -Sources ($ArrayRTL + @("simulation/v2/mac_puf_array_v2_tb.v")) `
    -Output "simulation/v2/mac_puf_array_8_regression.out"

# 6. 16-instance array test
Invoke-RegressionTest `
    -Name "16-Instance MAC Array Test" `
    -Top "mac_puf_array_v2_16inst_tb" `
    -Sources ($ArrayRTL + @("simulation/v2/mac_puf_array_v2_16inst_tb.v")) `
    -Output "simulation/v2/mac_puf_array_16_regression.out"

# 7. 32-instance array test
Invoke-RegressionTest `
    -Name "32-Instance MAC Array Test" `
    -Top "mac_puf_array_v2_32inst_tb" `
    -Sources ($ArrayRTL + @("simulation/v2/mac_puf_array_v2_32inst_tb.v")) `
    -Output "simulation/v2/mac_puf_array_32_regression.out"

# 8. 64-instance array test
Invoke-RegressionTest `
    -Name "64-Instance MAC Array Test" `
    -Top "mac_puf_array_v2_64inst_tb" `
    -Sources ($ArrayRTL + @("simulation/v2/mac_puf_array_v2_64inst_tb.v")) `
    -Output "simulation/v2/mac_puf_array_64_regression.out"

# 9. 80-instance array test
Invoke-RegressionTest `
    -Name "80-Instance MAC Array Test" `
    -Top "mac_puf_array_v2_80inst_tb" `
    -Sources ($ArrayRTL + @("simulation/v2/mac_puf_array_v2_80inst_tb.v")) `
    -Output "simulation/v2/mac_puf_array_80_regression.out"

# 10. 100-instance array test
Invoke-RegressionTest `
    -Name "100-Instance MAC Array Test" `
    -Top "mac_puf_array_v2_100inst_tb" `
    -Sources ($ArrayRTL + @("simulation/v2/mac_puf_array_v2_100inst_tb.v")) `
    -Output "simulation/v2/mac_puf_array_100_regression.out"
# 11. V2 MAC-PUF challenge verification
Invoke-RegressionTest `
    -Name "V2 MAC-PUF Challenge Verification" `
    -Top "mac_puf_top_v2_challenge_tb" `
    -Sources @(
        "rtl/v2/mac_puf_top_v2.v",
        "simulation/v2/mac_puf_top_v2_challenge_tb.v"
    ) `
    -Output "simulation/v2/mac_puf_top_v2_challenge_regression.out"
# Final report
Write-Host ""
Write-Host "========================================"
Write-Host "       RTL REGRESSION SUMMARY"
Write-Host "========================================"

foreach ($Result in $Results) {
    if ($Result.StartsWith("PASS")) {
        Write-Host $Result -ForegroundColor Green
    }
    else {
        Write-Host $Result -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "Passed: $Passed"
Write-Host "Failed: $Failed"
Write-Host "Total : $($Passed + $Failed)"

if ($Failed -gt 0) {
    Write-Host "REGRESSION FAILED" -ForegroundColor Red
    exit 1
}

Write-Host "ALL RTL REGRESSION TESTS PASSED" -ForegroundColor Green
